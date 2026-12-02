class_name TurretFX
extends Node3D
## Looks and feel of the turret gun: laser sight, muzzle flash, recoil, bullet tracer,
## impact effects and hit-stop. It needs NO changes to turret.gd: it finds the Turret it
## belongs to, listens to its signals, and turns off the turret's screen crosshair.
##
## Put this script on a Marker3D called "Muzzle", as a child of the turret's PitchPivot,
## placed at the tip of the barrel (its -Z axis points the way the gun points).
##
## What it uses from the Turret: the signals shot_fired(hit), interaction_started and
## interaction_ended; the properties is_interacting, view_point, max_range, hit_mask,
## show_crosshair. Everything visual is built in code.

@export_group("Nodes")
## Kicks back on every shot. Found by name (GunMesh, next to this node) if left empty.
@export var gun_mesh: Node3D

@export_group("Laser")
@export var laser_color: Color = Color(1.0, 0.1, 0.1)
## Beam thickness in metres. Keep it fairly thick: the retro post effect renders at a
## low resolution, and a very thin beam flickers in and out.
@export var beam_width: float = 0.02
## Dot size in metres per metre of distance, so it looks the same size at any range.
@export var dot_size: float = 0.02
## Smallest the dot gets, in metres, when the target is very close.
@export var min_dot_size: float = 0.04

@export_group("Muzzle Flash")
@export var flash_color: Color = Color(1.0, 0.65, 0.2)
## Width of the flash shape in metres.
@export var flash_size: float = 0.5
## How long the flash and its light last, in seconds.
@export var flash_time: float = 0.06
@export var flash_light_energy: float = 3.0
@export var flash_light_range: float = 6.0

@export_group("Recoil")
## How far the gun slides back, in metres.
@export var recoil_distance: float = 0.06
## How far the view tilts up, in degrees. Keep it small: the shot is fired from the view.
@export var camera_kick_degrees: float = 0.6
## Seconds to snap back, then to settle forward again.
@export var recoil_kick_time: float = 0.03
@export var recoil_recover_time: float = 0.12

@export_group("Tracer")
## The bright streak that flies from the muzzle to where the shot lands.
@export var tracer_color: Color = Color(1.0, 0.9, 0.5)
@export var tracer_width: float = 0.04
## Length of the streak in metres (shorter if the shot lands closer than this).
@export var tracer_length: float = 3.0
## How long the streak takes to fly the whole way, in seconds.
@export var tracer_time: float = 0.07

@export_group("Wall Impact")
@export var wall_spark_color: Color = Color(1.0, 0.8, 0.3)
@export var wall_spark_count: int = 8
@export var wall_flash_size: float = 0.18

@export_group("Enemy Impact")
@export var blood_color: Color = Color(0.55, 0.02, 0.02)
@export var blood_count: int = 14
@export var blood_flash_size: float = 0.14

@export_group("Hit Stop")
## Seconds the game freezes when a shot hits an enemy. 0 turns it off. Keep it short:
## with a fast fire rate it adds up (6 shots a second x 0.04 s = a quarter of the time).
@export_range(0.0, 0.3, 0.005) var hit_stop_time: float = 0.04
## Game speed during the freeze: 0 = completely still, 1 = no freeze at all.
@export_range(0.0, 1.0, 0.01) var hit_stop_speed: float = 0.05

const _FLASH_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;

uniform vec4 flash_color : source_color = vec4(1.0, 0.65, 0.2, 1.0);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float angle = atan(p.y, p.x);
	// A six-pointed star with a hard edge, to match the chunky retro look.
	float star_radius = 0.45 + 0.55 * abs(cos(angle * 3.0));
	float outer = step(r, star_radius);
	float core = step(r, 0.3);
	ALBEDO = mix(flash_color.rgb, vec3(1.0), core) * outer;
}
"""

var _turret: Turret
var _player: Node
var _view_point: Node3D
var _view_rest: Basis
var _gun_rest: Vector3

var _beam: MeshInstance3D
var _dot: MeshInstance3D
var _flash: MeshInstance3D
var _flash_light: OmniLight3D
## Where the laser pointed last frame. A shot that hits nothing flies to here.
var _laser_target: Vector3

var _flash_tween: Tween
var _recoil_tween: Tween
var _recoil_amount: float = 0.0
var _hit_stopping: bool = false


func _ready() -> void:
	var node := get_parent()
	while node != null and not node is Turret:
		node = node.get_parent()
	_turret = node as Turret
	if _turret == null:
		push_error("TurretFX (%s) must be inside a Turret." % name)
		return

	if gun_mesh == null and get_parent() != null:
		gun_mesh = get_parent().find_child("GunMesh", true, false) as Node3D
	if gun_mesh == null:
		push_warning("TurretFX can't find a GunMesh next to it, so the gun won't kick back.")
	else:
		_gun_rest = gun_mesh.position

	_build_laser()
	_build_flash()

	_turret.show_crosshair = false  # the laser sight shows where the gun is aiming instead
	_turret.shot_fired.connect(_on_shot_fired)
	_turret.interaction_started.connect(_on_interaction_started)
	_turret.interaction_ended.connect(_on_interaction_ended)


func _exit_tree() -> void:
	if _hit_stopping:
		Engine.time_scale = 1.0  # never leave the game frozen
		_hit_stopping = false


func _process(_delta: float) -> void:
	if _turret == null:
		return
	if not _turret.is_interacting:
		_hide_laser()
		return

	var camera := get_viewport().get_camera_3d()
	if camera == null:
		_hide_laser()
		return

	var hit := _ray(camera)
	if hit.is_empty():
		_show_laser(_camera_end(camera), Vector3.UP, false)
	else:
		_show_laser(hit.position, hit.normal, true)


func _on_interaction_started(player: Node) -> void:
	_player = player
	_view_point = _turret.view_point
	# The camera rides on the view point, so tilting it kicks the view.
	if _view_point != null and _recoil_amount == 0.0:
		_view_rest = _view_point.basis


func _on_interaction_ended(_player_node: Node) -> void:
	_stop()


## Every shot the turret fires: flash, recoil, tracer, impact and hit-stop.
func _on_shot_fired(hit: Dictionary) -> void:
	var from := global_position
	var camera := get_viewport().get_camera_3d()

	var to := _laser_target
	var normal := Vector3.UP
	var enemy: Enemy = null
	if not hit.is_empty():
		to = hit.position
		normal = hit.normal
		enemy = _find_enemy(hit.collider as Node)
	elif camera != null:
		to = _camera_end(camera)

	_play_flash()
	_play_recoil()
	_spawn_tracer(from, to)

	if not hit.is_empty():
		_spawn_impact(to, normal, enemy != null)
	if enemy != null:
		_hit_stop()


# --- Laser -----------------------------------------------------------------

## The same ray the turret fires, so the dot lands exactly where the bullet will.
func _ray(camera: Camera3D) -> Dictionary:
	var from := camera.global_position
	var to := _camera_end(camera)
	var mask: int = _turret_value("hit_mask", 0xFFFFFFFF)

	var exclude: Array[RID] = [_turret.get_rid()]
	if _player is CollisionObject3D:
		exclude.append((_player as CollisionObject3D).get_rid())

	var query := PhysicsRayQueryParameters3D.create(from, to, mask, exclude)
	return get_world_3d().direct_space_state.intersect_ray(query)


func _camera_end(camera: Camera3D) -> Vector3:
	var max_range: float = _turret_value("max_range", 100.0)
	return camera.global_position - camera.global_transform.basis.z * max_range


## Reads a property of the turret, or a default if it doesn't have it any more.
func _turret_value(property: String, fallback: Variant) -> Variant:
	var value: Variant = _turret.get(property)
	return fallback if value == null else value


## Draws the beam from the muzzle to `target`. The dot only shows if the shot would
## actually land on something (`has_hit`); `normal` is the surface it lands on.
func _show_laser(target: Vector3, normal: Vector3, has_hit: bool) -> void:
	_laser_target = target
	var from := global_position
	var offset := target - from
	var length := offset.length()
	if length < 0.01:
		_hide_laser()
		return

	var direction := offset / length
	_beam.global_transform = _stretched_between(from, direction, 0.0, length, beam_width)
	_beam.visible = true

	_dot.visible = has_hit
	if has_hit:
		var size := maxf(length * dot_size, min_dot_size)
		var dot_basis := Basis.from_scale(Vector3.ONE * size)
		# Lifted off the surface a little so it doesn't sink into it.
		_dot.global_transform = Transform3D(dot_basis, target + normal * size * 0.25)


func _hide_laser() -> void:
	if _beam == null:
		return
	if _beam.visible:
		_beam.visible = false
	if _dot.visible:
		_dot.visible = false


func _build_laser() -> void:
	var beam_mesh := BoxMesh.new()
	beam_mesh.size = Vector3.ONE  # scaled to the right length every frame
	beam_mesh.material = _unshaded_material(laser_color)
	_beam = _make_mesh_instance(beam_mesh, self)

	var dot_mesh := SphereMesh.new()
	dot_mesh.radius = 0.5
	dot_mesh.height = 1.0
	dot_mesh.radial_segments = 8  # low poly on purpose
	dot_mesh.rings = 4
	dot_mesh.material = _unshaded_material(laser_color.lerp(Color.WHITE, 0.4))
	_dot = _make_mesh_instance(dot_mesh, self)


# --- Muzzle flash and recoil -------------------------------------------------

func _stop() -> void:
	_hide_laser()
	if _flash_tween != null:
		_flash_tween.kill()
	if _recoil_tween != null:
		_recoil_tween.kill()
	_end_flash()
	_apply_recoil(0.0)


func _build_flash() -> void:
	var shader := Shader.new()
	shader.code = _FLASH_SHADER
	var flash_material := ShaderMaterial.new()
	flash_material.shader = shader
	flash_material.set_shader_parameter("flash_color", flash_color)

	var quad := QuadMesh.new()
	quad.size = Vector2(flash_size, flash_size)
	quad.material = flash_material

	_flash = MeshInstance3D.new()
	_flash.mesh = quad
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.position = Vector3(0.0, 0.0, -flash_size * 0.25)  # a little in front of the barrel
	_flash.visible = false
	add_child(_flash)

	_flash_light = OmniLight3D.new()
	_flash_light.light_color = flash_color
	_flash_light.omni_range = flash_light_range
	_flash_light.shadow_enabled = false
	_flash_light.position = Vector3(0.0, 0.0, -0.3)
	_flash_light.visible = false
	add_child(_flash_light)


func _play_flash() -> void:
	# A different rotation and size each shot, so the flash doesn't look copy-pasted.
	_flash.rotation.z = randf() * TAU
	_flash.scale = Vector3.ONE * randf_range(0.8, 1.25)
	_flash.visible = true

	_flash_light.light_energy = flash_light_energy
	_flash_light.visible = true

	if _flash_tween != null:
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_property(_flash_light, "light_energy", 0.0, flash_time)
	_flash_tween.tween_callback(_end_flash)


func _end_flash() -> void:
	_flash.visible = false
	_flash_light.visible = false


func _play_recoil() -> void:
	if _recoil_tween != null:
		_recoil_tween.kill()
	# Starts from wherever the last recoil got to, so rapid fire doesn't jerk.
	_recoil_tween = create_tween()
	_recoil_tween.tween_method(_apply_recoil, _recoil_amount, 1.0, recoil_kick_time) \
			.set_ease(Tween.EASE_OUT)
	_recoil_tween.tween_method(_apply_recoil, 1.0, 0.0, recoil_recover_time) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


## amount: 0 = at rest, 1 = fully kicked back.
func _apply_recoil(amount: float) -> void:
	_recoil_amount = amount
	if gun_mesh != null:
		# The gun points along -Z, so back is +Z.
		gun_mesh.position = _gun_rest + Vector3(0.0, 0.0, recoil_distance * amount)
	if _view_point != null:
		_view_point.basis = _view_rest * Basis(Vector3.RIGHT, deg_to_rad(camera_kick_degrees) * amount)


# --- Tracer ------------------------------------------------------------------

## A short bright streak that flies from `from` to `to`, then vanishes.
func _spawn_tracer(from: Vector3, to: Vector3) -> void:
	var scene := get_tree().current_scene
	var offset := to - from
	var length := offset.length()
	if scene == null or length < 0.1:
		return

	var direction := offset / length
	var segment := minf(tracer_length, length)

	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE
	mesh.material = _unshaded_material(tracer_color)
	var streak := _make_mesh_instance(mesh, scene)
	streak.visible = true

	# t goes 0 -> 1. The front of the streak runs to the target and stops there,
	# while the back catches up and swallows it.
	var travel := length + segment
	var fly := func(t: float) -> void:
		var head := minf(t * travel, length)
		var tail := maxf(t * travel - segment, 0.0)
		streak.global_transform = _stretched_between(
				from, direction, tail, maxf(head - tail, 0.001), tracer_width)

	var tween := streak.create_tween()
	tween.tween_method(fly, 0.0, 1.0, tracer_time)
	tween.tween_callback(streak.queue_free)


# --- Impacts -----------------------------------------------------------------

## Different looks: sparks and a yellow flash on walls, a red spray on enemies.
func _spawn_impact(point: Vector3, normal: Vector3, on_enemy: bool) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	if normal.length() < 0.1:
		normal = Vector3.UP
	normal = normal.normalized()

	if on_enemy:
		_spawn_flash_ball(scene, point + normal * 0.03, blood_color, blood_flash_size)
		_spawn_particles(scene, point, normal, blood_color, blood_count, {
				"lifetime": 0.55, "speed_min": 1.5, "speed_max": 4.0, "gravity": 12.0,
				"size": 0.07, "spread": 55.0})
	else:
		_spawn_flash_ball(scene, point + normal * 0.03, wall_spark_color, wall_flash_size)
		_spawn_particles(scene, point, normal, wall_spark_color, wall_spark_count, {
				"lifetime": 0.35, "speed_min": 2.5, "speed_max": 6.0, "gravity": 9.0,
				"size": 0.04, "spread": 45.0})


## A quick blob that pops up at the impact and shrinks away.
func _spawn_flash_ball(scene: Node, point: Vector3, color: Color, size: float) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 8
	mesh.rings = 4
	mesh.material = _unshaded_material(color)

	var ball := _make_mesh_instance(mesh, scene)
	ball.visible = true
	ball.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * size), point)

	var tween := ball.create_tween()
	tween.tween_property(ball, "scale", Vector3.ZERO, 0.1)
	tween.tween_callback(ball.queue_free)


func _spawn_particles(scene: Node, point: Vector3, normal: Vector3, color: Color,
		count: int, look: Dictionary) -> void:
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE * look.size
	cube.material = _unshaded_material(color)

	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, 0.0))

	var particles := CPUParticles3D.new()
	particles.mesh = cube
	particles.amount = count
	particles.lifetime = look.lifetime
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.local_coords = false
	particles.direction = normal
	particles.spread = look.spread
	particles.initial_velocity_min = look.speed_min
	particles.initial_velocity_max = look.speed_max
	particles.gravity = Vector3(0.0, -look.gravity, 0.0)
	particles.scale_amount_curve = shrink
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.finished.connect(particles.queue_free)

	scene.add_child(particles)
	particles.global_position = point
	particles.emitting = true


# --- Hit-stop ----------------------------------------------------------------

## Freezes the whole game for a moment. It can't stack: hits during a freeze don't
## start another one.
func _hit_stop() -> void:
	if hit_stop_time <= 0.0 or _hit_stopping:
		return
	_hit_stopping = true
	Engine.time_scale = hit_stop_speed
	# The last argument makes the timer ignore the slowdown, or it would never end.
	await get_tree().create_timer(hit_stop_time, true, false, true).timeout
	Engine.time_scale = 1.0
	_hit_stopping = false


# --- Helpers -----------------------------------------------------------------

## The Enemy a collider belongs to, if any (walks up from the hit zone).
func _find_enemy(collider: Node) -> Enemy:
	var node := collider
	while node != null:
		if node is Enemy:
			return node as Enemy
		node = node.get_parent()
	return null


## A box transform that starts `start` metres from `origin` along `direction`, is
## `length` long, and `width` thick. (The box mesh is 1 m wide, centred on its origin.)
func _stretched_between(origin: Vector3, direction: Vector3, start: float,
		length: float, width: float) -> Transform3D:
	var up := Vector3.UP if absf(direction.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	var box_basis := Basis.looking_at(direction, up) \
			* Basis.from_scale(Vector3(width, width, length))
	return Transform3D(box_basis, origin + direction * (start + length * 0.5))


func _unshaded_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.disable_fog = true
	return material


## A mesh that ignores its parent's movement: its transform is set in world space.
func _make_mesh_instance(mesh: Mesh, parent: Node) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.top_level = true
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.visible = false
	parent.add_child(instance)
	return instance

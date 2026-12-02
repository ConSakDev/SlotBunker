class_name Enemy
extends Node3D
## Base enemy. Walks down the hallway toward the door at its end, the way its
## Movement behavior decides (straight, stumbling...), then attacks the door.
## It has health and takes damage through its hit zones (see hitbox.gd).
##
## The turret shoots a Hitbox, the Hitbox tells this enemy which zone was hit,
## and this enemy decides what that means. Later systems (the wave spawner, the
## style system) just listen to the signals below.
##
## Expected scene layout (a plain Node3D root, nothing else needed):
##   Enemy (Node3D)                 <- this script
##   ├─ Body (AnimatableBody3D)     <- hitbox.gd, Zone = Body
##   │  ├─ CollisionShape3D
##   │  └─ MeshInstance3D
##   └─ Head (AnimatableBody3D)     <- hitbox.gd, Zone = Head, higher damage multiplier
##      ├─ CollisionShape3D
##      └─ MeshInstance3D
##
## The enemy faces -Z (like everything in Godot), so model it facing -Z.
## Its origin is at its feet.
##
## Every enemy joins the group "enemies" (the trinket effects use it to find them).
## Status effects it can have: oil and burning (Oil Rounds), slowed (glue puddles)
## and pulled (black holes). Oil and fire show as a coat over every mesh of the enemy.
##
## Health bar: a thin vertical bar on the front of its torso (the way Dead Space shows
## the hero's health on his back). It is built by this script, so there is nothing to
## add to the enemy scene. It starts blue, turns yellow as the health drops and red when
## it is critical. See the "Health Bar" group in the Inspector for size, place and colours.

enum Zone { BODY, HEAD }

## Emitted on every hit that connects, with how much damage it did after the zone multiplier.
signal damaged(amount: float, zone: Zone, hit: Dictionary)
## `zone` and `hit` describe the killing shot, which the style system will use.
## `hit` can carry "blood_mult" (a blood bonus from Serrated / Slayer rounds).
signal died(enemy: Enemy, zone: Zone, hit: Dictionary)
## It got to the door at the end of the hallway and will now attack it.
signal reached_door(enemy: Enemy)

@export var max_health: float = 30.0
## How fast it advances toward the door, in metres per second. Movement
## behaviors may speed it up or slow it down from moment to moment.
@export var move_speed: float = 1.0
## Prints hits and arrivals to the Output panel.
@export var debug_prints: bool = true

@export_group("Type")
## Elites take only a percentage of their max health from a black hole instead of
## dying outright. Tick it on the root of every elite enemy scene.
@export var is_elite: bool = false

@export_group("Hallway")
## The hallway it walks down. The spawner will set this; for a hand-placed enemy
## assign it in the Inspector.
@export var hallway: Hallway
## How it moves. Leave empty to walk straight at the door. Each enemy gets its own copy.
@export var movement: MovementBehavior
## It stops this far before the door line.
@export_range(0.05, 5.0, 0.05, "or_greater") var stop_distance: float = 0.5
## It keeps this far from the hallway walls (about its body radius).
@export var wall_margin: float = 0.4
## How quickly it turns to face where it's heading.
@export var turn_speed: float = 6.0

@export_group("Health Bar")
## Show the vertical health bar on the torso.
@export var show_health_bar: bool = true
## Where the middle of the bar is, relative to the enemy's feet. The enemy faces -Z, so
## a negative Z is its FRONT: set Z to just in front of the body's surface.
@export var bar_position: Vector3 = Vector3(0.0, 0.75, -0.305)
## Width and height of the bar in metres.
@export var bar_size: Vector2 = Vector2(0.1, 0.7)
## Colour at full health.
@export var bar_full_color: Color = Color(0.2, 0.5, 1.0)
## Colour at the "yellow" point.
@export var bar_warning_color: Color = Color(1.0, 0.85, 0.1)
## Colour when critical.
@export var bar_critical_color: Color = Color(1.0, 0.1, 0.1)
## At this share of health the bar is fully yellow (0.5 = half health).
@export_range(0.0, 1.0, 0.01) var bar_yellow_at: float = 0.5
## At or below this share of health the bar is fully red.
@export_range(0.0, 1.0, 0.01) var bar_red_at: float = 0.25

@export_group("Attack")
## Damage dealt to the door each time it attacks.
@export var attack_damage: float = 5.0
## Seconds between attacks once it has reached the door.
@export var attack_interval: float = 1.0

var health: float = 0.0
var is_dead: bool = false
## Where it is in the hallway: x = sideways metres from the middle,
## y = metres left before the door.
var lane_position: Vector2 = Vector2.ZERO
## Covered in oil: the next bullet that isn't an Oil Round sets it alight.
var oiled: bool = false
## On fire: it takes burn damage that grows with every tick.
var burning: bool = false

var _arrived: bool = false
var _attack_clock: float = 0.0

# Oil and burning. The burn's numbers come from the Oil Rounds that oiled it.
var _oil_expires: bool = false
var _oil_time_left: float = 0.0
var _burn_tick_damage: float = 1.0
var _burn_tick_interval: float = 0.5
var _burn_duration: float = 4.0
var _burn_time_left: float = 0.0
var _burn_clock: float = 0.0
var _burn_ticks: int = 0
var _burn_hit: Dictionary = {}
# Slow (glue) and pull (black hole).
var _slow_factor: float = 1.0
var _slow_time_left: float = 0.0
var _hold_time_left: float = 0.0
# Looks.
var _oil_material: StandardMaterial3D
var _fire_material: StandardMaterial3D
var _embers: CPUParticles3D
# Health bar parts (built in _ready).
var _bar_root: Node3D
var _bar_fill: Node3D
var _bar_fill_material: StandardMaterial3D


func _ready() -> void:
	add_to_group("enemies")
	health = max_health
	_build_health_bar()

	if hallway == null:
		push_warning("%s has no Hallway, so it will stand still." % name)
		return

	lane_position = hallway.to_lane(global_position)
	# Every enemy needs its own copy, because behaviors keep their own state.
	if movement != null:
		movement = movement.duplicate() as MovementBehavior
	else:
		movement = MovementBehavior.new()

	_face_now(hallway.get_forward())


func _physics_process(delta: float) -> void:
	if is_dead or hallway == null:
		return

	_update_statuses(delta)
	if is_dead:
		return

	if _hold_time_left > 0.0:
		return  # a black hole has hold of it: it doesn't walk or attack by itself

	if _arrived:
		_face(hallway.get_forward(), delta)
		_attack(delta)
	else:
		_walk(delta)


## Half the width it can actually use: the hallway minus a margin at each wall.
func lane_half_width() -> float:
	if hallway == null:
		return 0.0
	return maxf(hallway.width * 0.5 - wall_margin, 0.0)


## Puts the enemy at a spot in its hallway (see hallway.gd for lane positions).
## The spawner calls this right after adding the enemy to the scene.
func place_at(lane: Vector2) -> void:
	lane_position = lane
	global_position = hallway.from_lane(lane)
	_face_now(hallway.get_forward())


func _walk(delta: float) -> void:
	var motion := movement.get_motion(self, delta) * _slow_factor  # glue slows it

	var half := lane_half_width()
	lane_position.x = clampf(lane_position.x + motion.x * delta, -half, half)
	lane_position.y = clampf(lane_position.y - motion.y * delta, stop_distance, hallway.length)
	global_position = hallway.from_lane(lane_position)

	var heading := hallway.lane_to_world_direction(motion)
	if heading.length_squared() > 0.0001:
		_face(heading, delta)

	if lane_position.y <= stop_distance:
		_arrived = true
		if debug_prints:
			print("%s reached the door" % name)
		reached_door.emit(self)


func _attack(delta: float) -> void:
	_attack_clock += delta
	if _attack_clock < attack_interval:
		return
	_attack_clock = 0.0

	if hallway.door != null:
		hallway.door.take_damage(attack_damage)


## Turns smoothly to face a direction in the world (the model faces -Z).
func _face(world_direction: Vector3, delta: float) -> void:
	var yaw := atan2(-world_direction.x, -world_direction.z)
	var blend := 1.0 - exp(-turn_speed * delta)
	global_rotation = Vector3(0.0, lerp_angle(global_rotation.y, yaw, blend), 0.0)


func _face_now(world_direction: Vector3) -> void:
	global_rotation = Vector3(0.0, atan2(-world_direction.x, -world_direction.z), 0.0)


## Called by a Hitbox after it has applied its damage multiplier.
## (A hit dictionary with "quiet" set to true doesn't print, used for burn ticks.)
func take_damage(amount: float, zone: Zone, hit: Dictionary) -> void:
	if is_dead:
		return

	health -= amount
	_update_health_bar()
	if debug_prints and not hit.get("quiet", false):
		print("%s hit in the %s for %.0f (%.0f HP left)" % [
				name, Zone.keys()[zone], amount, maxf(health, 0.0)])
	damaged.emit(amount, zone, hit)

	if health <= 0.0:
		_die(zone, hit)


func _die(zone: Zone, hit: Dictionary) -> void:
	is_dead = true
	oiled = false
	burning = false
	_update_look()
	if _bar_root != null:
		_bar_root.visible = false

	# Stop being a target while it plays out its death.
	for node in find_children("*", "AnimatableBody3D", true, false):
		(node as CollisionObject3D).collision_layer = 0

	if debug_prints:
		print("%s died (%s shot)" % [name, Zone.keys()[zone]])
	died.emit(self, zone, hit)

	# Placeholder death: shrink away, then disappear. It shrinks to almost nothing and
	# not to exactly zero, because a zero scale makes the physics engine (Jolt) complain
	# about the hitboxes' transforms.
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector3.ONE * 0.01, 0.25)
	tween.finished.connect(queue_free)


# --- Health bar ------------------------------------------------------------------

## Builds the bar: a dark frame with a coloured fill in front of it. The fill is a box of
## height 1 inside a pivot at the bottom of the bar, so scaling the pivot's Y makes it
## shrink downward, toward the feet.
func _build_health_bar() -> void:
	if not show_health_bar:
		return

	_bar_root = Node3D.new()
	_bar_root.name = "HealthBar"
	_bar_root.position = bar_position
	add_child(_bar_root)

	var frame_material := StandardMaterial3D.new()
	frame_material.albedo_color = Color(0.02, 0.02, 0.04)
	frame_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var frame_mesh := BoxMesh.new()
	frame_mesh.size = Vector3(bar_size.x + 0.03, bar_size.y + 0.03, 0.02)
	frame_mesh.material = frame_material
	var frame := MeshInstance3D.new()
	frame.mesh = frame_mesh
	frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bar_root.add_child(frame)

	_bar_fill_material = StandardMaterial3D.new()
	_bar_fill_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bar_fill_material.albedo_color = bar_full_color

	var fill_mesh := BoxMesh.new()
	fill_mesh.size = Vector3(bar_size.x, 1.0, 0.02)
	fill_mesh.material = _bar_fill_material
	var fill := MeshInstance3D.new()
	fill.mesh = fill_mesh
	fill.position = Vector3(0.0, 0.5, -0.012)  # half a unit up inside the pivot, a bit in front
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_bar_fill = Node3D.new()
	_bar_fill.position = Vector3(0.0, -bar_size.y * 0.5, 0.0)  # the bottom edge of the bar
	_bar_fill.add_child(fill)
	_bar_root.add_child(_bar_fill)

	_update_health_bar()


## Sets the bar's length and colour from the current health.
func _update_health_bar() -> void:
	if _bar_fill == null:
		return
	var fraction := clampf(health / maxf(max_health, 0.001), 0.0, 1.0)
	_bar_fill.scale = Vector3(1.0, maxf(bar_size.y * fraction, 0.0001), 1.0)
	_bar_fill_material.albedo_color = _bar_color(fraction)


## Blue at full health, yellow at `bar_yellow_at`, red at `bar_red_at` and below, blended
## smoothly in between.
func _bar_color(fraction: float) -> Color:
	if fraction >= bar_yellow_at:
		var span := maxf(1.0 - bar_yellow_at, 0.001)
		return bar_warning_color.lerp(bar_full_color, (fraction - bar_yellow_at) / span)
	if fraction > bar_red_at:
		var span := maxf(bar_yellow_at - bar_red_at, 0.001)
		return bar_critical_color.lerp(bar_warning_color, (fraction - bar_red_at) / span)
	return bar_critical_color


# --- Oil and burning ---------------------------------------------------------

## Coats the enemy in oil. It stays oiled until something that isn't an Oil Round
## hits it (`oil_duration` of 0), or until that many seconds pass. The burn that
## follows uses these numbers: on tick number n it does n x `tick_damage`, every
## `tick_interval` seconds, for `burn_duration` seconds.
func apply_oil(tick_damage: float, tick_interval: float, burn_duration: float,
		oil_duration: float = 0.0) -> void:
	if is_dead:
		return
	oiled = true
	_burn_tick_damage = tick_damage
	_burn_tick_interval = maxf(tick_interval, 0.05)
	_burn_duration = burn_duration
	_oil_expires = oil_duration > 0.0
	_oil_time_left = oil_duration
	_update_look()


## Sets an oiled enemy alight (does nothing if it isn't oiled). `hit` is the hit
## that lit it: a burn kill passes on its blood bonus. If it is already burning
## the fire just lasts longer and keeps growing.
func ignite(hit: Dictionary) -> void:
	if is_dead or not oiled:
		return
	oiled = false
	_oil_expires = false

	if not burning:
		burning = true
		_burn_ticks = 0
		_burn_clock = 0.0
	_burn_time_left = _burn_duration

	_burn_hit = hit.duplicate()
	_burn_hit["source"] = "burn"
	_burn_hit["quiet"] = true  # the ticks don't spam the Output panel
	_burn_hit.erase("blood_scatter")  # burning to death is not an explosion
	_update_look()


# --- Slow and pull ---------------------------------------------------------------

## Slows the enemy for `duration` seconds: 0.5 = 50% slower. Glue puddles call this
## all the time while it stands in them. The strongest slow counts (they don't add up).
func apply_slow(strength: float, duration: float) -> void:
	var factor := clampf(1.0 - strength, 0.0, 1.0)
	if _slow_time_left <= 0.0 or factor < _slow_factor:
		_slow_factor = factor
	_slow_time_left = maxf(_slow_time_left, duration)


## A black hole drags the enemy toward a spot in the world. While it is pulled it
## doesn't walk or attack by itself. Returns how far (in metres along the hallway)
## it still is from the spot. The black hole calls this every physics frame.
func pull_toward(world_point: Vector3, speed: float, delta: float) -> float:
	if is_dead or hallway == null:
		return INF

	_hold_time_left = 0.2  # renewed every frame while the hole is pulling

	var target := hallway.to_lane(world_point)
	var half := lane_half_width()
	target.x = clampf(target.x, -half, half)
	target.y = clampf(target.y, stop_distance, hallway.length)

	lane_position = lane_position.move_toward(target, speed * delta)
	global_position = hallway.from_lane(lane_position)
	if lane_position.y > stop_distance + 0.05:
		_arrived = false  # dragged away from the door
	return lane_position.distance_to(target)


# --- Status upkeep ---------------------------------------------------------------

func _update_statuses(delta: float) -> void:
	if _slow_time_left > 0.0:
		_slow_time_left -= delta
		if _slow_time_left <= 0.0:
			_slow_factor = 1.0
	if _hold_time_left > 0.0:
		_hold_time_left -= delta

	if oiled and _oil_expires:
		_oil_time_left -= delta
		if _oil_time_left <= 0.0:
			oiled = false
			_update_look()

	if burning:
		_burn_time_left -= delta
		_burn_clock += delta
		# The burn grows: tick 1 does 1 x damage, tick 2 does 2 x damage, and so on.
		while burning and not is_dead and _burn_clock >= _burn_tick_interval:
			_burn_clock -= _burn_tick_interval
			_burn_ticks += 1
			take_damage(_burn_tick_damage * float(_burn_ticks), Zone.BODY, _burn_hit)
		if not is_dead and _burn_time_left <= 0.0:
			burning = false
			_burn_ticks = 0
			_update_look()


# --- Looks (placeholder: a coat over every mesh, and some embers) ----------------

## Oil makes the enemy glossy black, fire makes it glow orange with rising embers.
func _update_look() -> void:
	var overlay: Material = null
	if burning:
		overlay = _get_fire_material()
	elif oiled:
		overlay = _get_oil_material()

	for node in find_children("*", "MeshInstance3D", true, false):
		if _bar_root != null and _bar_root.is_ancestor_of(node):
			continue  # the health bar keeps its own colours
		(node as MeshInstance3D).material_overlay = overlay
	_set_embers(burning)


func _get_oil_material() -> StandardMaterial3D:
	if _oil_material == null:
		_oil_material = StandardMaterial3D.new()
		_oil_material.albedo_color = Color(0.04, 0.03, 0.07, 0.8)
		_oil_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_oil_material.metallic = 0.6
		_oil_material.roughness = 0.1
	return _oil_material


func _get_fire_material() -> StandardMaterial3D:
	if _fire_material == null:
		_fire_material = StandardMaterial3D.new()
		_fire_material.albedo_color = Color(1.0, 0.45, 0.1, 0.55)
		_fire_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_fire_material.emission_enabled = true
		_fire_material.emission = Color(1.0, 0.4, 0.05)
		_fire_material.emission_energy_multiplier = 2.0
	return _fire_material


func _set_embers(on: bool) -> void:
	if on and _embers == null:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(1.0, 0.55, 0.1)
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

		var spark := SphereMesh.new()
		spark.radius = 0.04
		spark.height = 0.08
		spark.material = material

		_embers = CPUParticles3D.new()
		_embers.mesh = spark
		_embers.amount = 14
		_embers.lifetime = 0.7
		_embers.direction = Vector3.UP
		_embers.spread = 25.0
		_embers.gravity = Vector3.ZERO
		_embers.initial_velocity_min = 0.6
		_embers.initial_velocity_max = 1.4
		_embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		_embers.emission_sphere_radius = 0.3
		_embers.position = Vector3(0.0, 0.9, 0.0)
		add_child(_embers)
	elif not on and _embers != null:
		_embers.queue_free()
		_embers = null

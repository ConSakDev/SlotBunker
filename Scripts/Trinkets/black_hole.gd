class_name BlackHole
extends Node3D
## A black hole (made by Black Hole Rounds). For its whole lifetime it pulls EVERY
## enemy in the hallway toward its centre. An enemy that reaches the centre
## explodes (it dies; an elite only takes a percentage of its max health).
##
## Made in code by ShotEffects: set data, shot and effects, add it to the level,
## then place it on the floor where the bullet landed. The numbers (how long it
## lasts, how fast it pulls, how close counts as "the centre") come from the
## Black Hole trinket's data.

var data: TrinketData
var shot: ShotInfo
var effects: ShotEffects

var _age: float = 0.0
var _ring: MeshInstance3D


func _ready() -> void:
	_build()
	scale = Vector3.ONE * 0.01
	create_tween().tween_property(self, "scale", Vector3.ONE, 0.25) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _physics_process(delta: float) -> void:
	if data == null:
		queue_free()
		return

	_age += delta
	if _age >= data.hole_duration:
		_close()
		return

	# The ring throbs a little.
	if _ring != null:
		_ring.scale = Vector3.ONE * (1.0 + 0.15 * sin(_age * 12.0))

	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy == null or enemy.is_dead:
			continue
		var distance_left := enemy.pull_toward(global_position, data.hole_pull_speed, delta)
		if distance_left <= data.hole_kill_radius and effects != null:
			effects.hole_kill(enemy, data, shot)


func _close() -> void:
	set_physics_process(false)
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector3.ONE * 0.01, 0.25)
	tween.tween_callback(queue_free)


## A black ball with a glowing purple ring, at about chest height.
func _build() -> void:
	var core_material := StandardMaterial3D.new()
	core_material.albedo_color = Color.BLACK
	core_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var ball := SphereMesh.new()
	ball.radius = 0.3
	ball.height = 0.6
	ball.material = core_material

	var core := MeshInstance3D.new()
	core.mesh = ball
	core.position = Vector3(0.0, 0.9, 0.0)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(core)

	var ring_material := StandardMaterial3D.new()
	ring_material.albedo_color = Color(0.6, 0.2, 1.0)
	ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var torus := TorusMesh.new()
	torus.inner_radius = 0.38
	torus.outer_radius = 0.55
	torus.material = ring_material

	_ring = MeshInstance3D.new()
	_ring.mesh = torus
	_ring.position = Vector3(0.0, 0.9, 0.0)
	_ring.rotation = Vector3(deg_to_rad(70.0), 0.0, 0.0)
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)

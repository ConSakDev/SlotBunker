class_name GluePuddle
extends Node3D
## A puddle of glue on the hallway floor (made by Glue Rounds). Any enemy standing
## in it is slowed. It fades and disappears after its lifetime.
##
## Made in code by ShotEffects: set the three values below, add it to the level,
## then place it. Distances are measured along the floor (height is ignored).

## How much slower enemies walk in it: 0.5 = 50% slower.
var slow_strength: float = 0.5
## Radius of the puddle in metres.
var radius: float = 1.0
## Seconds before it dissipates.
var lifetime: float = 5.0

var _age: float = 0.0
var _material: StandardMaterial3D


func _ready() -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.03
	disc.radial_segments = 24
	disc.rings = 1

	_material = StandardMaterial3D.new()
	_material.albedo_color = Color(0.45, 0.9, 0.25, 0.55)
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disc.material = _material

	var mesh := MeshInstance3D.new()
	mesh.mesh = disc
	mesh.position = Vector3(0.0, 0.03, 0.0)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)

	# It splats out quickly.
	scale = Vector3(0.1, 1.0, 0.1)
	create_tween().tween_property(self, "scale", Vector3.ONE, 0.15) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= lifetime:
		queue_free()
		return

	# Fades during its last 0.8 seconds.
	var fade := clampf((lifetime - _age) / 0.8, 0.0, 1.0)
	_material.albedo_color.a = 0.55 * fade

	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy == null or enemy.is_dead:
			continue
		var flat := Vector2(enemy.global_position.x - global_position.x,
				enemy.global_position.z - global_position.z)
		if flat.length() <= radius:
			# Short slow that the puddle keeps renewing while the enemy is inside.
			enemy.apply_slow(slow_strength, 0.2)

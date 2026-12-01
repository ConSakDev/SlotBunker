class_name BunkerDoor
extends Node3D
## The bunker door. Enemies walk up to it and chew through its health. When it
## reaches 0 the run is over (GameState.trigger_game_over).
##
## Make it a child of the Hallway node, at the hallway's origin. The Hallway
## fits the placeholder door to its own width, and enemies at the end of the
## hallway attack it through take_damage(amount).
##
## Expected layout (a placeholder until the real door is modeled):
##   BunkerDoor (Node3D)               <- this script
##   └─ DoorMesh (MeshInstance3D)      (found by name; turns red as health drops)

signal damaged(amount: float, health: float)
signal destroyed

@export var max_health: float = 100.0
@export var healthy_color: Color = Color(0.35, 0.4, 0.5, 0.55)
@export var broken_color: Color = Color(0.85, 0.1, 0.1, 0.75)

var health: float = 0.0
var is_destroyed: bool = false

var _material: StandardMaterial3D


func _ready() -> void:
	health = max_health

	var mesh := get_node_or_null("DoorMesh") as MeshInstance3D
	if mesh != null:
		# Semi-transparent, so you can still see the enemies behind the placeholder door.
		_material = StandardMaterial3D.new()
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mesh.material_override = _material
	_update_color()


## Called by the Hallway so the placeholder door always spans the whole hallway.
func fit_to_width(width: float) -> void:
	var mesh := get_node_or_null("DoorMesh") as MeshInstance3D
	if mesh == null:
		return
	var box := mesh.mesh as BoxMesh
	if box != null:
		box.size = Vector3(width, box.size.y, box.size.z)


func take_damage(amount: float) -> void:
	if is_destroyed:
		return

	health = maxf(health - amount, 0.0)
	print("Door took %.0f damage (%.0f HP left)" % [amount, health])
	_update_color()
	damaged.emit(amount, health)

	if health <= 0.0:
		is_destroyed = true
		print("The door is destroyed!")
		destroyed.emit()
		GameState.trigger_game_over()


func _update_color() -> void:
	if _material != null:
		_material.albedo_color = broken_color.lerp(healthy_color, health / max_health)

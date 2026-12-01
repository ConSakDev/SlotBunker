class_name Hallway
extends Node3D
## The hallway enemies walk down. It defines the lane they move in: how wide it
## is, how long it is, and where its end is. The door spans the whole end of the
## hallway, so enemies can reach it anywhere along its width.
##
## Place this node at the CENTER of the door end of the hallway, on the floor.
## Its blue (+Z) axis arrow points the way enemies walk, toward the door, so the
## hallway itself stretches out behind it along -Z. Rotate the node to match
## your real hallway; do not scale it, use Width and Length instead.
##
## Expected layout:
##   Hallway (Node3D)               <- this script, at the middle of the door end
##   └─ BunkerDoor (Node3D)         (at position 0,0,0; it is fitted to the width)
##
## Positions inside the hallway are called "lane positions" (a Vector2):
##   x = sideways, in metres from the center line (positive = the hallway's +X side)
##   y = metres still to go before reaching the door (0 = at the door)

## How wide the hallway is, and so how wide the door is.
@export var width: float = 4.0
## How far the hallway stretches back from the door. Enemies start at the far end.
@export var length: float = 10.0
## Found automatically (a node named BunkerDoor anywhere inside this one) if left empty.
@export var door: BunkerDoor
## Draws a see-through green strip over the hallway while the game runs, so you
## can check its position, size and direction. Turn it off when you're done.
@export var show_debug_floor: bool = true


func _ready() -> void:
	if door == null:
		door = find_child("BunkerDoor", true, false) as BunkerDoor
	if door != null:
		door.fit_to_width(width)
	else:
		push_warning("Hallway has no BunkerDoor, so enemies will have nothing to attack.")

	if show_debug_floor:
		_add_debug_floor()


## The direction enemies walk (toward the door), in world space.
func get_forward() -> Vector3:
	return global_transform.basis.z.normalized()


## Turns a world position into a lane position (see the top of this file).
func to_lane(world_position: Vector3) -> Vector2:
	var local := to_local(world_position)
	return Vector2(local.x, -local.z)


## Turns a lane position into a world position on the hallway floor.
func from_lane(lane: Vector2) -> Vector3:
	return to_global(Vector3(lane.x, 0.0, -lane.y))


## Turns a movement in lane terms (x = sideways, y = forward toward the door)
## into a direction in the world.
func lane_to_world_direction(lane_motion: Vector2) -> Vector3:
	return global_transform.basis * Vector3(lane_motion.x, 0.0, lane_motion.y)


func _add_debug_floor() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(width, length)

	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.2, 0.9, 0.3, 0.25)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	plane.material = material

	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = plane
	floor_mesh.position = Vector3(0.0, 0.02, -length / 2.0)
	add_child(floor_mesh)

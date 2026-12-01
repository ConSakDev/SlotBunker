class_name SlotLever
extends Node3D
## The lever on the side of the slot machine. When the coin is in, it swings
## (down in the machine's Lever Pull Time), then springs back.
##
## Put this on a Node3D whose origin is the lever's pivot (its base), with the
## stick and knob meshes as its children. Rotate and place it however you like
## on the turret. It swings around Pull Axis, which is an axis of the lever's own
## space (the red X arrow by default). If it swings the wrong way, make Pull
## Angle negative; if it swings sideways, try the green Y arrow (0, 1, 0) or
## the blue Z arrow (0, 0, 1) as the axis.
##
##   Lever (Node3D)                 <- this script, at the base of the lever
##   ├─ Stick (MeshInstance3D)
##   └─ Knob (MeshInstance3D)
##
## It finds the SlotMachine by itself (a parent, or anywhere in the turret scene).

## Found automatically if left empty.
@export var machine: SlotMachine
## How far the lever swings, in degrees. Negative swings the other way.
@export_range(-120.0, 120.0, 1.0) var pull_angle: float = 55.0
## The axis it swings around, in the lever's own space.
@export var pull_axis: Vector3 = Vector3.RIGHT
## Seconds for the springy return. (The pull down takes the machine's Lever Pull Time.)
@export var return_time: float = 0.45

var _rest_rotation: Quaternion
var _tween: Tween


func _ready() -> void:
	_rest_rotation = quaternion
	if machine == null:
		machine = SlotMachine.find_for(self)
	if machine == null:
		push_error("SlotLever can't find a SlotMachine. Put it inside the SlotMachine node, or assign it.")
		return
	machine.lever_pulled.connect(_on_lever_pulled)


func _on_lever_pulled() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()

	_tween = create_tween()
	_tween.tween_method(_set_swing, 0.0, pull_angle, machine.lever_pull_time) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_method(_set_swing, pull_angle, 0.0, return_time) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Turns only the rotation and leaves the node's scale alone, so a scaled lever
## swings cleanly instead of skewing.
func _set_swing(angle_degrees: float) -> void:
	quaternion = _rest_rotation * Quaternion(pull_axis.normalized(), deg_to_rad(angle_degrees))

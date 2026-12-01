class_name AutoStartSwitch
extends Interactable
## The small switch next to the start lever. Look at it and left-click to flip it.
##
##   OFF: after every stage the game pauses (blinds close) until the lever is pulled.
##   ON:  no pauses. The next stage begins by itself and the blinds stay open.
##
## Turning it on during a pause does not start anything; it applies from the end
## of the next stage. A light and a floating label show the current state.
##
## Expected scene layout:
##   AutoStartSwitch (StaticBody3D)    <- this script
##   ├─ CollisionShape3D               (so the player can look at it and click it)
##   ├─ Base meshes...
##   ├─ Handle (Node3D)                (pivot at the base of the toggle; it tilts one way for ON, the other for OFF)
##   │  └─ Toggle mesh
##   └─ Light (MeshInstance3D)         (a small sphere or box; green when ON, dim red when OFF)
##
## Handle and Light are both optional. The label always works.

const ON_COLOR := Color(0.35, 1.0, 0.45)
const OFF_COLOR := Color(0.55, 0.12, 0.1)

## The toggle that tilts. Found by name (Handle) if left empty.
@export var handle: Node3D
## The indicator light. Found by name (Light) if left empty.
@export var light: MeshInstance3D
## How far the handle tilts each way from its resting angle: +this for ON, -this for OFF.
@export_range(0.0, 90.0, 1.0) var flip_angle: float = 25.0
## The axis it tilts around, in the Handle's own space (the red X arrow by default).
@export var flip_axis: Vector3 = Vector3.RIGHT

@export_group("Label")
@export var show_label: bool = true
## Where the floating label sits, relative to this node.
@export var label_offset: Vector3 = Vector3(0.0, 0.4, 0.0)

var _flow: RunFlow
var _label: Label3D
var _light_material: StandardMaterial3D
var _rest_rotation: Quaternion
var _angle: float = 0.0
var _tween: Tween


func _init() -> void:
	quick_use = true  # one click, no camera move


func _ready() -> void:
	if handle == null:
		handle = get_node_or_null("Handle") as Node3D
	if handle != null:
		_rest_rotation = handle.quaternion
		_angle = -flip_angle
		_apply_angle(_angle)

	if light == null:
		light = get_node_or_null("Light") as MeshInstance3D
	if light != null:
		_light_material = StandardMaterial3D.new()
		_light_material.emission_enabled = true
		_light_material.emission_energy_multiplier = 2.0
		light.material_override = _light_material
		light.add_to_group("no_highlight")  # keep the signal colour readable when highlighted

	if show_label:
		_build_label()
	_refresh(false)
	# Wait a moment so the RunFlow is ready, whichever got ready first.
	_connect_flow.call_deferred()


func _connect_flow() -> void:
	_flow = get_tree().get_first_node_in_group("run_flow") as RunFlow
	if _flow == null:
		push_warning("AutoStartSwitch found no RunFlow. Add a Node with run_flow.gd to the level.")
		return
	_flow.auto_start_changed.connect(_on_auto_start_changed)
	_refresh(false)


func _on_used(_player: Node) -> void:
	if _flow != null:
		_flow.toggle_auto_start()


func _on_auto_start_changed(_enabled: bool) -> void:
	_refresh(true)


## Shows the current state on the handle, the light and the label.
func _refresh(animate: bool) -> void:
	var on := _flow != null and _flow.auto_start_next_stage

	if handle != null:
		var target := flip_angle if on else -flip_angle
		if animate:
			if _tween != null and _tween.is_valid():
				_tween.kill()
			_tween = create_tween()
			_tween.tween_method(_apply_angle, _angle, target, 0.15) \
					.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		else:
			_apply_angle(target)

	if _light_material != null:
		var color := ON_COLOR if on else OFF_COLOR
		_light_material.albedo_color = color
		_light_material.emission = color

	if _label != null:
		_label.text = "AUTO START: %s\n%s" % [
				"ON" if on else "OFF",
				"no pauses between stages" if on else "pause after every stage"]
		_label.modulate = ON_COLOR if on else Color(0.8, 0.8, 0.8)


## Turns only the rotation and leaves the scale alone, so a scaled handle tilts
## cleanly instead of skewing.
func _apply_angle(angle_degrees: float) -> void:
	_angle = angle_degrees
	handle.quaternion = _rest_rotation * Quaternion(flip_axis.normalized(), deg_to_rad(angle_degrees))


func _build_label() -> void:
	_label = Label3D.new()
	_label.name = "StatusLabel"
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 40
	_label.pixel_size = 0.003
	_label.outline_size = 10
	_label.shaded = false
	_label.position = label_offset
	add_child(_label)

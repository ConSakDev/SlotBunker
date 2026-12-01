class_name BloodDrain
extends Node3D
## A drain in the hallway floor. When an enemy dies, its blood flows across the
## floor to the nearest drain (see blood_system.gd), and the drain pulses as each
## drop falls in. The blood that goes down the drain fills the blood coin bar.
##
## Place one or more on the floor of the hallway, with the node's origin at the
## middle of the drain opening and its Y at floor height. Add your own drain
## model as children, or leave it empty and a dark placeholder disc is made.
##
##   BloodDrain (Node3D)            <- this script
##   └─ your meshes (optional)

## One drop of blood just fell in.
signal blood_received

## Draws a dark disc when the node has no children of its own.
@export var show_placeholder: bool = true
@export var placeholder_radius: float = 0.3

var _base_scale: Vector3 = Vector3.ONE
var _tween: Tween


func _ready() -> void:
	add_to_group("blood_drain")
	_base_scale = scale
	if show_placeholder and get_child_count() == 0:
		_build_placeholder()


## Called by the blood system when a drop arrives. The drain gives a little pulse.
func receive_blood() -> void:
	blood_received.emit()

	if _tween != null and _tween.is_valid():
		_tween.kill()
	scale = _base_scale
	_tween = create_tween()
	_tween.tween_property(self, "scale", _base_scale * 1.15, 0.06)
	_tween.tween_property(self, "scale", _base_scale, 0.12)


func _build_placeholder() -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = placeholder_radius
	disc.bottom_radius = placeholder_radius
	disc.height = 0.03
	disc.radial_segments = 24
	disc.rings = 1

	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.04, 0.02, 0.02)
	material.emission_enabled = true
	material.emission = Color(0.5, 0.03, 0.03)
	material.emission_energy_multiplier = 0.35
	disc.material = material

	var mesh := MeshInstance3D.new()
	mesh.name = "PlaceholderDisc"
	mesh.mesh = disc
	mesh.position = Vector3(0.0, 0.015, 0.0)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)

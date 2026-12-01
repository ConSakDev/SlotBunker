class_name Interactable
extends StaticBody3D
## Base class for anything the player can look at and left-click:
## slot machine, gun turret, shop terminal, etc.
##
## Use it directly on a StaticBody3D, or make your own script that starts with
## `extends Interactable` and override the two _on_interaction_* functions.

signal interaction_started(player: Node)
signal interaction_ended(player: Node)
## A quick-use object was clicked (see Quick Use below).
signal used(player: Node)

## Where the camera goes while interacting. Add a Marker3D as a child, place it
## in front of the object, and rotate it so its -Z axis (forward) faces the object.
## The camera follows this marker every frame, so it can be on a moving part.
@export var view_point: Marker3D
## Seconds the camera takes to glide to (and back from) the view point.
@export var view_transition_time: float = 0.4
## Keep the screen-center crosshair visible while interacting (turret aiming, etc.).
@export var show_crosshair: bool = false
## Where the player ends up standing after leaving, however they came in. Add a
## Marker3D on the floor next to the object (not inside it). Leave empty to
## stay put, wherever the player was standing when they started.
@export var exit_point: Marker3D
## Right click leaves this object (Space always does). Turn it off when right
## click is needed for something else, like rolling the slots on the turret.
@export var right_click_exits: bool = true
## A click does something right away, without moving the camera to a view point
## (a button, a vending machine). It needs no View Point. Override _on_used.
@export var quick_use: bool = false

@export_group("Highlight")
@export var highlight_color: Color = Color(1.0, 0.85, 0.3)
## Constant glow over the whole surface.
@export_range(0.0, 1.0) var base_glow: float = 0.25
## Extra glow on surfaces that face away from the camera (the edges).
@export_range(0.0, 2.0) var rim_strength: float = 1.0

var is_interacting: bool = false

var _highlight_material: ShaderMaterial

const _HIGHLIGHT_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;

uniform vec4 glow_color : source_color = vec4(1.0, 0.85, 0.3, 1.0);
uniform float base_glow = 0.25;
uniform float rim_strength = 1.0;

void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.5);
	ALBEDO = glow_color.rgb * (base_glow + rim * rim_strength);
}
"""


## Called by the player. Turns the glow on or off for every mesh under this node.
func set_highlighted(on: bool) -> void:
	if on and _highlight_material == null:
		_highlight_material = _build_highlight_material()

	var overlay: Material = _highlight_material if on else null
	for node in find_children("*", "MeshInstance3D", true, false):
		if node.is_in_group("no_highlight"):
			continue  # screens mounted on the object shouldn't glow
		(node as MeshInstance3D).material_overlay = overlay


## Called by the player once the camera has arrived at the view point.
func start_interaction(player: Node) -> void:
	is_interacting = true
	_on_interaction_started(player)
	interaction_started.emit(player)


## Called by the player when Space (or right click, if allowed) is pressed.
func end_interaction(player: Node) -> void:
	is_interacting = false
	_on_interaction_ended(player)
	interaction_ended.emit(player)


## Called by the player when they click a quick-use object.
func use(player: Node) -> void:
	_on_used(player)
	used.emit(player)


## Override these in your own scripts (slot machine, turret, shop...).
func _on_interaction_started(_player: Node) -> void:
	print("Started interacting with ", name)


func _on_interaction_ended(_player: Node) -> void:
	print("Stopped interacting with ", name)


func _on_used(_player: Node) -> void:
	print("Used ", name)


func _build_highlight_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = _HIGHLIGHT_SHADER

	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("glow_color", highlight_color)
	material.set_shader_parameter("base_glow", base_glow)
	material.set_shader_parameter("rim_strength", rim_strength)
	return material

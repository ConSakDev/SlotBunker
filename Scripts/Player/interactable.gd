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
## The outline drawn around the object while the player looks at it.
@export var highlight_color: Color = Color(1.0, 0.85, 0.3)
## Outline thickness as a share of the screen height. With the retro filter, keep it at
## least one big pixel: 1 divided by the filter's virtual height (1 / 270 = 0.0037).
## The default is about two big pixels.
@export_range(0.001, 0.03, 0.0005) var outline_thickness: float = 0.008

var is_interacting: bool = false

var _outline_material: ShaderMaterial
## Smoothed copies of meshes, shared by every object that uses the same mesh.
var _smoothed_meshes: Dictionary = {}

const _OUTLINE_GROUP := "highlight_outline"
const _OUTLINE_META := "highlight_outline_node"

# The "inverted hull" outline: the mesh is drawn again, only its back faces, pushed
# outwards on the screen by a fixed number of pixels. Only the rim peeks out from behind
# the object, so it is an outline of its shape and not a glow over all of it.
const _OUTLINE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque, fog_disabled;

uniform vec4 outline_color : source_color = vec4(1.0, 0.85, 0.3, 1.0);
// Share of the screen height.
uniform float thickness = 0.008;

void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 view_normal = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec2 direction = view_normal.xy;
	if (length(direction) > 0.0001) {
		direction = normalize(direction);
	}
	vec2 offset = direction * vec2(2.0 * thickness * VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 2.0 * thickness);
	clip.xy += offset * clip.w;
	POSITION = clip;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
"""


## Called by the player. Turns the outline on or off for every mesh under this node.
func set_highlighted(on: bool) -> void:
	if on:
		if _outline_material == null:
			_outline_material = ShaderMaterial.new()
			var shader := Shader.new()
			shader.code = _OUTLINE_SHADER
			_outline_material.shader = shader
		_outline_material.set_shader_parameter("outline_color", highlight_color)
		_outline_material.set_shader_parameter("thickness", outline_thickness)

	for node in find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.is_in_group("no_highlight") or mesh_instance.is_in_group(_OUTLINE_GROUP):
			continue  # screens mounted on the object shouldn't be outlined; nor the outlines

		var outline: MeshInstance3D = null
		if mesh_instance.has_meta(_OUTLINE_META):
			outline = mesh_instance.get_meta(_OUTLINE_META) as MeshInstance3D
		if not on:
			if outline != null:
				outline.visible = false
			continue

		# Hidden helper meshes (laser, muzzle flash) and world-space ones get no outline.
		if mesh_instance.mesh == null or mesh_instance.top_level or not mesh_instance.is_visible_in_tree():
			continue
		if outline == null:
			outline = _make_outline(mesh_instance)
			if outline == null:
				continue
		outline.visible = true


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


# --- Outline -----------------------------------------------------------------

## Adds the outline copy of a mesh as its child, and remembers it.
func _make_outline(mesh_instance: MeshInstance3D) -> MeshInstance3D:
	var smoothed := _get_smoothed(mesh_instance.mesh)
	if smoothed == null:
		return null

	var outline := MeshInstance3D.new()
	outline.mesh = smoothed
	outline.material_override = _outline_material
	outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	outline.visible = false
	outline.add_to_group(_OUTLINE_GROUP)
	mesh_instance.add_child(outline)
	mesh_instance.set_meta(_OUTLINE_META, outline)
	return outline


func _get_smoothed(source: Mesh) -> ArrayMesh:
	if not _smoothed_meshes.has(source):
		_smoothed_meshes[source] = _smooth_copy(source)
	return _smoothed_meshes[source] as ArrayMesh


## A copy of the mesh whose normals are averaged where vertices share a position. A box has
## separate normals on each face, which would tear its outline apart at the corners;
## averaged, the whole outline moves outwards together.
func _smooth_copy(source: Mesh) -> ArrayMesh:
	var result := ArrayMesh.new()

	for surface in source.get_surface_count():
		# Only ArrayMesh can tell its primitive type; the built-in shapes (box, capsule...) are all triangles.
		if source is ArrayMesh:
			var array_mesh := source as ArrayMesh
			if array_mesh.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
				continue
		var arrays := source.surface_get_arrays(surface)
		var vertices_data: Variant = arrays[Mesh.ARRAY_VERTEX]
		var normals_data: Variant = arrays[Mesh.ARRAY_NORMAL]
		if not (vertices_data is PackedVector3Array and normals_data is PackedVector3Array):
			continue
		var vertices: PackedVector3Array = vertices_data
		var normals: PackedVector3Array = normals_data
		if normals.size() != vertices.size():
			continue

		var sums: Dictionary = {}
		for i in vertices.size():
			var key := Vector3i((vertices[i] * 1000.0).round())
			sums[key] = (sums.get(key, Vector3.ZERO) as Vector3) + normals[i]

		var smooth := PackedVector3Array()
		smooth.resize(vertices.size())
		for i in vertices.size():
			var key := Vector3i((vertices[i] * 1000.0).round())
			var total: Vector3 = sums[key]
			smooth[i] = total.normalized() if total.length_squared() > 0.0001 else normals[i]

		arrays[Mesh.ARRAY_NORMAL] = smooth
		arrays[Mesh.ARRAY_TANGENT] = null  # no longer matches the normals; the outline doesn't need it
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	return result if result.get_surface_count() > 0 else null

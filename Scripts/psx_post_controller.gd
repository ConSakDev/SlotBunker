extends ColorRect
## Keeps the screens you are using readable through the retro filter.
##
## Attach to the full-screen ColorRect that has psx_post.gdshader (in the psx_graphics scene).
## While the player is interacting with something (turret, vending machine...), the on-screen
## area covered by that object's screens is drawn at full resolution, without the pixelation,
## dither and colour banding. Everything else keeps the retro look, and while walking around
## nothing is sharp.
##
## Which parts count as screens:
##   - everything mounted on the object's ViewPoint (the turret's slot machine, ammo counter,
##     blood bar and trinket sockets), found automatically;
##   - any mesh on the object that shows a SubViewport's picture, found automatically (this is
##     how the vending machine's screen is made);
##   - anything else on that object that you put in the group "readable"
##     (select the node, open the Node tab next to Inspector, choose Groups, add "readable").

const MAX_RECTS := 16
const READABLE_GROUP := "readable"

## Extra room around each screen, as a share of the screen size (0.01 = 1%).
@export_range(0.0, 0.05, 0.001) var padding: float = 0.008

var _shader_material: ShaderMaterial
var _roots: Array[Node3D] = []
var _active: bool = false


func _ready() -> void:
	_shader_material = material as ShaderMaterial
	if _shader_material == null:
		push_error("psx_post_controller.gd must be on the ColorRect that has the psx_post shader material.")
		set_process(false)
		return

	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply(PackedVector4Array())

	# Wait a frame so the whole level exists before looking for interactable objects.
	await get_tree().process_frame
	if get_tree().current_scene != null:
		_connect_interactables(get_tree().current_scene)


func _process(_delta: float) -> void:
	if not _active:
		return

	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return

	var view_size := get_viewport().get_visible_rect().size
	var rects := PackedVector4Array()
	for root in _roots:
		if not is_instance_valid(root) or not root.is_visible_in_tree():
			continue
		var rect := _projected_rect(root, camera, view_size)
		if rect.size.x > 0.0 and rect.size.y > 0.0:
			rects.append(Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y))
		if rects.size() >= MAX_RECTS:
			break
	_apply(rects)


# --- Finding the screens -----------------------------------------------------

func _connect_interactables(node: Node) -> void:
	if node is Interactable:
		var interactable := node as Interactable
		interactable.interaction_started.connect(_on_interaction_started.bind(interactable))
		interactable.interaction_ended.connect(_on_interaction_ended.bind(interactable))
	for child in node.get_children():
		_connect_interactables(child)


func _on_interaction_started(_player: Node, interactable: Interactable) -> void:
	_roots = _find_screens(interactable)
	_active = true


func _on_interaction_ended(_player: Node, _interactable: Interactable) -> void:
	_active = false
	_roots.clear()
	_apply(PackedVector4Array())  # the whole picture goes back to retro


func _find_screens(interactable: Interactable) -> Array[Node3D]:
	var screens: Array[Node3D] = []

	if interactable.view_point != null:
		for child in interactable.view_point.get_children():
			if child is Node3D:
				screens.append(child as Node3D)

	# Screens drawn from a SubViewport (the vending machine builds its own in code).
	for shape in interactable.find_children("*", "GeometryInstance3D", true, false):
		var geometry := shape as GeometryInstance3D
		if _shows_viewport(geometry) and not _is_covered(screens, geometry):
			screens.append(geometry)

	for node in get_tree().get_nodes_in_group(READABLE_GROUP):
		if node is Node3D and interactable.is_ancestor_of(node) and not _is_covered(screens, node):
			screens.append(node as Node3D)

	return screens


## True if `node` is already in the list, or sits inside something that is.
func _is_covered(screens: Array[Node3D], node: Node) -> bool:
	for screen in screens:
		if screen == node or screen.is_ancestor_of(node):
			return true
	return false


## True if this mesh shows a SubViewport's picture, which means it is a screen.
func _shows_viewport(geometry: GeometryInstance3D) -> bool:
	var materials: Array[Material] = []
	if geometry.material_override != null:
		materials.append(geometry.material_override)
	if geometry is MeshInstance3D:
		var mesh_instance := geometry as MeshInstance3D
		for i in mesh_instance.get_surface_override_material_count():
			var surface_material := mesh_instance.get_active_material(i)
			if surface_material != null:
				materials.append(surface_material)

	for candidate in materials:
		if candidate is BaseMaterial3D:
			var standard := candidate as BaseMaterial3D
			if standard.albedo_texture is ViewportTexture or standard.emission_texture is ViewportTexture:
				return true
		elif candidate is ShaderMaterial:
			var custom := candidate as ShaderMaterial
			if custom.shader == null:
				continue
			for uniform in custom.shader.get_shader_uniform_list():
				if custom.get_shader_parameter(uniform.name) is ViewportTexture:
					return true
	return false


# --- Where a screen is on the display ------------------------------------------

## The rectangle (0..1 screen coordinates) that contains everything visible under `root`.
## An empty Rect2 if there is nothing to show or part of it is behind the camera.
func _projected_rect(root: Node3D, camera: Camera3D, view_size: Vector2) -> Rect2:
	var shapes: Array[Node] = root.find_children("*", "GeometryInstance3D", true, false)
	if root is GeometryInstance3D:
		shapes.append(root)

	var found := false
	var low := Vector2.ZERO
	var high := Vector2.ZERO

	for shape in shapes:
		var geometry := shape as GeometryInstance3D
		if not geometry.is_visible_in_tree():
			continue
		var box := geometry.get_aabb()
		for i in 8:
			var corner := geometry.global_transform * box.get_endpoint(i)
			if camera.is_position_behind(corner):
				return Rect2()
			var point := camera.unproject_position(corner) / view_size
			if not found:
				low = point
				high = point
				found = true
			else:
				low = Vector2(minf(low.x, point.x), minf(low.y, point.y))
				high = Vector2(maxf(high.x, point.x), maxf(high.y, point.y))

	if not found:
		return Rect2()

	low = (low - Vector2.ONE * padding).clamp(Vector2.ZERO, Vector2.ONE)
	high = (high + Vector2.ONE * padding).clamp(Vector2.ZERO, Vector2.ONE)
	return Rect2(low, high - low)


func _apply(rects: PackedVector4Array) -> void:
	var count := rects.size()
	rects.resize(MAX_RECTS)  # the shader array has a fixed size
	_shader_material.set_shader_parameter("readable_count", count)
	_shader_material.set_shader_parameter("readable_rects", rects)

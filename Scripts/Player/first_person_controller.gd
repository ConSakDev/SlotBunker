class_name FirstPersonController
extends CharacterBody3D
## First-person controller: mouse look, WASD movement, hover highlighting,
## left click to interact, Space to stop interacting. Right click is the
## "secondary action" (the turret uses it to roll the slots); it only leaves an
## object if that object's Right Click Exits is on.
##
## Expected scene layout (Player origin at floor level):
##   Player (CharacterBody3D)   <- this script
##   ├─ CollisionShape3D        (CapsuleShape3D, height 1.8, radius 0.3, position y = 0.9)
##   ├─ Head (Node3D)           (position y = 1.6)
##   │  └─ Camera3D
##   └─ HUD (CanvasLayer)
##      └─ Crosshair (Control)  <- crosshair.gd, anchors preset: Full Rect

enum State {
	EXPLORING,    ## walking around, looking for things to interact with
	ENTERING,     ## camera is gliding to the object's view point
	INTERACTING,  ## camera rides on the view point; Space leaves
	EXITING,      ## camera is gliding back to the player's eyes
}

@export_group("Movement")
@export var move_speed: float = 4.0

@export_group("Look")
## Radians of rotation per pixel of mouse movement.
@export var mouse_sensitivity: float = 0.002
@export_range(1.0, 89.0) var max_look_angle: float = 85.0

@export_group("Interaction")
@export var interact_distance: float = 3.0
@export_flags_3d_physics var interact_mask: int = 0xFFFFFFFF

## Master switch for cutscenes, TV monologues, etc.
var control_enabled: bool = true
var state: State = State.EXPLORING

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _hovered: Interactable = null
var _current: Interactable = null
var _camera_rest: Transform3D
var _tween: Tween

@onready var _head: Node3D = $Head
@onready var _camera: Camera3D = $Head/Camera3D
@onready var _crosshair: Crosshair = $HUD/Crosshair


func _ready() -> void:
	_register_input_actions()
	_camera_rest = _camera.transform
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	# Esc frees the cursor (handy while testing); clicking re-captures it.
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return

	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		if event.is_action_pressed("primary_action"):
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			get_viewport().set_input_as_handled()  # this click only re-captures the mouse
		return

	if not control_enabled:
		return

	match state:
		State.EXPLORING:
			if event is InputEventMouseMotion:
				_look(event as InputEventMouseMotion)
			elif event.is_action_pressed("primary_action") and _hovered != null:
				if _hovered.quick_use:
					_hovered.use(self)  # a button-style object: no camera move
				else:
					_begin_interaction(_hovered)
		State.INTERACTING:
			var leave := event.is_action_pressed("stop_interacting")
			if is_instance_valid(_current) and _current.right_click_exits:
				leave = leave or event.is_action_pressed("secondary_action")
			if leave:
				_end_interaction()


func _process(_delta: float) -> void:
	# While interacting, the camera rides on the view point, so objects that
	# move it (like an aiming turret) carry the player's view along.
	if state == State.INTERACTING and is_instance_valid(_current):
		_camera.global_transform = _current.view_point.global_transform.orthonormalized()


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta

	var input_dir := Vector2.ZERO
	if _can_explore():
		input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_back")

	var direction := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	velocity.x = direction.x * move_speed
	velocity.z = direction.z * move_speed

	move_and_slide()

	# Ray queries belong in the physics step.
	_set_hovered(_find_interactable() if _can_explore() else null)


func _can_explore() -> bool:
	return control_enabled \
			and state == State.EXPLORING \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


# --- Looking ---------------------------------------------------------------

func _look(motion: InputEventMouseMotion) -> void:
	# Yaw turns the whole body, pitch only tilts the head.
	rotate_y(-motion.relative.x * mouse_sensitivity)

	var limit := deg_to_rad(max_look_angle)
	_head.rotation.x = clampf(_head.rotation.x - motion.relative.y * mouse_sensitivity, -limit, limit)


# --- Hovering --------------------------------------------------------------

func _find_interactable() -> Interactable:
	var from := _camera.global_position
	var to := from - _camera.global_transform.basis.z * interact_distance

	var query := PhysicsRayQueryParameters3D.create(from, to, interact_mask, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return null

	# Walk up from the collider until we find an Interactable.
	var node := hit.collider as Node
	while node != null:
		if node is Interactable:
			return node as Interactable
		node = node.get_parent()
	return null


func _set_hovered(target: Interactable) -> void:
	if not is_instance_valid(_hovered):
		_hovered = null
	if target == _hovered:
		return

	if _hovered != null:
		_hovered.set_highlighted(false)
	_hovered = target
	if _hovered != null:
		_hovered.set_highlighted(true)

	_crosshair.hovering = _hovered != null


# --- Interaction -----------------------------------------------------------

func _begin_interaction(target: Interactable) -> void:
	if target.view_point == null:
		push_warning("%s has no View Point assigned, so it can't be interacted with." % target.name)
		return

	_set_hovered(null)  # no highlight while interacting
	_crosshair.visible = target.show_crosshair
	_current = target
	state = State.ENTERING

	# Looked up every frame of the glide, in case the view point is moving.
	var view_point := target.view_point
	var get_view := func() -> Transform3D:
		return view_point.global_transform.orthonormalized()
	_move_camera_to(get_view, target.view_transition_time, _on_entered)


func _on_entered() -> void:
	state = State.INTERACTING
	_current.start_interaction(self)


func _end_interaction() -> void:
	state = State.EXITING
	_current.end_interaction(self)

	# Step out next to the object, wherever we entered from. The camera stays
	# where it is for now and glides to the player's eyes at the new spot.
	var camera_now := _camera.global_transform
	if _current.exit_point != null:
		_move_to_exit_point(_current.exit_point, camera_now)
		_camera.global_transform = camera_now  # moving the body carried it along

	var get_rest := func() -> Transform3D:
		return _head.global_transform * _camera_rest
	_move_camera_to(get_rest, _current.view_transition_time, _on_exited)


## Puts the player next to the exit point, looking the way the camera was looking.
## Only the marker's spot on the floor counts: the player keeps their own height,
## so a marker that floats above the floor (or sinks into it) can't drop or pop
## the player when they leave.
func _move_to_exit_point(point: Marker3D, camera_transform: Transform3D) -> void:
	var spot := point.global_position
	global_position = Vector3(spot.x, global_position.y, spot.z)
	velocity = Vector3.ZERO

	var forward := -camera_transform.basis.z
	rotation.y = atan2(-forward.x, -forward.z)
	_head.rotation.x = 0.0  # look level again


func _on_exited() -> void:
	_camera.transform = _camera_rest
	_current = null
	_crosshair.visible = true
	state = State.EXPLORING


## Glides the camera from where it is now to whatever `get_target` returns.
func _move_camera_to(get_target: Callable, duration: float, on_done: Callable) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()

	var start := _camera.global_transform
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	# interpolate_with blends position and rotation properly.
	_tween.tween_method(
		func(weight: float) -> void:
			_camera.global_transform = start.interpolate_with(get_target.call(), weight),
		0.0, 1.0, duration)
	_tween.finished.connect(on_done)


# --- Input setup -----------------------------------------------------------

## Registers our controls in code so there's nothing to set up in the Input Map.
## WASD and Space use physical keys, so they work on any keyboard layout.
func _register_input_actions() -> void:
	_add_key("move_forward", KEY_W)
	_add_key("move_back", KEY_S)
	_add_key("move_left", KEY_A)
	_add_key("move_right", KEY_D)
	_add_mouse_button("primary_action", MOUSE_BUTTON_LEFT)
	_add_mouse_button("secondary_action", MOUSE_BUTTON_RIGHT)
	_add_key("stop_interacting", KEY_SPACE)


func _add_key(action: StringName, keycode: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	_add_action_event(action, event)


func _add_mouse_button(action: StringName, button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	_add_action_event(action, event)


func _add_action_event(action: StringName, event: InputEvent) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	if not InputMap.action_has_event(action, event):
		InputMap.action_add_event(action, event)

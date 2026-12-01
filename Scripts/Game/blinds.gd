class_name Blinds
extends Node3D
## The garage-door blinds in front of the turret's window. They are closed while
## the game is paused for the Prep phase (and when the game starts) and open while
## waves are running. The RunFlow opens and closes them.
##
## Expected layout:
##   Blinds (Node3D)              <- this script (put it anywhere near the window)
##   └─ Shutter (Node3D)          <- the moving part; put its mesh(es) inside it
##
## Place the Shutter where it sits when the blinds are CLOSED, covering the window.
## Open Offset is how far it slides to open. The offset follows the Blinds node's own
## axes (select Blinds and look at its arrows: green is Y, which is up if the node
## isn't rotated). The default (0, 2, 0) lifts it 2 metres, like a garage door.
## Make Open Offset at least as tall as the window, so the window is fully
## uncovered. The open shutter ends up above the window, so hide that space behind
## the ceiling or a wall box, or it will stick out.

## The blinds started to open.
signal opening_started
## The blinds are fully open.
signal opened
signal closing_started
## The blinds are fully closed.
signal closed

## The part that moves. Found by name (Shutter, a child of this node) if left empty.
@export var shutter: Node3D
## How far the shutter slides when opening, in this node's space.
@export var open_offset: Vector3 = Vector3(0.0, 2.0, 0.0)
@export_group("Timing")
## Seconds for a full opening and a full closing.
@export_range(0.1, 10.0, 0.1, "or_greater") var open_time: float = 1.6
@export_range(0.1, 10.0, 0.1, "or_greater") var close_time: float = 1.2
## Starts the game closed. Turn it off to start with the blinds open (handy for testing).
@export var start_closed: bool = true
## Prints to the Output panel when the blinds move.
@export var debug_prints: bool = true

## 0 = closed, 1 = open, and in between while moving.
var openness: float = 0.0

var _closed_position: Vector3
var _tween: Tween


func _enter_tree() -> void:
	# So the turret and the RunFlow can find the blinds without a hand-made link.
	add_to_group("blinds")


func _ready() -> void:
	if shutter == null:
		shutter = get_node_or_null("Shutter") as Node3D
	if shutter == null:
		push_warning("Blinds has no Shutter. Add a Node3D named Shutter inside it (with the blinds' mesh), or assign it.")
	else:
		_closed_position = shutter.position

	_set_openness(0.0 if start_closed else 1.0)


## Fully open (the gun can fire).
func is_open() -> bool:
	return openness >= 0.999


func is_closed() -> bool:
	return openness <= 0.001


## Slides the blinds open. Emits `opened` when they get there.
func open() -> void:
	if is_open():
		return
	if debug_prints:
		print("Blinds: opening")
	opening_started.emit()
	_move_to(1.0, open_time)


## Slides the blinds shut. Emits `closed` when they get there.
func close() -> void:
	if is_closed():
		return
	if debug_prints:
		print("Blinds: closing")
	closing_started.emit()
	_move_to(0.0, close_time)


## Moves from wherever the blinds are now, so reversing halfway works smoothly
## (a half-open blind takes half the time to finish).
func _move_to(target: float, full_time: float) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()

	if shutter == null:
		_set_openness(target)
		_on_move_finished(target)
		return

	var time := maxf(full_time * absf(target - openness), 0.01)
	_tween = create_tween()
	_tween.tween_method(_set_openness, openness, target, time) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_callback(_on_move_finished.bind(target))


func _on_move_finished(target: float) -> void:
	if target >= 1.0:
		if debug_prints:
			print("Blinds: open")
		opened.emit()
	else:
		if debug_prints:
			print("Blinds: closed")
		closed.emit()


func _set_openness(value: float) -> void:
	openness = clampf(value, 0.0, 1.0)
	if shutter != null:
		shutter.position = _closed_position.lerp(_closed_position + open_offset, openness)

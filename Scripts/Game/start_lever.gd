class_name StartLever
extends Interactable
## The lever by the blinds. It starts the waves AND controls auto start:
##
##   - CLICK it while the game is paused (Prep): the blinds open and the next stage
##     begins. The game pauses again after that stage's last wave.
##   - HOLD the click for a moment (Hold Time): the same, but with AUTO START turned
##     on. The lever locks down a little further, the stages follow each other with
##     no pauses and the blinds stay open.
##   - HOLD it while a stage is running (auto start off): turns auto start on.
##   - FLICK it (a quick click) while auto start is on: turns auto start off, so the
##     game pauses after the last wave of the current stage.
##
## A click on a running stage with auto start off does nothing but shake the lever.
## While you hold, the lever creeps down and the label fills up; let go early and
## it counts as a click.
##
## Expected scene layout:
##   StartLever (StaticBody3D)         <- this script
##   ├─ CollisionShape3D               (so the player can look at it and click it)
##   ├─ Base meshes...                 (the plate or box the lever sits on)
##   └─ Handle (Node3D)                (its origin is the lever's pivot, at the BASE of the stick)
##      └─ Stick and knob meshes
##
## Moving the pivot works like the slot machine's lever: the Handle node's origin
## is what it swings around. If it swings the wrong way, make Pull Angle negative.

const IDLE_COLOR := Color(1.0, 0.85, 0.4)
const RUNNING_COLOR := Color(0.85, 0.9, 1.0)
const AUTO_COLOR := Color(0.45, 1.0, 0.5)
const REFUSE_COLOR := Color(1.0, 0.4, 0.35)

## The part that swings. Found by name (Handle) if left empty.
@export var handle: Node3D
## How far the lever swings down while a stage runs, in degrees. Negative swings the other way.
@export_range(-120.0, 120.0, 1.0) var pull_angle: float = 60.0
## The axis it swings around, in the Handle's own space (the red X arrow by default).
@export var pull_axis: Vector3 = Vector3.RIGHT
## Seconds to pull it down.
@export var pull_time: float = 0.35
## With auto start on, the lever sits this many degrees further down, as if locked in.
@export_range(0.0, 60.0, 1.0) var latch_extra_angle: float = 12.0
## Seconds you hold the click to turn auto start on.
@export_range(0.2, 3.0, 0.05) var hold_time: float = 0.6

@export_group("Label")
@export var show_label: bool = true
## Where the floating label sits, relative to this node.
@export var label_offset: Vector3 = Vector3(0.0, 0.6, 0.0)

var _flow: RunFlow
var _label: Label3D
var _rest_rotation: Quaternion
var _angle: float = 0.0
var _tween: Tween
var _message_id: int = 0
var _holding: bool = false
var _hold_elapsed: float = 0.0
var _hold_start_angle: float = 0.0


func _init() -> void:
	quick_use = true  # a click works on it without moving the camera


func _ready() -> void:
	set_process(false)  # only runs while the click is held

	if handle == null:
		handle = get_node_or_null("Handle") as Node3D
	if handle == null:
		push_warning("StartLever has no Handle node, so nothing will swing. Add a Node3D named Handle with the lever's meshes inside.")
	else:
		_rest_rotation = handle.quaternion

	if show_label:
		_build_label()
	# Wait a moment so the RunFlow has found its spawner, whichever got ready first.
	_connect_flow.call_deferred()


func _connect_flow() -> void:
	_flow = get_tree().get_first_node_in_group("run_flow") as RunFlow
	if _flow == null:
		push_warning("StartLever found no RunFlow. Add a Node with run_flow.gd to the level.")
		_say_now("NO RUNFLOW IN LEVEL", REFUSE_COLOR)
		return

	_flow.stage_started.connect(_on_stage_started)
	_flow.prep_started.connect(_on_prep_started)
	_flow.auto_start_changed.connect(_on_auto_start_changed)
	if _flow.spawner != null:
		_flow.spawner.wave_started.connect(_on_wave_started)
	_refresh_label()
	_swing_to(_resting_angle(), 0.01, Tween.TRANS_LINEAR, Tween.EASE_IN)


## The player pressed the click on the lever.
func _on_used(_player: Node) -> void:
	if _flow == null or GameState.is_game_over:
		return

	# Auto start is on and a stage is running: a click is the "flick it up" that
	# stops after this stage. It happens at once, with no waiting for a hold.
	if _flow.phase == RunFlow.Phase.COMBAT and _flow.auto_start_next_stage:
		_flow.set_auto_start(false)
		_say("PAUSING AFTER WAVE %d" % _flow.stage_last_wave(), RUNNING_COLOR)
		return

	# Otherwise wait and see whether this click turns into a hold.
	_kill_tween()
	_holding = true
	_hold_elapsed = 0.0
	_hold_start_angle = _angle
	set_process(true)


func _process(delta: float) -> void:
	if not _holding:
		set_process(false)
		return

	if not Input.is_action_pressed("primary_action"):
		# Let go before the time was up: it was just a click.
		_holding = false
		set_process(false)
		_on_clicked()
		return

	_hold_elapsed += delta
	var progress := clampf(_hold_elapsed / hold_time, 0.0, 1.0)
	_set_swing(lerpf(_hold_start_angle, _latched_angle(), progress * 0.5))
	_show_hold_progress(progress)

	if progress >= 1.0:
		_holding = false
		set_process(false)
		_on_held()


## A quick click.
func _on_clicked() -> void:
	if _flow.phase == RunFlow.Phase.PREP:
		if not _flow.start_stage():
			_swing_to(_resting_angle(), 0.3, Tween.TRANS_QUAD, Tween.EASE_OUT)
			_refresh_label()
		return  # on success the stage_started signal pulls the lever down

	print("Start lever: a stage is running (hold the click to turn on auto start)")
	_say("WAVES ARE RUNNING\nhold to turn on auto start", REFUSE_COLOR)
	_jiggle()


## The click was held long enough: auto start goes on.
func _on_held() -> void:
	_flow.set_auto_start(true)
	if _flow.phase == RunFlow.Phase.PREP and not _flow.start_stage():
		_flow.set_auto_start(false)  # the game is over or the stage couldn't start
		_swing_to(_resting_angle(), 0.3, Tween.TRANS_QUAD, Tween.EASE_OUT)
		_refresh_label()
		return

	_swing_to(_resting_angle(), 0.25, Tween.TRANS_BACK, Tween.EASE_OUT)  # snaps into the lock
	_say("AUTO START ON", AUTO_COLOR)


func _on_stage_started(_stage_number: int) -> void:
	_swing_to(_resting_angle(), pull_time, Tween.TRANS_QUAD, Tween.EASE_OUT)
	_refresh_label()


func _on_wave_started(_wave_number: int, _wave: WaveData) -> void:
	_refresh_label()


func _on_prep_started(_stage_number: int) -> void:
	# Springs back up, ready for the next stage.
	_swing_to(_resting_angle(), 0.6, Tween.TRANS_BACK, Tween.EASE_OUT)
	_refresh_label()


func _on_auto_start_changed(_enabled: bool) -> void:
	_swing_to(_resting_angle(), 0.25, Tween.TRANS_BACK, Tween.EASE_OUT)
	_refresh_label()


# --- Lever movement --------------------------------------------------------

## Where the lever sits for the current state: up while paused, down while a
## stage runs, and a bit further down when auto start is locked on.
func _resting_angle() -> float:
	if _flow == null or _flow.phase == RunFlow.Phase.PREP:
		return 0.0
	return _latched_angle() if _flow.auto_start_next_stage else pull_angle


func _latched_angle() -> float:
	return pull_angle + signf(pull_angle) * latch_extra_angle


func _swing_to(target: float, duration: float, trans: Tween.TransitionType, easing: Tween.EaseType) -> void:
	_kill_tween()
	if handle == null:
		_angle = target
		return
	_tween = create_tween()
	_tween.tween_method(_set_swing, _angle, target, duration).set_trans(trans).set_ease(easing)


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()


## A small shake of the lever, for "not now".
func _jiggle() -> void:
	if handle == null:
		return
	_kill_tween()
	var rest := _resting_angle()
	var nudge := signf(pull_angle) * 8.0
	_tween = create_tween()
	_tween.tween_method(_set_swing, _angle, rest + nudge, 0.07)
	_tween.tween_method(_set_swing, rest + nudge, rest, 0.12)


## Turns only the rotation and leaves the scale alone, so a scaled lever swings
## cleanly instead of skewing.
func _set_swing(angle_degrees: float) -> void:
	_angle = angle_degrees
	if handle != null:
		handle.quaternion = _rest_rotation * Quaternion(pull_axis.normalized(), deg_to_rad(angle_degrees))


# --- Label -----------------------------------------------------------------

## Shows a message for a moment, then goes back to the normal text.
func _say(text: String, color: Color) -> void:
	if _label == null:
		return
	_message_id += 1
	_label.text = text
	_label.modulate = color
	get_tree().create_timer(1.5).timeout.connect(_restore_label.bind(_message_id))


## A message that stays (used for setup problems).
func _say_now(text: String, color: Color) -> void:
	if _label == null:
		return
	_message_id += 1
	_label.text = text
	_label.modulate = color


func _restore_label(id: int) -> void:
	if id == _message_id:  # unless a newer message replaced this one
		_refresh_label()


## The bar that fills while you hold the click.
func _show_hold_progress(progress: float) -> void:
	if _label == null:
		return
	_message_id += 1  # cancels any message that was about to restore the normal text
	var filled := roundi(progress * 10.0)
	_label.text = "HOLD FOR AUTO START\n[%s%s]" % ["|".repeat(filled), ".".repeat(10 - filled)]
	_label.modulate = AUTO_COLOR


func _refresh_label() -> void:
	if _label == null or _flow == null:
		return
	_message_id += 1

	if _flow.phase == RunFlow.Phase.PREP:
		_label.text = "PULL TO START\nSTAGE %d  -  hold for auto start" % (_flow.stage + 1)
		_label.modulate = IDLE_COLOR
		return

	var progress := "STAGE %d  WAVE %d/%d" % [_flow.stage, maxi(_flow.wave_in_stage(), 1), _flow.waves_per_stage]
	if _flow.auto_start_next_stage:
		_label.text = "%s\nAUTO ON - flick to pause after wave %d" % [progress, _flow.stage_last_wave()]
		_label.modulate = AUTO_COLOR
	else:
		_label.text = "%s\nhold for auto start" % progress
		_label.modulate = RUNNING_COLOR


func _build_label() -> void:
	_label = Label3D.new()
	_label.name = "StatusLabel"
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED  # always turns to face the player
	_label.font_size = 48
	_label.pixel_size = 0.0035
	_label.outline_size = 10
	_label.shaded = false
	_label.position = label_offset
	_label.text = "PULL TO START"
	_label.modulate = IDLE_COLOR
	add_child(_label)

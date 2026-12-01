class_name SlotReelsDisplay
extends Control
## Everything the player sees and hears when the slot machine spins: the reels
## on its screen, a hint with the spin cost, win flashes and sounds.
##
## The SlotMachine creates this itself, inside a SubViewport, and shows that
## viewport's image on its screen quad (see slot_machine.gd). It only listens to
## the machine's signals, so real art can replace it later without touching the
## machine or the rules. The bullet and coin counts are not shown here: the
## turret's ammo counter does that.

const BACKGROUND_COLOR := Color(0.05, 0.07, 0.15)
const IDLE_COLOR := Color(0.35, 0.35, 0.4)
const WIN_FLASH_COLOR := Color(0.1, 0.45, 0.2)
const JACKPOT_FLASH_COLOR := Color(0.9, 0.7, 0.1)
const REJECT_FLASH_COLOR := Color(0.55, 0.1, 0.1)
const HINT_COLOR := Color(0.6, 0.65, 0.75)

## Set by the SlotMachine that creates this.
@export var machine: SlotMachine
@export var reel_font_size: int = 36
## Seconds between symbol changes while a reel is spinning.
@export var flicker_interval: float = 0.07
## How much earlier each reel stops than the one to its right.
@export var stop_stagger: float = 0.35

@export_group("Sounds")
## All optional: leave them empty until you have sounds, nothing plays.
@export var spin_sound: AudioStream
## Plays each time a reel lands.
@export var reel_stop_sound: AudioStream
@export var win_sound: AudioStream
@export var jackpot_sound: AudioStream
## Plays when the player can't afford a spin.
@export var reject_sound: AudioStream

var _background: ColorRect
var _reel_rects: Array[ColorRect] = []
var _reel_labels: Array[Label] = []
var _hint_label: Label
var _result_label: Label

var _spinning: bool = false
var _elapsed: float = 0.0
var _flicker_clock: float = 0.0
var _final_symbols: Array[SlotSymbol] = []
var _stop_times: Array[float] = []
var _stopped: Array[bool] = []

var _flash_tween: Tween


func _ready() -> void:
	if machine == null:
		push_error("SlotReelsDisplay needs its SlotMachine. The SlotMachine node creates this itself.")
		return

	_build_ui()
	_show_idle()

	machine.spin_started.connect(_on_spin_started)
	machine.spin_finished.connect(_on_spin_finished)
	machine.spin_rejected.connect(_on_spin_rejected)


func _process(delta: float) -> void:
	if machine != null and _spinning:
		_update_reels(delta)


# --- Per-frame updates -----------------------------------------------------

func _update_reels(delta: float) -> void:
	_elapsed += delta
	_flicker_clock += delta
	var flicker := _flicker_clock >= flicker_interval
	if flicker:
		_flicker_clock = 0.0

	for i in _reel_rects.size():
		if _stopped[i]:
			continue
		if _elapsed >= _stop_times[i]:
			_stopped[i] = true
			_show_symbol(i, _final_symbols[i])  # this reel lands
			_pop_reel(i)
			_play_sound(reel_stop_sound)
		elif flicker:
			_show_symbol(i, _random_symbol())


# --- Machine events --------------------------------------------------------

func _on_spin_started(result: SlotLogic.SpinResult) -> void:
	_final_symbols = result.symbols
	_elapsed = 0.0
	_flicker_clock = flicker_interval  # change symbols right away
	_stop_times.clear()
	_stopped.clear()

	# The last reel stops exactly when the spin ends; the others stop a bit earlier.
	var count := _reel_rects.size()
	for i in count:
		var reels_after := count - 1 - i
		_stop_times.append(maxf(machine.spin_duration - reels_after * stop_stagger, 0.0))
		_stopped.append(false)

	_result_label.text = ""
	_spinning = true
	_play_sound(spin_sound)


func _on_spin_finished(result: SlotLogic.SpinResult) -> void:
	_spinning = false
	for i in _reel_rects.size():
		_show_symbol(i, result.symbols[i])  # make sure every reel shows its real result

	var text := "+%d bullets     +%d coins" % [result.ammo, result.coins]
	if result.is_jackpot:
		text = "JACKPOT!   " + text
		_flash_background(JACKPOT_FLASH_COLOR, 4)
		_play_sound(jackpot_sound)
	elif result.ammo > 0 or result.coins > 0 or not result.trinket_counts.is_empty():
		_flash_background(WIN_FLASH_COLOR, 1)
		_play_sound(win_sound)
	_result_label.text = text


func _on_spin_rejected() -> void:
	var message := "NEED %d COIN%s" % [machine.spin_cost, "" if machine.spin_cost == 1 else "S"]
	_result_label.text = message
	_flash_background(REJECT_FLASH_COLOR, 2)
	_play_sound(reject_sound)

	get_tree().create_timer(1.5).timeout.connect(_clear_result.bind(message))


## Clears the result text, unless something else has replaced it in the meantime.
func _clear_result(message: String) -> void:
	if _result_label.text == message:
		_result_label.text = ""


# --- Showing things --------------------------------------------------------

func _show_symbol(index: int, symbol: SlotSymbol) -> void:
	_reel_rects[index].color = symbol.color
	_reel_labels[index].text = symbol.display_name


func _show_idle() -> void:
	for i in _reel_rects.size():
		_reel_rects[i].color = IDLE_COLOR
		_reel_labels[i].text = "?"
	_result_label.text = ""


func _random_symbol() -> SlotSymbol:
	return machine.all_symbols().pick_random() as SlotSymbol  # includes the trinket icons


## A reel swells a little and settles back when it lands.
func _pop_reel(index: int) -> void:
	var reel := _reel_rects[index]
	reel.pivot_offset = reel.size / 2.0
	reel.scale = Vector2(1.18, 1.18)
	create_tween() \
			.tween_property(reel, "scale", Vector2.ONE, 0.2) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## The screen background flashes a color and fades back, `pulses` times.
func _flash_background(color: Color, pulses: int) -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = create_tween()
	for i in pulses:
		_flash_tween.tween_property(_background, "color", color, 0.08)
		_flash_tween.tween_property(_background, "color", BACKGROUND_COLOR, 0.25)


## Plays a sound once, even if it overlaps another. Does nothing if no sound is set.
func _play_sound(stream: AudioStream) -> void:
	if stream == null:
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


# --- Setup -----------------------------------------------------------------

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_background = ColorRect.new()
	_background.color = BACKGROUND_COLOR
	add_child(_background)
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)

	_hint_label = _make_label(20)
	_hint_label.add_theme_color_override("font_color", HINT_COLOR)
	_hint_label.text = "RIGHT CLICK TO ROLL  -  %d COIN%s" % [
			machine.spin_cost, "" if machine.spin_cost == 1 else "S"]
	column.add_child(_hint_label)

	var reel_row := HBoxContainer.new()
	reel_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	reel_row.add_theme_constant_override("separation", 12)
	column.add_child(reel_row)

	for i in machine.reel_count:
		var reel := ColorRect.new()
		reel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		reel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		reel_row.add_child(reel)

		var label := _make_label(reel_font_size)
		label.add_theme_color_override("font_color", Color.BLACK)
		label.clip_text = true  # a long symbol name gets cut off instead of overlapping its neighbor
		reel.add_child(label)
		label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

		_reel_rects.append(reel)
		_reel_labels.append(label)

	_result_label = _make_label(24)
	column.add_child(_result_label)


func _make_label(font_px: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_px)
	return label

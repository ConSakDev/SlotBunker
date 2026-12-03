class_name SlotReelsDisplay
extends Control
## Everything the player sees and hears when the slot machine spins: the reels
## on its screen, a hint with the spin cost, win flashes and sounds.
##
## Each reel is a column of symbols that scrolls downwards while it spins, then
## slows down and settles on its result, left to right. The old symbols slide out
## at the bottom and new ones drop in from the top.
##
## The SlotMachine creates this itself, inside a SubViewport, and shows that
## viewport's image on its screen quad (see slot_machine.gd). It only listens to
## the machine's signals, so real art can replace it later without touching the
## machine or the rules. The bullet and coin counts are not shown here: the
## turret's ammo counter does that.

const BACKGROUND_COLOR := Color(0.05, 0.07, 0.15)
const REEL_BACK_COLOR := Color(0.02, 0.03, 0.08)
const IDLE_COLOR := Color(0.35, 0.35, 0.4)
const WIN_FLASH_COLOR := Color(0.1, 0.45, 0.2)
const JACKPOT_FLASH_COLOR := Color(0.9, 0.7, 0.1)
const REJECT_FLASH_COLOR := Color(0.55, 0.1, 0.1)
const HINT_COLOR := Color(0.6, 0.65, 0.75)

## Pixels of space between two symbols in a column.
const SYMBOL_GAP := 6.0

## Set by the SlotMachine that creates this.
@export var machine: SlotMachine
@export var reel_font_size: int = 36
## How many symbols pass by each second while a reel spins at full speed.
@export var spin_speed: float = 12.0
## Seconds a reel takes to slow down and land on its result.
@export var settle_time: float = 0.5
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


## One column of the machine.
class Reel extends RefCounted:
	const IDLE := 0      # nothing has been rolled yet: shows "?"
	const SPINNING := 1  # scrolling at full speed
	const SETTLING := 2  # slowing down onto its result
	const STOPPED := 3   # landed

	var window: Control          # clips the symbols
	var cells: Array[ColorRect] = []   # two symbols are visible at most: one leaving, one arriving
	var labels: Array[Label] = []
	## Symbol number -> symbol. Number n sits in the middle of the window when pos == n,
	## and a higher number is further up, so the column moves down as pos grows.
	var symbols: Dictionary = {}
	var pos: float = 0.0
	var state: int = IDLE
	var stop_time: float = 0.0
	var tween: Tween


var _background: ColorRect
var _reels: Array[Reel] = []
var _hint_label: Label
var _result_label: Label

var _spinning: bool = false
var _elapsed: float = 0.0
var _final_symbols: Array[SlotSymbol] = []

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
	for i in _reels.size():
		var reel := _reels[i]
		if reel.state != Reel.SPINNING:
			continue
		if _elapsed >= reel.stop_time - _settle_length(reel):
			_begin_settle(i)
		else:
			reel.pos += spin_speed * delta
			_layout(reel)


## How long this reel's slowdown lasts (shorter if the whole spin is very short).
func _settle_length(reel: Reel) -> float:
	return minf(settle_time, reel.stop_time)


## The reel starts slowing down and heads for a spot a few symbols further on, where
## its result has been placed.
func _begin_settle(index: int) -> void:
	var reel := _reels[index]
	reel.state = Reel.SETTLING

	var duration := maxf(reel.stop_time - _elapsed, 0.05)
	# An ease-out starts at twice the average speed, so this distance starts it at spin_speed.
	var distance := maxf(spin_speed * duration * 0.5, 1.0)
	var target := ceili(reel.pos + distance)
	reel.symbols[target] = _final_symbols[index]

	reel.tween = create_tween()
	reel.tween.tween_method(_set_reel_position.bind(index), reel.pos, float(target), duration) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	reel.tween.tween_callback(_on_reel_landed.bind(index))


func _set_reel_position(value: float, index: int) -> void:
	var reel := _reels[index]
	reel.pos = value
	_layout(reel)


func _on_reel_landed(index: int) -> void:
	var reel := _reels[index]
	reel.state = Reel.STOPPED
	reel.pos = roundf(reel.pos)
	_layout(reel)
	_pop_reel(index)
	_play_sound(reel_stop_sound)


# --- Machine events --------------------------------------------------------

func _on_spin_started(result: SlotLogic.SpinResult) -> void:
	_final_symbols = result.symbols
	_elapsed = 0.0

	# The last reel stops exactly when the spin ends; the others stop a bit earlier.
	var count := _reels.size()
	for i in count:
		var reel := _reels[i]
		if reel.tween != null and reel.tween.is_valid():
			reel.tween.kill()

		if reel.state == Reel.IDLE:
			reel.pos = 0.0
			reel.symbols = {0: _random_symbol()}
		reel.state = Reel.SPINNING

		var reels_after := count - 1 - i
		reel.stop_time = maxf(machine.spin_duration - reels_after * stop_stagger, 0.0)

	_result_label.text = ""
	_spinning = true
	_play_sound(spin_sound)


func _on_spin_finished(result: SlotLogic.SpinResult) -> void:
	_spinning = false
	for i in _reels.size():
		# Make sure every reel shows its real result, even if it hasn't quite finished.
		var reel := _reels[i]
		if reel.tween != null and reel.tween.is_valid():
			reel.tween.kill()
		reel.state = Reel.STOPPED
		reel.pos = roundf(reel.pos)
		reel.symbols[roundi(reel.pos)] = result.symbols[i]
		_layout(reel)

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

## Puts the reel's symbols where they belong for its current position.
func _layout(reel: Reel) -> void:
	var window_size := reel.window.size

	if reel.state == Reel.IDLE:
		_set_cell(reel, 0, IDLE_COLOR, "?", 0.0, window_size)
		reel.cells[1].visible = false
		return

	var base := floori(reel.pos)
	for k in 2:
		var number := base + k
		var symbol := _symbol_at(reel, number)
		_set_cell(reel, k, symbol.color, symbol.display_name,
				(reel.pos - number) * window_size.y, window_size)

	# Symbols that have scrolled far out of sight are forgotten.
	for key in reel.symbols.keys():
		if (key as int) < base - 2:
			reel.symbols.erase(key)


func _set_cell(reel: Reel, k: int, color: Color, text: String, y: float, window_size: Vector2) -> void:
	var cell := reel.cells[k]
	cell.visible = true
	cell.color = color
	cell.size = Vector2(window_size.x, maxf(window_size.y - SYMBOL_GAP, 1.0))
	cell.position = Vector2(0.0, y + SYMBOL_GAP * 0.5)
	reel.labels[k].text = text


## The symbol at a spot in the column. Spots nobody has asked for yet are made up when
## they first scroll into view.
func _symbol_at(reel: Reel, number: int) -> SlotSymbol:
	if not reel.symbols.has(number):
		var neighbour: SlotSymbol = reel.symbols.get(number - 1)
		reel.symbols[number] = _random_symbol(neighbour)
	return reel.symbols[number] as SlotSymbol


func _show_idle() -> void:
	for reel in _reels:
		reel.state = Reel.IDLE
		_layout(reel)
	_result_label.text = ""


## A random symbol (the trinket icons included), different from `avoid` when there is a choice.
func _random_symbol(avoid: SlotSymbol = null) -> SlotSymbol:
	var pool := machine.all_symbols()
	var choice := pool.pick_random() as SlotSymbol
	if avoid != null and pool.size() > 1:
		for attempt in 5:
			if choice != avoid:
				break
			choice = pool.pick_random() as SlotSymbol
	return choice


## A reel swells a little and settles back when it lands.
func _pop_reel(index: int) -> void:
	var window := _reels[index].window
	window.pivot_offset = window.size / 2.0
	window.scale = Vector2(1.08, 1.08)
	create_tween() \
			.tween_property(window, "scale", Vector2.ONE, 0.2) \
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
		_reels.append(_build_reel(reel_row))

	_result_label = _make_label(24)
	column.add_child(_result_label)


## One column: a window that clips, a dark back, and two symbol cells that slide through it.
func _build_reel(parent: Control) -> Reel:
	var reel := Reel.new()

	reel.window = Control.new()
	reel.window.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reel.window.size_flags_vertical = Control.SIZE_EXPAND_FILL
	reel.window.clip_contents = true
	parent.add_child(reel.window)

	var back := ColorRect.new()
	back.color = REEL_BACK_COLOR
	reel.window.add_child(back)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	for k in 2:
		var cell := ColorRect.new()
		reel.window.add_child(cell)

		var label := _make_label(reel_font_size)
		label.add_theme_color_override("font_color", Color.BLACK)
		label.clip_text = true  # a long symbol name gets cut off instead of overlapping its neighbor
		cell.add_child(label)
		label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

		reel.cells.append(cell)
		reel.labels.append(label)

	# Place the symbols again whenever the window changes size (it only gets its size after layout).
	reel.window.resized.connect(_layout.bind(reel))
	return reel


func _make_label(font_px: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_px)
	return label

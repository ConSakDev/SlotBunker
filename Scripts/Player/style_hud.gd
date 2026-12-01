class_name StyleHud
extends Control
## The on-screen side of the wave and style systems, drawn over the game:
##   - a WAVE banner when a wave starts, and an ENEMIES LEFT counter during it
##   - a HORDE! flash when a big group arrives together
##   - a HEADSHOT popup near the crosshair on headshot kills
##   - the kill COMBO, right of the crosshair, with a bar that drains until it drops
##   - a "WAVE CLEARED" results panel with the coin payout, line by line
##
## Add it as a child of the Player's HUD node (the CanvasLayer), next to the
## HealthBar. It builds everything itself and finds the StyleTracker in the level:
##   Player/HUD (CanvasLayer)
##   ├─ HealthBar (Control)
##   └─ StyleHud (Control)           <- this script

const GOLD := Color(1.0, 0.82, 0.25)
const DIM := Color(0.62, 0.62, 0.62, 0.85)
const RED := Color(0.95, 0.2, 0.15)
const ORANGE := Color(1.0, 0.55, 0.15)

## How long the results panel stays up after the last line has appeared, in seconds.
@export var results_time: float = 3.5
## The HORDE! flash only shows for hordes at least this big.
@export var horde_popup_min: int = 3
## The combo only shows from this count on (one kill isn't a combo yet).
@export var combo_min_shown: int = 2

var _tracker: StyleTracker
var _spawner: WaveSpawner

var _left_label: Label
var _banner_box: VBoxContainer
var _banner_title: Label
var _banner_sub: Label
var _horde_label: Label
var _combo_box: VBoxContainer
var _combo_number: Label
var _combo_track: ColorRect
var _combo_fill: ColorRect
var _results: PanelContainer
var _results_rows: VBoxContainer

var _banner_tween: Tween
var _horde_tween: Tween
var _results_tween: Tween
var _results_hide_tween: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	# Wait a moment so the tracker has found the spawner, whichever got ready first.
	_connect_tracker.call_deferred()


func _process(_delta: float) -> void:
	if _tracker == null:
		return

	if _combo_box.visible:
		_combo_fill.size = Vector2(_combo_track.size.x * _tracker.combo_time_fraction(), _combo_track.size.y)

	if _spawner != null:
		_left_label.visible = _spawner.is_wave_active
		if _left_label.visible:
			_left_label.text = "ENEMIES LEFT  %d" % _spawner.enemies_remaining()


func _connect_tracker() -> void:
	_tracker = get_tree().get_first_node_in_group("style_tracker") as StyleTracker
	if _tracker == null:
		push_warning("StyleHud found no StyleTracker. Add a Node with style_tracker.gd to the level.")
		return

	_spawner = _tracker.spawner
	if _spawner != null:
		_spawner.wave_started.connect(_on_wave_started)
		_spawner.horde_spawned.connect(_on_horde_spawned)
	_tracker.combo_changed.connect(_on_combo_changed)
	_tracker.kill_scored.connect(_on_kill_scored)
	_tracker.wave_paid.connect(_on_wave_paid)


# --- Reacting to the game --------------------------------------------------

func _on_wave_started(wave_number: int, wave: WaveData) -> void:
	_hide_results()
	_banner_title.text = "WAVE %d" % wave_number
	_banner_sub.text = "%d ENEMIES" % wave.total_enemies()

	if _banner_tween != null:
		_banner_tween.kill()
	_banner_box.modulate.a = 0.0
	_banner_tween = create_tween()
	_banner_tween.tween_property(_banner_box, "modulate:a", 1.0, 0.2)
	_banner_tween.tween_interval(1.6)
	_banner_tween.tween_property(_banner_box, "modulate:a", 0.0, 0.6)


func _on_horde_spawned(count: int) -> void:
	if count < horde_popup_min:
		return
	_horde_label.text = "HORDE!  x%d" % count

	if _horde_tween != null:
		_horde_tween.kill()
	_horde_label.modulate.a = 1.0
	_horde_label.pivot_offset = _horde_label.size * 0.5
	_horde_label.scale = Vector2(1.4, 1.4)
	_horde_tween = create_tween()
	_horde_tween.tween_property(_horde_label, "scale", Vector2.ONE, 0.15)
	_horde_tween.tween_interval(0.6)
	_horde_tween.tween_property(_horde_label, "modulate:a", 0.0, 0.5)


func _on_kill_scored(_enemy: Enemy, zone: Enemy.Zone, _combo: int) -> void:
	if zone == Enemy.Zone.HEAD:
		_popup("HEADSHOT", GOLD)


func _on_combo_changed(count: int) -> void:
	_combo_box.visible = count >= combo_min_shown
	if not _combo_box.visible:
		return

	var color := _combo_color(count)
	_combo_number.text = "x%d" % count
	_combo_number.add_theme_color_override("font_color", color)
	_combo_fill.color = color

	# A little pop every time the combo grows.
	_combo_number.pivot_offset = Vector2(_combo_number.size.x, _combo_number.size.y * 0.5)
	_combo_number.scale = Vector2(1.35, 1.35)
	create_tween().tween_property(_combo_number, "scale", Vector2.ONE, 0.12)


func _on_wave_paid(summary: Dictionary) -> void:
	for child in _results_rows.get_children():
		_results_rows.remove_child(child)
		child.queue_free()

	var earned_head: int = summary["headshot_pay"]
	var earned_combo: int = summary["combo_pay"]
	var earned_flawless: int = summary["flawless_pay"]

	_results_rows.add_child(_make_label("WAVE %d CLEARED" % int(summary["wave"]), 32, GOLD))
	_results_rows.add_child(_make_row("Wave clear", "+%d" % int(summary["base"]), true))
	_results_rows.add_child(_make_row("Headshots  x%d" % int(summary["headshots"]), "+%d" % earned_head, earned_head > 0))
	_results_rows.add_child(_make_row("Best combo  x%d" % int(summary["best_combo"]), "+%d" % earned_combo, earned_combo > 0))
	_results_rows.add_child(_make_row("Flawless defence", "+%d" % earned_flawless if earned_flawless > 0 else "-", earned_flawless > 0))
	_results_rows.add_child(HSeparator.new())
	_results_rows.add_child(_make_row("TOTAL", "+%d COINS" % int(summary["total"]), true, 30, GOLD))

	# The lines appear one after another.
	if _results_tween != null:
		_results_tween.kill()
	if _results_hide_tween != null:
		_results_hide_tween.kill()
	_results.visible = true
	_results.modulate.a = 1.0

	_results_tween = create_tween()
	_results_tween.set_parallel(true)
	var delay := 0.0
	for child in _results_rows.get_children():
		var row := child as Control
		row.modulate.a = 0.0
		_results_tween.tween_property(row, "modulate:a", 1.0, 0.15).set_delay(delay)
		delay += 0.25

	_results_hide_tween = create_tween()
	_results_hide_tween.tween_interval(delay + results_time)
	_results_hide_tween.tween_property(_results, "modulate:a", 0.0, 0.5)
	_results_hide_tween.tween_callback(_results.hide)


func _hide_results() -> void:
	if _results_tween != null:
		_results_tween.kill()
	if _results_hide_tween != null:
		_results_hide_tween.kill()
	_results.visible = false


# --- Building the screen ---------------------------------------------------

func _build() -> void:
	# ENEMIES LEFT, top middle.
	_left_label = _make_label("", 22, Color(0.9, 0.9, 0.9))
	add_child(_left_label)
	_left_label.visible = false
	_place(_left_label, Control.PRESET_CENTER_TOP, Vector2(-300.0, 14.0), Vector2(300.0, 46.0))

	# WAVE banner, below it.
	_banner_box = VBoxContainer.new()
	_banner_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_box.modulate.a = 0.0
	add_child(_banner_box)
	_place(_banner_box, Control.PRESET_CENTER_TOP, Vector2(-300.0, 64.0), Vector2(300.0, 64.0))
	_banner_title = _make_label("", 64, Color.WHITE)
	_banner_sub = _make_label("", 24, Color(0.85, 0.85, 0.85))
	_banner_box.add_child(_banner_title)
	_banner_box.add_child(_banner_sub)

	# HORDE! flash.
	_horde_label = _make_label("", 56, RED)
	_horde_label.modulate.a = 0.0
	add_child(_horde_label)
	_place(_horde_label, Control.PRESET_CENTER_TOP, Vector2(-300.0, 190.0), Vector2(300.0, 190.0))

	# Combo, right of the crosshair.
	_combo_box = VBoxContainer.new()
	_combo_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combo_box.visible = false
	add_child(_combo_box)
	_place(_combo_box, Control.PRESET_CENTER_RIGHT, Vector2(-230.0, -60.0), Vector2(-28.0, 60.0))
	_combo_box.add_child(_make_label("COMBO", 22, Color(0.9, 0.9, 0.9), HORIZONTAL_ALIGNMENT_RIGHT))
	_combo_number = _make_label("x0", 80, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
	_combo_box.add_child(_combo_number)
	_combo_track = ColorRect.new()
	_combo_track.color = Color(0.0, 0.0, 0.0, 0.55)
	_combo_track.custom_minimum_size = Vector2(190.0, 8.0)
	_combo_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combo_box.add_child(_combo_track)
	_combo_fill = ColorRect.new()
	_combo_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combo_track.add_child(_combo_fill)

	# Results panel, upper middle.
	_results = PanelContainer.new()
	_results.visible = false
	_results.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.03, 0.04, 0.88)
	style.border_color = Color(0.6, 0.12, 0.12)
	style.set_border_width_all(3)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(22.0)
	_results.add_theme_stylebox_override("panel", style)
	_results.custom_minimum_size = Vector2(420.0, 0.0)
	add_child(_results)
	_results.anchor_left = 0.5
	_results.anchor_right = 0.5
	_results.anchor_top = 0.28
	_results.anchor_bottom = 0.28
	_results.offset_left = 0.0
	_results.offset_right = 0.0
	_results.offset_top = 0.0
	_results.offset_bottom = 0.0
	_results.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_results.grow_vertical = Control.GROW_DIRECTION_BOTH
	_results_rows = VBoxContainer.new()
	_results_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_results_rows.add_theme_constant_override("separation", 8)
	_results.add_child(_results_rows)


## Anchors a control with a preset, then sets its offsets (left/top, right/bottom).
func _place(control: Control, preset: Control.LayoutPreset, top_left: Vector2, bottom_right: Vector2) -> void:
	control.set_anchors_preset(preset)
	control.offset_left = top_left.x
	control.offset_top = top_left.y
	control.offset_right = bottom_right.x
	control.offset_bottom = bottom_right.y


func _make_label(text: String, font_size: int, color: Color = Color.WHITE,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = align
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", maxi(roundi(font_size * 0.12), 2))
	return label


## One line of the results panel: a name on the left, the coins on the right.
## Lines that earned nothing are dimmed, so you can see what to aim for.
func _make_row(name_text: String, value_text: String, earned: bool,
		font_size: int = 24, earned_color: Color = Color.WHITE) -> HBoxContainer:
	var color := earned_color if earned else DIM
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_label := _make_label(name_text, font_size, color, HORIZONTAL_ALIGNMENT_LEFT)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	row.add_child(_make_label(value_text, font_size, color, HORIZONTAL_ALIGNMENT_RIGHT))
	return row


## Floating text that rises and fades near the crosshair (headshots...).
func _popup(text: String, color: Color) -> void:
	var label := _make_label(text, 28, color)
	add_child(label)
	var middle := size * 0.5
	label.position = middle + Vector2(50.0 + randf_range(-20.0, 20.0), -70.0)

	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - 50.0, 0.7)
	tween.tween_property(label, "modulate:a", 0.0, 0.5).set_delay(0.2)
	tween.chain().tween_callback(label.queue_free)


## The combo changes color as it grows: white, gold, orange, then red.
func _combo_color(count: int) -> Color:
	if count >= 11:
		return RED
	if count >= 7:
		return ORANGE
	if count >= 4:
		return GOLD
	return Color.WHITE

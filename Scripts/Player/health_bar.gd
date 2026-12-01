class_name HealthBar
extends Control
## The player's health bar, in the bottom-left corner of the screen. It reads
## GameState, so it follows damage, healing and blood donations by itself. The
## fill changes color as health drops, flashes white when you are hurt, and a pale
## trail slowly drains behind it so you can see how much you just lost.
##
## Add it as a child of the Player's HUD node (the CanvasLayer). It positions
## and builds itself, so there is nothing else to set up:
##   Player/HUD (CanvasLayer)
##   └─ HealthBar (Control)           <- this script

const BACK_COLOR := Color(0.1, 0.02, 0.03, 0.8)
const TRAIL_COLOR := Color(0.95, 0.9, 0.85, 0.85)
const FULL_COLOR := Color(0.3, 0.8, 0.35)
const MID_COLOR := Color(0.95, 0.75, 0.15)
const LOW_COLOR := Color(0.9, 0.15, 0.15)

## Size of the bar, in pixels.
@export var bar_size: Vector2 = Vector2(320.0, 26.0)
## Distance from the left and bottom edges of the screen, in pixels.
@export var margin: Vector2 = Vector2(24.0, 24.0)
@export var font_size: int = 18

var _back: ColorRect
var _trail: ColorRect
var _fill: ColorRect
var _label: Label

var _health: float = 1.0
var _max_health: float = 1.0
var _shown: float = 1.0  # the fill, 0 to 1
var _trail_shown: float = 1.0  # the pale trail, 0 to 1
var _flash: float = 0.0  # 1 right after being hurt, fades to 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	offset_left = margin.x
	offset_right = margin.x + bar_size.x
	offset_top = -margin.y - bar_size.y
	offset_bottom = -margin.y

	_build()

	_health = GameState.health
	_max_health = GameState.MAX_HEALTH
	_shown = _health / _max_health
	_trail_shown = _shown
	_update_label()

	GameState.health_changed.connect(_on_health_changed)


func _process(delta: float) -> void:
	var target := _health / _max_health

	_shown = lerpf(_shown, target, 1.0 - exp(-14.0 * delta))
	if _trail_shown > _shown:
		_trail_shown = maxf(_trail_shown - 0.3 * delta, _shown)  # drains slowly
	else:
		_trail_shown = _shown
	_flash = maxf(_flash - 4.0 * delta, 0.0)

	_fill.size = Vector2(bar_size.x * _shown, bar_size.y)
	_trail.size = Vector2(bar_size.x * _trail_shown, bar_size.y)
	_fill.color = _health_color(target).lerp(Color.WHITE, _flash)


func _on_health_changed(health: float, max_health: float) -> void:
	if health < _health:
		_flash = 1.0  # hurt
	_health = health
	_max_health = max_health
	_update_label()


func _update_label() -> void:
	_label.text = "HP  %d" % ceili(_health)


## Green when healthy, yellow in the middle, red when low.
func _health_color(fraction: float) -> Color:
	if fraction > 0.5:
		return MID_COLOR.lerp(FULL_COLOR, (fraction - 0.5) * 2.0)
	return LOW_COLOR.lerp(MID_COLOR, fraction * 2.0)


func _build() -> void:
	_back = _add_rect(BACK_COLOR)
	_back.size = bar_size
	_trail = _add_rect(TRAIL_COLOR)
	_fill = _add_rect(FULL_COLOR)

	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", font_size)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	add_child(_label)
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _add_rect(color: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = color
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.position = Vector2.ZERO
	add_child(rect)
	return rect

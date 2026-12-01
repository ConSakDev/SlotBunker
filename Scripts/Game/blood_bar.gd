class_name BloodBar
extends Node3D
## A small screen with the blood coin bar: blood from kills fills it up, and each
## full bar turns into a coin. It builds itself (a panel, a bar and some text) and
## only reads GameState, so it works wherever you put it.
##
## Next to the turret's ammo counter, on the left, keeping the same distance:
##   Turret/YawPivot/PitchPivot/ViewPoint/BloodBar (Node3D)   <- this script
## It also works on a wall or on the turret model, anywhere you place it.

const BACK_COLOR := Color(0.05, 0.07, 0.15)
const TITLE_COLOR := Color(0.6, 0.65, 0.75)
const TRACK_COLOR := Color(0.16, 0.03, 0.04)
const BLOOD_COLOR := Color(0.75, 0.05, 0.08)
const COIN_COLOR := Color(1.0, 0.82, 0.25)

## Size of the panel in the world, in metres. The text scales with it.
@export var panel_size: Vector2 = Vector2(0.22, 0.14)
## How fast the bar moves, as a share of the whole bar per second.
@export var fill_speed: float = 1.5

var _fill: MeshInstance3D
var _fill_material: StandardMaterial3D
var _title: Label3D
var _bar_width: float = 0.0
var _shown: float = 0.0  # what the bar looks like now, 0 to 1
var _target: float = 0.0  # where it is heading
var _wraps: int = 0  # full bars still to play (the bar fills up, then starts again)
var _message_id: int = 0


func _ready() -> void:
	_build()

	_target = GameState.blood / GameState.BLOOD_PER_COIN
	_shown = _target
	_apply_fill()

	GameState.blood_changed.connect(_on_blood_changed)
	GameState.blood_coin_earned.connect(_on_blood_coin_earned)


func _process(delta: float) -> void:
	var step := fill_speed * delta
	if _wraps > 0:
		# A coin was earned: fill to the top, then start the next bar from empty.
		_shown = move_toward(_shown, 1.0, step)
		if _shown >= 1.0:
			_shown = 0.0
			_wraps -= 1
	else:
		_shown = move_toward(_shown, _target, step)
	_apply_fill()


# --- Events ----------------------------------------------------------------

func _on_blood_changed(blood: float, blood_per_coin: float) -> void:
	_target = blood / blood_per_coin


func _on_blood_coin_earned(coins: int) -> void:
	_wraps += coins
	_say("+%d COIN%s" % [coins, "" if coins == 1 else "S"])


# --- Showing things --------------------------------------------------------

func _apply_fill() -> void:
	var fraction := clampf(_shown, 0.0, 1.0)
	# The bar is a quad stretched sideways, shifted so it grows from the left end.
	_fill.scale.x = maxf(fraction, 0.001)
	_fill.position.x = -_bar_width * 0.5 + _bar_width * fraction * 0.5
	_fill_material.albedo_color = BLOOD_COLOR.lerp(COIN_COLOR, smoothstep(0.85, 1.0, fraction))


## Shows a message in place of the title for a moment, then puts "BLOOD" back.
func _say(text: String) -> void:
	_message_id += 1
	_title.text = text
	_title.modulate = COIN_COLOR
	_title.scale = Vector3.ONE * 1.3
	create_tween() \
			.tween_property(_title, "scale", Vector3.ONE, 0.2) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	get_tree().create_timer(1.2).timeout.connect(_restore_title.bind(_message_id))


func _restore_title(id: int) -> void:
	if id != _message_id:
		return  # a newer message replaced it
	_title.text = "BLOOD"
	_title.modulate = TITLE_COLOR


# --- Setup -----------------------------------------------------------------

func _build() -> void:
	var bar_height := panel_size.y * 0.28
	var bar_y := panel_size.y * -0.12
	_bar_width = panel_size.x * 0.84

	_add_quad("Panel", panel_size, BACK_COLOR, Vector3.ZERO)
	_add_quad("Track", Vector2(_bar_width, bar_height), TRACK_COLOR, Vector3(0.0, bar_y, 0.002))
	_fill = _add_quad("Fill", Vector2(_bar_width, bar_height), BLOOD_COLOR, Vector3(0.0, bar_y, 0.004))
	_fill_material = _fill.material_override as StandardMaterial3D

	_title = Label3D.new()
	_title.text = "BLOOD"
	_title.font_size = 30
	# The text is sized as if the panel were 240 pixels wide, so it scales with the panel.
	_title.pixel_size = panel_size.x / 240.0
	_title.modulate = TITLE_COLOR
	_title.outline_size = 0
	_title.shaded = false
	_title.double_sided = false
	_title.position = Vector3(0.0, panel_size.y * 0.27, 0.006)
	add_child(_title)


func _add_quad(quad_name: String, size: Vector2, color: Color, at: Vector3) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var quad := QuadMesh.new()
	quad.size = size

	var mesh := MeshInstance3D.new()
	mesh.name = quad_name
	mesh.mesh = quad
	mesh.material_override = material
	mesh.position = at
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.add_to_group("no_highlight")  # the turret's hover glow skips it
	add_child(mesh)
	return mesh

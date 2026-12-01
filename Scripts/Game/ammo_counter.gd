class_name AmmoCounter
extends Node3D
## A small screen on the turret that shows how many bullets are left (and, if you
## like, how many coins you have, since slot spins cost coins).
##
## It builds itself: a dark panel with text on it. Put it inside the turret's
## ViewPoint, next to the slot machine, so it stays fixed in the player's view:
##   Turret/YawPivot/PitchPivot/ViewPoint/AmmoCounter (Node3D)   <- this script
##
## It only reads GameState, so it works with whatever fills or spends the ammo.
## The number pops when bullets are added, turns red when you're nearly out, and
## jumps when you pull the trigger with an empty gun.

const BACK_COLOR := Color(0.05, 0.07, 0.15)
const TITLE_COLOR := Color(0.6, 0.65, 0.75)
const AMMO_COLOR := Color(0.9, 0.95, 1.0)
const LOW_AMMO_COLOR := Color(1.0, 0.35, 0.25)
const COIN_COLOR := Color(1.0, 0.82, 0.25)

## Size of the panel in the world, in metres. The text scales with it.
@export var panel_size: Vector2 = Vector2(0.22, 0.14)
## Shows your coins under the bullets. Handy while slot spins cost coins.
@export var show_coins: bool = true
## At or below this many bullets the number turns red.
@export var low_ammo_threshold: int = 5

var _ammo_label: Label3D
var _coins_label: Label3D
var _last_ammo: int = 0
var _last_coins: int = 0


func _ready() -> void:
	_build_panel()
	_build_labels()

	_last_ammo = GameState.ammo
	_last_coins = GameState.coins
	_refresh_ammo()
	_refresh_coins()

	GameState.ammo_changed.connect(_on_ammo_changed)
	GameState.coins_changed.connect(_on_coins_changed)

	# Flash when the player pulls the trigger on an empty gun.
	var node: Node = get_parent()
	while node != null and not node is Turret:
		node = node.get_parent()
	if node != null:
		(node as Turret).dry_fired.connect(_on_dry_fired)


# --- Events ----------------------------------------------------------------

func _on_ammo_changed(ammo: int) -> void:
	var gained := ammo > _last_ammo
	_last_ammo = ammo
	_refresh_ammo()
	if gained:
		_pop(_ammo_label, 1.3)


func _on_coins_changed(coins: int) -> void:
	var gained := coins > _last_coins
	_last_coins = coins
	_refresh_coins()
	if gained:
		_pop(_coins_label, 1.3)


func _on_dry_fired() -> void:
	_pop(_ammo_label, 1.4)


# --- Showing things --------------------------------------------------------

func _refresh_ammo() -> void:
	_ammo_label.text = str(GameState.ammo)
	_ammo_label.modulate = LOW_AMMO_COLOR if GameState.ammo <= low_ammo_threshold else AMMO_COLOR


func _refresh_coins() -> void:
	_coins_label.text = "COINS  %d" % GameState.coins


## The text swells and settles back.
func _pop(label: Label3D, strength: float) -> void:
	label.scale = Vector3.ONE * strength
	create_tween() \
			.tween_property(label, "scale", Vector3.ONE, 0.2) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# --- Setup -----------------------------------------------------------------

func _build_panel() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = BACK_COLOR
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var quad := QuadMesh.new()
	quad.size = panel_size

	var panel := MeshInstance3D.new()
	panel.name = "Panel"
	panel.mesh = quad
	panel.material_override = material
	panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	panel.add_to_group("no_highlight")  # the turret's hover glow skips it
	add_child(panel)


func _build_labels() -> void:
	var height := panel_size.y
	var title_y := height * 0.39 if show_coins else height * 0.30
	var ammo_y := height * -0.02 if show_coins else height * -0.10

	_make_label("BULLETS", 24, TITLE_COLOR, title_y)
	_ammo_label = _make_label("0", 84, AMMO_COLOR, ammo_y)
	_coins_label = _make_label("", 26, COIN_COLOR, height * -0.39)
	_coins_label.visible = show_coins


func _make_label(text: String, font_px: int, color: Color, y: float) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = font_px
	# The text is sized as if the panel were 240 pixels wide, so it scales with the panel.
	label.pixel_size = panel_size.x / 240.0
	label.modulate = color
	label.outline_size = 0
	label.shaded = false
	label.double_sided = false
	label.position = Vector3(0.0, y, 0.004)  # a hair in front of the panel
	add_child(label)
	return label

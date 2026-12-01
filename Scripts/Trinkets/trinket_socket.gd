class_name TrinketSocket
extends Node3D
## A small screen on the turret that shows one trinket slot: the slot's colour, the
## trinket in it, how many charges it has left, and a flash when it triggers or
## burns out. Make one per slot and set Slot Index (0 = first slot, 1 = second...).
## It builds itself and only listens to the TrinketLoadout.
##
## Under the turret's ViewPoint, next to the ammo counter and the blood bar:
##   Turret/YawPivot/PitchPivot/ViewPoint/TrinketSocket   (Node3D)   <- this script, Slot Index 0
##   Turret/YawPivot/PitchPivot/ViewPoint/TrinketSocket2  (Node3D)   <- this script, Slot Index 1

const BACK_COLOR := Color(0.05, 0.07, 0.15)
const TITLE_COLOR := Color(0.9, 0.95, 1.0)
const DIM_COLOR := Color(0.4, 0.43, 0.5)
const INFO_COLOR := Color(0.6, 0.65, 0.75)
const TRACK_COLOR := Color(0.12, 0.13, 0.2)
const BURN_COLOR := Color(1.0, 0.45, 0.2)
const BURN_FLASH_COLOR := Color(0.5, 0.1, 0.05)

## Which slot of the TrinketLoadout this screen shows. 0 is the first one.
@export var slot_index: int = 0
## Size of the panel in the world, in metres. The text scales with it.
@export var panel_size: Vector2 = Vector2(0.22, 0.14)

var _loadout: TrinketLoadout
var _panel_material: StandardMaterial3D
var _strip_material: StandardMaterial3D
var _fill: MeshInstance3D
var _fill_material: StandardMaterial3D
var _title: Label3D
var _info: Label3D
var _charges_label: Label3D
var _bar_width: float = 0.0

var _flash_tween: Tween
var _message_id: int = 0
var _message_active: bool = false


func _ready() -> void:
	_build()
	# The loadout sets itself up in its own _ready, so wait until everything is ready.
	_connect_loadout.call_deferred()


func _connect_loadout() -> void:
	_loadout = get_tree().get_first_node_in_group("trinket_loadout") as TrinketLoadout
	if _loadout == null:
		push_warning("TrinketSocket can't find a TrinketLoadout. Add one to the level (it can be a child of the Turret).")
		return
	if slot_index < 0 or slot_index >= _loadout.slot_count():
		push_warning("TrinketSocket: Slot Index %d doesn't exist (the loadout has %d slots)." % [slot_index, _loadout.slot_count()])
		return

	_loadout.slot_changed.connect(_on_slot_changed)
	_loadout.trinket_triggered.connect(_on_trinket_triggered)
	_loadout.trinket_burnt.connect(_on_trinket_burnt)
	_loadout.boost_changed.connect(_on_boost_changed)
	_refresh()


# --- Events ----------------------------------------------------------------

func _on_slot_changed(index: int) -> void:
	if index != slot_index:
		return
	_refresh()
	if _loadout.get_trinket(slot_index) != null:
		_pop(_title, 1.3)  # something was just put in


func _on_trinket_triggered(index: int, _trinket: TrinketInstance) -> void:
	if index != slot_index:
		return
	_refresh()
	_flash(_loadout.slot_color(slot_index).darkened(0.35))
	_pop(_title, 1.3)


func _on_trinket_burnt(index: int, _trinket: TrinketInstance) -> void:
	if index != slot_index:
		return
	_flash(BURN_FLASH_COLOR)
	_say("BURNT OUT")


func _on_boost_changed(_multiplier: float, _shots_left: int) -> void:
	_refresh()  # boosted shots left and loaded rounds show on the screen


# --- Showing things --------------------------------------------------------

func _refresh() -> void:
	if _loadout == null:
		return

	var color := _loadout.slot_color(slot_index)
	_strip_material.albedo_color = color
	_fill_material.albedo_color = color

	var trinket := _loadout.get_trinket(slot_index)
	if trinket == null:
		if not _message_active:
			_title.text = "%s SLOT" % _loadout.slot_name(slot_index).to_upper()
			_title.modulate = DIM_COLOR
		_info.text = "EMPTY"
		_info.modulate = DIM_COLOR
		_charges_label.text = ""
		_set_fill(0.0)
		return

	if not _message_active:
		_title.text = trinket.data.display_name
		_title.modulate = TITLE_COLOR
	_info.text = _info_text(trinket)
	_info.modulate = INFO_COLOR
	_charges_label.text = "%d / %d" % [trinket.charges, trinket.data.max_charges]
	_set_fill(float(trinket.charges) / float(maxi(trinket.data.max_charges, 1)))


## What the trinket says about itself right now (boosted shots left, bullets loaded...),
## or what it does if it has nothing live to show.
func _info_text(trinket: TrinketInstance) -> String:
	var live := trinket.data.live_text(_loadout)
	return live if live != "" else trinket.data.effect_text()


## The charge bar is a quad stretched sideways, shifted so it shrinks toward the left end.
func _set_fill(fraction: float) -> void:
	fraction = clampf(fraction, 0.0, 1.0)
	_fill.visible = fraction > 0.0
	_fill.scale.x = maxf(fraction, 0.001)
	_fill.position.x = -_bar_width * 0.5 + _bar_width * fraction * 0.5


## The panel flashes a colour and fades back.
func _flash(color: Color) -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_property(_panel_material, "albedo_color", color, 0.08)
	_flash_tween.tween_property(_panel_material, "albedo_color", BACK_COLOR, 0.35)


## Shows a message in place of the title for a moment, then puts the title back.
func _say(text: String) -> void:
	_message_id += 1
	_message_active = true
	_title.text = text
	_title.modulate = BURN_COLOR
	_pop(_title, 1.3)
	get_tree().create_timer(1.2).timeout.connect(_restore_title.bind(_message_id))


func _restore_title(id: int) -> void:
	if id != _message_id:
		return  # a newer message replaced it
	_message_active = false
	_refresh()


## The text swells and settles back.
func _pop(label: Label3D, strength: float) -> void:
	label.scale = Vector3.ONE * strength
	create_tween() \
			.tween_property(label, "scale", Vector3.ONE, 0.2) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# --- Setup -----------------------------------------------------------------

func _build() -> void:
	var height := panel_size.y
	var bar_height := height * 0.18
	var bar_y := height * -0.27
	_bar_width = panel_size.x * 0.84

	var panel := _add_quad("Panel", panel_size, BACK_COLOR, Vector3.ZERO)
	_panel_material = panel.material_override as StandardMaterial3D

	var strip := _add_quad("ColorStrip", Vector2(panel_size.x, height * 0.1), Color.WHITE,
			Vector3(0.0, height * 0.45, 0.002))
	_strip_material = strip.material_override as StandardMaterial3D

	_add_quad("ChargeTrack", Vector2(_bar_width, bar_height), TRACK_COLOR, Vector3(0.0, bar_y, 0.002))
	_fill = _add_quad("ChargeFill", Vector2(_bar_width, bar_height), Color.WHITE, Vector3(0.0, bar_y, 0.004))
	_fill_material = _fill.material_override as StandardMaterial3D

	_title = _add_label("", 30, DIM_COLOR, Vector3(0.0, height * 0.24, 0.006))
	_info = _add_label("", 16, INFO_COLOR, Vector3(0.0, height * 0.02, 0.006))
	_charges_label = _add_label("", 20, Color.WHITE, Vector3(0.0, bar_y, 0.008))
	_charges_label.outline_size = 8
	_charges_label.outline_modulate = Color(0.0, 0.0, 0.0, 0.9)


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


func _add_label(text: String, font_px: int, color: Color, at: Vector3) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = font_px
	# The text is sized as if the panel were 240 pixels wide, so it scales with the panel.
	label.pixel_size = panel_size.x / 240.0
	label.modulate = color
	label.outline_size = 0
	label.shaded = false
	label.double_sided = false
	label.position = at
	add_child(label)
	return label

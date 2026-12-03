class_name VendingMachine
extends Interactable
## The trinket shop. A machine in the bunker with 9 positions, each holding a
## trinket for sale or standing empty (there are always at least 2 trinkets to
## choose from). Its stock is replaced every time a stage is cleared (every 5
## waves), and the player can pay to reroll it, each reroll costing more than the
## last until the next restock.
##
## When the stock changes while the player is at the machine, the three columns of the
## screen roll like slot reels: the cards scroll downwards, then the columns settle one
## after the other (left to right) on the new stock. Nothing can be clicked until the
## last column has landed.
##
## Left click on the machine to walk up to it (the camera glides to the View Point),
## like the turret. While you are at it:
##   - the mouse moves a pointer over the screen
##   - LEFT CLICK on a trinket buys it, straight into the first free turret slot
##   - LEFT CLICK on one of YOUR TURRET SLOTS (bottom row) scraps the trinket in it,
##     to make room. It asks for a second click to be sure.
##   - RIGHT CLICK rerolls the stock
##   - SPACE leaves
##
## Expected scene layout (the machine's FRONT is its +Z side, the blue arrow in the
## editor: turn the node so the blue arrow points to where the player stands):
##   VendingMachine (StaticBody3D)   <- this script
##   ├─ CollisionShape3D             (so the player can look at it and click it)
##   ├─ MeshInstance3D...            (the cabinet, any meshes you like)
##   ├─ ViewPoint (Marker3D)         ~0.7 m in front of the screen, same height, not turned
##   │                               (assign it to View Point in the Inspector)
##   └─ ExitPoint (Marker3D)         on the floor in front, optional (assign to Exit Point)
## The screen builds itself (see Screen Offset and Screen Size). There must be a
## TrinketLoadout in the level (the one the turret uses), and a RunFlow if the
## stock should refresh by itself when a stage ends.

## The stock was replaced (a restock or a reroll).
signal stock_changed
## A trinket was bought and put in a turret slot.
signal bought(trinket: TrinketData, slot_index: int)
signal rerolled(cost: int)
## A trinket was scrapped from a turret slot.
signal scrapped(trinket: TrinketInstance)
## A click was turned down, with the reason in words.
signal refused(reason: String)
## The columns started rolling.
signal roll_started
## One column has landed (0 = the left one).
signal roll_column_landed(column: int)
## All columns have landed and the new stock can be used.
signal roll_finished

const BACK_COLOR := Color(0.05, 0.07, 0.15)
const TITLE_COLOR := Color(0.6, 0.65, 0.75)
const HINT_COLOR := Color(0.6, 0.65, 0.75)
const NAME_COLOR := Color(0.9, 0.95, 1.0)
const INFO_COLOR := Color(0.6, 0.65, 0.75)
const DIM_COLOR := Color(0.35, 0.38, 0.48)
const COIN_COLOR := Color(1.0, 0.82, 0.25)
const CANT_AFFORD_COLOR := Color(0.95, 0.4, 0.3)
const OK_COLOR := Color(0.4, 1.0, 0.5)
const REFUSE_COLOR := Color(1.0, 0.4, 0.35)
const CELL_COLOR := Color(0.1, 0.12, 0.22)
const CELL_EMPTY_COLOR := Color(0.06, 0.07, 0.12)
const CELL_HOVER_COLOR := Color(0.17, 0.2, 0.36)
const BORDER_COLOR := Color(0.2, 0.23, 0.38)
const HOVER_BORDER_COLOR := Color(1.0, 0.85, 0.3)
const SCRAP_BORDER_COLOR := Color(1.0, 0.3, 0.25)
const BUY_FLASH_COLOR := Color(0.1, 0.4, 0.2)
const REFUSE_FLASH_COLOR := Color(0.45, 0.08, 0.08)

const COLUMNS := 3
## Space between two rows of the grid, in screen pixels (matches the grid's v_separation).
const ROW_GAP := 8.0
## Seconds the player has to click a second time to confirm a scrap.
const SCRAP_CONFIRM_SECONDS := 2.5

@export_group("Stock")
## What the machine can sell. Leave it empty to use the built-in test trinkets
## (Ammo Pouch, Ammo Crate, Lucky Coin, Gold Tooth, Heavy Rounds, Overcharge).
## Each one's Shop Weight sets how often it shows up.
@export var trinkets: Array[TrinketData] = []
## How many positions the machine has. Keep it a multiple of 3 (3 per row).
@export_range(3, 12, 3) var positions: int = 9
## Every stock holds at least this many trinkets...
@export_range(1, 12, 1) var min_items: int = 2
## ...and at most this many. The rest of the positions stay empty.
@export_range(1, 12, 1) var max_items: int = 5
## Can the same trinket be in several positions of one stock?
@export var allow_duplicates: bool = false

@export_group("Reroll")
## What the first reroll after a restock costs.
@export_range(0, 99, 1, "or_greater") var reroll_base_cost: int = 2
## How much more each further reroll costs (2, 3, 4, 5... at the defaults).
@export_range(0, 99, 1, "or_greater") var reroll_cost_increase: int = 1

@export_group("Rules")
## Scrapping gives back this share of the trinket's price, scaled by the charges it
## has left. 0 = nothing back.
@export_range(0.0, 1.0, 0.05) var scrap_refund: float = 0.0
## Turn on to close the machine while a stage is running (it works in Prep only).
## Off: it can be used at any time.
@export var only_between_stages: bool = false

@export_group("Roll animation")
## Turn off to change the stock instantly, with no rolling.
@export var roll_animation: bool = true
## Seconds the left column rolls before it lands.
@export_range(0.2, 5.0, 0.05) var roll_time: float = 0.9
## How much longer each column to its right keeps rolling.
@export_range(0.0, 2.0, 0.05) var roll_stagger: float = 0.35
## How many cards pass by each second when a column starts rolling.
@export_range(2.0, 30.0, 0.5) var roll_speed: float = 10.0

@export_group("Screen")
## Size of the screen in the world, in metres. Keep it 3:2 like the image.
@export var screen_size: Vector2 = Vector2(0.9, 0.6)
## Where the screen sits, relative to this node. Put it just in front of the
## cabinet's front surface (the +Z side).
@export var screen_offset: Vector3 = Vector3(0.0, 1.3, 0.31)
## Resolution of the screen image. Keep it the same shape as the screen (3:2).
@export var screen_resolution: Vector2i = Vector2i(768, 512)
## How far the pointer moves for each pixel the mouse moves.
@export_range(0.1, 5.0, 0.05) var pointer_speed: float = 1.0

@export_group("Testing")
## N gives the machine a new stock for free.
@export var debug_keys: bool = true
## Prints every new stock to the Output panel.
@export var debug_prints: bool = true


## One box on the screen: a trinket for sale, or one of the turret's slots.
class ShopCell extends RefCounted:
	var panel: PanelContainer
	var style: StyleBoxFlat
	var name_label: Label
	var info_label: Label
	var price_label: Label


var _logic: ShopLogic
var _stock: Array[TrinketData] = []  # one entry per spot, null where empty
var _default_pool: Array[TrinketData] = []
var _rerolls: int = 0  # rerolls since the last restock

var _loadout: TrinketLoadout
var _run_flow: RunFlow

var _viewport: SubViewport
var _screen_root: Control
var _background: ColorRect
var _coins_label: Label
var _message_label: Label
var _hint_label: Label
var _grid: GridContainer
var _slots_row: HBoxContainer
var _pointer_node: ColorRect
var _stock_cells: Array = []  # of ShopCell
var _slot_cells: Array = []  # of ShopCell

var _pointer: Vector2 = Vector2.ZERO  # in screen pixels
var _hovered_stock: int = -1
var _hovered_slot: int = -1
var _scrap_pending: int = -1  # the turret slot waiting for a second click, or -1
var _scrap_token: int = 0
var _message_id: int = 0
var _flash_tween: Tween

## True while the columns are rolling. Nothing can be bought, scrapped or rerolled then.
var _rolling: bool = false
var _roll_overlays: Array[Control] = []
var _roll_tweens: Array[Tween] = []
var _columns_landed: int = 0


func _init() -> void:
	quick_use = false  # you walk up to it, like the turret
	show_crosshair = false  # the machine has its own pointer
	right_click_exits = false  # right click rerolls; Space leaves


func _ready() -> void:
	_logic = ShopLogic.new()
	_logic.positions = positions
	_logic.min_items = min_items
	_logic.max_items = max_items
	_logic.allow_duplicates = allow_duplicates
	_logic.reroll_base_cost = reroll_base_cost
	_logic.reroll_cost_increase = reroll_cost_increase

	_stock.resize(positions)
	_build_screen()
	# The loadout and the RunFlow set themselves up in their own _ready, so wait.
	_setup.call_deferred()


func _setup() -> void:
	var loadout := _get_loadout()
	if loadout == null:
		push_warning("VendingMachine can't find a TrinketLoadout, so nothing can be bought. Add one to the level.")
	else:
		_build_slot_cells(loadout)
		loadout.slot_changed.connect(_on_slot_changed)

	_run_flow = get_tree().get_first_node_in_group("run_flow") as RunFlow
	if _run_flow != null:
		_run_flow.stage_cleared.connect(_on_stage_cleared)
	else:
		print("Vending machine: there is no RunFlow in the level, so the stock won't restock by itself.")

	GameState.coins_changed.connect(_on_coins_changed)
	_restock()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if debug_keys and key != null and key.pressed and not key.echo and key.keycode == KEY_N:
		_restock("[DEBUG] FREE NEW STOCK")
		return

	if not is_interacting or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return

	if event is InputEventMouseMotion:
		_move_pointer((event as InputEventMouseMotion).relative)
	elif event.is_action_pressed("primary_action"):
		_click()
	elif event.is_action_pressed("secondary_action"):
		_reroll()


func _on_interaction_started(_player: Node) -> void:
	_pointer = Vector2(screen_resolution) * 0.5
	_scrap_pending = -1
	_move_pointer(Vector2.ZERO)
	_refresh_all()


# --- Stock -----------------------------------------------------------------

## Replaces the stock, and the next reroll costs the starting price again.
func _restock(message: String = "") -> void:
	var old_stock := _stock.duplicate()
	_rerolls = 0
	_scrap_pending = -1
	_stock = _logic.roll_stock(_pool())
	_print_stock("restocked")
	stock_changed.emit()
	if message != "":
		_say(message, OK_COLOR)
	_play_roll(old_stock)
	_refresh_all()


func _on_stage_cleared(stage_number: int) -> void:
	_restock("NEW STOCK  -  STAGE %d CLEARED" % stage_number)


func _pool() -> Array[TrinketData]:
	if not trinkets.is_empty():
		return trinkets
	if _default_pool.is_empty():
		_default_pool = TrinketPool.defaults()
	return _default_pool


# --- Clicks ----------------------------------------------------------------

func _click() -> void:
	if GameState.is_game_over or _rolling:
		return
	if _hovered_stock >= 0:
		_buy(_hovered_stock)
	elif _hovered_slot >= 0:
		_scrap(_hovered_slot)


func _buy(spot: int) -> void:
	_scrap_pending = -1
	var trinket := _stock[spot]
	if trinket == null:
		return  # an empty spot: nothing to buy
	if _is_closed():
		_refuse("CLOSED WHILE WAVES RUN")
		return

	var loadout := _get_loadout()
	if loadout == null:
		_refuse("THE TURRET HAS NO TRINKET SLOTS")
		return
	if loadout.reels_busy():
		_refuse("WAIT FOR THE REELS TO STOP")
		return
	var slot_index := loadout.first_free_slot()
	if slot_index < 0:
		_refuse("SLOTS FULL  -  SCRAP ONE BELOW")
		return
	if not GameState.spend_coins(trinket.price):
		_refuse("NEED %d COIN%s" % [trinket.price, "" if trinket.price == 1 else "S"])
		return

	if not loadout.equip(TrinketInstance.new(trinket), slot_index):
		GameState.add_coins(trinket.price)  # something stopped it: give the money back
		_refuse("COULDN'T FIT IT")
		return

	_stock[spot] = null  # a bought spot stays empty until the next restock
	print("Vending machine: bought %s for %d coins (%d coins left)." % [
			trinket.display_name, trinket.price, GameState.coins])
	bought.emit(trinket, slot_index)
	_flash(BUY_FLASH_COLOR)
	_say("BOUGHT %s  -  %s SLOT" % [trinket.display_name.to_upper(), loadout.slot_name(slot_index).to_upper()], OK_COLOR)
	_refresh_all()


func _reroll() -> void:
	if GameState.is_game_over or _rolling:
		return
	if _is_closed():
		_refuse("CLOSED WHILE WAVES RUN")
		return

	var cost := _logic.reroll_cost(_rerolls)
	if not GameState.spend_coins(cost):
		_refuse("A REROLL NEEDS %d COIN%s" % [cost, "" if cost == 1 else "S"])
		return

	var old_stock := _stock.duplicate()
	_rerolls += 1
	_scrap_pending = -1
	_stock = _logic.roll_stock(_pool())
	print("Vending machine: rerolled for %d coins." % cost)
	_print_stock("rerolled")
	rerolled.emit(cost)
	stock_changed.emit()
	_say("REROLLED  -  %d COIN%s" % [cost, "" if cost == 1 else "S"], OK_COLOR)
	_play_roll(old_stock)
	_refresh_all()


## Scraps the trinket in a turret slot. The first click asks for a second one.
func _scrap(slot_index: int) -> void:
	var loadout := _get_loadout()
	if loadout == null or loadout.get_trinket(slot_index) == null:
		return
	if loadout.reels_busy():
		_refuse("WAIT FOR THE REELS TO STOP")
		return

	if _scrap_pending != slot_index:
		_scrap_pending = slot_index
		_scrap_token += 1
		get_tree().create_timer(SCRAP_CONFIRM_SECONDS).timeout.connect(_cancel_scrap.bind(_scrap_token))
		_say("CLICK AGAIN TO SCRAP %s" % loadout.get_trinket(slot_index).data.display_name.to_upper(), SCRAP_BORDER_COLOR)
		_refresh_all()
		return

	_scrap_pending = -1
	var removed := loadout.remove(slot_index)
	if removed == null:
		return
	var charge_share := float(removed.charges) / float(maxi(removed.data.max_charges, 1))
	var refund := floori(removed.data.price * scrap_refund * charge_share)
	if refund > 0:
		GameState.add_coins(refund)
	print("Vending machine: scrapped %s (%d coins back)." % [removed.data.display_name, refund])
	scrapped.emit(removed)
	_say("SCRAPPED %s%s" % [removed.data.display_name.to_upper(), "  +%d COINS" % refund if refund > 0 else ""], OK_COLOR)
	_refresh_all()


func _cancel_scrap(token: int) -> void:
	if token == _scrap_token and _scrap_pending >= 0:
		_scrap_pending = -1
		_refresh_all()


func _refuse(reason: String) -> void:
	print("Vending machine: ", reason)
	refused.emit(reason)
	_flash(REFUSE_FLASH_COLOR)
	_say(reason, REFUSE_COLOR)


func _is_closed() -> bool:
	return only_between_stages and _run_flow != null and _run_flow.phase == RunFlow.Phase.COMBAT


func _get_loadout() -> TrinketLoadout:
	if _loadout == null:
		_loadout = get_tree().get_first_node_in_group("trinket_loadout") as TrinketLoadout
	return _loadout


func _on_slot_changed(_slot_index: int) -> void:
	_refresh_all()


func _on_coins_changed(_coins: int) -> void:
	_refresh_all()


# --- The roll animation ------------------------------------------------------

## Rolls the three columns like slot reels, from the old stock to the new one. Only plays
## while the player is at the machine; otherwise the new stock just appears.
func _play_roll(old_stock: Array) -> void:
	_finish_roll()
	if not roll_animation or not is_interacting or _grid == null or _stock_cells.is_empty():
		return

	@warning_ignore("integer_division")
	var rows := positions / COLUMNS
	var pool := _pool()

	_rolling = true
	_columns_landed = 0
	roll_started.emit()

	for column in COLUMNS:
		var first := (_stock_cells[column] as ShopCell).panel.get_global_rect()
		var last := (_stock_cells[column + (rows - 1) * COLUMNS] as ShopCell).panel.get_global_rect()
		var column_rect := first.merge(last)
		var pitch := first.size.y + ROW_GAP if rows == 1 else (last.position.y - first.position.y) / float(rows - 1)

		# The strip holds, from top to bottom: the new stock (where it ends up), a number of
		# random cards that fly past, and the old stock (where it starts). It moves down.
		var duration := roll_time + column * roll_stagger
		var fillers := maxi(roundi(roll_speed * duration * 0.5), 3)
		var total := rows * 2 + fillers

		var overlay := Control.new()
		overlay.clip_contents = true
		overlay.position = column_rect.position
		overlay.size = column_rect.size
		_screen_root.add_child(overlay)
		_roll_overlays.append(overlay)

		# Opaque, so the real cells underneath don't show through the gaps.
		var back := ColorRect.new()
		back.color = BACK_COLOR
		overlay.add_child(back)
		back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

		var strip := Control.new()
		overlay.add_child(strip)
		for k in total:
			var trinket: TrinketData = null
			if k < rows:
				trinket = _stock[column + k * COLUMNS]
			elif k >= rows + fillers:
				var old_spot := column + (k - rows - fillers) * COLUMNS
				if old_spot < old_stock.size():
					trinket = old_stock[old_spot]
			else:
				trinket = _random_filler(pool)

			var card := _make_cell(22, 15, 18)
			_show_trinket_in_cell(card, trinket, false)
			card.panel.size = Vector2(column_rect.size.x, first.size.y)
			card.panel.position = Vector2(0.0, k * pitch)
			strip.add_child(card.panel)

		strip.position.y = -(rows + fillers) * pitch

		var tween := create_tween()
		tween.tween_property(strip, "position:y", 0.0, duration) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_callback(_on_column_landed.bind(column))
		_roll_tweens.append(tween)

	# The pointer stays on top of the rolling columns.
	_screen_root.move_child(_pointer_node, -1)


func _on_column_landed(column: int) -> void:
	_columns_landed += 1
	roll_column_landed.emit(column)
	if _columns_landed >= COLUMNS:
		_finish_roll()
		roll_finished.emit()


## Removes the rolling columns, so the real cells (already showing the new stock) are visible.
func _finish_roll() -> void:
	for tween in _roll_tweens:
		if tween.is_valid():
			tween.kill()
	_roll_tweens.clear()
	for overlay in _roll_overlays:
		overlay.queue_free()
	_roll_overlays.clear()

	if _rolling:
		_rolling = false
		_update_hover()
		_refresh_all()


## A random card to fly past while rolling: a trinket from the pool, or sometimes an empty one.
func _random_filler(pool: Array[TrinketData]) -> TrinketData:
	if pool.is_empty() or randf() < 0.25:
		return null
	return pool.pick_random() as TrinketData


# --- The pointer -----------------------------------------------------------

func _move_pointer(relative: Vector2) -> void:
	_pointer = (_pointer + relative * pointer_speed).clamp(Vector2.ZERO, Vector2(screen_resolution))
	_pointer_node.position = _pointer - _pointer_node.size * 0.5
	_update_hover()


## Works out which box the pointer is over, and repaints if that changed.
func _update_hover() -> void:
	var stock := -1
	for i in _stock_cells.size():
		if (_stock_cells[i] as ShopCell).panel.get_global_rect().has_point(_pointer):
			stock = i
			break

	var slot := -1
	if stock < 0:
		for i in _slot_cells.size():
			if (_slot_cells[i] as ShopCell).panel.get_global_rect().has_point(_pointer):
				slot = i
				break

	if stock != _hovered_stock or slot != _hovered_slot:
		_hovered_stock = stock
		_hovered_slot = slot
		_refresh_all()


# --- Showing things --------------------------------------------------------

func _refresh_all() -> void:
	if _grid == null:
		return
	_coins_label.text = "COINS  %d" % GameState.coins
	_hint_label.text = "LEFT CLICK: BUY      RIGHT CLICK: REROLL (%d)      SPACE: LEAVE" % _logic.reroll_cost(_rerolls)

	for i in _stock_cells.size():
		_refresh_stock_cell(i)
	_refresh_slot_cells()


func _refresh_stock_cell(spot: int) -> void:
	var trinket: TrinketData = null
	if spot < _stock.size():
		trinket = _stock[spot]
	_show_trinket_in_cell(_stock_cells[spot] as ShopCell, trinket, spot == _hovered_stock)


## Fills a box with a trinket for sale (or the empty look, for null).
func _show_trinket_in_cell(cell: ShopCell, trinket: TrinketData, hovered: bool) -> void:
	if trinket == null:
		cell.name_label.text = "-"
		cell.name_label.add_theme_color_override("font_color", DIM_COLOR)
		cell.info_label.text = ""
		cell.price_label.text = ""
		_style_cell(cell, CELL_EMPTY_COLOR, BORDER_COLOR)
		return

	cell.name_label.text = trinket.display_name
	cell.name_label.add_theme_color_override("font_color", NAME_COLOR)
	cell.info_label.text = trinket.effect_text()
	cell.price_label.text = "%d COIN%s  -  %d CHARGES" % [
			trinket.price, "" if trinket.price == 1 else "S", trinket.max_charges]
	cell.price_label.add_theme_color_override("font_color",
			COIN_COLOR if GameState.coins >= trinket.price else CANT_AFFORD_COLOR)
	_style_cell(cell,
			CELL_HOVER_COLOR if hovered else CELL_COLOR,
			HOVER_BORDER_COLOR if hovered else BORDER_COLOR)


func _refresh_slot_cells() -> void:
	var loadout := _get_loadout()
	if loadout == null:
		return

	for i in _slot_cells.size():
		var cell := _slot_cells[i] as ShopCell
		var trinket := loadout.get_trinket(i)
		var slot_color := loadout.slot_color(i)
		var hovered := i == _hovered_slot and trinket != null
		var slot_name := loadout.slot_name(i).to_upper()

		cell.name_label.add_theme_color_override("font_color", slot_color.lightened(0.3))
		if trinket == null:
			cell.name_label.text = "%s: EMPTY" % slot_name
			cell.info_label.text = ""
		else:
			cell.name_label.text = "%s: %s" % [slot_name, trinket.data.display_name]
			cell.info_label.text = "%d / %d CHARGES" % [trinket.charges, trinket.data.max_charges]

		var border := slot_color.darkened(0.4)
		if i == _scrap_pending:
			border = SCRAP_BORDER_COLOR
		elif hovered:
			border = HOVER_BORDER_COLOR
		_style_cell(cell, CELL_HOVER_COLOR if hovered else CELL_COLOR, border)


func _style_cell(cell: ShopCell, background: Color, border: Color) -> void:
	cell.style.bg_color = background
	cell.style.border_color = border


## Shows a message for a moment, then clears it.
func _say(text: String, color: Color) -> void:
	_message_id += 1
	_message_label.text = text
	_message_label.add_theme_color_override("font_color", color)
	get_tree().create_timer(2.0).timeout.connect(_clear_message.bind(_message_id))


func _clear_message(id: int) -> void:
	if id == _message_id:  # unless a newer message replaced it
		_message_label.text = ""


## The screen background flashes a colour and fades back.
func _flash(color: Color) -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_property(_background, "color", color, 0.08)
	_flash_tween.tween_property(_background, "color", BACK_COLOR, 0.3)


func _print_stock(reason: String) -> void:
	if not debug_prints:
		return
	var items := PackedStringArray()
	for i in _stock.size():
		var trinket := _stock[i]
		if trinket != null:
			items.append("[%d] %s (%d coins)" % [i + 1, trinket.display_name, trinket.price])
	print("Vending machine %s: %d items: %s.   Next reroll costs %d." % [
			reason, items.size(), ", ".join(items), _logic.reroll_cost(_rerolls)])


# --- Building the screen ---------------------------------------------------

## Creates the screen's contents (inside a SubViewport) and a quad that shows them.
func _build_screen() -> void:
	_viewport = SubViewport.new()
	_viewport.name = "ScreenViewport"
	_viewport.size = screen_resolution
	_viewport.disable_3d = true
	_viewport.gui_disable_input = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)

	var root := Control.new()
	_screen_root = root
	_viewport.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_background = ColorRect.new()
	_background.color = BACK_COLOR
	root.add_child(_background)
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var margin := MarginContainer.new()
	root.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	margin.add_child(column)

	# Title and coins.
	var header := HBoxContainer.new()
	column.add_child(header)
	var title := _make_label("VENDING MACHINE", 26, TITLE_COLOR, HORIZONTAL_ALIGNMENT_LEFT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_coins_label = _make_label("", 26, COIN_COLOR, HORIZONTAL_ALIGNMENT_RIGHT)
	_coins_label.clip_text = false  # a clipped label can shrink to nothing next to the title
	_coins_label.custom_minimum_size = Vector2(230.0, 0.0)
	header.add_child(_coins_label)

	# The positions for sale.
	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", int(ROW_GAP))
	column.add_child(_grid)
	for i in positions:
		var cell := _make_cell(22, 15, 18)
		cell.panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cell.panel.custom_minimum_size = Vector2(0.0, 50.0)
		_grid.add_child(cell.panel)
		_stock_cells.append(cell)

	# The turret's slots (filled in once the loadout is known).
	column.add_child(_make_label("YOUR TURRET SLOTS  (click one to scrap its trinket)", 14, TITLE_COLOR, HORIZONTAL_ALIGNMENT_LEFT))
	_slots_row = HBoxContainer.new()
	_slots_row.add_theme_constant_override("separation", 8)
	_slots_row.custom_minimum_size = Vector2(0.0, 50.0)
	column.add_child(_slots_row)

	# Messages and the controls.
	_message_label = _make_label("", 20, HINT_COLOR)
	column.add_child(_message_label)
	_hint_label = _make_label("", 14, HINT_COLOR)
	column.add_child(_hint_label)

	# The pointer is drawn last, so it is on top of everything.
	_pointer_node = ColorRect.new()
	_pointer_node.color = Color.WHITE
	_pointer_node.size = Vector2(14.0, 14.0)
	var dot := ColorRect.new()
	dot.color = Color.BLACK
	dot.size = Vector2(6.0, 6.0)
	dot.position = Vector2(4.0, 4.0)
	_pointer_node.add_child(dot)
	root.add_child(_pointer_node)
	_pointer = Vector2(screen_resolution) * 0.5
	_pointer_node.position = _pointer - _pointer_node.size * 0.5

	# The quad in the world that shows all of this.
	var material := StandardMaterial3D.new()
	material.albedo_texture = _viewport.get_texture()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var quad := QuadMesh.new()
	quad.size = screen_size

	var display := MeshInstance3D.new()
	display.name = "Display"
	display.mesh = quad
	display.material_override = material
	display.position = screen_offset
	display.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	display.add_to_group("no_highlight")  # the hover glow skips the screen
	add_child(display)


## One box per turret slot, along the bottom of the screen.
func _build_slot_cells(loadout: TrinketLoadout) -> void:
	for i in loadout.slot_count():
		var cell := _make_cell(18, 14, 14)
		cell.price_label.visible = false
		_slots_row.add_child(cell.panel)
		_slot_cells.append(cell)


func _make_cell(name_px: int, info_px: int, price_px: int) -> ShopCell:
	var cell := ShopCell.new()
	cell.style = StyleBoxFlat.new()
	cell.style.bg_color = CELL_EMPTY_COLOR
	cell.style.border_color = BORDER_COLOR
	cell.style.set_border_width_all(3)
	cell.style.set_corner_radius_all(6)
	cell.style.set_content_margin_all(6.0)

	cell.panel = PanelContainer.new()
	cell.panel.add_theme_stylebox_override("panel", cell.style)
	cell.panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.panel.clip_contents = true

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 0)
	cell.panel.add_child(box)

	cell.name_label = _make_label("", name_px, NAME_COLOR)
	box.add_child(cell.name_label)
	cell.info_label = _make_label("", info_px, INFO_COLOR)
	box.add_child(cell.info_label)
	cell.price_label = _make_label("", price_px, COIN_COLOR)
	box.add_child(cell.price_label)
	return cell


func _make_label(text: String, font_px: int, color: Color,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_px)
	label.add_theme_color_override("font_color", color)
	label.clip_text = true  # a long name gets cut off instead of pushing the box wider
	return label

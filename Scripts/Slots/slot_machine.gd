class_name SlotMachine
extends Node3D
## The slot machine, mounted on the turret. The turret calls try_spin() when the
## player right-clicks. A roll goes through these steps, and the player can keep
## shooting the whole time:
##
##   1. the coin is paid (spin_cost) and a coin flies into the coin slot
##      (coin_insert_started; takes coin_insert_time seconds)
##   2. the coin is in, so the lever is pulled (lever_pulled; takes lever_pull_time)
##   3. the lever is down, so the reels start turning (spin_started)
##   4. after spin_duration the reels land and the result pays out (spin_finished)
##
## This node builds the reels screen itself. The lever (slot_lever.gd) and the
## coin slot (coin_slot.gd) are separate nodes that just listen to the signals,
## so you can model and place them wherever you like. Put them inside this node
## or anywhere in the turret scene; they find the machine on their own.
##   Turret/YawPivot/PitchPivot/ViewPoint/SlotMachine (Node3D)   <- this script
##
## The spin result is decided the moment the coin is paid, so animations can
## use it to know where each reel should land. Money arrives when it finishes.

## The coin has been paid and should now fly into the coin slot.
signal coin_insert_started
## The coin is in. The lever should be pulled now.
signal lever_pulled
## The lever is down and the reels start turning.
signal spin_started(result: SlotLogic.SpinResult)
signal spin_finished(result: SlotLogic.SpinResult)
## The player tried to spin without enough coins. Nothing was spent.
signal spin_rejected

@export_group("Reels")
## Drag your symbol .tres files in here. Items will add more of these later.
@export var symbols: Array[SlotSymbol] = []
@export var reel_count: int = 3

@export_group("Spinning")
## Coins taken from the player at the start of every roll.
@export_range(0, 100, 1, "or_greater") var spin_cost: int = 1
## How long the reels turn before the result pays out.
@export_range(0.1, 10.0, 0.1, "or_greater") var spin_duration: float = 1.5

@export_group("Coin and lever")
## Seconds the coin takes to fly into the slot.
@export_range(0.0, 3.0, 0.05, "or_greater") var coin_insert_time: float = 0.35
## Seconds the lever takes to reach the bottom of its swing.
@export_range(0.0, 2.0, 0.05, "or_greater") var lever_pull_time: float = 0.15

@export_group("Screen")
## Size of the screen in the world, in metres. Keep it 2:1 like the image.
@export var screen_size: Vector2 = Vector2(0.4, 0.2)
## Resolution of the screen image. Keep it the same shape as the screen (2:1).
@export var screen_resolution: Vector2i = Vector2i(512, 256)

## True from the moment the coin is paid until the result has paid out.
## The machine can't start another roll in that time.
var is_spinning: bool = false
var last_result: SlotLogic.SpinResult

var _logic: SlotLogic
var _extra_symbols: Array[SlotSymbol] = []  # trinket icons, set through set_extra_symbols()


func _ready() -> void:
	if symbols.is_empty():
		push_error("SlotMachine has no symbols. Drag your symbol .tres files into its Symbols array.")
		return
	_logic = SlotLogic.new(symbols, reel_count)
	_logic.extra_symbols = _extra_symbols  # a trinket may have been equipped before this node was ready
	_build_screen()


## Finds the SlotMachine a part (lever, coin slot) belongs to: first among its
## parents, then anywhere in the same scene. Returns null if there isn't one.
static func find_for(node: Node) -> SlotMachine:
	var ancestor := node.get_parent()
	while ancestor != null:
		if ancestor is SlotMachine:
			return ancestor as SlotMachine
		ancestor = ancestor.get_parent()
	if node.owner != null:
		return node.owner.find_child("SlotMachine", true, false) as SlotMachine
	return null


## Trinkets put their coloured icons on the reels through this (see trinket_loadout.gd).
## The new list is used by rolls that start after this call; a roll in progress is
## already decided.
func set_extra_symbols(extras: Array[SlotSymbol]) -> void:
	_extra_symbols = extras
	if _logic != null:
		_logic.extra_symbols = extras


## Every symbol that can land right now: the normal ones plus the trinket icons.
func all_symbols() -> Array[SlotSymbol]:
	if _logic != null:
		return _logic.all_symbols()
	return symbols


## The chance that one reel shows this symbol (0 to 1), with the current icons.
func chance_per_reel(symbol: SlotSymbol) -> float:
	return 0.0 if _logic == null else _logic.chance_per_reel(symbol)


## The chance that a roll shows this symbol on at least one reel (0 to 1).
func chance_per_roll(symbol: SlotSymbol) -> float:
	return 0.0 if _logic == null else _logic.chance_per_roll(symbol)


## Pays the spin cost and starts a roll. Returns false if the machine is busy,
## not set up, or the player can't afford it.
func try_spin() -> bool:
	if is_spinning or _logic == null:
		return false

	if not GameState.spend_coins(spin_cost):
		print("Slot machine: a spin costs %d coin(s), you have %d" % [spin_cost, GameState.coins])
		spin_rejected.emit()
		return false

	is_spinning = true
	last_result = _logic.spin()
	print("Slot machine: coin in... (-%d coin(s))" % spin_cost)
	coin_insert_started.emit()
	_after(coin_insert_time, _on_coin_inserted)
	return true


func _on_coin_inserted() -> void:
	lever_pulled.emit()
	_after(lever_pull_time, _on_lever_down)


func _on_lever_down() -> void:
	print("Slot machine: spinning...")
	spin_started.emit(last_result)
	_after(spin_duration, _on_spin_done.bind(last_result))


func _on_spin_done(result: SlotLogic.SpinResult) -> void:
	GameState.add_ammo(result.ammo)
	GameState.add_coins(result.coins)
	is_spinning = false

	print("Slot machine: ", result, "   (now %d ammo, %d coins)" % [GameState.ammo, GameState.coins])
	spin_finished.emit(result)


## Calls `what` after `seconds`. (Nothing happens if the machine is gone by then.)
func _after(seconds: float, what: Callable) -> void:
	get_tree().create_timer(seconds).timeout.connect(what)


# --- Screen ----------------------------------------------------------------

## Creates the reels (inside a SubViewport) and a quad that shows their image.
func _build_screen() -> void:
	var viewport := SubViewport.new()
	viewport.name = "ScreenViewport"
	viewport.size = screen_resolution
	viewport.disable_3d = true
	viewport.gui_disable_input = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)

	var reels := SlotReelsDisplay.new()
	reels.name = "Reels"
	reels.machine = self  # set before it enters the tree, so its _ready can use it
	viewport.add_child(reels)

	var material := StandardMaterial3D.new()
	material.albedo_texture = viewport.get_texture()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var quad := QuadMesh.new()
	quad.size = screen_size

	var display := MeshInstance3D.new()
	display.name = "Display"
	display.mesh = quad
	display.material_override = material
	display.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	display.add_to_group("no_highlight")  # the turret's hover glow skips it
	add_child(display)

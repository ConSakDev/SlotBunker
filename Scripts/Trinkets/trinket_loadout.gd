class_name TrinketLoadout
extends Node
## The turret's trinket slots and the trinkets sitting in them.
##
## How it works with the slot machine:
##   - Every slot has a colour (Red, Blue...). While a trinket sits in a slot, that
##     slot's coloured icon is added to the reels (see TrinketSlotData.icon_weight).
##   - After a roll, every slot whose colour landed (on one, two or all three reels)
##     triggers its trinket ONCE and the trinket loses 1 charge.
##   - A trinket with 0 charges left burns and the slot is empty again. Its last
##     charge still does its effect.
##
## Place it anywhere in the level, not inside a mesh, for example as a child of the
## Turret. It finds the SlotMachine by itself. The TrinketSocket screens, the turret
## (for damage boosts) and later the vending machine all find it through the group
## "trinket_loadout".
##
## Testing: press Y to put the next test trinket into the first free slot and U to
## empty all the slots. (Turn that off with Debug Keys when the shop exists.)

## A trinket's slot changed: something was equipped, removed or burnt.
signal slot_changed(slot_index: int)
## A trinket just did its effect and lost a charge.
signal trinket_triggered(slot_index: int, trinket: TrinketInstance)
## A trinket ran out of charges. (slot_changed follows right after.)
signal trinket_burnt(slot_index: int, trinket: TrinketInstance)
## The damage boost changed: the multiplier (1.0 = none) and how many boosted shots are left.
signal boost_changed(multiplier: float, shots_left: int)

## One entry per slot. Leave it empty to get two slots, Red and Blue.
@export var slot_data: Array[TrinketSlotData] = []
## Found by itself (a node called SlotMachine) if left empty.
@export var slot_machine: SlotMachine

@export_group("Testing")
## Keys Y (equip the next test trinket) and U (empty all slots).
@export var debug_keys: bool = true
## The trinkets that Y cycles through. Leave it empty to use three made in code:
## Ammo Pouch (+6 bullets), Lucky Coin (+2 coins) and Heavy Rounds (x2 damage).
@export var test_trinkets: Array[TrinketData] = []

var _slots: Array[TrinketSlotData] = []
var _slot_symbols: Array[SlotSymbol] = []  # the icon of each slot, made once and reused
var _equipped: Array[TrinketInstance] = []  # null where a slot is empty

var _boost_multiplier: float = 1.0
var _boost_shots_left: int = 0

var _default_trinkets: Array[TrinketData] = []
var _next_test: int = 0


func _enter_tree() -> void:
	add_to_group("trinket_loadout")


func _ready() -> void:
	if slot_data.is_empty():
		_slots.append(_make_slot_data("Red", Color(0.9, 0.15, 0.15)))
		_slots.append(_make_slot_data("Blue", Color(0.2, 0.45, 1.0)))
	else:
		for data in slot_data:
			if data != null:
				_slots.append(data)

	for i in _slots.size():
		_equipped.append(null)
		_slot_symbols.append(_make_icon_symbol(_slots[i], i))

	if slot_machine == null:
		slot_machine = SlotMachine.find_for(self)
	if slot_machine == null and get_tree().current_scene != null:
		slot_machine = get_tree().current_scene.find_child("SlotMachine", true, false) as SlotMachine
	if slot_machine == null:
		push_warning("TrinketLoadout can't find a SlotMachine, so no trinket icons will show up on the reels.")
	else:
		slot_machine.spin_finished.connect(_on_spin_finished)

	print("Trinkets: %d slots ready.%s" % [
			_slots.size(), "  Y equips a test trinket, U empties the slots." if debug_keys else ""])


func _unhandled_input(event: InputEvent) -> void:
	if not debug_keys:
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_Y:
			_debug_equip_next()
		KEY_U:
			_debug_clear()


# --- Looking at the slots --------------------------------------------------

func slot_count() -> int:
	return _slots.size()


func slot_name(slot_index: int) -> String:
	if slot_index < 0 or slot_index >= _slots.size():
		return ""
	return _slots[slot_index].display_name


func slot_color(slot_index: int) -> Color:
	if slot_index < 0 or slot_index >= _slots.size():
		return Color.WHITE
	return _slots[slot_index].color


## The trinket in a slot, or null if the slot is empty (or doesn't exist).
func get_trinket(slot_index: int) -> TrinketInstance:
	if slot_index < 0 or slot_index >= _equipped.size():
		return null
	return _equipped[slot_index]


## The first empty slot, or -1 if they are all full.
func first_free_slot() -> int:
	for i in _equipped.size():
		if _equipped[i] == null:
			return i
	return -1


## True while the reels are turning. Trinkets can't be changed until they stop.
func reels_busy() -> bool:
	return _machine_busy()


func boost_multiplier() -> float:
	return _boost_multiplier


func boost_shots_left() -> int:
	return _boost_shots_left


# --- Changing the slots ----------------------------------------------------

## Puts a trinket in a slot (the first free one if slot_index is -1). Returns false
## if there is no room, or the reels are turning. While they turn the roll is
## already decided, so the trinkets can't change until it has landed.
func equip(trinket: TrinketInstance, slot_index: int = -1) -> bool:
	if trinket == null or trinket.is_burnt():
		return false
	if _machine_busy():
		print("Trinkets: wait until the reels have stopped to change trinkets.")
		return false

	if slot_index < 0:
		slot_index = first_free_slot()
	if slot_index < 0 or slot_index >= _slots.size():
		print("Trinkets: there is no free slot.")
		return false
	if _equipped[slot_index] != null:
		print("Trinkets: the %s slot is already taken." % _slots[slot_index].display_name)
		return false

	_equipped[slot_index] = trinket
	_refresh_extra_symbols()
	slot_changed.emit(slot_index)
	_print_equipped(slot_index)
	return true


## Takes the trinket out of a slot and gives it back, with the charges it has left.
## Returns null if the slot is empty or the reels are turning.
func remove(slot_index: int) -> TrinketInstance:
	if get_trinket(slot_index) == null or _machine_busy():
		return null
	var trinket := _equipped[slot_index]
	_equipped[slot_index] = null
	_refresh_extra_symbols()
	slot_changed.emit(slot_index)
	return trinket


## The turret calls this for every shot it fires. Returns the damage multiplier for
## that shot (1.0 when no boost is active) and uses up one boosted shot.
func consume_shot_multiplier() -> float:
	if _boost_shots_left <= 0:
		return 1.0
	var multiplier := _boost_multiplier
	_boost_shots_left -= 1
	if _boost_shots_left <= 0:
		_boost_multiplier = 1.0
	boost_changed.emit(_boost_multiplier, _boost_shots_left)
	return multiplier


# --- After a roll ----------------------------------------------------------

func _on_spin_finished(result: SlotLogic.SpinResult) -> void:
	var triggered := false
	for key in result.trinket_counts:
		var slot_index: int = key
		var trinket := get_trinket(slot_index)
		if trinket != null:
			_trigger(slot_index, trinket)
			triggered = true

	if triggered:
		_refresh_extra_symbols()  # a burnt trinket's icon leaves the reels


func _trigger(slot_index: int, trinket: TrinketInstance) -> void:
	var data := trinket.data
	match data.effect:
		TrinketData.Effect.BONUS_AMMO:
			GameState.add_ammo(roundi(data.amount))
		TrinketData.Effect.BONUS_COINS:
			GameState.add_coins(roundi(data.amount))
		TrinketData.Effect.DAMAGE_BOOST:
			# Triggering again while a boost is running adds its shots to the ones
			# left, and the strongest multiplier wins.
			_boost_multiplier = maxf(_boost_multiplier, data.amount)
			_boost_shots_left += data.boost_shots
			boost_changed.emit(_boost_multiplier, _boost_shots_left)

	trinket.charges -= 1
	print("Trinkets: %s (%s slot) triggered: %s.  %d charge(s) left." % [
			data.display_name, _slots[slot_index].display_name, data.effect_text(), trinket.charges])
	trinket_triggered.emit(slot_index, trinket)

	if trinket.is_burnt():
		_equipped[slot_index] = null
		print("Trinkets: %s burnt out." % data.display_name)
		trinket_burnt.emit(slot_index, trinket)
		slot_changed.emit(slot_index)


# --- Reel icons ------------------------------------------------------------

## Gives the slot machine the icons of every slot that has a trinket in it.
func _refresh_extra_symbols() -> void:
	if slot_machine == null:
		return
	var extras: Array[SlotSymbol] = []
	for i in _slots.size():
		if _equipped[i] != null:
			extras.append(_slot_symbols[i])
	slot_machine.set_extra_symbols(extras)


func _machine_busy() -> bool:
	return slot_machine != null and slot_machine.is_spinning


func _make_slot_data(slot_name_text: String, color: Color) -> TrinketSlotData:
	var data := TrinketSlotData.new()
	data.display_name = slot_name_text
	data.color = color
	return data


## The symbol that lands on the reels for a slot. It pays nothing by itself: the
## slot machine just reports that it landed, and this node triggers the trinket.
func _make_icon_symbol(slot: TrinketSlotData, slot_index: int) -> SlotSymbol:
	var symbol := SlotSymbol.new()
	symbol.display_name = slot.display_name
	symbol.color = slot.color
	symbol.icon = slot.icon
	symbol.weight = slot.icon_weight
	symbol.payout_type = SlotSymbol.Payout.NONE
	symbol.payout_amount = 0
	symbol.trinket_slot = slot_index
	return symbol


func _print_equipped(slot_index: int) -> void:
	var trinket := _equipped[slot_index]
	var text := "Trinkets: %s equipped in the %s slot (%d charges: %s)." % [
			trinket.data.display_name, _slots[slot_index].display_name,
			trinket.charges, trinket.data.effect_text()]

	if slot_machine != null:
		var symbol := _slot_symbols[slot_index]
		var per_reel := slot_machine.chance_per_reel(symbol)
		var per_roll := slot_machine.chance_per_roll(symbol)
		text += "  Its icon lands on %.1f%% of reels, so %.1f%% of rolls" % [per_reel * 100.0, per_roll * 100.0]
		if per_roll > 0.0:
			text += " (about %.1f rolls per charge)." % (1.0 / per_roll)
		else:
			text += "."
	print(text)


# --- Testing ---------------------------------------------------------------

func _debug_equip_next() -> void:
	var pool := _test_pool()
	if pool.is_empty():
		return
	var data := pool[_next_test % pool.size()]
	if equip(TrinketInstance.new(data)):
		_next_test += 1  # only moves on when it fitted, so a full loadout doesn't skip one


func _debug_clear() -> void:
	if _machine_busy():
		print("Trinkets: wait until the reels have stopped to change trinkets.")
		return
	for i in _slots.size():
		_equipped[i] = null
		slot_changed.emit(i)
	_refresh_extra_symbols()
	print("Trinkets: all slots emptied.")


func _test_pool() -> Array[TrinketData]:
	if not test_trinkets.is_empty():
		return test_trinkets
	if _default_trinkets.is_empty():
		_default_trinkets.append(TrinketData.create("Ammo Pouch", TrinketData.Effect.BONUS_AMMO, 6.0, 5))
		_default_trinkets.append(TrinketData.create("Lucky Coin", TrinketData.Effect.BONUS_COINS, 2.0, 5))
		_default_trinkets.append(TrinketData.create("Heavy Rounds", TrinketData.Effect.DAMAGE_BOOST, 2.0, 4, 10))
	return _default_trinkets

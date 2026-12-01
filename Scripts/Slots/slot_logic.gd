class_name SlotLogic
extends RefCounted
## The rules of the slot machine, with no visuals and no scene nodes.
##
## It picks which symbol lands on each reel (weighted random) and works out what
## the result pays. The slot machine in the world will own one of these and
## show the result with animations; the rules never need to know about that.

## How much a symbol's payout is multiplied by, depending on how many of that
## symbol landed. Index = how many landed (index 0 is unused).
## One pays x1, two of a kind pays x2 each, three of a kind pays x5 each.
const MATCH_MULTIPLIERS: Array[int] = [0, 1, 2, 5]


class SpinResult extends RefCounted:
	## What landed on each reel, left to right.
	var symbols: Array[SlotSymbol] = []
	var coins: int = 0
	var ammo: int = 0
	## Every reel shows the same symbol, and that symbol pays something (or is a
	## trinket icon).
	var is_jackpot: bool = false
	## The trinket slots whose icon landed: slot number -> how many reels showed it.
	## A slot is listed once however many of its icons landed, because a trinket
	## loses one charge per roll and not one per icon.
	var trinket_counts: Dictionary = {}

	func _to_string() -> String:
		var names := PackedStringArray()
		for symbol in symbols:
			names.append(symbol.display_name)
		var text := "[%s]  ->  +%d ammo, +%d coins%s" % [
			" | ".join(names), ammo, coins, "   JACKPOT!" if is_jackpot else ""]
		if not trinket_counts.is_empty():
			text += "   trinket slots: " + str(trinket_counts.keys())
		return text


## The symbols that can always land (each one's weight sets how often).
var symbols: Array[SlotSymbol] = []
## Symbols added on top of those for now, such as the icons of equipped trinkets.
## They count in the odds exactly like the normal ones.
var extra_symbols: Array[SlotSymbol] = []
var reel_count: int = 3
## Public so tests can call rng.seed = 123 and get repeatable spins.
var rng := RandomNumberGenerator.new()


func _init(pool: Array[SlotSymbol] = [], reels: int = 3) -> void:
	symbols = pool
	reel_count = reels
	rng.randomize()


## Every symbol that can land right now: the normal ones plus the extras.
func all_symbols() -> Array[SlotSymbol]:
	var pool: Array[SlotSymbol] = []
	pool.append_array(symbols)
	pool.append_array(extra_symbols)
	return pool


## Spins every reel and returns what landed and what it pays.
func spin() -> SpinResult:
	if symbols.is_empty():
		push_error("SlotLogic has no symbols to spin.")
		return null

	var landed: Array[SlotSymbol] = []
	for i in reel_count:
		landed.append(_pick_symbol())
	return evaluate(landed)


## Works out what a set of landed symbols pays. Separate from spin() so a
## future 3x3 grid can evaluate several lines with the same rules.
func evaluate(landed: Array[SlotSymbol]) -> SpinResult:
	var result := SpinResult.new()
	result.symbols = landed

	var counts := {}  # SlotSymbol -> how many of it landed
	for symbol in landed:
		counts[symbol] = counts.get(symbol, 0) + 1

	for key in counts:
		var symbol := key as SlotSymbol
		var count: int = counts[symbol]

		# A trinket icon pays nothing itself: it only reports that its slot landed,
		# and the trinket in that slot does the work.
		if symbol.trinket_slot >= 0:
			result.trinket_counts[symbol.trinket_slot] = count
			continue

		var multiplier := MATCH_MULTIPLIERS[mini(count, MATCH_MULTIPLIERS.size() - 1)]
		var amount := symbol.payout_amount * count * multiplier

		match symbol.payout_type:
			SlotSymbol.Payout.COINS:
				result.coins += amount
			SlotSymbol.Payout.AMMO:
				result.ammo += amount

	result.is_jackpot = landed.size() > 1 \
			and counts.size() == 1 \
			and (landed[0].payout_type != SlotSymbol.Payout.NONE or landed[0].trinket_slot >= 0)
	return result


## The chance that one reel shows this symbol: its weight out of all the weights.
func chance_per_reel(symbol: SlotSymbol) -> float:
	var total_weight := 0.0
	for other in all_symbols():
		total_weight += other.weight
	if total_weight <= 0.0:
		return 0.0
	return symbol.weight / total_weight


## The chance that a roll shows this symbol on at least one of its reels:
## 1 - (1 - p)^reels, where p is the chance per reel.
func chance_per_roll(symbol: SlotSymbol) -> float:
	return 1.0 - pow(1.0 - chance_per_reel(symbol), reel_count)


## Spins many times and returns the averages, to help tune weights and payouts.
func simulate(spin_count: int) -> Dictionary:
	var total_ammo := 0
	var total_coins := 0
	var jackpots := 0
	var trinket_triggers := {}  # trinket slot -> how many rolls its icon landed in

	for i in spin_count:
		var result := spin()
		total_ammo += result.ammo
		total_coins += result.coins
		if result.is_jackpot:
			jackpots += 1
		for slot in result.trinket_counts:
			trinket_triggers[slot] = trinket_triggers.get(slot, 0) + 1

	var trinket_rates := {}
	for slot in trinket_triggers:
		trinket_rates[slot] = float(trinket_triggers[slot]) / spin_count

	return {
		"spins": spin_count,
		"avg_ammo": float(total_ammo) / spin_count,
		"avg_coins": float(total_coins) / spin_count,
		"jackpot_rate": float(jackpots) / spin_count,
		"trinket_rates": trinket_rates,  # slot -> share of rolls that triggered it
	}


func _pick_symbol() -> SlotSymbol:
	var pool := all_symbols()
	var total_weight := 0.0
	for symbol in pool:
		total_weight += symbol.weight

	# Walk through the symbols, using up the roll; whichever one it runs out on wins.
	var roll := rng.randf() * total_weight
	for symbol in pool:
		roll -= symbol.weight
		if roll < 0.0:
			return symbol
	return pool.back()

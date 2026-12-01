class_name ShopLogic
extends RefCounted
## The rules of the vending machine, with no visuals and no scene nodes: which of
## its positions hold a trinket after a restock or a reroll, and what a reroll costs.
##
## Every time the stock is made, a random number of positions (between Min Items
## and Max Items) are filled, each with a trinket picked by its Shop Weight; the
## rest stay empty. So there are always at least Min Items to choose from.

## How many positions the machine has (3 columns, so 9 means a 3x3 grid).
var positions: int = 9
## The fewest trinkets a stock can hold.
var min_items: int = 2
## The most trinkets a stock can hold.
var max_items: int = 5
## Can the same trinket be in several positions at once? If not, a stock is never
## bigger than the number of different trinkets that can be sold.
var allow_duplicates: bool = false
## What the first reroll after a restock costs.
var reroll_base_cost: int = 2
## How much more each further reroll costs than the last one.
var reroll_cost_increase: int = 1
## Public so tests can call rng.seed = 123 and get repeatable stock.
var rng := RandomNumberGenerator.new()


func _init() -> void:
	rng.randomize()


## Makes a new stock: an array with one entry per position, holding the trinket
## for sale there or null where the position is empty.
func roll_stock(pool: Array[TrinketData]) -> Array[TrinketData]:
	var stock: Array[TrinketData] = []
	stock.resize(positions)  # every position starts empty

	var candidates: Array[TrinketData] = []
	for trinket in pool:
		if trinket != null and trinket.shop_weight > 0.0:
			candidates.append(trinket)
	if candidates.is_empty():
		push_warning("ShopLogic: there is nothing to sell. Give the vending machine some trinkets.")
		return stock

	var low := clampi(min_items, 1, positions)
	var high := clampi(max_items, low, positions)
	var count := rng.randi_range(low, high)
	if not allow_duplicates:
		count = mini(count, candidates.size())

	var spots := _shuffled_positions()
	for n in count:
		var pick := _pick_weighted(candidates)
		stock[spots[n]] = candidates[pick]
		if not allow_duplicates:
			candidates.remove_at(pick)  # it can't be picked again for this stock
	return stock


## What the next reroll costs, after `rerolls_done` rerolls since the last restock:
## base, base + increase, base + 2 x increase...
func reroll_cost(rerolls_done: int) -> int:
	return reroll_base_cost + reroll_cost_increase * rerolls_done


## How many trinkets a stock holds.
static func count_items(stock: Array[TrinketData]) -> int:
	var count := 0
	for trinket in stock:
		if trinket != null:
			count += 1
	return count


## Every position number once, in random order (Fisher-Yates shuffle).
func _shuffled_positions() -> Array[int]:
	var spots: Array[int] = []
	for i in positions:
		spots.append(i)
	for i in range(spots.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap := spots[i]
		spots[i] = spots[j]
		spots[j] = swap
	return spots


## The index of one trinket, picked by shop weight.
func _pick_weighted(candidates: Array[TrinketData]) -> int:
	var total_weight := 0.0
	for trinket in candidates:
		total_weight += trinket.shop_weight

	# Same idea as the slot reels: use up the roll; whichever trinket it runs out on wins.
	var roll := rng.randf() * total_weight
	for i in candidates.size():
		roll -= candidates[i].shop_weight
		if roll < 0.0:
			return i
	return candidates.size() - 1

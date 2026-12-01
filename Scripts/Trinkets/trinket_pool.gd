class_name TrinketPool
extends RefCounted
## The built-in list of trinkets the vending machine sells until you give it your
## own (drag TrinketData files into the machine's Trinkets list). They are made in
## code, so there is nothing to set up.
##
## PLACEHOLDER numbers for testing, not balanced: see design/balance-math.md.


static func defaults() -> Array[TrinketData]:
	var pool: Array[TrinketData] = []
	#                          name            effect                           amount charges shots price weight
	pool.append(TrinketData.create("Ammo Pouch",   TrinketData.Effect.BONUS_AMMO,    6.0, 5, 10, 6,  12.0))
	pool.append(TrinketData.create("Ammo Crate",   TrinketData.Effect.BONUS_AMMO,   10.0, 4, 10, 9,   8.0))
	pool.append(TrinketData.create("Lucky Coin",   TrinketData.Effect.BONUS_COINS,   2.0, 5, 10, 5,  12.0))
	pool.append(TrinketData.create("Gold Tooth",   TrinketData.Effect.BONUS_COINS,   4.0, 3, 10, 8,   8.0))
	pool.append(TrinketData.create("Heavy Rounds", TrinketData.Effect.DAMAGE_BOOST,  2.0, 4, 10, 8,  10.0))
	pool.append(TrinketData.create("Overcharge",   TrinketData.Effect.DAMAGE_BOOST,  3.0, 3,  6, 10,  6.0))
	return pool

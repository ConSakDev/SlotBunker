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


## The seven rounds trinkets, in the order of the debug keys 1 to 7. NOT in the shop
## (shop weight 0): charges and prices are not decided yet, so the charges here
## (3 each) are only a placeholder to make them testable.
## The numbers of each effect (radius, slow, ricochet loss...) are Inspector fields
## of TrinketData: to tune them, make a TrinketData file per trinket and drag it
## into the TrinketLoadout's Test Trinkets list (it is used instead of these).
static func special_rounds() -> Array[TrinketData]:
	var rounds: Array[TrinketData] = []
	rounds.append(TrinketData.create_round("Explosive Rounds",
			TrinketData.Effect.EXPLOSIVE, PackedInt32Array([5, 10, 15])))
	rounds.append(TrinketData.create_round("Oil Rounds",
			TrinketData.Effect.OIL, PackedInt32Array([10, 20, 30])))
	rounds.append(TrinketData.create_round("Tesla Rounds",
			TrinketData.Effect.TESLA, PackedInt32Array([5, 10, 15])))
	rounds.append(TrinketData.create_round("Glue Rounds",
			TrinketData.Effect.GLUE, PackedInt32Array([3, 5, 10])))
	rounds.append(TrinketData.create_round("Black Hole Rounds",
			TrinketData.Effect.BLACK_HOLE, PackedInt32Array([1, 2, 3])))

	var slayer := TrinketData.create_round("Slayer Rounds",
			TrinketData.Effect.SLAYER, PackedInt32Array([1, 2, 3]))
	slayer.blood_multiplier = 10.0  # a weakspot kill gives ten times the blood
	rounds.append(slayer)

	var serrated := TrinketData.create_round("Serrated Rounds",
			TrinketData.Effect.SERRATED, PackedInt32Array([5, 10, 15]))
	serrated.blood_multiplier = 2.0  # every kill gives twice the blood
	rounds.append(serrated)
	return rounds

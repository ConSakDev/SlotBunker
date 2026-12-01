class_name TrinketData
extends Resource
## One kind of trinket: what it is called, how many charges it has and what it does
## each time its slot's colour lands on the reels. Pure data: each trinket is saved
## as its own .tres file (or made in code), and the vending machine will sell them.
##
## Each time the colour of the slot it sits in lands on a roll (on one, two or all
## three reels, it counts once), the trinket does its effect and loses 1 charge.
## At 0 charges it burns and disappears.

enum Effect {
	BONUS_AMMO,    ## adds bullets each time it triggers
	BONUS_COINS,   ## adds coins each time it triggers
	DAMAGE_BOOST,  ## the next few shots deal extra damage
}

@export var display_name: String = "Trinket"
## Shown in the shop later. Leave it empty to describe the effect automatically.
@export_multiline var description: String = ""
## How many times it can trigger before it burns.
@export_range(1, 99, 1, "or_greater") var max_charges: int = 5

@export_group("Effect")
@export var effect: Effect = Effect.BONUS_AMMO
## Bullet Bonus: bullets gained. Coin Bonus: coins gained. Damage Boost: the
## damage multiplier (2 = double damage).
@export var amount: float = 5.0
## Damage Boost only: how many shots the boost lasts.
@export_range(1, 99, 1, "or_greater") var boost_shots: int = 10

@export_group("Shop")
## What it costs at the vending machine (used once the shop exists).
@export_range(0, 999, 1, "or_greater") var price: int = 8
## How likely the vending machine is to stock it, compared with the other trinkets
## (the same kind of weight as on the slot symbols: ratios, not percentages).
## 0 means it is never sold.
@export_range(0.0, 100.0, 0.1, "or_greater") var shop_weight: float = 10.0


## What the trinket does, in words.
func effect_text() -> String:
	if description != "":
		return description
	match effect:
		Effect.BONUS_AMMO:
			return "+%d bullets" % roundi(amount)
		Effect.BONUS_COINS:
			return "+%d coins" % roundi(amount)
		Effect.DAMAGE_BOOST:
			return "x%.1f dmg, %d shots" % [amount, boost_shots]
	return ""


## Makes a trinket in code, for tests and the debug keys.
static func create(trinket_name: String, trinket_effect: Effect, trinket_amount: float,
		charges: int, shots: int = 10, shop_price: int = 8, weight: float = 10.0) -> TrinketData:
	var data := TrinketData.new()
	data.display_name = trinket_name
	data.effect = trinket_effect
	data.amount = trinket_amount
	data.max_charges = charges
	data.boost_shots = shots
	data.price = shop_price
	data.shop_weight = weight
	return data

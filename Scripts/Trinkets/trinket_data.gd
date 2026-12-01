class_name TrinketData
extends Resource
## One kind of trinket: what it is called, how many charges it has and what it does
## each time its slot's colour lands on the reels. Pure data: each trinket is saved
## as its own .tres file (or made in code), and the vending machine will sell them.
##
## Each time the colour of the slot it sits in lands on a roll (on one, two or all
## three reels, it counts once), the trinket does its effect and loses 1 charge.
## At 0 charges it burns and disappears.
##
## "ROUNDS" trinkets (Explosive, Oil, Tesla, Glue, Black Hole, Slayer, Serrated) load
## the next N bullets with an effect. N depends on how many icons of the trinket's
## colour landed on that roll: 1 icon, 2 icons or 3 icons (see Bullet Counts).

enum Effect {
	BONUS_AMMO,    ## adds bullets each time it triggers
	BONUS_COINS,   ## adds coins each time it triggers
	DAMAGE_BOOST,  ## the next few shots deal extra damage
	# --- Rounds (always add new ones at the END: saved files remember these as numbers) ---
	EXPLOSIVE,     ## next bullets explode where they land
	OIL,           ## next bullets coat enemies in oil; any other bullet then sets them alight
	TESLA,         ## next bullets send lightning ricocheting between enemies
	GLUE,          ## next bullets leave a puddle that slows enemies
	BLACK_HOLE,    ## next bullets open a black hole that pulls in every enemy
	SLAYER,        ## next bullets kill instantly
	SERRATED,      ## kills made by the next bullets give more blood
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

@export_group("Rounds: how many bullets")
## Rounds trinkets only. How many bullets get loaded when it triggers: the first
## number if 1 icon of its colour landed, the second for 2 icons, the third for 3.
## A trigger while bullets are still loaded adds to them.
@export var bullet_counts: PackedInt32Array = PackedInt32Array([5, 10, 15])
## Does this effect also apply to every Tesla ricochet of a bullet that carries it?
## (Turn it off to keep it to the first impact only.)
@export var applies_to_ricochets: bool = true

@export_group("Explosive")
## Blast radius in metres, measured along the floor.
@export_range(0.1, 20.0, 0.1, "or_greater") var blast_radius: float = 1.5
## The blast does this share of the bullet's damage (after every other
## multiplier) to every enemy in the radius, the enemy that was hit included.
@export_range(0.0, 5.0, 0.05, "or_greater") var blast_damage_fraction: float = 0.5

@export_group("Oil")
## Burn damage on tick number n is n times this value (the burn grows every tick).
@export_range(0.0, 100.0, 0.1, "or_greater") var burn_tick_damage: float = 1.0
## Seconds between burn ticks.
@export_range(0.05, 5.0, 0.05, "or_greater") var burn_tick_interval: float = 0.5
## Seconds an enemy burns once it has been set alight.
@export_range(0.1, 60.0, 0.1, "or_greater") var burn_duration: float = 4.0
## Seconds the oil stays on an enemy. 0 means until it is set alight (or dies).
@export_range(0.0, 60.0, 0.1, "or_greater") var oil_duration: float = 0.0

@export_group("Tesla")
## Each ricochet does this much less damage than the one before. The lightning stops
## when its damage reaches 0, so more damage on the first hit (a weakspot hit,
## a boost) means more ricochets.
@export_range(0.1, 100.0, 0.1, "or_greater") var arc_damage_loss: float = 2.0
## How far a ricochet can reach for its next enemy, in metres. Each enemy is hit once.
@export_range(0.1, 50.0, 0.1, "or_greater") var arc_reach: float = 3.0
## Seconds between ricochets (only so you can see them jump).
@export_range(0.0, 1.0, 0.01, "or_greater") var arc_delay: float = 0.06

@export_group("Glue")
## How much slower enemies walk in the puddle: 0.5 = 50% slower.
@export_range(0.0, 1.0, 0.05) var glue_slow: float = 0.5
## Puddle radius in metres.
@export_range(0.1, 20.0, 0.1, "or_greater") var glue_radius: float = 1.0
## Seconds before the puddle dissipates.
@export_range(0.1, 60.0, 0.1, "or_greater") var glue_lifetime: float = 5.0

@export_group("Black Hole")
## Seconds the black hole lasts.
@export_range(0.1, 30.0, 0.1, "or_greater") var hole_duration: float = 3.0
## How fast it drags enemies toward its centre, in metres per second.
@export_range(0.1, 50.0, 0.1, "or_greater") var hole_pull_speed: float = 3.0
## An enemy this close to the centre (metres) explodes.
@export_range(0.05, 5.0, 0.05, "or_greater") var hole_kill_radius: float = 0.5
## An elite that reaches the centre takes this share of its max health (0.25 = 25%).
@export_range(0.0, 1.0, 0.01) var hole_elite_percent: float = 0.25

@export_group("Blood")
## Serrated: kills made by its bullets give this many times the blood.
## Slayer: a kill with a weakspot hit gives this many times the blood.
## (If both are loaded on the same bullet they multiply.)
@export_range(1.0, 100.0, 0.5, "or_greater") var blood_multiplier: float = 2.0

@export_group("Shop")
## What it costs at the vending machine (used once the shop exists).
@export_range(0, 999, 1, "or_greater") var price: int = 8
## How likely the vending machine is to stock it, compared with the other trinkets
## (the same kind of weight as on the slot symbols: ratios, not percentages).
## 0 means it is never sold.
@export_range(0.0, 100.0, 0.1, "or_greater") var shop_weight: float = 10.0


## True for the rounds trinkets (the ones that load bullets).
func is_round() -> bool:
	return effect >= Effect.EXPLOSIVE


## How many bullets this trinket loads when `icon_count` icons of its colour landed.
func bullets_for(icon_count: int) -> int:
	if bullet_counts.is_empty():
		return 0
	var index := clampi(icon_count, 1, bullet_counts.size()) - 1
	return bullet_counts[index]


## The bullet counts as text, like "5/10/15".
func counts_text() -> String:
	var parts := PackedStringArray()
	for count in bullet_counts:
		parts.append(str(count))
	return "/".join(parts)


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
		Effect.EXPLOSIVE:
			return "next %s: explosive" % counts_text()
		Effect.OIL:
			return "next %s: oil, then burn" % counts_text()
		Effect.TESLA:
			return "next %s: chain lightning" % counts_text()
		Effect.GLUE:
			return "next %s: glue puddles" % counts_text()
		Effect.BLACK_HOLE:
			return "next %s: black holes" % counts_text()
		Effect.SLAYER:
			return "next %s: instant kill" % counts_text()
		Effect.SERRATED:
			return "next %s: x%.0f blood" % [counts_text(), blood_multiplier]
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


## Makes a rounds trinket in code. Charges are a PLACEHOLDER and it is NOT sold at
## the vending machine (shop weight 0) until the designer sets its charges and price.
static func create_round(trinket_name: String, trinket_effect: Effect, counts: PackedInt32Array,
		charges: int = 3) -> TrinketData:
	var data := TrinketData.new()
	data.display_name = trinket_name
	data.effect = trinket_effect
	data.bullet_counts = counts
	data.max_charges = charges
	data.shop_weight = 0.0
	return data

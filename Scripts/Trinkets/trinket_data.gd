class_name TrinketData
extends Resource
## The base of every trinket. It only holds what ALL trinkets have: a name, how many
## charges, and the shop numbers. Each kind of trinket is its own small script that
## extends this one (or RoundsTrinket) and adds ITS OWN numbers and ITS OWN effect:
##
##   BonusAmmo, BonusCoins, DamageBoost                       (Scripts/Trinkets/Types)
##   ExplosiveRounds, OilRounds, TeslaRounds, GlueRounds,
##   BlackHoleRounds, SlayerRounds, SerratedRounds            (Scripts/Trinkets/Types)
##
## To make one in the editor: FileSystem > right click > New > Resource, then pick the
## kind (for example ExplosiveRounds). The Inspector then shows only that trinket's
## own numbers. Save it as a .tres and drag it into the vending machine's Trinkets
## list (or the loadout's Test Trinkets list). Several .tres files of the same kind
## are fine (a weak and a strong Explosive Rounds, say).
##
## To add a NEW trinket: make a new script that extends TrinketData (or RoundsTrinket),
## give it a class_name, export its numbers and override the functions below. Nothing
## else in the game needs to change.
##
## Each time the colour of the slot a trinket sits in lands on a roll (on one, two or
## all three reels, it counts once), the trinket does its effect (on_trigger) and
## loses 1 charge. At 0 charges it burns and disappears.

@export var display_name: String = "Trinket"
## Shown in the shop later. Leave it empty to describe the effect automatically.
@export_multiline var description: String = ""
## How many times it can trigger before it burns.
@export_range(1, 99, 1, "or_greater") var max_charges: int = 5

@export_group("Shop")
## What it costs at the vending machine (used once the shop exists).
@export_range(0, 999, 1, "or_greater") var price: int = 8
## How likely the vending machine is to stock it, compared with the other trinkets
## (the same kind of weight as on the slot symbols: ratios, not percentages).
## 0 means it is never sold.
@export_range(0.0, 100.0, 0.1, "or_greater") var shop_weight: float = 10.0


## OVERRIDE THIS to give a trinket made in code its placeholder numbers (name, charges,
## bullet counts...). It is NOT called when a saved trinket loads: do not set these in
## _init(), because Godot does not save a value that equals the default, so _init()
## would silently overwrite what you set in the Inspector.
func use_placeholder_values() -> void:
	pass


## OVERRIDE THIS. It runs each time the trinket triggers. `loadout` is the turret's
## TrinketLoadout (to load rounds, add a boost...) and `icon_count` is how many
## reels showed the trinket's colour in that roll (1, 2 or 3).
func on_trigger(_loadout: TrinketLoadout, _icon_count: int) -> void:
	push_warning("'%s' is a plain TrinketData and does nothing. Make it from one of the trinket kinds instead (New Resource > ExplosiveRounds, BonusAmmo...)." % display_name)


## What the trinket does, in words (your description if you wrote one).
func effect_text() -> String:
	if description != "":
		return description
	return _default_text()


## OVERRIDE THIS to describe the effect automatically.
func _default_text() -> String:
	return ""


## OVERRIDE THIS if the trinket has something live to show on its turret screen
## (bullets still loaded, boosted shots left...). Return "" to show effect_text().
func live_text(_loadout: TrinketLoadout) -> String:
	return ""

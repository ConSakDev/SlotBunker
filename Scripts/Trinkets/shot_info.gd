class_name ShotInfo
extends RefCounted
## What one bullet carries when it leaves the turret: its damage multiplier (Heavy
## Rounds style boosts) and the "rounds" trinket effects that are loaded on it
## (Explosive, Oil, Tesla, Glue, Black Hole, Slayer, Serrated).
##
## The turret asks the TrinketLoadout for one of these for every shot, and the
## ShotEffects node uses it to work out what the bullet does when it lands.

## Damage multiplier from boost trinkets (1.0 = none).
var multiplier: float = 1.0
## The trinkets (their data) whose rounds are loaded on this bullet.
var effects: Array[TrinketData] = []


## True if this bullet carries that kind of round.
func has(effect: TrinketData.Effect) -> bool:
	return get_data(effect) != null


## The data of that kind of round (its radius, damage and so on), or null if this
## bullet doesn't carry it.
func get_data(effect: TrinketData.Effect) -> TrinketData:
	for data in effects:
		if data.effect == effect:
			return data
	return null

class_name ShotInfo
extends RefCounted
## What one bullet carries when it leaves the turret: its damage multiplier (Heavy
## Rounds style boosts) and the "rounds" trinkets loaded on it (Explosive, Oil,
## Tesla, Glue, Black Hole, Slayer, Serrated...).
##
## The turret asks the TrinketLoadout for one of these for every shot, and the
## ShotEffects node uses it to work out what the bullet does when it lands.

## Damage multiplier from boost trinkets (1.0 = none).
var multiplier: float = 1.0
## The rounds trinkets loaded on this bullet (one entry per kind).
var effects: Array[RoundsTrinket] = []


## True if one of the loaded rounds coats enemies in oil.
func has_oil() -> bool:
	for data in effects:
		if data.applies_oil():
			return true
	return false

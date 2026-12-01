class_name RoundsTrinket
extends TrinketData
## The base of every "rounds" trinket: when it triggers it loads the next N bullets,
## and each of those bullets then does the trinket's effect where it lands.
## N depends on how many icons of the trinket's colour landed on the roll (1, 2 or 3).
##
## A rounds trinket does its effect by overriding one or more of these hooks (they
## are called by ShotEffects for every hit a loaded bullet makes, see shot_hit.gd):
##   modify_hit   before the damage is dealt, to an enemy that was hit  (Oil, Slayer)
##   after_hit    after the damage, wherever it landed                  (Explosive, Glue, Black Hole)
##   on_impact    once per bullet, after its first hit                  (Tesla)
##   blood_factor how much more blood a kill by this bullet gives       (Serrated, Slayer)

@export_group("Rounds")
## How many bullets get loaded when it triggers: the first number if 1 icon of its
## colour landed, the second for 2 icons, the third for 3. A trigger while bullets
## of this kind are still loaded adds to them.
@export var bullet_counts: PackedInt32Array = PackedInt32Array([5, 10, 15])
## Does this effect also apply to every Tesla ricochet of a bullet that carries it?
## (Turn it off to keep it to the first impact only.)
@export var applies_to_ricochets: bool = true


func on_trigger(loadout: TrinketLoadout, icon_count: int) -> void:
	loadout.load_rounds(self, icon_count)


func live_text(loadout: TrinketLoadout) -> String:
	var left := loadout.rounds_left(self)
	if left > 0:
		return "%d BULLETS LOADED" % left
	return ""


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


## True if this is the kind of round that coats enemies in oil. A bullet that doesn't
## carry one sets oily enemies alight instead.
func applies_oil() -> bool:
	return false


## OVERRIDE: before the hit's damage. Only called when a living enemy was hit.
## May change h.damage, apply a status to h.target, or set h.kill_outright.
func modify_hit(_h: ShotHit) -> void:
	pass


## OVERRIDE: after the hit's damage, wherever the bullet landed (h.target is null
## if it hit a wall or the floor).
func after_hit(_h: ShotHit) -> void:
	pass


## OVERRIDE: once per bullet, right after its first hit (not for ricochets).
func on_impact(_h: ShotHit) -> void:
	pass


## OVERRIDE: the blood multiplier of a kill by this bullet (1.0 = no change).
## `zone` is the zone of the killing hit. Multipliers of all loaded rounds multiply.
func blood_factor(_zone: Enemy.Zone) -> float:
	return 1.0

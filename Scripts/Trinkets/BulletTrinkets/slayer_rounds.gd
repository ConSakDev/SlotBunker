class_name SlayerRounds
extends RoundsTrinket
## The next bullets kill whatever they hit, elites and bosses included. A kill with a
## weakspot hit gives extra blood.

const SLAYER_COLOR := Color(0.9, 0.05, 0.08)

@export_group("Slayer")
## A weakspot kill gives this many times the blood. (It multiplies with other blood
## bonuses on the same bullet, like Serrated Rounds.)
@export_range(1.0, 100.0, 0.5, "or_greater") var weakspot_blood_multiplier: float = 10.0


## The placeholder numbers of this trinket. NOT run when the game loads a saved
## trinket (a saved file must keep exactly what you set, even when it equals a
## default): only used when a trinket is made in code with no catalog file.
func use_placeholder_values() -> void:
	display_name = "Slayer Rounds"
	bullet_counts = PackedInt32Array([1, 2, 3])
	max_charges = 3  # PLACEHOLDER: not decided yet
	shop_weight = 0.0


func modify_hit(h: ShotHit) -> void:
	h.kill_outright = true
	h.effects.spawn_burst(h.point, 0.7, SLAYER_COLOR)


func blood_factor(zone: Enemy.Zone) -> float:
	return weakspot_blood_multiplier if zone == Enemy.Zone.HEAD else 1.0


func _default_text() -> String:
	return "next %s: instant kill" % counts_text()

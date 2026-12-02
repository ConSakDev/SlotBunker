class_name SerratedRounds
extends RoundsTrinket
## Enemies killed by the next bullets give more blood.

@export_group("Serrated")
## Kills give this many times the blood. (It multiplies with other blood bonuses on
## the same bullet, like Slayer Rounds.)
@export_range(1.0, 100.0, 0.5, "or_greater") var blood_multiplier: float = 2.0


## The placeholder numbers of this trinket. NOT run when the game loads a saved
## trinket (a saved file must keep exactly what you set, even when it equals a
## default): only used when a trinket is made in code with no catalog file.
func use_placeholder_values() -> void:
	display_name = "Serrated Rounds"
	bullet_counts = PackedInt32Array([5, 10, 15])
	max_charges = 3  # PLACEHOLDER: not decided yet
	shop_weight = 0.0


func blood_factor(_zone: Enemy.Zone) -> float:
	return blood_multiplier


func _default_text() -> String:
	return "next %s: x%.0f blood" % [counts_text(), blood_multiplier]

class_name OilRounds
extends RoundsTrinket
## The next bullets coat enemies in oil. Any bullet that isn't an Oil Round (a normal
## bullet, or any other kind) then sets an oily enemy alight. The burn grows with
## every tick: tick 1 does 1x the tick damage, tick 2 does 2x, and so on.

@export_group("Oil")
## Burn damage on tick number n is n times this value.
@export_range(0.0, 100.0, 0.1, "or_greater") var burn_tick_damage: float = 1.0
## Seconds between burn ticks.
@export_range(0.05, 5.0, 0.05, "or_greater") var burn_tick_interval: float = 0.5
## Seconds an enemy burns once it has been set alight.
@export_range(0.1, 60.0, 0.1, "or_greater") var burn_duration: float = 4.0
## Seconds the oil stays on an enemy. 0 means until it is set alight (or dies).
@export_range(0.0, 60.0, 0.1, "or_greater") var oil_duration: float = 0.0


## The placeholder numbers of this trinket. NOT run when the game loads a saved
## trinket (a saved file must keep exactly what you set, even when it equals a
## default): only used when a trinket is made in code with no catalog file.
func use_placeholder_values() -> void:
	display_name = "Oil Rounds"
	bullet_counts = PackedInt32Array([10, 20, 30])
	max_charges = 3  # PLACEHOLDER: not decided yet
	shop_weight = 0.0


func applies_oil() -> bool:
	return true


func modify_hit(h: ShotHit) -> void:
	h.target.apply_oil(burn_tick_damage, burn_tick_interval, burn_duration, oil_duration)
	h.oil_applied = true


func _default_text() -> String:
	return "next %s: oil, then burn" % counts_text()

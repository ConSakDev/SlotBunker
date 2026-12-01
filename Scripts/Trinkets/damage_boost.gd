class_name DamageBoost
extends TrinketData
## Each time it triggers, the next few shots deal more damage. Triggering again while
## a boost is running adds its shots to the ones left, and the strongest multiplier wins.

@export_group("Damage Boost")
## Damage multiplier (2 = double damage).
@export_range(1.0, 20.0, 0.1, "or_greater") var multiplier: float = 2.0
## How many shots the boost lasts.
@export_range(1, 99, 1, "or_greater") var boost_shots: int = 10


func _init() -> void:
	display_name = "Heavy Rounds"


func on_trigger(loadout: TrinketLoadout, _icon_count: int) -> void:
	loadout.add_damage_boost(multiplier, boost_shots)


func live_text(loadout: TrinketLoadout) -> String:
	if loadout.boost_shots_left() > 0:
		return "BOOST x%.1f  %d SHOTS LEFT" % [loadout.boost_multiplier(), loadout.boost_shots_left()]
	return ""


func _default_text() -> String:
	return "x%.1f dmg, %d shots" % [multiplier, boost_shots]

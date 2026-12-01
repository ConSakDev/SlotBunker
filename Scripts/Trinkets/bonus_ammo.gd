class_name BonusAmmo
extends TrinketData
## Each time it triggers, gives bullets.

@export_group("Bonus Ammo")
## Bullets gained each time it triggers.
@export_range(1, 999, 1, "or_greater") var bullets: int = 6


func _init() -> void:
	display_name = "Ammo Pouch"


func on_trigger(_loadout: TrinketLoadout, _icon_count: int) -> void:
	GameState.add_ammo(bullets)


func _default_text() -> String:
	return "+%d bullets" % bullets

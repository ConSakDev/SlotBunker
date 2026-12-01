class_name BonusCoins
extends TrinketData
## Each time it triggers, gives coins.

@export_group("Bonus Coins")
## Coins gained each time it triggers.
@export_range(1, 999, 1, "or_greater") var coins: int = 2


func _init() -> void:
	display_name = "Lucky Coin"


func on_trigger(_loadout: TrinketLoadout, _icon_count: int) -> void:
	GameState.add_coins(coins)


func _default_text() -> String:
	return "+%d coins" % coins

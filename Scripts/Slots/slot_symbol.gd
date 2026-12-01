class_name SlotSymbol
extends Resource
## One kind of symbol that can land on a slot machine reel (bullets, coins, blank...).
##
## This is pure data. Each symbol is saved as its own .tres file, and the slot
## machine holds a list of them. Roguelike items will add new symbols to that
## list later (elemental bullets, etc.) without any change to the machine's code.

enum Payout {
	NONE,   ## pays nothing (a blank)
	COINS,  ## pays coins into GameState.coins
	AMMO,   ## pays bullets into GameState.ammo
}

@export var display_name: String = "Symbol"
## Shown on the reel. Optional until there is art.
@export var icon: Texture2D
## Used by the placeholder reels (a colored label) until icons exist.
@export var color: Color = Color.WHITE

@export_group("Odds")
## How likely this symbol is relative to the others in the pool. These are
## ratios, not percentages: weights 40/35/25 mean the same as 4/3.5/2.5.
@export_range(0.0, 100.0, 0.1, "or_greater") var weight: float = 10.0

@export_group("Payout")
@export var payout_type: Payout = Payout.NONE
## What a single one of these pays when it lands. Bonuses for matching symbols
## are decided by the spin logic, not stored here.
@export var payout_amount: int = 0

## Only the trinket system sets this: which trinket slot this icon belongs to
## (0 = the first slot...), or -1 for an ordinary symbol. Not shown in the Inspector.
var trinket_slot: int = -1


func _to_string() -> String:
	return display_name

class_name TrinketCatalog
extends Resource
## One file that holds EVERY trinket in the game. Open it in the Inspector to edit
## the numbers of all trinkets in one place (each entry is a collapsible block),
## and add a new trinket with "Add Element" and picking its kind.
##
## The game reads it from res://Trinkets/trinket_catalog.tres (see TrinketPool):
##   - the vending machine sells the trinkets that have a Shop Weight above 0
##   - the debug keys (Y, 1 to 7) use the matching trinkets of the catalog
## If the file isn't there, the built-in placeholder trinkets are used instead.

@export var trinkets: Array[TrinketData] = []


## The first trinket of a kind (a BonusAmmo, an ExplosiveRounds...), or null.
func first_of(kind: GDScript) -> TrinketData:
	for trinket in trinkets:
		if trinket != null and trinket.get_script() == kind:
			return trinket
	return null


## The trinkets the vending machine may sell: the ones with a Shop Weight above 0.
func shop_trinkets() -> Array[TrinketData]:
	var result: Array[TrinketData] = []
	for trinket in trinkets:
		if trinket != null and trinket.shop_weight > 0.0:
			result.append(trinket)
	return result

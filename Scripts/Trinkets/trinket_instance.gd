class_name TrinketInstance
extends RefCounted
## One trinket the player owns: the kind (TrinketData) plus how many charges it has
## left. Two trinkets of the same kind each keep their own charges.

var data: TrinketData
var charges: int = 0


func _init(trinket_data: TrinketData) -> void:
	data = trinket_data
	charges = trinket_data.max_charges


func is_burnt() -> bool:
	return charges <= 0

class_name TrinketSlotData
extends Resource
## One trinket slot on the turret: its colour and how often its icon shows up on
## the slot machine's reels while a trinket sits in it. Later the colours become
## symbols (hearts, diamonds...): that is just a new name, colour and Icon here.
##
## The TrinketLoadout makes a red and a blue one by itself when its Slot Data list
## is empty, so you only need these files when you want to change the slots.

@export var display_name: String = "Red"
## The colour of the icon on the reels and of the trinket's socket on the turret.
@export var color: Color = Color(0.9, 0.15, 0.15)
## Optional picture for the icon. The reels use the colour until there is art.
@export var icon: Texture2D

@export_group("Reels")
## How likely this slot's icon is on a reel, compared with the other symbols (the
## same kind of weight as on the symbol files). With the other symbols adding up
## to 100, a weight of 11 means about 10% of each reel. Equipping a trinket adds
## this on top, so every other symbol lands a little less often.
@export_range(0.0, 100.0, 0.1, "or_greater") var icon_weight: float = 10.0

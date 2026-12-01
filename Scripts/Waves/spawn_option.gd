class_name SpawnOption
extends Resource
## One kind of enemy the wave generator may pick from, and what it costs.
## Every wave gets a budget of "difficulty points"; each enemy it spawns spends
## its Cost from that budget. A tough enemy costs more, so a wave of the same
## budget has fewer of them. Add one of these per enemy type to the generator.

## The enemy's scene (for example enemy.tscn). Its root must use enemy.gd.
@export var enemy_scene: PackedScene
## Difficulty points this enemy spends from the wave's budget. The starter
## zombie is 1; a tougher enemy might be 3 or 5.
@export_range(0.1, 100.0, 0.1, "or_greater") var cost: float = 1.0
## The first wave this enemy can show up in.
@export_range(1, 999, 1, "or_greater") var first_wave: int = 1
## How likely it is to be picked compared to the others (2 = twice as often as 1).
@export_range(0.0, 100.0, 0.1, "or_greater") var weight: float = 1.0

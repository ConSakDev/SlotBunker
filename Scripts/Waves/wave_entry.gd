class_name WaveEntry
extends Resource
## One kind of enemy inside a wave, and how many of them come.
## A wave is a list of these, so a wave can mix several enemy types.

## The enemy's scene (for example enemy.tscn). Its root must use enemy.gd.
@export var enemy_scene: PackedScene
@export_range(1, 100, 1, "or_greater") var count: int = 3

class_name WaveData
extends Resource
## One wave of enemies: what comes and how quickly. Saved as its own .tres file
## (wave_01.tres, wave_02.tres...) and listed, in order, on the WaveSpawner.

## What spawns in this wave. Each entry is one enemy type with a count.
@export var entries: Array[WaveEntry] = []
## Seconds between one enemy appearing and the next.
@export_range(0.1, 30.0, 0.1, "or_greater") var spawn_interval: float = 2.5
## How many enemies appear at the same moment each time the timer runs out.
## Later waves use bigger groups so the hallway fills up faster.
@export_range(1, 20, 1, "or_greater") var spawn_batch: int = 1
## Multiplies every enemy's health in this wave (1.5 = 50% tougher).
@export_range(0.1, 20.0, 0.05, "or_greater") var health_multiplier: float = 1.0

@export_group("Hordes")
## Chance, each time the spawn timer runs out, that a horde appears instead of the
## usual batch: a random number of enemies, all at the same moment (0.3 = about
## three spawns in ten). 0 turns hordes off.
@export_range(0.0, 1.0, 0.01) var horde_chance: float = 0.3
## The smallest and biggest horde. Each one is a random size in between, and never
## bigger than what is left of the wave.
@export_range(1, 50, 1, "or_greater") var horde_min: int = 1
@export_range(1, 50, 1, "or_greater") var horde_max: int = 6


## How many enemies the whole wave contains.
func total_enemies() -> int:
	var total := 0
	for entry in entries:
		if entry != null:
			total += entry.count
	return total

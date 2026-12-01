class_name WaveGenerator
extends Resource
## Builds endless waves that keep getting bigger and faster, so the player always
## has more coming than the last time. Give the spawner one of these and it uses
## it once its hand-made Waves list runs out (or from the very start, if you leave
## the list empty).
##
## How a wave is made:
##   1. It gets a BUDGET of difficulty points that grows every wave.
##   2. The generator keeps picking enemies from the Options list (only the ones
##      unlocked by that wave) and spends each one's Cost, until the budget is gone.
##   3. Later waves also spawn faster, in small groups, and with tougher enemies.
##
## Budget for wave N  =  Start Budget + Linear Growth x (N-1) + Quadratic Growth x (N-1)^2
## The quadratic part is what makes late waves ramp up hard. In the Inspector,
## press L while the game runs to print a table of the first waves, so you can tune
## the numbers without playing through them.

## The enemy types it can pick from. Add a second type later by adding another option.
@export var options: Array[SpawnOption] = []

@export_group("Difficulty")
## Points to spend on wave 1. With the starter zombie costing 1, that's 3 zombies.
@export var start_budget: float = 3.0
## Points added to the budget each wave, in a straight line.
@export var linear_growth: float = 1.0
## Extra points that grow faster every wave. Raise it for a steeper late game.
@export var quadratic_growth: float = 0.06
## Each wave's budget is randomly a bit above or below, so waves aren't identical (0.1 = 10%).
@export_range(0.0, 0.5, 0.01) var variance: float = 0.1
## No wave ever has more enemies than this, whatever the budget.
@export_range(1, 1000, 1, "or_greater") var max_enemies: int = 150

@export_group("Pacing")
## Seconds between spawns in wave 1.
@export var start_spawn_interval: float = 2.5
## Each wave the gap between spawns is multiplied by this (0.93 = 7% faster each wave).
@export_range(0.5, 1.0, 0.005) var interval_decay: float = 0.93
## The gap never gets shorter than this.
@export var min_spawn_interval: float = 0.5
## Every this many waves, one more enemy appears at a time (a small group
## instead of one by one).
@export_range(1, 100, 1, "or_greater") var batch_every: int = 8

@export_group("Toughness")
## Enemies get this much more health every wave (0.04 = +4% per wave). 0 turns it off.
@export var health_growth: float = 0.04

@export_group("Hordes")
## Chance, each time the spawn timer runs out, that a horde appears instead of the
## usual batch: a random number of enemies, all at the same moment.
@export_range(0.0, 1.0, 0.01) var horde_chance: float = 0.3
## The smallest and biggest horde. Each one is a random size in between, and never
## bigger than what is left of the wave.
@export_range(1, 50, 1, "or_greater") var horde_min_size: int = 1
@export_range(1, 50, 1, "or_greater") var horde_max_size: int = 6


## The budget of difficulty points for a wave (1 = the first), before the random variance.
func get_budget(wave_number: int) -> float:
	var n := maxi(wave_number - 1, 0)
	return start_budget + linear_growth * n + quadratic_growth * n * n


## Builds the wave with this number (1 = the first).
func generate(wave_number: int) -> WaveData:
	var wave := WaveData.new()
	var n := maxi(wave_number - 1, 0)

	wave.spawn_interval = maxf(start_spawn_interval * pow(interval_decay, n), min_spawn_interval)
	wave.spawn_batch = 1 + floori(float(n) / float(maxi(batch_every, 1)))
	wave.health_multiplier = 1.0 + health_growth * n
	wave.horde_chance = horde_chance
	wave.horde_min = horde_min_size
	wave.horde_max = horde_max_size

	var available := _unlocked(wave_number)
	if available.is_empty():
		push_warning("WaveGenerator has no enemy options for wave %d. Add a SpawnOption with an Enemy Scene." % wave_number)
		return wave

	var budget := get_budget(wave_number) * randf_range(1.0 - variance, 1.0 + variance)
	var counts: Dictionary = {}  # SpawnOption -> how many of it
	var total := 0
	var spent := 0.0
	while total < max_enemies:
		var pick := _pick(available, budget - spent)
		if pick == null:
			break  # nothing left that the budget can pay for
		counts[pick] = int(counts.get(pick, 0)) + 1
		spent += pick.cost
		total += 1

	if total == 0:
		# The budget was too small for anything: send one of the cheapest enemy so the wave isn't empty.
		counts[_cheapest(available)] = 1

	for key in counts:
		var option := key as SpawnOption
		var entry := WaveEntry.new()
		entry.enemy_scene = option.enemy_scene
		entry.count = counts[option]
		wave.entries.append(entry)
	return wave


## Prints the first waves as a table (the spawner calls this when you press L),
## so you can see how fast the difficulty climbs. The numbers change a little each
## time because of the random variance.
func print_table(wave_count: int = 30) -> void:
	print("--- Wave table (budget points, enemies, gap between spawns, spawned at once, enemy health, horde chance and size) ---")
	for number in range(1, wave_count + 1):
		var wave := generate(number)
		print("Wave %3d | budget %6.1f | %3d enemies | every %.2f s | %d at once | health x%.2f | horde %2d%% of spawns, %d-%d enemies" % [
				number, get_budget(number), wave.total_enemies(),
				wave.spawn_interval, wave.spawn_batch, wave.health_multiplier,
				roundi(wave.horde_chance * 100.0), wave.horde_min, wave.horde_max])


# --- Helpers ---------------------------------------------------------------

## The options that can appear in this wave.
func _unlocked(wave_number: int) -> Array[SpawnOption]:
	var result: Array[SpawnOption] = []
	for option in options:
		if option != null and option.enemy_scene != null and option.first_wave <= wave_number:
			result.append(option)
	return result


## Picks one affordable option at random, favouring the ones with more weight.
## Returns null if none of them fits in what's left of the budget.
func _pick(available: Array[SpawnOption], remaining: float) -> SpawnOption:
	var total_weight := 0.0
	for option in available:
		if option.cost <= remaining:
			total_weight += option.weight
	if total_weight <= 0.0:
		return null

	var roll := randf() * total_weight
	var last: SpawnOption = null
	for option in available:
		if option.cost > remaining:
			continue
		last = option
		roll -= option.weight
		if roll <= 0.0:
			return option
	return last  # only reached through rounding; the last affordable one is fine


func _cheapest(available: Array[SpawnOption]) -> SpawnOption:
	var best: SpawnOption = available[0]
	for option in available:
		if option.cost < best.cost:
			best = option
	return best

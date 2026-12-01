class_name WaveSpawner
extends Node
## Sends waves of enemies down the hallway, one wave after another. Enemies
## appear at the far end of the hallway at random spots across its width.
##
## A wave is cleared when every enemy in it is dead. Other systems (payouts,
## the style system, the Prep phase) just listen to the signals below.
##
## Add it as a plain Node in the level. Enemies are added as its children.

signal wave_started(wave_number: int, wave: WaveData)
signal wave_cleared(wave_number: int)
## The Waves list ran out and there is no Generator to make more.
signal all_waves_cleared
signal enemy_spawned(enemy: Enemy)
## `count` enemies (2 or more) just appeared at the same moment.
signal horde_spawned(count: int)
## Relays every enemy death, so rewards and the style system have one place to listen.
signal enemy_killed(enemy: Enemy, zone: Enemy.Zone, hit: Dictionary)

## The hallway the enemies spawn in and walk down.
@export var hallway: Hallway
## Hand-made waves, in the order they come. Good for a gentle opening or special waves.
@export var waves: Array[WaveData] = []
## Makes endless, ever-growing waves once the list above runs out. Leave the list
## empty to let it make every wave from the very first. Leave this empty too and
## the game stops after the last wave in the list.
@export var generator: WaveGenerator

@export_group("Timing")
## Starts the first wave by itself, then each next wave after the previous one
## is cleared. Ignored (and not needed) when a RunFlow node is in the level: it
## starts the waves from the lever and handles the pauses between stages.
@export var auto_start: bool = true
## Seconds before the first wave, so you have time to spin for bullets.
@export var start_delay: float = 15.0
@export var time_between_waves: float = 5.0

@export_group("Hordes")
## When several enemies appear at once, each starts at its own spot across the
## hallway, and also up to this many metres further back along it, so they don't
## spawn inside each other. 0 puts them all on the very end of the hallway.
@export var horde_depth: float = 1.5

## Prints what the spawner is doing to the Output panel.
@export var debug_prints: bool = true

## Which wave is current (1 = the first). 0 means none has started yet.
var wave_number: int = 0
var enemies_alive: int = 0
var is_wave_active: bool = false

var _current_wave: WaveData
var _fallback_generator: WaveGenerator
var _queue: Array[PackedScene] = []
var _spawn_clock: float = 0.0
var _total_spawned: int = 0


func _ready() -> void:
	if hallway == null:
		push_error("WaveSpawner needs a Hallway. Assign it in the Inspector.")
		return
	if waves.is_empty() and generator == null:
		push_warning("WaveSpawner has no waves. Add WaveData files to its Waves list, or assign a Generator.")

	if debug_prints:
		print("WaveSpawner ready: %d hand-made wave(s), generator %s, hallway '%s'" % [
				waves.size(), "on" if generator != null else "off", hallway.name])

	if _is_conducted():
		if debug_prints:
			print("WaveSpawner: a RunFlow is in the level, so waves start from the lever (Auto Start and Start Delay are ignored).")
	elif auto_start:
		if debug_prints:
			print("WaveSpawner: wave 1 starts in %.0f seconds" % start_delay)
		get_tree().create_timer(start_delay).timeout.connect(start_next_wave)


func _process(delta: float) -> void:
	if _queue.is_empty():
		return

	_spawn_clock -= delta
	if _spawn_clock <= 0.0:
		_spawn_clock = _current_wave.spawn_interval
		_spawn_group()


func _unhandled_input(event: InputEvent) -> void:
	# Debug (editor builds only): L prints a table of the generator's first waves.
	if not OS.is_debug_build() or generator == null:
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_L:
		generator.print_table()


## Starts the next wave: the next one in the Waves list, then generated ones.
## Does nothing while a wave is still going.
func start_next_wave() -> void:
	if hallway == null:
		push_error("WaveSpawner can't start wave %d: its Hallway slot is empty." % (wave_number + 1))
		return
	if GameState.is_game_over:
		print("WaveSpawner: wave %d not started because the game is over." % (wave_number + 1))
		return
	if is_wave_active:
		print("WaveSpawner: start_next_wave ignored, wave %d is still going (%d alive, %d still to spawn)." % [
				wave_number, enemies_alive, _queue.size()])
		return

	var next_wave: WaveData
	if wave_number < waves.size():
		next_wave = waves[wave_number]
		if next_wave == null:
			push_error("Wave %d can't start: slot %d of the Waves list is empty. Drag a WaveData file into it, or remove the slot." % [wave_number + 1, wave_number])
			return
	else:
		var maker := _get_generator()
		if maker != null:
			next_wave = maker.generate(wave_number + 1)
		else:
			print("All waves cleared! There are no more hand-made waves and no enemy to build more from. Add a WaveData with an enemy to the Waves list, or drag wave_generator.tres into the Generator slot.")
			all_waves_cleared.emit()
			return

	_current_wave = next_wave
	wave_number += 1

	_queue.clear()
	for entry in _current_wave.entries:
		if entry == null or entry.enemy_scene == null:
			push_warning("Wave %d has an entry with no Enemy Scene." % wave_number)
			continue
		for i in entry.count:
			_queue.append(entry.enemy_scene)

	if _queue.is_empty():
		push_error("Wave %d came out with no enemies, so the waves stop here. If it came from the generator, open wave_generator.tres and check that Options has a SpawnOption with an Enemy Scene, and that the file is saved (Ctrl+S)." % wave_number)
		return

	_queue.shuffle()  # mixed waves come in a random order
	_spawn_clock = 0.0  # the first enemy appears right away
	is_wave_active = true
	print("Wave %d started: %d enemies (every %.2f s, health x%.2f, %d%% chance of %d-%d at once)" % [
			wave_number, _queue.size(), _current_wave.spawn_interval,
			_current_wave.health_multiplier, roundi(_current_wave.horde_chance * 100.0),
			_current_wave.horde_min, _current_wave.horde_max])
	wave_started.emit(wave_number, _current_wave)


## Sends out whatever the spawn timer is due. Usually that is the wave's spawn
## batch (one enemy), but each time there's a chance it is a horde instead: a
## random number of enemies, from Horde Min to Horde Max, all appearing at once.
## It never sends more than what is left of the wave.
func _spawn_group() -> void:
	var count := _current_wave.spawn_batch
	if randf() < _current_wave.horde_chance:
		var smallest := mini(_current_wave.horde_min, _current_wave.horde_max)
		var biggest := maxi(_current_wave.horde_min, _current_wave.horde_max)
		count = maxi(count, randi_range(smallest, biggest))
	count = mini(count, _queue.size())
	if count <= 0:
		return

	for i in count:
		_spawn_enemy(_queue.pop_back(), count > 1)

	if count > 1:
		if debug_prints:
			print("%d enemies spawned at once (%d left in the wave)" % [count, _queue.size()])
		horde_spawned.emit(count)


## `stagger` pushes the enemy a random distance back along the hallway, used when
## several spawn together so they don't stand inside each other.
func _spawn_enemy(scene: PackedScene, stagger: bool = false) -> void:
	var enemy := scene.instantiate() as Enemy
	if enemy == null:
		push_error("The enemy scene's root node must use enemy.gd.")
		_check_wave_cleared()
		return

	_total_spawned += 1
	enemy.name = "Enemy%d" % _total_spawned
	enemy.hallway = hallway  # set before adding it, so its _ready can use the hallway
	enemy.max_health *= _current_wave.health_multiplier  # later waves are tougher
	add_child(enemy)

	var half := enemy.lane_half_width()
	var lane := Vector2(randf_range(-half, half), hallway.length)
	if stagger:
		lane.y -= randf_range(0.0, horde_depth)
	enemy.place_at(lane)

	if debug_prints:
		print("Spawned %s at %s" % [enemy.name, enemy.global_position])

	enemy.died.connect(_on_enemy_died)
	enemies_alive += 1
	enemy_spawned.emit(enemy)


## True when a RunFlow is in the level. It decides when each wave starts (the lever,
## the pauses between stages), so the spawner doesn't start waves by itself.
func _is_conducted() -> bool:
	return get_tree().get_first_node_in_group("run_flow") != null


## Enemies still to deal with in this wave: the ones alive plus the ones that
## haven't spawned yet.
func enemies_remaining() -> int:
	return enemies_alive + _queue.size()


func _on_enemy_died(enemy: Enemy, zone: Enemy.Zone, hit: Dictionary) -> void:
	enemies_alive -= 1
	enemy_killed.emit(enemy, zone, hit)
	_check_wave_cleared()


func _check_wave_cleared() -> void:
	if not is_wave_active or not _queue.is_empty() or enemies_alive > 0:
		return

	is_wave_active = false
	print("Wave %d cleared!" % wave_number)
	wave_cleared.emit(wave_number)

	if _is_conducted():
		return  # the RunFlow decides what comes next

	if auto_start:
		if debug_prints:
			print("WaveSpawner: wave %d starts in %.0f seconds" % [wave_number + 1, time_between_waves])
		get_tree().create_timer(time_between_waves).timeout.connect(start_next_wave)
	elif debug_prints:
		print("WaveSpawner: Auto Start is off, so the next wave won't begin until start_next_wave() is called.")


## The generator that makes waves once the hand-made list runs out. If none is
## assigned, one is made on the spot from the enemy types used in the Waves list,
## so the waves keep coming without any setup. Returns null if there is no enemy
## to build from.
func _get_generator() -> WaveGenerator:
	if generator != null:
		return generator
	if _fallback_generator == null:
		_fallback_generator = WaveGenerator.new()
		var seen: Array[PackedScene] = []
		for wave in waves:
			if wave == null:
				continue
			for entry in wave.entries:
				if entry == null or entry.enemy_scene == null or seen.has(entry.enemy_scene):
					continue
				seen.append(entry.enemy_scene)
				var option := SpawnOption.new()
				option.enemy_scene = entry.enemy_scene
				_fallback_generator.options.append(option)
		if not _fallback_generator.options.is_empty():
			print("WaveSpawner: no Generator assigned, so wave %d onwards is built from the %d enemy type(s) in your Waves list. Assign wave_generator.tres to the Generator slot to tune it." % [
					wave_number + 1, _fallback_generator.options.size()])
	if _fallback_generator.options.is_empty():
		return null
	return _fallback_generator

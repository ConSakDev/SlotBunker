class_name BloodSystem
extends Node
## Turns kills into blood, and blood into coins. Whenever the wave spawner
## reports a kill, drops of blood spill from the dead enemy, run across the
## floor and fall into the nearest drain (BloodDrain nodes). Each drop that
## lands fills the blood coin bar; a full bar turns into a coin (GameState).
##
## How the enemy died decides how much blood it gives, so this is also the first
## taste of the style system: a headshot is worth more than a body shot.
## Rounds trinkets (Serrated, Slayer) can multiply a kill's blood: the bonus
## travels in the hit dictionary as "blood_mult" (1.0 when there is none).
##
## Add it as a plain Node in the level and assign the WaveSpawner. If there are
## no drains in the level, the blood goes straight into the bar.

## Found by name (WaveSpawner) in the level if left empty.
@export var spawner: WaveSpawner

@export_group("Blood per kill")
@export var body_kill_blood: float = 25.0
@export var head_kill_blood: float = 40.0

@export_group("Drops")
@export_range(1, 30, 1) var drops_per_kill: int = 8
## How fast a drop slides toward the drain, in metres per second.
@export var drop_speed: float = 3.0
## Size of a drop, in metres.
@export var drop_size: float = 0.12
## How far around the body the drops start.
@export var start_spread: float = 0.35
@export var drop_color: Color = Color(0.55, 0.02, 0.03)

## Prints each kill and where its blood goes to the Output panel.
@export var debug_prints: bool = true

var _drop_mesh: SphereMesh
var _drop_material: StandardMaterial3D


func _ready() -> void:
	if spawner == null and owner != null:
		spawner = owner.find_child("WaveSpawner", true, false) as WaveSpawner
	if spawner == null:
		push_error("BloodSystem needs the WaveSpawner. Assign it in the Inspector.")
		return

	_drop_mesh = SphereMesh.new()
	_drop_mesh.radius = drop_size * 0.5
	_drop_mesh.height = drop_size * 0.6  # a squashed sphere, like a blob on the floor
	_drop_mesh.radial_segments = 10
	_drop_mesh.rings = 5

	_drop_material = StandardMaterial3D.new()
	_drop_material.albedo_color = drop_color
	_drop_material.roughness = 0.25
	_drop_material.emission_enabled = true
	_drop_material.emission = drop_color
	_drop_material.emission_energy_multiplier = 0.3

	spawner.enemy_killed.connect(_on_enemy_killed)


func _on_enemy_killed(enemy: Enemy, zone: Enemy.Zone, hit: Dictionary) -> void:
	var amount := head_kill_blood if zone == Enemy.Zone.HEAD else body_kill_blood
	var bonus := float(hit.get("blood_mult", 1.0))  # Serrated / Slayer rounds
	amount *= bonus
	var origin := enemy.global_position
	var drain := _nearest_drain(origin)

	if debug_prints:
		print("Blood: %s died (%s shot) -> %.0f blood%s" % [
				enemy.name, Enemy.Zone.keys()[zone], amount,
				"  (x%.1f bonus)" % bonus if not is_equal_approx(bonus, 1.0) else ""])

	if drain == null:
		if debug_prints:
			print("Blood: no BloodDrain in the level, so the blood goes straight into the bar")
		GameState.add_blood(amount)
		return

	_spill(origin, amount, drain)


## Sends a kill's blood as several drops toward the drain.
func _spill(origin: Vector3, amount: float, drain: BloodDrain) -> void:
	var per_drop := amount / float(drops_per_kill)
	var finish_base := drain.global_position + Vector3(0.0, 0.04, 0.0)

	for i in drops_per_kill:
		var start := origin + Vector3(
				randf_range(-start_spread, start_spread), 0.05,
				randf_range(-start_spread, start_spread))
		var finish := finish_base + Vector3(randf_range(-0.08, 0.08), 0.0, randf_range(-0.08, 0.08))

		var drop := MeshInstance3D.new()
		drop.mesh = _drop_mesh
		drop.material_override = _drop_material
		drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(drop)
		drop.global_position = start

		var duration := maxf(start.distance_to(finish) / drop_speed, 0.15) * randf_range(0.85, 1.15)
		var phase := randf() * TAU

		var tween := drop.create_tween()
		tween.tween_interval(randf_range(0.0, 0.5))  # the drops don't all leave at once
		tween.tween_method(_move_drop.bind(drop, start, finish, phase), 0.0, 1.0, duration) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_callback(_on_drop_arrived.bind(drop, drain, per_drop))


## Slides a drop along the floor with a little side-to-side wobble.
## `t` goes from 0 (start) to 1 (at the drain). The bound arguments come after it.
func _move_drop(t: float, drop: Node3D, start: Vector3, finish: Vector3, phase: float) -> void:
	var along := finish - start
	var side := Vector3(-along.z, 0.0, along.x).normalized()
	var wobble := sin(t * TAU * 1.5 + phase) * 0.08 * (1.0 - t)
	drop.global_position = start.lerp(finish, t) + side * wobble
	drop.scale = Vector3.ONE * lerpf(1.0, 0.4, t)


func _on_drop_arrived(drop: Node3D, drain: BloodDrain, amount: float) -> void:
	GameState.add_blood(amount)
	if is_instance_valid(drain):
		drain.receive_blood()
	drop.queue_free()


func _nearest_drain(from: Vector3) -> BloodDrain:
	var best: BloodDrain = null
	var best_distance := INF
	for node in get_tree().get_nodes_in_group("blood_drain"):
		var drain := node as BloodDrain
		if drain == null:
			continue
		var distance := drain.global_position.distance_squared_to(from)
		if distance < best_distance:
			best_distance = distance
			best = drain
	return best

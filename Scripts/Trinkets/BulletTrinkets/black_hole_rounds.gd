class_name BlackHoleRounds
extends RoundsTrinket
## Each of the next bullets opens a black hole where it lands. For a few seconds it
## pulls EVERY enemy in the hallway toward its centre. An enemy that reaches the
## centre explodes: it dies, or, if it is an elite, takes a share of its max health.

const HOLE_COLOR := Color(0.6, 0.2, 1.0)

@export_group("Black Hole")
## Seconds the black hole lasts.
@export_range(0.1, 30.0, 0.1, "or_greater") var duration: float = 3.0
## How fast it drags enemies toward its centre, in metres per second.
@export_range(0.1, 50.0, 0.1, "or_greater") var pull_speed: float = 3.0
## An enemy this close to the centre (metres) explodes.
@export_range(0.05, 5.0, 0.05, "or_greater") var kill_radius: float = 0.5
## An elite that reaches the centre takes this share of its max health (0.25 = 25%).
@export_range(0.0, 1.0, 0.01) var elite_percent: float = 0.25


## The placeholder numbers of this trinket. NOT run when the game loads a saved
## trinket (a saved file must keep exactly what you set, even when it equals a
## default): only used when a trinket is made in code with no catalog file.
func use_placeholder_values() -> void:
	display_name = "Black Hole Rounds"
	bullet_counts = PackedInt32Array([1, 2, 3])
	max_charges = 3  # PLACEHOLDER: not decided yet
	shop_weight = 0.0


func after_hit(h: ShotHit) -> void:
	var hole := BlackHole.new()
	hole.data = self
	hole.shot = h.shot
	hole.effects = h.effects
	h.effects.scene().add_child(hole)
	hole.global_position = Vector3(h.point.x, h.effects.floor_y(h.point.y), h.point.z)


## An enemy reached the centre of a black hole (called by the BlackHole): it explodes.
## A normal enemy dies; an elite takes a percentage of its max health instead.
func kill_enemy(enemy: Enemy, shot: ShotInfo, effects: ShotEffects) -> void:
	if enemy == null or not is_instance_valid(enemy) or enemy.is_dead:
		return
	var amount := enemy.max_health
	if enemy.is_elite:
		amount = enemy.max_health * elite_percent

	var event := {
		"position": enemy.global_position,
		"shot": shot,
		"source": "hole",
		"blood_mult": effects.blood_multiplier(shot, Enemy.Zone.BODY, false),
	}
	effects.spawn_burst(enemy.global_position + Vector3(0.0, 0.9, 0.0), 1.0, HOLE_COLOR)
	enemy.take_damage(amount, Enemy.Zone.BODY, event)


func _default_text() -> String:
	return "next %s: black holes" % counts_text()

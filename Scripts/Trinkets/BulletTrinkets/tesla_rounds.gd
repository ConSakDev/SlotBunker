class_name TeslaRounds
extends RoundsTrinket
## The next bullets send lightning from the enemy they hit to the CLOSEST enemy it
## hasn't hit yet, and on from there. There is no range: it keeps jumping. Every enemy
## is hit at most once. Each jump does a fixed amount less damage than the one before
## and the lightning dies when it reaches 0 (or when no enemy is left to hit), so a
## stronger first hit (a weakspot hit, a boost) makes more jumps.
##
## Every ricochet is a full hit: the other loaded rounds apply to it too (unless they
## are set not to apply to ricochets).

@export_group("Tesla")
## Each ricochet does this much less damage than the one before.
@export_range(0.1, 100.0, 0.1, "or_greater") var arc_damage_loss: float = 2.0
## Seconds between ricochets (only so you can see them jump).
@export_range(0.0, 1.0, 0.01, "or_greater") var arc_delay: float = 0.06


## The placeholder numbers of this trinket. NOT run when the game loads a saved
## trinket (a saved file must keep exactly what you set, even when it equals a
## default): only used when a trinket is made in code with no catalog file.
func use_placeholder_values() -> void:
	display_name = "Tesla Rounds"
	bullet_counts = PackedInt32Array([5, 10, 15])
	max_charges = 3  # PLACEHOLDER: not decided yet
	shop_weight = 0.0


func on_impact(h: ShotHit) -> void:
	if h.target == null:
		return
	var already_hit: Array = [h.target]
	_jump(h.effects, h.point, already_hit, h.damage - arc_damage_loss, h.shot)


## One jump of the lightning. It goes to the closest enemy (to where it is now) that it
## hasn't hit yet, hits it with `arc_damage`, then jumps again with the damage reduced
## by a fixed amount. It stops when the damage reaches 0 or no enemy is left to hit.
func _jump(effects: ShotEffects, origin: Vector3, already_hit: Array, arc_damage: float,
		shot: ShotInfo) -> void:
	if arc_damage <= 0.0 or not is_instance_valid(effects):
		return

	var next: Enemy = effects.nearest_enemy(origin, already_hit)
	if next == null:
		return
	already_hit.append(next)

	var landing := next.global_position + Vector3(0.0, 0.9, 0.0)
	effects.spawn_bolt(origin, landing)
	effects.hit_event(next, landing, Enemy.Zone.BODY, arc_damage, {}, shot, true)

	var next_damage := arc_damage - arc_damage_loss
	if next_damage > 0.0:
		effects.get_tree().create_timer(arc_delay).timeout.connect(
				_jump.bind(effects, landing, already_hit, next_damage, shot))


func _default_text() -> String:
	return "next %s: chain lightning" % counts_text()

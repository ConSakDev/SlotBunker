class_name GlueRounds
extends RoundsTrinket
## Each of the next bullets leaves a puddle of glue on the floor where it lands.
## Enemies standing in it are slowed. The puddle dissipates after a few seconds.

@export_group("Glue")
## How much slower enemies walk in the puddle: 0.5 = 50% slower.
@export_range(0.0, 1.0, 0.05) var glue_slow: float = 0.5
## Puddle radius in metres.
@export_range(0.1, 20.0, 0.1, "or_greater") var glue_radius: float = 1.0
## Seconds before the puddle dissipates.
@export_range(0.1, 60.0, 0.1, "or_greater") var glue_lifetime: float = 5.0


## The placeholder numbers of this trinket. NOT run when the game loads a saved
## trinket (a saved file must keep exactly what you set, even when it equals a
## default): only used when a trinket is made in code with no catalog file.
func use_placeholder_values() -> void:
	display_name = "Glue Rounds"
	bullet_counts = PackedInt32Array([3, 5, 10])
	max_charges = 3  # PLACEHOLDER: not decided yet
	shop_weight = 0.0


func after_hit(h: ShotHit) -> void:
	var puddle := GluePuddle.new()
	puddle.slow_strength = glue_slow
	puddle.radius = glue_radius
	puddle.lifetime = glue_lifetime
	h.effects.scene().add_child(puddle)
	puddle.global_position = Vector3(h.point.x, h.effects.floor_y(h.point.y), h.point.z)


func _default_text() -> String:
	return "next %s: glue puddles" % counts_text()

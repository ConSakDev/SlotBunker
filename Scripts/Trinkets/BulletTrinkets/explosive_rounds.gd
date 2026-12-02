class_name ExplosiveRounds
extends RoundsTrinket
## The next bullets explode where they land. The blast hits every enemy in the radius,
## the enemy that was hit included, for a share of the hit's damage (after every
## other multiplier).

@export_group("Explosive")
## Blast radius in metres, measured along the floor.
@export_range(0.1, 20.0, 0.1, "or_greater") var blast_radius: float = 1.5
## The blast does this share of the hit's damage (0.5 = 50%).
@export_range(0.0, 5.0, 0.05, "or_greater") var blast_damage_fraction: float = 0.5


## The placeholder numbers of this trinket. NOT run when the game loads a saved
## trinket (a saved file must keep exactly what you set, even when it equals a
## default): only used when a trinket is made in code with no catalog file.
func use_placeholder_values() -> void:
	display_name = "Explosive Rounds"
	bullet_counts = PackedInt32Array([5, 10, 15])
	max_charges = 3  # PLACEHOLDER: not decided yet
	shop_weight = 0.0  # not sold until the designer sets charges and price


## Anything this hit kills scatters its blood around, as far as the blast reaches (the
## BloodSystem reads "blood_scatter" from the hit). This is for the bullet's own hit; the
## blast's splash on other enemies carries the same mark (see ShotEffects.explode).
func modify_hit(h: ShotHit) -> void:
	h.event["blood_scatter"] = maxf(float(h.event.get("blood_scatter", 0.0)), blast_radius)


func after_hit(h: ShotHit) -> void:
	h.effects.explode(h.point, h.damage * blast_damage_fraction, blast_radius, h.shot, h.from_arc)


func _default_text() -> String:
	return "next %s: explosive" % counts_text()

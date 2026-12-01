class_name ShotHit
extends RefCounted
## One hit made by a bullet that carries rounds: its impact, or one Tesla ricochet.
## ShotEffects makes one and hands it to every loaded round's hooks (see
## rounds_trinket.gd), so the rounds can read what happened and change it.

## The ShotEffects node: use it for helpers (explode, spawn_burst, enemies_within...).
var effects: ShotEffects
## Everything the bullet carries.
var shot: ShotInfo
## The enemy that was hit, or null if the bullet hit a wall or the floor.
var target: Enemy = null
## Where it hit, in the world.
var point: Vector3 = Vector3.ZERO
var zone: Enemy.Zone = Enemy.Zone.BODY
## The damage of this hit, after every multiplier (weakspot, boosts). Rounds may change
## it in modify_hit.
var damage: float = 0.0
## The hit dictionary that travels with the damage (to the Enemy and on to the
## BloodSystem when it kills). "blood_mult" is in here.
var event: Dictionary = {}
## True for a Tesla ricochet, false for the bullet's own impact.
var from_arc: bool = false

## Set by Oil Rounds when this hit coated the enemy in oil (so it doesn't also ignite it).
var oil_applied: bool = false
## Set by Slayer Rounds: the hit kills the enemy whatever its health.
var kill_outright: bool = false


## True if a living enemy was hit.
func has_target() -> bool:
	return target != null and is_instance_valid(target) and not target.is_dead

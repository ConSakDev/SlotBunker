class_name Hitbox
extends AnimatableBody3D
## One shootable part of an enemy (head, body...). The turret's shot lands on
## this node, it passes the damage up to the Enemy along with which zone was
## hit, and applies this zone's damage multiplier on the way.
##
## Put it on an AnimatableBody3D inside an Enemy scene, with a CollisionShape3D
## as its child, and set Zone and Damage Multiplier in the Inspector.

@export var zone: Enemy.Zone = Enemy.Zone.BODY
## 1.0 = normal damage, 2.0 = double (headshots).
@export var damage_multiplier: float = 1.0

var _enemy: Enemy


func _ready() -> void:
	# Find the Enemy this part belongs to by walking up the tree.
	var node := get_parent()
	while node != null and not node is Enemy:
		node = node.get_parent()
	_enemy = node as Enemy

	if _enemy == null:
		push_error("Hitbox %s must be inside an Enemy." % name)


## The turret looks for a take_hit method on whatever it shot.
func take_hit(damage: float, hit: Dictionary) -> void:
	if _enemy != null:
		_enemy.take_damage(damage * damage_multiplier, zone, hit)

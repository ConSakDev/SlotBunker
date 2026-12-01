class_name Enemy
extends Node3D
## Base enemy. Walks down the hallway toward the door at its end, the way its
## Movement behavior decides (straight, stumbling...), then attacks the door.
## It has health and takes damage through its hit zones (see hitbox.gd).
##
## The turret shoots a Hitbox, the Hitbox tells this enemy which zone was hit,
## and this enemy decides what that means. Later systems (the wave spawner, the
## style system) just listen to the signals below.
##
## Expected scene layout (a plain Node3D root, nothing else needed):
##   Enemy (Node3D)                 <- this script
##   ├─ Body (AnimatableBody3D)     <- hitbox.gd, Zone = Body
##   │  ├─ CollisionShape3D
##   │  └─ MeshInstance3D
##   └─ Head (AnimatableBody3D)     <- hitbox.gd, Zone = Head, higher damage multiplier
##      ├─ CollisionShape3D
##      └─ MeshInstance3D
##
## The enemy faces -Z (like everything in Godot), so model it facing -Z.
## Its origin is at its feet.

enum Zone { BODY, HEAD }

## Emitted on every hit that connects, with how much damage it did after the zone multiplier.
signal damaged(amount: float, zone: Zone, hit: Dictionary)
## `zone` and `hit` describe the killing shot, which the style system will use.
signal died(enemy: Enemy, zone: Zone, hit: Dictionary)
## It got to the door at the end of the hallway and will now attack it.
signal reached_door(enemy: Enemy)

@export var max_health: float = 30.0
## How fast it advances toward the door, in metres per second. Movement
## behaviors may speed it up or slow it down from moment to moment.
@export var move_speed: float = 1.0
## Prints hits and arrivals to the Output panel.
@export var debug_prints: bool = true

@export_group("Hallway")
## The hallway it walks down. The spawner will set this; for a hand-placed enemy
## assign it in the Inspector.
@export var hallway: Hallway
## How it moves. Leave empty to walk straight at the door. Each enemy gets its own copy.
@export var movement: MovementBehavior
## It stops this far before the door line.
@export_range(0.05, 5.0, 0.05, "or_greater") var stop_distance: float = 0.5
## It keeps this far from the hallway walls (about its body radius).
@export var wall_margin: float = 0.4
## How quickly it turns to face where it's heading.
@export var turn_speed: float = 6.0

@export_group("Attack")
## Damage dealt to the door each time it attacks.
@export var attack_damage: float = 5.0
## Seconds between attacks once it has reached the door.
@export var attack_interval: float = 1.0

var health: float = 0.0
var is_dead: bool = false
## Where it is in the hallway: x = sideways metres from the middle,
## y = metres left before the door.
var lane_position: Vector2 = Vector2.ZERO

var _arrived: bool = false
var _attack_clock: float = 0.0


func _ready() -> void:
	health = max_health

	if hallway == null:
		push_warning("%s has no Hallway, so it will stand still." % name)
		return

	lane_position = hallway.to_lane(global_position)
	# Every enemy needs its own copy, because behaviors keep their own state.
	if movement != null:
		movement = movement.duplicate() as MovementBehavior
	else:
		movement = MovementBehavior.new()

	_face_now(hallway.get_forward())


func _physics_process(delta: float) -> void:
	if is_dead or hallway == null:
		return

	if _arrived:
		_face(hallway.get_forward(), delta)
		_attack(delta)
	else:
		_walk(delta)


## Half the width it can actually use: the hallway minus a margin at each wall.
func lane_half_width() -> float:
	if hallway == null:
		return 0.0
	return maxf(hallway.width * 0.5 - wall_margin, 0.0)


## Puts the enemy at a spot in its hallway (see hallway.gd for lane positions).
## The spawner calls this right after adding the enemy to the scene.
func place_at(lane: Vector2) -> void:
	lane_position = lane
	global_position = hallway.from_lane(lane)
	_face_now(hallway.get_forward())


func _walk(delta: float) -> void:
	var motion := movement.get_motion(self, delta)

	var half := lane_half_width()
	lane_position.x = clampf(lane_position.x + motion.x * delta, -half, half)
	lane_position.y = clampf(lane_position.y - motion.y * delta, stop_distance, hallway.length)
	global_position = hallway.from_lane(lane_position)

	var heading := hallway.lane_to_world_direction(motion)
	if heading.length_squared() > 0.0001:
		_face(heading, delta)

	if lane_position.y <= stop_distance:
		_arrived = true
		if debug_prints:
			print("%s reached the door" % name)
		reached_door.emit(self)


func _attack(delta: float) -> void:
	_attack_clock += delta
	if _attack_clock < attack_interval:
		return
	_attack_clock = 0.0

	if hallway.door != null:
		hallway.door.take_damage(attack_damage)


## Turns smoothly to face a direction in the world (the model faces -Z).
func _face(world_direction: Vector3, delta: float) -> void:
	var yaw := atan2(-world_direction.x, -world_direction.z)
	var blend := 1.0 - exp(-turn_speed * delta)
	global_rotation = Vector3(0.0, lerp_angle(global_rotation.y, yaw, blend), 0.0)


func _face_now(world_direction: Vector3) -> void:
	global_rotation = Vector3(0.0, atan2(-world_direction.x, -world_direction.z), 0.0)


## Called by a Hitbox after it has applied its damage multiplier.
func take_damage(amount: float, zone: Zone, hit: Dictionary) -> void:
	if is_dead:
		return

	health -= amount
	if debug_prints:
		print("%s hit in the %s for %.0f (%.0f HP left)" % [
				name, Zone.keys()[zone], amount, maxf(health, 0.0)])
	damaged.emit(amount, zone, hit)

	if health <= 0.0:
		_die(zone, hit)


func _die(zone: Zone, hit: Dictionary) -> void:
	is_dead = true

	# Stop being a target while it plays out its death.
	for node in find_children("*", "AnimatableBody3D", true, false):
		(node as CollisionObject3D).collision_layer = 0

	if debug_prints:
		print("%s died (%s shot)" % [name, Zone.keys()[zone]])
	died.emit(self, zone, hit)

	# Placeholder death: shrink away, then disappear.
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector3.ZERO, 0.25)
	tween.finished.connect(queue_free)

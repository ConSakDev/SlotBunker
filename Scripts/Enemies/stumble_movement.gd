class_name StumbleMovement
extends MovementBehavior
## The zombie shuffle. The enemy moves in short "legs": for each one it picks
## a random sideways direction (left, straight or right) and a random forward
## speed, so it lurches toward the door in uneven diagonals. Near a wall it
## steers back toward the middle.

## Sideways speed during a leg, in metres per second.
@export var sway_speed: float = 0.8
## Each leg lasts a random time between these two values, in seconds.
@export var min_leg_time: float = 0.6
@export var max_leg_time: float = 1.8
## Forward speed during a leg, as a fraction of the enemy's Move Speed
## (a random value between these two).
@export var min_forward_scale: float = 0.4
@export var max_forward_scale: float = 1.2

var _time_left: float = 0.0
var _side: float = 0.0
var _forward_scale: float = 1.0


func get_motion(enemy: Enemy, delta: float) -> Vector2:
	_time_left -= delta
	if _time_left <= 0.0:
		_pick_next_leg(enemy)
	return Vector2(_side * sway_speed, enemy.move_speed * _forward_scale)


func _pick_next_leg(enemy: Enemy) -> void:
	_time_left = randf_range(min_leg_time, max_leg_time)
	_forward_scale = randf_range(min_forward_scale, max_forward_scale)
	_side = float(randi_range(-1, 1))  # -1 = left, 0 = straight on, 1 = right

	# Near a wall? Head back toward the middle instead.
	var limit := enemy.lane_half_width()
	if enemy.lane_position.x > limit * 0.7:
		_side = -1.0
	elif enemy.lane_position.x < -limit * 0.7:
		_side = 1.0

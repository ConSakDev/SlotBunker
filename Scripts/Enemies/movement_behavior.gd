class_name MovementBehavior
extends Resource
## Decides how an enemy moves down the hallway. This base version walks
## straight at the door. Other behaviors (stumbling, zig-zagging, charging...)
## extend this script and override get_motion().
##
## To give an enemy a behavior, set its Movement property in the Inspector
## (Movement > New StumbleMovement, for example). Each enemy gets its own copy
## of the behavior when it spawns, so behaviors can keep their own state.


## Called every physics frame. Returns how the enemy moves, in lane terms:
##   x = sideways metres per second (positive = toward the hallway's +X side)
##   y = forward metres per second, toward the door
## The enemy keeps itself inside the hallway walls, so behaviors don't have to.
func get_motion(enemy: Enemy, _delta: float) -> Vector2:
	return Vector2(0.0, enemy.move_speed)

class_name Crosshair
extends Control
## Dot crosshair in the middle of the screen. It grows and changes color
## while the player is looking at something they can interact with.
##
## Attach to a Control with its anchors preset set to Full Rect.

@export var idle_color: Color = Color(1.0, 1.0, 1.0, 0.8)
@export var hover_color: Color = Color(1.0, 0.85, 0.3, 1.0)
@export var idle_radius: float = 2.0
@export var hover_radius: float = 4.0

## Set by the player each time the thing under the crosshair changes.
var hovering: bool = false:
	set(value):
		if hovering == value:
			return
		hovering = value
		queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	var radius := hover_radius if hovering else idle_radius
	var color := hover_color if hovering else idle_color
	draw_circle(size / 2.0, radius, color)

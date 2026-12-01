extends CanvasLayer
## Full-screen "GAME OVER" overlay. When GameState says the run is lost it
## dims the screen, freezes the game and waits for R to restart the level.
##
## Add it as a plain CanvasLayer node anywhere in the level. It builds its own
## screen, so there is nothing else to set up.


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # keeps listening while the game is paused
	layer = 100
	visible = false
	_build_ui()
	GameState.game_over.connect(_on_game_over)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return

	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_R:
		_restart()


func _on_game_over() -> void:
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _restart() -> void:
	get_tree().paused = false
	GameState.reset_run()
	get_tree().reload_current_scene()


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.7)
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var label := Label.new()
	label.text = "GAME OVER\n\nPress R to restart"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 48)
	add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

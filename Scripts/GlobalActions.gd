extends Node

signal toggle_options_requested

func _input(event):
	# Quit the game when backspace is pressed
	if event.is_action_pressed("quit_game"):
		get_tree().quit()
	if event.is_action_pressed("ui_cancel"):
		emit_signal("toggle_options_requested")

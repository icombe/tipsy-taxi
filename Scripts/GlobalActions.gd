extends Node

signal toggle_options_requested
signal quit_requested

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("quit_game"):
		emit_signal("quit_requested")

	if event.is_action_pressed("ui_cancel"):
		emit_signal("toggle_options_requested")

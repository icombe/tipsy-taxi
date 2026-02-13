extends Node

signal toggle_options_requested
signal quit_requested

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process_input(true)
	set_process_unhandled_input(true)

func _unhandled_input(event):
	if event.is_action_pressed("quit_game"):
		emit_signal("quit_requested")

	if event.is_action_pressed("ui_cancel"):
		emit_signal("toggle_options_requested")

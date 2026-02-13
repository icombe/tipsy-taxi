extends CanvasLayer

signal start_requested
signal options_requested
signal quit_game_requested

func _on_start_button_pressed() -> void:
	emit_signal("start_requested")

func _on_options_button_pressed() -> void:
	emit_signal("options_requested")

func _on_quit_button_pressed() -> void:
	emit_signal("quit_game_requested")

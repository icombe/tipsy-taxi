extends Node

func _input(event):
	# Quit the game when esc is pressed
	if event.is_action_pressed("ui_cancel"):
		get_tree().quit()

extends Node

func _input(event):
	# Quit the game when backspace is pressed
	if event.is_action_pressed("quit_game"):
		get_tree().quit()

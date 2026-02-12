extends Node

@onready var title_screen: CanvasLayer = $TitleScreen
@onready var options_menu: CanvasLayer = $OptionsMenu

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass

# Title Screen Buttons
func _on_start_button_pressed() -> void:
	title_screen.hide()

func _on_options_button_pressed() -> void:
	title_screen.hide()
	options_menu.show()

func _on_quit_button_pressed() -> void:
	# Quit the game
	get_tree().quit()

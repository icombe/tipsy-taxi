extends Node

@onready var title_screen: CanvasLayer = $TitleScreen
@onready var options_menu: CanvasLayer = $OptionsMenu

var in_game: bool = false

func _ready():
	GlobalActions.toggle_options_requested.connect(_on_toggle_options)
	title_screen.visible = true
	options_menu.visible = false

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass

# Title Screen Buttons
func _on_start_button_pressed() -> void:
	title_screen.hide()
	in_game = true

func _on_options_button_pressed() -> void:
	title_screen.hide()
	options_menu.show()

func _on_quit_button_pressed() -> void:
	# Quit the game
	get_tree().quit()

# Options Menu Buttons
func _on_back_button_pressed() -> void:
	options_menu.hide()
	if in_game:
		get_tree().paused = false
	else:
		title_screen.show()

func _on_toggle_options():
	# Toggle the visibility of the options menu
	if not in_game:
		if title_screen.visible:
			title_screen.hide()
		else:
			title_screen.show()
	options_menu.visible = not options_menu.visible

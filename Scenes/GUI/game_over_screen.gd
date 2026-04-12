extends CanvasLayer

signal restart_requested
signal quit_to_menu_requested

@onready var score_label: Label = $Root/CenterContainer/VBoxContainer/Label
@onready var restart_button: TextureButton = $Root/CenterContainer/VBoxContainer/CenterContainer/HBoxContainer/RestartButton
@onready var quit_button: TextureButton = $Root/CenterContainer/VBoxContainer/CenterContainer/HBoxContainer/QuitButton

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

	if not restart_button.pressed.is_connected(_on_restart_button_pressed):
		restart_button.pressed.connect(_on_restart_button_pressed)
	if not quit_button.pressed.is_connected(_on_quit_button_pressed):
		quit_button.pressed.connect(_on_quit_button_pressed)


func show_with_score(final_score: int) -> void:
	set_final_score(final_score)
	visible = true


func hide_screen() -> void:
	visible = false


func set_final_score(final_score: int) -> void:
	var safe_score := maxi(final_score, 0)
	score_label.text = "Final Score: %06d" % safe_score


func _on_restart_button_pressed() -> void:
	emit_signal("restart_requested")


func _on_quit_button_pressed() -> void:
	emit_signal("quit_to_menu_requested")

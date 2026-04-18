extends CanvasLayer

signal restart_requested
signal quit_to_menu_requested

@export var fade_in_duration_seconds: float = 2.0

@onready var root_control: Control = $Root
@onready var score_label: Label = $Root/CenterContainer/VBoxContainer/Label
@onready var restart_button: TextureButton = $Root/CenterContainer/VBoxContainer/CenterContainer/HBoxContainer/RestartButton
@onready var quit_button: TextureButton = $Root/CenterContainer/VBoxContainer/CenterContainer/HBoxContainer/QuitButton

var _is_fading_in: bool = false
var _fade_elapsed_seconds: float = 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	root_control.modulate = Color(1.0, 1.0, 1.0, 1.0)

	if not restart_button.pressed.is_connected(_on_restart_button_pressed):
		restart_button.pressed.connect(_on_restart_button_pressed)
	if not quit_button.pressed.is_connected(_on_quit_button_pressed):
		quit_button.pressed.connect(_on_quit_button_pressed)

func _process(delta: float) -> void:
	if not _is_fading_in:
		return

	var fade_duration := maxf(fade_in_duration_seconds, 0.001)
	_fade_elapsed_seconds += delta
	var alpha := clampf(_fade_elapsed_seconds / fade_duration, 0.0, 1.0)
	root_control.modulate.a = alpha

	if alpha >= 1.0:
		_is_fading_in = false


func show_with_score(final_score: int) -> void:
	set_final_score(final_score)
	visible = true
	root_control.modulate.a = 0.0
	_fade_elapsed_seconds = 0.0
	_is_fading_in = true


func hide_screen() -> void:
	visible = false
	_is_fading_in = false
	_fade_elapsed_seconds = 0.0
	root_control.modulate.a = 1.0


func set_final_score(final_score: int) -> void:
	var safe_score := maxi(final_score, 0)
	score_label.text = "Final Score: %06d" % safe_score


func _on_restart_button_pressed() -> void:
	emit_signal("restart_requested")


func _on_quit_button_pressed() -> void:
	emit_signal("quit_to_menu_requested")

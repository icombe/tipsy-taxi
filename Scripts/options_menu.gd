extends CanvasLayer

signal back_requested
signal options_quit_requested

@onready var fullscreen_toggle: TextureButton = $Root/Panel/VBoxContainer/HBoxContainer/Layout/RowFullscreen/Toggle

# ON state textures
@export var on_normal: Texture2D
@export var on_hover: Texture2D

# OFF state textures
@export var off_normal: Texture2D
@export var off_hover: Texture2D

func _ready() -> void:
	fullscreen_toggle.toggle_mode = true
	if not fullscreen_toggle.toggled.is_connected(_on_fullscreen_toggled):
		fullscreen_toggle.toggled.connect(_on_fullscreen_toggled)
	_apply_toggle_textures(fullscreen_toggle.button_pressed)

func _on_back_button_pressed() -> void:
	emit_signal("back_requested")

func _on_quit_button_pressed() -> void:
	emit_signal("options_quit_requested")

func _on_fullscreen_toggled(pressed: bool) -> void:
	_apply_toggle_textures(pressed)
	set_fullscreen(pressed)

func _apply_toggle_textures(is_on: bool) -> void:
	if is_on:
		fullscreen_toggle.texture_normal = on_normal
		fullscreen_toggle.texture_hover = on_hover
	else:
		fullscreen_toggle.texture_normal = off_normal
		fullscreen_toggle.texture_hover = off_hover

func set_fullscreen(enabled: bool) -> void:
	# Try true fullscreen; if embedded/editor prevents it, fall back to borderless+maximized
	if enabled:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_FULLSCREEN:
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
	else:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)

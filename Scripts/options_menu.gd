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

	_sync_fullscreen_toggle_to_window()

func _on_back_button_pressed() -> void:
	emit_signal("back_requested")

func _on_quit_button_pressed() -> void:
	emit_signal("options_quit_requested")

func _on_fullscreen_toggled(pressed: bool) -> void:
	set_fullscreen(pressed)

	_sync_fullscreen_toggle_to_window()

func _sync_fullscreen_toggle_to_window() -> void:
	var is_fs := _is_effectively_fullscreen()

	if fullscreen_toggle.button_pressed != is_fs:
		fullscreen_toggle.set_pressed_no_signal(is_fs)

	_apply_toggle_textures(is_fs)

func _apply_toggle_textures(is_on: bool) -> void:
	if is_on:
		fullscreen_toggle.texture_normal = on_normal
		fullscreen_toggle.texture_hover = on_hover
	else:
		fullscreen_toggle.texture_normal = off_normal
		fullscreen_toggle.texture_hover = off_hover

func _is_effectively_fullscreen() -> bool:
	var mode := DisplayServer.window_get_mode()
	if mode == DisplayServer.WINDOW_MODE_FULLSCREEN:
		return true

	# Treat borderless+maximized as "fullscreen-like"
	var borderless := DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_BORDERLESS)
	return borderless and mode == DisplayServer.WINDOW_MODE_MAXIMIZED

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

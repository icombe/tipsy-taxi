extends CanvasLayer

@onready var fullscreen_toggle: TextureButton = $Root/Panel/VBoxContainer/HBoxContainer/Layout/RowFullscreen/Toggle

@export var on_normal: Texture2D
@export var off_normal: Texture2D

func _ready() -> void:
	fullscreen_toggle.toggled.connect(_on_fullscreen_toggled)
	_apply_toggle_textures(fullscreen_toggle.button_pressed)

func _on_fullscreen_toggled(pressed: bool) -> void:
	_apply_toggle_textures(pressed)
	# Apply setting immediately:
	_apply_fullscreen(pressed)

func _apply_toggle_textures(is_on: bool) -> void:
	if is_on:
		fullscreen_toggle.texture_normal = on_normal
	else:
		fullscreen_toggle.texture_normal = off_normal

func _apply_fullscreen(enabled: bool) -> void:
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if enabled else DisplayServer.WINDOW_MODE_WINDOWED
	DisplayServer.window_set_mode(mode)

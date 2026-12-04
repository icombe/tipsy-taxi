extends CanvasLayer

signal back_requested
signal options_quit_requested
signal restart_requested

@onready var fullscreen_toggle: TextureButton = $Root/Panel/VBoxContainer/HBoxContainer/Layout/RowFullscreen/Toggle
@onready var sfx_slider: HSlider = $Root/Panel/VBoxContainer/HBoxContainer/Layout/RowSFX/HSlider
@onready var music_slider: HSlider = $Root/Panel/VBoxContainer/HBoxContainer/Layout/RowMusic/HSlider
@onready var restart_button: TextureButton = $Root/Panel/VBoxContainer/HBoxContainer/Layout/Buttons/RestartButton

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
	if not visibility_changed.is_connected(_on_visibility_changed):
		visibility_changed.connect(_on_visibility_changed)

	_sync_fullscreen_toggle_to_window()
	_sync_audio_sliders_to_buses()
	
	music_slider.value_changed.connect(_on_music_changed)
	sfx_slider.value_changed.connect(_on_sfx_changed)

func _on_music_changed(v: float) -> void:
	set_bus_volume_linear("Music", v)
	GameState.save_audio_settings(music_slider.value, sfx_slider.value)

func _on_sfx_changed(v: float) -> void:
	set_bus_volume_linear("SFX", v)
	GameState.save_audio_settings(music_slider.value, sfx_slider.value)
	Sfx.play("combo", -6.0)

func _on_visibility_changed() -> void:
	if visible:
		_sync_audio_sliders_to_buses()

func _sync_audio_sliders_to_buses() -> void:
	if music_slider:
		music_slider.set_value_no_signal(_get_bus_volume_linear("Music"))
	if sfx_slider:
		sfx_slider.set_value_no_signal(_get_bus_volume_linear("SFX"))

func _on_back_button_pressed() -> void:
	emit_signal("back_requested")

func _on_quit_button_pressed() -> void:
	emit_signal("options_quit_requested")

func _on_fullscreen_toggled(pressed: bool) -> void:
	set_fullscreen(pressed)

	_sync_fullscreen_toggle_to_window()

func _on_restart_button_pressed() -> void:
	emit_signal("restart_requested")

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
		
func set_bus_volume_linear(bus_name: String, linear: float) -> void:
	var bus := AudioServer.get_bus_index(bus_name)
	if bus < 0:
		return
	linear = clampf(linear, 0.0, 1.0)

	var db := linear_to_db(maxf(linear, 0.0001))
	AudioServer.set_bus_volume_db(bus, db)

	# Optional: hard mute at 0 so it truly silences
	AudioServer.set_bus_mute(bus, linear <= 0.0001)

func linear_to_db(linear: float) -> float:
	return 20.0 * log(linear) / log(10.0) # log10(linear)

func db_to_linear(db: float) -> float:
	return pow(10.0, db / 20.0)

func _get_bus_volume_linear(bus_name: String) -> float:
	var bus := AudioServer.get_bus_index(bus_name)
	if bus < 0:
		return 1.0
	if AudioServer.is_bus_mute(bus):
		return 0.0
	return clampf(db_to_linear(AudioServer.get_bus_volume_db(bus)), 0.0, 1.0)

func set_restart_visible(option: bool) -> void:
	restart_button.visible = option

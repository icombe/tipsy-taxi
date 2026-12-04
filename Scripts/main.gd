extends Node

enum AppState { TITLE, PLAYING, OPTIONS_FROM_TITLE, OPTIONS_FROM_GAME, GAME_OVER }

@export var game_scene: PackedScene = preload("res://Scenes/game.tscn")

const MUSIC_TRACK_MIDWEST: AudioStream = preload("res://Audio/Music/nickpanekaiassets-midwest-emo-skater-punk-rock-instrumental-364033.mp3")
const MUSIC_TRACK_TWO: AudioStream = preload("res://Audio/Music/allworldmusic-lean-electric-punk-rock-music-259225.mp3")
const MUSIC_TRACK_THREE: AudioStream = preload("res://Audio/Music/nastelbom-rock-music-439492.mp3")

@onready var title_screen: CanvasLayer = $TitleScreen
@onready var options_menu: CanvasLayer = $OptionsMenu
@onready var game_root: Node3D = $Game
@onready var game_over_screen: CanvasLayer = $GameOverScreen
@onready var background: TextureRect = $OptionsMenu/Background
@onready var audio_manager: AudioStreamPlayer2D = $AudioManager

var state: AppState = AppState.TITLE
var _music_playlist: Array[AudioStream] = []
var _music_index: int = 0
var _music_lowpass_index: int = -1
var _best_label: Label = null

func _ready() -> void:
	# Pause the game initially
	get_tree().paused = false

	# Listen to global hotkeys
	GlobalActions.toggle_options_requested.connect(_on_toggle_options_requested)
	GlobalActions.quit_requested.connect(func(): get_tree().quit())

	# Listen to UI modules
	title_screen.start_requested.connect(_on_start_requested)
	title_screen.options_requested.connect(_open_options_from_title)
	title_screen.quit_game_requested.connect(func(): get_tree().quit())

	options_menu.back_requested.connect(_on_options_back_requested)
	options_menu.options_quit_requested.connect(_quit_from_options)
	options_menu.restart_requested.connect(_on_restart_requested)
	if game_over_screen.has_signal("restart_requested"):
		game_over_screen.connect("restart_requested", _on_game_over_restart_requested)
	if game_over_screen.has_signal("quit_to_menu_requested"):
		game_over_screen.connect("quit_to_menu_requested", _on_game_over_quit_requested)

	_setup_music_playlist()
	_setup_music_filter()
	_play_current_music_track()
	_build_title_records_label()

	if not GameState.run_ended.is_connected(_on_run_ended):
		GameState.run_ended.connect(_on_run_ended)
	_connect_game_over_signal()
	# Initial visibility
	_set_state(AppState.TITLE)

func _setup_music_playlist() -> void:
	_music_playlist = [
		MUSIC_TRACK_MIDWEST,
		MUSIC_TRACK_TWO,
		MUSIC_TRACK_THREE,
	]
	_music_index = randi() % _music_playlist.size()

	if audio_manager:
		audio_manager.bus = "Music"
		audio_manager.process_mode = Node.PROCESS_MODE_ALWAYS
		if not audio_manager.finished.is_connected(_on_music_track_finished):
			audio_manager.finished.connect(_on_music_track_finished)

func _play_current_music_track() -> void:
	if not audio_manager:
		return
	if _music_playlist.is_empty():
		return

	_music_index = posmod(_music_index, _music_playlist.size())
	var next_track := _music_playlist[_music_index]
	if next_track == null:
		return

	audio_manager.stream = next_track
	audio_manager.play()

func _on_music_track_finished() -> void:
	if _music_playlist.is_empty():
		return

	_music_index = (_music_index + 1) % _music_playlist.size()
	_play_current_music_track()

func _setup_music_filter() -> void:
	var bus := AudioServer.get_bus_index("Music")
	if bus < 0:
		return
	var lowpass := AudioEffectLowPassFilter.new()
	lowpass.cutoff_hz = 900.0
	AudioServer.add_bus_effect(bus, lowpass)
	_music_lowpass_index = AudioServer.get_bus_effect_count(bus) - 1
	AudioServer.set_bus_effect_enabled(bus, _music_lowpass_index, false)

func _set_music_muffled(muffled: bool) -> void:
	var bus := AudioServer.get_bus_index("Music")
	if bus < 0 or _music_lowpass_index < 0:
		return
	AudioServer.set_bus_effect_enabled(bus, _music_lowpass_index, muffled)

func _build_title_records_label() -> void:
	_best_label = Label.new()
	_best_label.name = "RecordsLabel"
	var settings := LabelSettings.new()
	settings.font_size = 34
	settings.font_color = Color(1.0, 0.9, 0.45)
	settings.outline_size = 12
	settings.outline_color = Color(0, 0, 0)
	_best_label.label_settings = settings
	_best_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_best_label.anchor_left = 0.0
	_best_label.anchor_right = 0.5
	_best_label.anchor_top = 1.0
	_best_label.anchor_bottom = 1.0
	_best_label.offset_top = -90.0
	_best_label.offset_bottom = -30.0
	_best_label.z_index = 5
	title_screen.add_child(_best_label)
	_refresh_title_records()

func _refresh_title_records() -> void:
	if _best_label == null:
		return
	if GameState.total_runs <= 0:
		_best_label.text = "Last call! Grab a fare, grab a drink, dodge the cops."
	else:
		_best_label.text = "Best: %d   |   Most fares: %d   |   Shifts worked: %d" % [GameState.best_score, GameState.best_fares, GameState.total_runs]

func _on_start_requested() -> void:
	_restart_game()
	_set_state(AppState.PLAYING)

func _on_restart_requested() -> void:
	get_tree().paused = false
	
	_restart_game()
	_set_state(AppState.PLAYING)

func _restart_game() -> void:
	if game_root:
		game_root.queue_free()

	if game_scene == null:
		push_warning("Main: game_scene is not assigned.")
		return

	DeliveryTimer.stop_timer()
	GlobalActions.reset_impairment()
	ScoreManager.reset_score()
	GameState.start_run()
	var new_game = game_scene.instantiate()
	add_child(new_game)
	game_root = new_game
	_connect_game_over_signal()
	_set_game_hud_visible(state == AppState.PLAYING)

func _open_options_from_title() -> void:
	_set_state(AppState.OPTIONS_FROM_TITLE)

func _open_options_from_game() -> void:
	_set_state(AppState.OPTIONS_FROM_GAME)

func _on_options_back_requested() -> void:
	# Return to where we came from
	if state == AppState.OPTIONS_FROM_GAME:
		_set_state(AppState.PLAYING)
	else:
		_set_state(AppState.TITLE)

func _quit_from_options() -> void:
	if state == AppState.OPTIONS_FROM_GAME:
		_abandon_run()
		_set_state(AppState.TITLE)
	else:
		get_tree().quit()

func _on_toggle_options_requested() -> void:
	if state == AppState.GAME_OVER:
		return

	match state:
		AppState.TITLE:
			_set_state(AppState.OPTIONS_FROM_TITLE)
		AppState.PLAYING:
			_set_state(AppState.OPTIONS_FROM_GAME)
		AppState.OPTIONS_FROM_TITLE:
			_set_state(AppState.TITLE)
		AppState.OPTIONS_FROM_GAME:
			_set_state(AppState.PLAYING)

func _connect_game_over_signal() -> void:
	# Run endings (strikes, busts) are routed through GameState.run_ended.
	pass

func _on_run_ended(_reason: String) -> void:
	# Give the moment a beat before the results screen.
	await get_tree().create_timer(1.0).timeout
	_on_game_over_requested()

func _on_game_over_requested() -> void:
	if state == AppState.GAME_OVER or state == AppState.TITLE:
		return
	if GameState.run_active:
		GameState.end_run("Game over")

	if game_over_screen.has_method("show_with_score"):
		game_over_screen.call("show_with_score", ScoreManager.score)
	_set_state(AppState.GAME_OVER)

func _on_game_over_restart_requested() -> void:
	_on_restart_requested()

func _on_game_over_quit_requested() -> void:
	_set_state(AppState.TITLE)

func _abandon_run() -> void:
	GameState.abort_run()
	DeliveryTimer.stop_timer()

func _set_state(new_state: AppState) -> void:
	state = new_state	

	match state:
		AppState.TITLE:
			get_tree().paused = false
			_refresh_title_records()
			title_screen.visible = true
			options_menu.visible = false
			game_over_screen.visible = false
			background.visible = false
			if game_root: game_root.visible = false

		AppState.PLAYING:
			get_tree().paused = false
			title_screen.visible = false
			options_menu.visible = false
			game_over_screen.visible = false
			background.visible = false
			if game_root: game_root.visible = true

		AppState.OPTIONS_FROM_TITLE:
			get_tree().paused = false
			title_screen.visible = false
			options_menu.visible = true
			game_over_screen.visible = false
			background.visible = true
			if game_root: game_root.visible = false
			options_menu.set_restart_visible(false)

		AppState.OPTIONS_FROM_GAME:
			get_tree().paused = true
			title_screen.visible = false
			options_menu.visible = true
			game_over_screen.visible = false
			background.visible = false
			if game_root: game_root.visible = true
			options_menu.set_restart_visible(true)

		AppState.GAME_OVER:
			get_tree().paused = true
			title_screen.visible = false
			options_menu.visible = false
			game_over_screen.visible = true
			background.visible = false
			if game_root: game_root.visible = true

	_set_game_hud_visible(state == AppState.PLAYING)
	_set_vehicle_audio_enabled(state == AppState.PLAYING)
	_set_music_muffled(state == AppState.OPTIONS_FROM_GAME or state == AppState.GAME_OVER)
	_set_police_audio_enabled(state == AppState.PLAYING)
	GlobalActions.set_drink_enabled(state == AppState.PLAYING)

	# OptionsMenu must still run while paused
	options_menu.process_mode = Node.PROCESS_MODE_ALWAYS
	game_over_screen.process_mode = Node.PROCESS_MODE_ALWAYS

func _set_game_hud_visible(is_visible: bool) -> void:
	if not game_root:
		return

	var hud := game_root.get_node_or_null("HUD") as CanvasLayer
	if hud:
		hud.visible = is_visible

func _set_vehicle_audio_enabled(is_enabled: bool) -> void:
	if not game_root:
		return

	var car_node := game_root.get_node_or_null("CarSphere")
	if car_node and car_node.has_method("set_vehicle_audio_enabled"):
		car_node.call("set_vehicle_audio_enabled", is_enabled)
		return

	car_node = game_root.get_node_or_null("Car")
	if car_node and car_node.has_method("set_vehicle_audio_enabled"):
		car_node.call("set_vehicle_audio_enabled", is_enabled)

func _set_police_audio_enabled(is_enabled: bool) -> void:
	# Sirens should not wail over the menus.
	for cop in get_tree().get_nodes_in_group("police"):
		if cop.has_method("set_siren_enabled") and not cop.call("is_wrecked"):
			cop.call("set_siren_enabled", is_enabled)

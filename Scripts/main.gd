extends Node

enum AppState { TITLE, PLAYING, OPTIONS_FROM_TITLE, OPTIONS_FROM_GAME, GAME_OVER }

@export var game_scene: PackedScene = preload("res://Scenes/game.tscn")

@onready var title_screen: CanvasLayer = $TitleScreen
@onready var options_menu: CanvasLayer = $OptionsMenu
@onready var game_root: Node3D = $Game
@onready var game_over_screen: CanvasLayer = $GameOverScreen
@onready var background: TextureRect = $OptionsMenu/Background

var state: AppState = AppState.TITLE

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

	_connect_game_over_signal()
	# Initial visibility
	_set_state(AppState.TITLE)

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

	var new_game = game_scene.instantiate()
	add_child(new_game)
	game_root = new_game
	_connect_game_over_signal()
	GlobalActions.reset_impairment()
	ScoreManager.reset_score()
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
	if not game_root:
		return

	var npc_manager := game_root.get_node_or_null("NPCContainer")
	if not npc_manager:
		return

	if npc_manager.has_signal("game_over_requested"):
		var callback := Callable(self, "_on_game_over_requested")
		if not npc_manager.is_connected("game_over_requested", callback):
			npc_manager.connect("game_over_requested", callback)

func _on_game_over_requested() -> void:
	if state == AppState.GAME_OVER:
		return

	if game_over_screen.has_method("show_with_score"):
		game_over_screen.call("show_with_score", ScoreManager.score)
	_set_state(AppState.GAME_OVER)

func _on_game_over_restart_requested() -> void:
	_on_restart_requested()

func _on_game_over_quit_requested() -> void:
	_set_state(AppState.TITLE)

func _set_state(new_state: AppState) -> void:
	state = new_state	

	match state:
		AppState.TITLE:
			get_tree().paused = false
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

extends Node

enum AppState { TITLE, PLAYING, OPTIONS_FROM_TITLE, OPTIONS_FROM_GAME }

@export var game_scene: PackedScene = preload("res://Scenes/game.tscn")

@onready var title_screen: CanvasLayer = $TitleScreen
@onready var options_menu: CanvasLayer = $OptionsMenu
@onready var game_root: Node3D = $Game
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
	# Initial visibility
	_set_state(AppState.TITLE)

func _on_start_requested() -> void:
	GlobalActions.reset_impairment()
	ScoreManager.reset_score()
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
	match state:
		AppState.TITLE:
			_set_state(AppState.OPTIONS_FROM_TITLE)
		AppState.PLAYING:
			_set_state(AppState.OPTIONS_FROM_GAME)
		AppState.OPTIONS_FROM_TITLE:
			_set_state(AppState.TITLE)
		AppState.OPTIONS_FROM_GAME:
			_set_state(AppState.PLAYING)

func _set_state(new_state: AppState) -> void:
	state = new_state	

	match state:
		AppState.TITLE:
			get_tree().paused = false
			title_screen.visible = true
			options_menu.visible = false
			background.visible = false
			if game_root: game_root.visible = false

		AppState.PLAYING:
			get_tree().paused = false
			title_screen.visible = false
			options_menu.visible = false
			background.visible = false
			if game_root: game_root.visible = true

		AppState.OPTIONS_FROM_TITLE:
			get_tree().paused = false
			title_screen.visible = false
			options_menu.visible = true
			background.visible = true
			if game_root: game_root.visible = false
			options_menu.set_restart_visible(false)

		AppState.OPTIONS_FROM_GAME:
			get_tree().paused = true
			title_screen.visible = false
			options_menu.visible = true
			background.visible = false
			if game_root: game_root.visible = true
			options_menu.set_restart_visible(true)

	_set_game_hud_visible(state == AppState.PLAYING)
	GlobalActions.set_drink_enabled(state == AppState.PLAYING)

	# OptionsMenu must still run while paused
	options_menu.process_mode = Node.PROCESS_MODE_ALWAYS

func _set_game_hud_visible(is_visible: bool) -> void:
	if not game_root:
		return

	var hud := game_root.get_node_or_null("HUD") as CanvasLayer
	if hud:
		hud.visible = is_visible

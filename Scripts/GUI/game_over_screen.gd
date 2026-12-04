extends CanvasLayer

signal restart_requested
signal quit_to_menu_requested

@export var fade_in_duration_seconds: float = 2.0

@onready var root_control: Control = $Root
@onready var score_label: Label = $Root/CenterContainer/VBoxContainer/Label
@onready var restart_button: TextureButton = $Root/CenterContainer/VBoxContainer/CenterContainer/HBoxContainer/RestartButton
@onready var quit_button: TextureButton = $Root/CenterContainer/VBoxContainer/CenterContainer/HBoxContainer/QuitButton

var _stats_label: Label = null
var _reason_label: Label = null
var _is_fading_in: bool = false
var _fade_elapsed_seconds: float = 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	root_control.modulate = Color(1.0, 1.0, 1.0, 1.0)

	_build_stat_labels()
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


func _build_stat_labels() -> void:
	var vbox := score_label.get_parent()
	_reason_label = Label.new()
	var rs := LabelSettings.new()
	rs.font_size = 44
	rs.font_color = Color(1.0, 0.45, 0.35)
	rs.outline_size = 14
	rs.outline_color = Color(0, 0, 0)
	_reason_label.label_settings = rs
	_reason_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_reason_label)
	vbox.move_child(_reason_label, score_label.get_index())

	_stats_label = Label.new()
	var ss := LabelSettings.new()
	ss.font_size = 30
	ss.font_color = Color(1, 1, 1)
	ss.outline_size = 10
	ss.outline_color = Color(0, 0, 0)
	ss.line_spacing = 4
	_stats_label.label_settings = ss
	_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_stats_label)
	vbox.move_child(_stats_label, score_label.get_index() + 1)

func _refresh_stats(_final_score: int) -> void:
	var st: Dictionary = GameState.stats
	var reason := GameState.game_over_reason
	_reason_label.text = reason.to_upper() if reason != "" else ""
	var t: float = st.get("time", 0.0)
	var lines: Array[String] = []
	if GameState.new_best_this_run:
		lines.append("NEW BEST SCORE!")
	else:
		lines.append("Best: %d" % GameState.best_score)
	lines.append("Rank reached: %s" % GameState.get_rank_name())
	lines.append("Fares: %d   |   Shift time: %d:%02d   |   Top speed: %d km/h" % [st.get("fares", 0), int(t) / 60, int(t) % 60, int(st.get("top_speed", 0.0))])
	lines.append("Best combo: x%d   |   Smashes: %d   |   Best air: %.1fs" % [st.get("best_combo", 0), st.get("smashes", 0), st.get("best_air", 0.0)])
	lines.append("Max wanted: %d stars   |   Escapes: %d   |   Cops wrecked: %d" % [st.get("max_stars", 0), st.get("escapes", 0), st.get("cops_wrecked", 0)])
	_stats_label.text = "\n".join(lines)
	if GameState.new_best_this_run:
		_stats_label.label_settings.font_color = Color(1.0, 0.9, 0.4)
	else:
		_stats_label.label_settings.font_color = Color.WHITE

func show_with_score(final_score: int) -> void:
	set_final_score(final_score)
	_refresh_stats(final_score)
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

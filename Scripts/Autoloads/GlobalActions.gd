extends Node

signal toggle_options_requested
signal quit_requested
signal impairment_changed(percent: float, multiplier: float)
signal impairment_marker_reached(marker_percent: int)

const IMPAIRMENT_MARKERS := [25, 50, 75, 100]

@export_range(0.1, 100.0, 0.1) var drink_amount_percent: float = 8.0
@export_range(0.0, 5.0, 0.01) var multiplier_scale: float = 1.0

var impairment_percent: float = 0.0
var score_multiplier: float = 1.0
var _drink_enabled: bool = false
var _reached_markers: Dictionary = {}

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process_input(true)
	set_process_unhandled_input(true)
	_reset_markers()
	_emit_impairment_changed()

func _unhandled_input(event):
	if event.is_action_pressed("quit_game"):
		emit_signal("quit_requested")

	if event.is_action_pressed("ui_cancel"):
		emit_signal("toggle_options_requested")

func _input(event):
	if _drink_enabled and event.is_action_pressed("drink"):
		add_impairment(drink_amount_percent)

func set_drink_enabled(is_enabled: bool) -> void:
	_drink_enabled = is_enabled

func add_impairment(amount_percent: float) -> void:
	set_impairment_percent(impairment_percent + amount_percent)

func set_impairment_percent(value: float) -> void:
	impairment_percent = clampf(value, 0.0, 100.0)
	score_multiplier = 1.0 + ((impairment_percent / 100.0) * multiplier_scale)
	_check_markers()
	_emit_impairment_changed()

func reset_impairment() -> void:
	impairment_percent = 0.0
	score_multiplier = 1.0
	_reset_markers()
	_emit_impairment_changed()

func _check_markers() -> void:
	for marker in IMPAIRMENT_MARKERS:
		if impairment_percent >= marker and not _reached_markers[marker]:
			_reached_markers[marker] = true
			emit_signal("impairment_marker_reached", marker)

func _reset_markers() -> void:
	_reached_markers.clear()
	for marker in IMPAIRMENT_MARKERS:
		_reached_markers[marker] = false

func _emit_impairment_changed() -> void:
	emit_signal("impairment_changed", impairment_percent, score_multiplier)

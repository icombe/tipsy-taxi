extends Node

signal toggle_options_requested
signal quit_requested
signal toggle_shader_requested
signal drink_used
signal impairment_changed(percent: float, multiplier: float)
signal impairment_marker_reached(marker_percent: int)
signal impairment_marker_crossed(marker_percent: int, crossed_up: bool)
signal impairment_tier_changed(previous_tier: int, new_tier: int)

const IMPAIRMENT_MARKERS := [25, 50, 75, 100]

@export_range(0.1, 100.0, 0.1) var drink_amount_percent: float = 20.0
@export_range(0.0, 10.0, 0.1) var drink_cooldown_seconds: float = 2.0
@export_range(0.0, 5.0, 0.1) var drink_speed_boost_duration_seconds: float = 1.0
@export_range(1.0, 2.0, 0.01) var drink_speed_boost_multiplier: float = 1.1
@export_range(0.1, 100.0, 0.1) var impairment_decay_per_second: float = 4.5 # 6
@export_range(0.0, 5.0, 0.01) var multiplier_scale: float = 1.0
@export var tutorial_enabled: bool = true
@export var tutorial_auto_skip_for_dev: bool = false
@export var tutorial_show_skip_button: bool = true

var impairment_percent: float = 0.0
var score_multiplier: float = 1.0
var _drink_enabled: bool = false
var _impairment_tier: int = 0
var _drink_cooldown_remaining: float = 0.0
var _drink_speed_boost_remaining: float = 0.0


func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(true)
	set_process_input(true)
	set_process_unhandled_input(true)
	_impairment_tier = get_impairment_tier()
	_emit_impairment_changed()

func _process(delta: float) -> void:
	if _drink_cooldown_remaining > 0.0:
		_drink_cooldown_remaining = maxf(_drink_cooldown_remaining - delta, 0.0)
	else:
		remove_impairment(impairment_decay_per_second * delta)

	if _drink_speed_boost_remaining > 0.0:
		_drink_speed_boost_remaining = maxf(_drink_speed_boost_remaining - delta, 0.0)

	if not _drink_enabled:
		return

	if impairment_percent <= 0.0:
		return

	

func _unhandled_input(event):
	if event.is_action_pressed("quit_game"):
		emit_signal("quit_requested")

	if event.is_action_pressed("ui_cancel"):
		emit_signal("toggle_options_requested")

	# Handle drink in unhandled input so UI clicks (like tutorial skip) can consume the event.
	if _drink_enabled and event.is_action_pressed("drink"):
		_try_use_drink()

func _input(event):
	if event.is_action_pressed("toggle_shader"):
		emit_signal("toggle_shader_requested")

func set_drink_enabled(is_enabled: bool) -> void:
	_drink_enabled = is_enabled

func get_drink_cooldown_remaining() -> float:
	return _drink_cooldown_remaining

func is_drink_speed_boost_active() -> bool:
	return _drink_speed_boost_remaining > 0.0

func get_drink_speed_boost_multiplier() -> float:
	if is_drink_speed_boost_active():
		return drink_speed_boost_multiplier
	return 1.0

func _try_use_drink() -> bool:
	if _drink_cooldown_remaining > 0.0:
		return false

	add_impairment(drink_amount_percent)
	_drink_cooldown_remaining = drink_cooldown_seconds
	_drink_speed_boost_remaining = drink_speed_boost_duration_seconds
	emit_signal("drink_used")
	return true

func add_impairment(amount_percent: float) -> void:
	set_impairment_percent(impairment_percent + amount_percent)

func remove_impairment(amount_percent: float) -> void:
	set_impairment_percent(impairment_percent - amount_percent)

func set_impairment_percent(value: float) -> void:
	var previous_percent := impairment_percent
	var previous_tier := _impairment_tier

	impairment_percent = clampf(value, 0.0, 100.0)
	score_multiplier = 1.0 + ((impairment_percent / 100.0) * multiplier_scale)
	_emit_marker_crossings(previous_percent, impairment_percent)

	_impairment_tier = get_impairment_tier()
	if _impairment_tier != previous_tier:
		emit_signal("impairment_tier_changed", previous_tier, _impairment_tier)

	_emit_impairment_changed()

func reset_impairment() -> void:
	_drink_cooldown_remaining = 0.0
	_drink_speed_boost_remaining = 0.0
	set_impairment_percent(0.0)

func get_impairment_ratio() -> float:
	return impairment_percent / 100.0

func should_run_tutorial() -> bool:
	return tutorial_enabled and not tutorial_auto_skip_for_dev

func can_show_tutorial_skip_button() -> bool:
	return tutorial_show_skip_button

func get_impairment_tier() -> int:
	var tier := 0
	for marker in IMPAIRMENT_MARKERS:
		if impairment_percent >= marker:
			tier += 1
	return tier

func is_impairment_at_or_above(percent: float) -> bool:
	return impairment_percent >= clampf(percent, 0.0, 100.0)

func _emit_marker_crossings(previous_percent: float, new_percent: float) -> void:
	if is_equal_approx(previous_percent, new_percent):
		return

	var crossed_up := new_percent > previous_percent
	for marker in IMPAIRMENT_MARKERS:
		if crossed_up and previous_percent < marker and new_percent >= marker:
			emit_signal("impairment_marker_reached", marker)
			emit_signal("impairment_marker_crossed", marker, true)
		elif not crossed_up and previous_percent >= marker and new_percent < marker:
			emit_signal("impairment_marker_crossed", marker, false)

func _emit_impairment_changed() -> void:
	emit_signal("impairment_changed", impairment_percent, score_multiplier)

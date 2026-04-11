extends Control

@onready var _bar: ProgressBar = $MeterBar
var _cooldown_bar: Range = null

func _ready() -> void:
	if _bar:
		_bar.min_value = 0.0
		_bar.max_value = 100.0

	var cooldown_node := find_child("CooldownBar", true, false)
	if cooldown_node is Range:
		_cooldown_bar = cooldown_node as Range
		_cooldown_bar.min_value = 0.0
		_cooldown_bar.max_value = 100.0
		_cooldown_bar.value = 0.0
		(_cooldown_bar as CanvasItem).visible = false

	GlobalActions.impairment_changed.connect(_on_impairment_changed)
	if GlobalActions.has_signal("drink_used") and not GlobalActions.drink_used.is_connected(_on_drink_used):
		GlobalActions.drink_used.connect(_on_drink_used)
	set_impairment_percent(GlobalActions.impairment_percent)
	_update_drink_cooldown_ui()

func _exit_tree() -> void:
	if GlobalActions.impairment_changed.is_connected(_on_impairment_changed):
		GlobalActions.impairment_changed.disconnect(_on_impairment_changed)
	if GlobalActions.has_signal("drink_used") and GlobalActions.drink_used.is_connected(_on_drink_used):
		GlobalActions.drink_used.disconnect(_on_drink_used)

func _process(_delta: float) -> void:
	_update_drink_cooldown_ui()

func set_impairment_percent(percent: float) -> void:
	var clamped_percent := clampf(percent, 0.0, 100.0)

	if _bar:
		_bar.value = clamped_percent

func _on_impairment_changed(percent: float, _multiplier: float) -> void:
	set_impairment_percent(percent)

func _on_drink_used() -> void:
	_update_drink_cooldown_ui()

func _update_drink_cooldown_ui() -> void:
	if not _cooldown_bar:
		return

	var cooldown_duration := maxf(GlobalActions.drink_cooldown_seconds, 0.0)
	var cooldown_remaining := maxf(GlobalActions.get_drink_cooldown_remaining(), 0.0)
	if cooldown_duration <= 0.0 or cooldown_remaining <= 0.0:
		(_cooldown_bar as CanvasItem).visible = false
		_cooldown_bar.value = 100.0
		return

	var progress_ratio := clampf((cooldown_duration - cooldown_remaining) / cooldown_duration, 0.0, 1.0)
	_cooldown_bar.value = progress_ratio * 100.0
	(_cooldown_bar as CanvasItem).visible = true

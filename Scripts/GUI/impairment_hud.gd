extends Control

@onready var _bar: TextureProgressBar = $MeterBar
@onready var _bottle: TextureRect = $ImpairmentBottle
@onready var _keybind_label: Label = $KeybindLabel
var _cooldown_bar: Range = null

@export var meter_texture_under: Texture2D
@export var meter_texture_progress: Texture2D
@export var meter_texture_over: Texture2D

var _bottle_original_modulate: Color = Color(1, 1, 1, 1)
var _is_flashing: bool = false
var _was_recharging: bool = false

func _ready() -> void:
	if _bar:
		_bar.min_value = 0.0
		_bar.max_value = 100.0
		if meter_texture_under:
			_bar.texture_under = meter_texture_under
		if meter_texture_progress:
			_bar.texture_progress = meter_texture_progress
		if meter_texture_over:
			_bar.texture_over = meter_texture_over

	if has_node("CooldownBar"):
		var cooldown_node := $CooldownBar
		if cooldown_node is Range:
			_cooldown_bar = cooldown_node as Range
			_cooldown_bar.min_value = 0.0
			_cooldown_bar.max_value = 100.0
			_cooldown_bar.value = 0.0
			(_cooldown_bar as CanvasItem).visible = false

	if _bottle:
		_bottle_original_modulate = _bottle.modulate
		_bottle.modulate = _bottle_original_modulate
	if _keybind_label:
		_keybind_label.text = "Left Mouse Button"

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
	var cooldown_duration := maxf(GlobalActions.drink_cooldown_seconds, 0.0)
	var cooldown_remaining := maxf(GlobalActions.get_drink_cooldown_remaining(), 0.0)
	var is_available := cooldown_duration <= 0.0 or cooldown_remaining <= 0.0

	if _keybind_label:
		_keybind_label.visible = is_available

	if not _cooldown_bar:
		if is_available:
			if _was_recharging:
				_trigger_recharge_flash()
				_was_recharging = false
			elif _bottle:
				_bottle.modulate = _bottle_original_modulate
		else:
			if _bottle:
				var c := _bottle_original_modulate
				c.a = 0.25
				_bottle.modulate = c
				_was_recharging = true
		return
	# Not recharging: ensure normal opacity and hide cooldown
	if is_available:
		(_cooldown_bar as CanvasItem).visible = false
		_cooldown_bar.value = 100.0
		# If we were recharging and now finished, flash and restore opacity
		if _was_recharging:
			_trigger_recharge_flash()
			_was_recharging = false
		elif _bottle:
			_bottle.modulate = _bottle_original_modulate
		return

	# Recharging: make the bottle 75% transparent (i.e. 25% opaque)
	var progress_ratio := clampf((cooldown_duration - cooldown_remaining) / cooldown_duration, 0.0, 1.0)
	_cooldown_bar.value = progress_ratio * 100.0
	(_cooldown_bar as CanvasItem).visible = true
	if _bottle:
		var c := _bottle_original_modulate
		c.a = 0.25
		_bottle.modulate = c
		_was_recharging = true

func _trigger_recharge_flash() -> void:
	if not _bottle or _is_flashing:
		return

	_is_flashing = true
	# Brighten for a short flash then restore original modulate
	_bottle.modulate = Color(1.6, 1.6, 1.6, 1.0)
	await get_tree().create_timer(0.12).timeout
	_bottle.modulate = _bottle_original_modulate
	_is_flashing = false

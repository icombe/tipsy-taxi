extends Control

@onready var timer_label = $TimerLabel

@export var warning_threshold_seconds: float = 20.0
@export var critical_threshold_seconds: float = 10.0
@export var warning_color: Color = Color(1.0, 0.9, 0.25, 1.0)
@export var critical_color: Color = Color(1.0, 0.25, 0.25, 1.0)
@export var warning_pulse_speed: float = 2.2
@export var critical_pulse_speed: float = 5.0
@export var pulse_scale_amplitude: float = 0.08

var _base_scale: Vector2 = Vector2.ONE
var _pulse_time: float = 0.0
var _current_time_left: float = 0.0
var _last_beep_second: int = -1

# Called when the node enters the scene tree for the first time.
func _ready():
	DeliveryTimer.connect("timer_updated", _on_timer_updated)
	DeliveryTimer.connect("timer_started", _on_timer_started)
	DeliveryTimer.connect("timer_stopped", _on_timer_stopped)
	if not timer_label.resized.is_connected(_update_timer_pivot):
		timer_label.resized.connect(_update_timer_pivot)
	
	_base_scale = timer_label.scale
	_update_timer_pivot()
	_reset_timer_visuals()
	
	timer_label.visible = false

func _process(delta: float) -> void:
	if not timer_label.visible:
		return

	_update_timer_visuals(delta)
	
func _on_timer_started():
	timer_label.visible = true
	_reset_timer_visuals()
	
func _on_timer_stopped():
	timer_label.visible = false
	_reset_timer_visuals()
	
func _on_timer_updated(time_left):
	_current_time_left = maxf(float(time_left), 0.0)
	timer_label.text = "Fare: %.1f" % time_left
	var whole := int(ceil(_current_time_left))
	if whole <= 5 and whole > 0 and whole != _last_beep_second:
		_last_beep_second = whole
		Sfx.play("beep", -10.0 + (5 - whole) * 1.5, 1.0 + (5 - whole) * 0.04)
	elif whole > 5:
		_last_beep_second = -1
	_update_timer_pivot()

func _update_timer_visuals(delta: float) -> void:
	var pulse_speed := 0.0
	if _current_time_left <= critical_threshold_seconds:
		timer_label.self_modulate = critical_color
		pulse_speed = critical_pulse_speed
	elif _current_time_left <= warning_threshold_seconds:
		timer_label.self_modulate = warning_color
		pulse_speed = warning_pulse_speed
	else:
		timer_label.self_modulate = Color.WHITE
		timer_label.scale = _base_scale
		_pulse_time = 0.0
		return

	_pulse_time += delta * pulse_speed
	var pulse_amount := (sin(_pulse_time) + 1.0) * 0.5
	var scale_multiplier := 1.0 + (pulse_amount * pulse_scale_amplitude)
	timer_label.scale = _base_scale * scale_multiplier

func _reset_timer_visuals() -> void:
	_pulse_time = 0.0
	timer_label.self_modulate = Color.WHITE
	timer_label.scale = _base_scale

func _update_timer_pivot() -> void:
	timer_label.pivot_offset = timer_label.size * 0.5

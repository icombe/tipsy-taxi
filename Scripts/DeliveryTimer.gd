extends Node

var time_remaining: float = 0
var active: bool = false

signal timer_updated(time_left)
signal timer_started
signal timer_stopped
signal timer_expired

func _ready() -> void:
	# Explicitly tie this autoload timer to pause state.
	process_mode = Node.PROCESS_MODE_PAUSABLE

func start_timer(seconds: float):
	time_remaining = seconds
	active = true
	emit_signal("timer_started")
	
func stop_timer():
	active = false
	emit_signal("timer_stopped")

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta):
	if get_tree().paused:
		return

	if active:
		time_remaining -= delta
		if time_remaining <= 0:
			time_remaining = 0
			emit_signal("timer_updated", time_remaining)
			emit_signal("timer_expired")
			stop_timer()
		else:
			emit_signal("timer_updated", time_remaining)

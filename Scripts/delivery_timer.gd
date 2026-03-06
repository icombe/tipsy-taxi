extends Node

var time_remaining: float = 0
var active: bool = false

signal timer_updated(time_left)
signal timer_started
signal timer_stopped

func start_timer(seconds: float):
	time_remaining = seconds
	active = true
	emit_signal("timer_started")
	
func stop_timer():
	active = false
	emit_signal("timer_stopped")

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta):
	if active:
		time_remaining -= delta
		emit_signal("timer_updated", time_remaining)
		if time_remaining <= 0:
			time_remaining = 0
			stop_timer()

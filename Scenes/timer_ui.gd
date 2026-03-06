extends CanvasLayer

@onready var timer_label = $TimerLabel

# Called when the node enters the scene tree for the first time.
func _ready():
	DeliveryTimer.connect("timer_updated", _on_timer_updated)
	DeliveryTimer.connect("timer_started", _on_timer_started)
	DeliveryTimer.connect("timer_stopped", _on_timer_stopped)
	
	timer_label.visible = false
	
func _on_timer_started():
	timer_label.visible = true
	
func _on_timer_stopped():
	timer_label.visible = false
	
func _on_timer_updated(time_left):
	timer_label.text = "Time: %.1f" % time_left

extends Node

var score: int = 0
var multiplier: float = 1.0

signal score_updated(new_score)

func _ready() -> void:
	GlobalActions.impairment_changed.connect(_on_impairment_changed)
	multiplier = GlobalActions.score_multiplier

func add_points(base_points: int):
	var final_points = int(base_points * multiplier)
	score += final_points
	emit_signal("score_updated", score)

func add_delivery():
	add_points(100)

func reset_score():
	score = 0 
	multiplier = GlobalActions.score_multiplier
	emit_signal("score_updated", score)

func _on_impairment_changed(_percent: float, new_multiplier: float) -> void:
	multiplier = new_multiplier

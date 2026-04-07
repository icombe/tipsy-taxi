extends Node

var score: int = 0
var multiplier: float = 1.0

signal score_updated(new_score)

func add_points(base_points: int):
	var final_points = int(base_points * multiplier)
	score += final_points
	emit_signal("score_updated", score)

func add_raw_points(points: int):
	# score += max(points, 0)
	# emit_signal("score_updated", score)
	var final_points = int(points * multiplier)
	score += max(final_points, 0)
	emit_signal("score_updated", score)

func add_delivery():
	# add_points(100)
	var drunk_bonus = int(50 * multiplier)
	add_points(100 + drunk_bonus)

func reset_score():
	score = 0 
	multiplier = 1.0
	emit_signal("score_updated", score)
	
func add_stunt_bonus(stunt_type: String):
	match stunt_type:
		"jump":
			add_raw_points(75)
		"big_jump":
			add_raw_points(150)
		"near_miss":
			add_raw_points(50)
		"drift":
			add_raw_points(40)

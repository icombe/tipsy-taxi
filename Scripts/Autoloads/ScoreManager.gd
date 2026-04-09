extends Node

var score: int = 0
var multiplier: float = 1.0

signal score_updated(new_score)
signal score_event(delta: int, reason: String, world_position: Vector3, has_world_position: bool, base_points: int, multiplier_used: float)

func _apply_score_delta(delta: int, reason: String, world_position: Vector3, has_world_position: bool, base_points: int, multiplier_used: float) -> void:
	var previous_score := score
	score = maxi(score + delta, 0)
	var applied_delta := score - previous_score
	emit_signal("score_updated", score)
	emit_signal("score_event", applied_delta, reason, world_position, has_world_position, base_points, multiplier_used)

func add_points(base_points: int, reason: String = "generic", world_position: Vector3 = Vector3.ZERO, has_world_position: bool = false):
	var final_points = int(base_points * multiplier)
	_apply_score_delta(final_points, reason, world_position, has_world_position, base_points, multiplier)

func add_raw_points(points: int, reason: String = "raw", world_position: Vector3 = Vector3.ZERO, has_world_position: bool = false, base_points: int = -1, multiplier_used: float = 1.0):
	var base_value = abs(points) if base_points < 0 else base_points
	_apply_score_delta(points, reason, world_position, has_world_position, base_value, multiplier_used)

func add_penalty(points: int, reason: String = "penalty", world_position: Vector3 = Vector3.ZERO, has_world_position: bool = false) -> void:
	var penalty = -abs(points)
	_apply_score_delta(penalty, reason, world_position, has_world_position, abs(points), 1.0)

func add_delivery():
	# add_points(100)
	var drunk_bonus = int(50 * multiplier)
	add_points(100 + drunk_bonus, "delivery")

func reset_score():
	score = 0 
	multiplier = 1.0
	emit_signal("score_updated", score)
	
func add_stunt_bonus(stunt_type: String):
	match stunt_type:
		"jump":
			add_raw_points(75, "jump")
		"big_jump":
			add_raw_points(150, "big_jump")
		"near_miss":
			add_raw_points(50, "near_miss")
		"drift":
			add_raw_points(40, "drift")

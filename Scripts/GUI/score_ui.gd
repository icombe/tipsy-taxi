extends Control

@onready var score_label: Label = $ScoreLabel
@onready var score_popup_layer: Control = $"../ScorePopup"
@onready var score_popup_template: Control = $"../ScorePopup/PopupTemplate"

@export var popup_minor_rise_px: float = 42.0
@export var popup_major_rise_px: float = 64.0
@export var popup_minor_duration: float = 1.1
@export var popup_major_duration: float = 1.8
@export var popup_spawn_jitter_px: float = 24.0

const POPUP_TIER_MINOR := 0
const POPUP_TIER_MAJOR := 1

const COLOR_POSITIVE_MINOR := Color(0.93, 0.95, 1.0, 1.0)
const COLOR_POSITIVE_MAJOR := Color(1.0, 0.45, 0.2, 1.0)
const COLOR_NEGATIVE := Color(1.0, 0.35, 0.35, 1.0)

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# Connect score updates for static HUD value and event-based popup feedback.
	ScoreManager.connect("score_updated", _on_score_updated)
	if ScoreManager.has_signal("score_event"):
		ScoreManager.connect("score_event", _on_score_event)

	_on_score_updated(ScoreManager.score)

	if score_popup_layer:
		score_popup_layer.visible = true
	if score_popup_template:
		score_popup_template.visible = false

func _on_score_updated(new_score: int) -> void:
	score_label.text = "Score: %06d" % new_score

func _on_score_event(delta: int, reason: String, world_position: Vector3, has_world_position: bool, base_points: int, multiplier_used: float) -> void:
	if delta == 0:
		return
	if not score_popup_layer or not score_popup_template:
		return

	var popup := score_popup_template.duplicate() as Control
	if not popup:
		return

	popup.visible = true
	popup.scale = Vector2.ONE * 0.88
	popup.rotation = deg_to_rad(randf_range(-2.0, 2.0))
	popup.modulate = Color(1.0, 1.0, 1.0, 1.0)
	popup.size = score_popup_template.custom_minimum_size
	popup.anchor_left = 0.0
	popup.anchor_top = 0.0
	popup.anchor_right = 0.0
	popup.anchor_bottom = 0.0
	score_popup_layer.add_child(popup)

	var value_label := popup.get_node_or_null("ValueLabel") as Label
	var detail_label := popup.get_node_or_null("DetailLabel") as Label

	var is_negative := delta < 0
	var tier := _pick_popup_tier(reason, abs(delta), multiplier_used)
	_apply_popup_style(tier, is_negative, value_label, detail_label)
	if value_label:
		value_label.text = "%+d" % delta
	if detail_label:
		detail_label.text = _build_detail_text(reason, base_points, multiplier_used, is_negative)

	_position_popup(popup, world_position, has_world_position)
	_animate_popup(popup, tier, is_negative)

func _pick_popup_tier(reason: String, magnitude: int, multiplier_used: float) -> int:
	if reason == "dropoff":
		return POPUP_TIER_MAJOR
	if magnitude >= 150 or multiplier_used >= 2.0:
		return POPUP_TIER_MAJOR
	return POPUP_TIER_MINOR

func _apply_popup_style(tier: int, is_negative: bool, value_label: Label, detail_label: Label) -> void:
	var value_color := COLOR_POSITIVE_MINOR
	var detail_color := Color(0.83, 0.87, 0.95, 1.0)

	if is_negative:
		value_color = COLOR_NEGATIVE
		detail_color = Color(1.0, 0.72, 0.72, 1.0)
	elif tier == POPUP_TIER_MAJOR:
		value_color = COLOR_POSITIVE_MAJOR
		detail_color = Color(1.0, 0.77, 0.61, 1.0)

	if value_label:
		value_label.add_theme_color_override("font_color", value_color)
	if detail_label:
		detail_label.add_theme_color_override("font_color", detail_color)

func _build_detail_text(reason: String, base_points: int, multiplier_used: float, is_negative: bool) -> String:
	if reason == "dropoff":
		return "%d x %.2f" % [base_points, multiplier_used]

	if is_negative:
		return "Penalty"

	var pretty_reason := reason.replace("_", " ").capitalize()
	if base_points > 0 and absf(multiplier_used - 1.0) > 0.001:
		return "%d x %.2f  %s" % [base_points, multiplier_used, pretty_reason]
	if pretty_reason.strip_edges().is_empty() or pretty_reason == "Raw" or pretty_reason == "Generic":
		return "Score"
	return pretty_reason

func _position_popup(popup: Control, world_position: Vector3, has_world_position: bool) -> void:
	var viewport_size := get_viewport_rect().size
	var viewport_center := viewport_size * 0.5
	var template_center := score_popup_template.get_global_rect().get_center()
	var template_offset := template_center - viewport_center
	var target_position := template_center

	if has_world_position:
		var camera := get_viewport().get_camera_3d()
		if camera and not camera.is_position_behind(world_position):
			target_position = camera.unproject_position(world_position) + template_offset

	var jitter := Vector2(randf_range(-popup_spawn_jitter_px, popup_spawn_jitter_px), randf_range(-10.0, 8.0))
	popup.position = target_position + jitter - (popup.size * 0.5)

func _animate_popup(popup: Control, tier: int, is_negative: bool) -> void:
	var is_major := tier == POPUP_TIER_MAJOR
	var duration := popup_major_duration if is_major else popup_minor_duration

	var rise_distance := popup_major_rise_px if is_major else popup_minor_rise_px

	var peak_scale := 1.18 if is_major else 1.06
	if is_negative:
		peak_scale += 0.02
		popup.rotation = deg_to_rad(randf_range(-6.0, -2.0))

	var intro_tween := create_tween()
	intro_tween.tween_property(popup, "scale", Vector2.ONE * peak_scale, 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	intro_tween.tween_property(popup, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	var travel_tween := create_tween()
	travel_tween.set_parallel(true)
	travel_tween.tween_property(popup, "position:y", popup.position.y - rise_distance, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	travel_tween.tween_property(popup, "rotation", 0.0, duration * 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	travel_tween.tween_property(popup, "modulate:a", 0.0, duration * 0.58).set_delay(duration * 0.42).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	travel_tween.chain().tween_callback(Callable(popup, "queue_free"))

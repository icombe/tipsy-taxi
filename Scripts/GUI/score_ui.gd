extends Control

@onready var score_label: Label = $ScoreLabel
@onready var score_popup_layer: Control = $"../ScorePopup"
@onready var score_popup_template: Control = $"../ScorePopup/PopupTemplate"

@export var popup_minor_rise_px: float = 42.0
@export var popup_major_rise_px: float = 64.0
@export var popup_minor_duration: float = 1.1
@export var popup_major_duration: float = 1.8
@export var popup_spawn_jitter_px: float = 24.0
@export var popup_stack_spacing_px: float = 14.0

const POPUP_TIER_MINOR := 0
const POPUP_TIER_MAJOR := 1

const COLOR_NEGATIVE := Color(1.0, 0.0, 0.0, 1.0)
const COLOR_STYLE := Color(0.45, 0.95, 1.0, 1.0)
const MAX_ACTIVE_POPUPS := 5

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
	# delta == 0 events are style-chain previews (stunts, smashes, pickups).
	var is_style := delta == 0
	if is_style and base_points <= 0 and reason.strip_edges().is_empty():
		return
	if not score_popup_layer or not score_popup_template:
		return
	if _get_popup_stack_index() >= MAX_ACTIVE_POPUPS:
		return

	var popup := score_popup_template.duplicate() as Control
	if not popup:
		return
	var stack_index := _get_popup_stack_index()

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
	if is_style:
		popup.scale = Vector2.ONE * 0.7
		_set_label_font_color(value_label, COLOR_STYLE)
		_set_label_font_color(detail_label, COLOR_STYLE)
		if value_label:
			value_label.text = reason if base_points <= 0 else "+%d" % base_points
		if detail_label:
			detail_label.text = "" if base_points <= 0 else reason
		_position_popup(popup, world_position, has_world_position, stack_index)
		_animate_popup(popup, POPUP_TIER_MINOR, false, 0.7)
		return
	if value_label:
		value_label.text = "%+d" % delta
	if detail_label:
		detail_label.text = _build_detail_text(reason, base_points, multiplier_used, is_negative)

	_position_popup(popup, world_position, has_world_position, stack_index)
	_animate_popup(popup, tier, is_negative)

func _get_popup_stack_index() -> int:
	if not score_popup_layer:
		return 0

	var active_count := 0
	for child in score_popup_layer.get_children():
		if child == score_popup_template:
			continue
		if child is Control:
			active_count += 1

	return active_count

func _pick_popup_tier(reason: String, magnitude: int, multiplier_used: float) -> int:
	if reason == "npc_hit_penalty":
		return POPUP_TIER_MINOR
	if reason == "dropoff" or reason.begins_with("Combo"):
		return POPUP_TIER_MAJOR
	if magnitude >= 150 or multiplier_used >= 2.0:
		return POPUP_TIER_MAJOR
	return POPUP_TIER_MINOR

func _apply_popup_style(_tier: int, is_negative: bool, value_label: Label, detail_label: Label) -> void:
	if not is_negative:
		return

	_set_label_font_color(value_label, COLOR_NEGATIVE)
	_set_label_font_color(detail_label, COLOR_NEGATIVE)

func _set_label_font_color(label: Label, color: Color) -> void:
	if not label:
		return

	if label.label_settings:
		var unique_settings := label.label_settings.duplicate() as LabelSettings
		if unique_settings:
			unique_settings.font_color = color
			label.label_settings = unique_settings
			return

	label.add_theme_color_override("font_color", color)

func _build_detail_text(reason: String, base_points: int, multiplier_used: float, is_negative: bool) -> String:
	if reason == "dropoff":
		return "Fare  %d x %.2f" % [base_points, multiplier_used]
	if reason == "npc_hit_penalty":
		return "%d x %.2f" % [base_points, multiplier_used]

	if is_negative:
		return "Penalty"

	var pretty_reason := reason
	if reason.find("!") == -1:
		pretty_reason = reason.replace("_", " ").capitalize()
	if base_points > 0 and absf(multiplier_used - 1.0) > 0.001:
		return "%d x %.2f  %s" % [base_points, multiplier_used, pretty_reason]
	if pretty_reason.strip_edges().is_empty() or pretty_reason == "Raw" or pretty_reason == "Generic":
		return "Score"
	return pretty_reason

func _position_popup(popup: Control, _world_position: Vector3, _has_world_position: bool, stack_index: int) -> void:
	var viewport_size := get_viewport_rect().size
	var half_size := popup.size * 0.5

	# Fixed spawn point at the intersection of the top-third and right-third guide lines.
	var target_position := Vector2(
		viewport_size.x * (2.0 / 3.0),
		viewport_size.y * (1.0 / 3.0)
	)
	target_position.y += float(stack_index) * (popup.size.y + popup_stack_spacing_px)
	target_position.y = clampf(target_position.y, half_size.y, viewport_size.y - half_size.y)
	popup.position = target_position - half_size

func _animate_popup(popup: Control, tier: int, is_negative: bool, base_scale: float = 1.0) -> void:
	var is_major := tier == POPUP_TIER_MAJOR
	var duration := popup_major_duration if is_major else popup_minor_duration

	var rise_distance := popup_major_rise_px if is_major else popup_minor_rise_px

	var peak_scale := 1.18 if is_major else 1.06
	if is_negative:
		peak_scale += 0.02
		popup.rotation = deg_to_rad(randf_range(-6.0, -2.0))

	var intro_tween := create_tween()
	intro_tween.tween_property(popup, "scale", Vector2.ONE * peak_scale * base_scale, 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	intro_tween.tween_property(popup, "scale", Vector2.ONE * base_scale, 0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	var travel_tween := create_tween()
	travel_tween.set_parallel(true)
	travel_tween.tween_property(popup, "position:y", popup.position.y - rise_distance, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	travel_tween.tween_property(popup, "rotation", 0.0, duration * 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	travel_tween.tween_property(popup, "modulate:a", 0.0, duration * 0.58).set_delay(duration * 0.42).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	travel_tween.chain().tween_callback(Callable(popup, "queue_free"))

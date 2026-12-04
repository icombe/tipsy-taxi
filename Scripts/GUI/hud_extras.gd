extends Control
## Extra HUD layer: wanted stars, bust/evade meters, speedometer, fare/streak/rank
## panel, style combo meter, centre banners and a vector minimap. Everything is
## built in code so the HUD scene stays simple.

const COLOR_GOLD := Color(1.0, 0.85, 0.3)
const COLOR_RED := Color(1.0, 0.28, 0.25)
const COLOR_BLUE := Color(0.3, 0.55, 1.0)
const STAR_SIZE := 26.0

var _car: Node = null
var _npc_manager: Node = null
var _police_manager: Node = null
var _roads := RoadPoints.new()

var _stars_control: Control
var _bust_box: Control
var _bust_bar: ProgressBar
var _evade_box: Control
var _evade_bar: ProgressBar
var _speed_label: Label
var _speed_unit: Label
var _drift_label: Label
var _info_label: Label
var _rank_label: Label
var _strikes_control: Control
var _combo_box: Control
var _combo_label: Label
var _combo_points: Label
var _combo_bar: ProgressBar
var _banner: Control
var _banner_label: Label
var _banner_sub: Label
var _banner_queue: Array[Dictionary] = []
var _banner_busy: bool = false
var _minimap: Control
var _flash_t: float = 0.0
var _last_strikes: int = 0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var game := get_parent().get_parent()
	_car = game.get_node_or_null("CarSphere")
	_npc_manager = game.get_node_or_null("NPCContainer")
	_police_manager = game.get_node_or_null("PoliceManager")
	_roads.build(game.get_node_or_null("Roads") as Node3D)

	_build_stars()
	_build_meters()
	_build_speedometer()
	_build_info_panel()
	_build_combo()
	_build_banner()
	_build_minimap()

	GameState.banner_requested.connect(_on_banner_requested)
	GameState.combo_changed.connect(_on_combo_changed)
	GameState.combo_banked.connect(_on_combo_banked)
	GameState.combo_dropped.connect(_on_combo_dropped)
	GameState.strikes_changed.connect(_on_strikes_changed)
	GameState.streak_changed.connect(func(_s): _refresh_info())
	GameState.rank_changed.connect(func(_i, _n): _refresh_info())
	_refresh_info()

func _exit_tree() -> void:
	for sig in [GameState.banner_requested, GameState.combo_changed, GameState.combo_banked, GameState.combo_dropped, GameState.strikes_changed, GameState.streak_changed, GameState.rank_changed]:
		for c in sig.get_connections():
			if c["callable"].get_object() == self:
				sig.disconnect(c["callable"])

# ------------------------------------------------------------------ builders

func _label(size: int, color: Color = Color.WHITE, outline: int = 10) -> Label:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.font_color = color
	ls.outline_size = outline
	ls.outline_color = Color(0, 0, 0, 0.9)
	l.label_settings = ls
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _bar(fill: Color, size: Vector2) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = size
	b.show_percentage = false
	b.min_value = 0.0
	b.max_value = 1.0
	b.step = 0.0
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.55)
	bg.set_corner_radius_all(6)
	bg.set_border_width_all(2)
	bg.border_color = Color(0, 0, 0, 0.8)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill
	fg.set_corner_radius_all(6)
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fg)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b

func _build_stars() -> void:
	_stars_control = Control.new()
	_stars_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stars_control.anchor_left = 0.5
	_stars_control.anchor_right = 0.5
	_stars_control.offset_left = -5 * STAR_SIZE * 1.25 * 0.5
	_stars_control.offset_right = 5 * STAR_SIZE * 1.25 * 0.5
	_stars_control.offset_top = 76
	_stars_control.offset_bottom = 76 + STAR_SIZE + 10
	_stars_control.draw.connect(_draw_stars)
	add_child(_stars_control)

func _build_meters() -> void:
	_bust_box = VBoxContainer.new()
	_bust_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bust_box.anchor_left = 0.5
	_bust_box.anchor_right = 0.5
	_bust_box.anchor_top = 0.62
	_bust_box.anchor_bottom = 0.62
	_bust_box.offset_left = -170
	_bust_box.offset_right = 170
	var bl := _label(34, COLOR_RED, 12)
	bl.text = "GETTING BUSTED - MOVE!"
	bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bust_box.add_child(bl)
	_bust_bar = _bar(COLOR_RED, Vector2(340, 22))
	_bust_box.add_child(_bust_bar)
	_bust_box.visible = false
	add_child(_bust_box)

	_evade_box = VBoxContainer.new()
	_evade_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_evade_box.anchor_left = 0.5
	_evade_box.anchor_right = 0.5
	_evade_box.offset_left = -110
	_evade_box.offset_right = 110
	_evade_box.offset_top = 116
	var el := _label(20, Color(0.75, 0.9, 1.0), 8)
	el.text = "LOSING THEM..."
	el.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_evade_box.add_child(el)
	_evade_bar = _bar(Color(0.4, 0.75, 1.0), Vector2(220, 12))
	_evade_box.add_child(_evade_bar)
	_evade_box.visible = false
	add_child(_evade_box)

func _build_speedometer() -> void:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.anchor_left = 1.0
	box.anchor_right = 1.0
	box.anchor_top = 1.0
	box.anchor_bottom = 1.0
	box.offset_left = -560
	box.offset_right = -300
	box.offset_top = -150
	box.offset_bottom = -20
	box.alignment = BoxContainer.ALIGNMENT_END
	add_child(box)
	_drift_label = _label(26, COLOR_BLUE, 8)
	_drift_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	box.add_child(_drift_label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	_speed_label = _label(72, Color.WHITE, 14)
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_speed_label)
	_speed_unit = _label(26, Color(1, 1, 1, 0.85), 8)
	_speed_unit.text = " km/h"
	_speed_unit.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_speed_unit.size_flags_vertical = Control.SIZE_SHRINK_END
	row.add_child(_speed_unit)

func _build_info_panel() -> void:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.anchor_left = 1.0
	box.anchor_right = 1.0
	box.offset_left = -420
	box.offset_right = -14
	box.offset_top = 62
	box.add_theme_constant_override("separation", 2)
	add_child(box)
	_info_label = _label(28, Color.WHITE, 9)
	_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	box.add_child(_info_label)
	_rank_label = _label(24, COLOR_GOLD, 8)
	_rank_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	box.add_child(_rank_label)
	_strikes_control = Control.new()
	_strikes_control.custom_minimum_size = Vector2(400, 34)
	_strikes_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strikes_control.draw.connect(_draw_strikes)
	box.add_child(_strikes_control)

func _build_combo() -> void:
	_combo_box = VBoxContainer.new()
	_combo_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combo_box.anchor_left = 1.0
	_combo_box.anchor_right = 1.0
	_combo_box.anchor_top = 0.5
	_combo_box.anchor_bottom = 0.5
	_combo_box.offset_left = -360
	_combo_box.offset_right = -24
	_combo_box.offset_top = 20
	_combo_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(_combo_box)
	_combo_label = _label(44, COLOR_GOLD, 12)
	_combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_combo_box.add_child(_combo_label)
	_combo_points = _label(30, Color.WHITE, 9)
	_combo_points.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_combo_box.add_child(_combo_points)
	_combo_bar = _bar(COLOR_GOLD, Vector2(336, 10))
	_combo_box.add_child(_combo_bar)
	_combo_box.visible = false
	_combo_box.pivot_offset = Vector2(336, 0)

func _build_banner() -> void:
	_banner = VBoxContainer.new()
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.anchor_left = 0.5
	_banner.anchor_right = 0.5
	_banner.anchor_top = 0.24
	_banner.anchor_bottom = 0.24
	_banner.offset_left = -600
	_banner.offset_right = 600
	_banner.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_banner)
	_banner_label = _label(78, Color.WHITE, 20)
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_child(_banner_label)
	_banner_sub = _label(34, Color.WHITE, 10)
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_child(_banner_sub)
	_banner.pivot_offset = Vector2(600, 60)
	_banner.visible = false

func _build_minimap() -> void:
	var frame := Panel.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.anchor_left = 1.0
	frame.anchor_right = 1.0
	frame.anchor_top = 1.0
	frame.anchor_bottom = 1.0
	frame.offset_left = -284
	frame.offset_right = -20
	frame.offset_top = -284
	frame.offset_bottom = -20
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.2, 0.12, 0.72)
	sb.set_corner_radius_all(132)
	sb.set_border_width_all(4)
	sb.border_color = Color(0, 0, 0, 0.85)
	frame.add_theme_stylebox_override("panel", sb)
	frame.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	add_child(frame)
	_minimap = Control.new()
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap.set_anchors_preset(Control.PRESET_FULL_RECT)
	_minimap.draw.connect(_draw_minimap)
	frame.add_child(_minimap)

# ------------------------------------------------------------------ per-frame

func _process(delta: float) -> void:
	_flash_t += delta
	_stars_control.queue_redraw()
	_minimap.queue_redraw()

	if _car and _car.has_method("get_planar_speed"):
		var kmh := int(_car.call("get_planar_speed") * 3.6)
		_speed_label.text = str(kmh)
		var boosting: bool = _car.call("is_boosting")
		_speed_label.label_settings.font_color = Color(1.0, 0.6, 0.2) if boosting else Color.WHITE
		var level: int = _car.call("get_drift_charge_level")
		if level == 2:
			_drift_label.text = "DRIFT BOOST II"
			_drift_label.label_settings.font_color = Color(1.0, 0.55, 0.15)
		elif level == 1:
			_drift_label.text = "DRIFT BOOST I"
			_drift_label.label_settings.font_color = COLOR_BLUE
		else:
			_drift_label.text = ""

	if _police_manager:
		var bust: float = _police_manager.call("get_bust_ratio")
		_bust_box.visible = bust > 0.01 and GameState.run_active
		_bust_bar.value = bust
		var ev: float = _police_manager.call("get_evade_ratio")
		_evade_box.visible = ev > 0.02 and GameState.stars > 0
		_evade_bar.value = ev

	if _banner_queue.size() > 0 and not _banner_busy:
		_show_next_banner()

# ------------------------------------------------------------------ drawing

func _star_points(center: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 10:
		var ang := -PI * 0.5 + i * PI / 5.0
		var rr := r if i % 2 == 0 else r * 0.45
		pts.append(center + Vector2(cos(ang), sin(ang)) * rr)
	return pts

func _draw_stars() -> void:
	var stars := GameState.stars
	var heat := GameState.heat
	var flash := fmod(_flash_t, 0.5) < 0.25
	for i in 5:
		var c := Vector2(STAR_SIZE * 0.62 + i * STAR_SIZE * 1.25, STAR_SIZE * 0.6)
		var pts := _star_points(c, STAR_SIZE * 0.55)
		var outline := pts.duplicate()
		outline.append(pts[0])
		var fill := Color(0, 0, 0, 0.35)
		if i < stars:
			fill = (COLOR_RED if flash else COLOR_BLUE) if stars >= 1 else COLOR_GOLD
		elif i == stars:
			# Partial progress toward the next star.
			var lo := 0.0 if i == 0 else GameState.STAR_THRESHOLDS[i - 1]
			var hi: float = GameState.STAR_THRESHOLDS[i]
			var t := clampf((heat - lo) / (hi - lo), 0.0, 1.0)
			fill = Color(1.0, 0.6, 0.2, 0.25 + 0.6 * t)
		_stars_control.draw_colored_polygon(pts, fill)
		_stars_control.draw_polyline(outline, Color(0, 0, 0, 0.9), 3.0, true)
		if i < stars:
			_stars_control.draw_polyline(outline, Color(1, 1, 1, 0.8), 1.2, true)

func _draw_strikes() -> void:
	var max_s := GameState.max_strikes
	var w := _strikes_control.size.x
	for i in max_s:
		var x := w - 26.0 - i * 40.0
		var rect := Rect2(x - 14, 4, 28, 26)
		var used := i < GameState.strikes
		_strikes_control.draw_rect(rect, Color(0.12, 0.12, 0.12, 0.75) if used else Color(1.0, 0.82, 0.2, 0.95))
		_strikes_control.draw_rect(rect, Color(0, 0, 0, 0.9), false, 2.5)
		if used:
			_strikes_control.draw_line(rect.position + Vector2(5, 5), rect.end - Vector2(5, 5), COLOR_RED, 4.0)
			_strikes_control.draw_line(Vector2(rect.end.x - 5, rect.position.y + 5), Vector2(rect.position.x + 5, rect.end.y - 5), COLOR_RED, 4.0)
		else:
			_strikes_control.draw_rect(Rect2(x - 5, 0, 10, 5), Color(1, 1, 1, 0.9))

func _draw_minimap() -> void:
	if _car == null or not is_instance_valid(_car):
		return
	var size := _minimap.size
	var center := size * 0.5
	var scale := 1.15 # pixels per metre
	var ppos: Vector3 = (_car as Node3D).global_position
	var fwd: Vector3 = _car.call("get_forward")
	var yaw := atan2(fwd.x, fwd.z)

	var to_map := func(world: Vector3) -> Vector2:
		var rel := Vector2(world.x - ppos.x, world.z - ppos.z)
		# Rotate so the car's heading points up on the map.
		var r := rel.rotated(yaw)
		return center + Vector2(-r.x, -r.y) * scale

	# Roads.
	for seg in _roads.segments:
		var gt: Transform3D = seg["transform"]
		var hx := gt.basis.x * 0.5
		var hz := gt.basis.z * 0.5
		var o := gt.origin
		var quad := PackedVector2Array([to_map.call(o - hx - hz), to_map.call(o + hx - hz), to_map.call(o + hx + hz), to_map.call(o - hx + hz)])
		_minimap.draw_colored_polygon(quad, Color(0.42, 0.42, 0.45, 0.95))

	# Pickups.
	for p in get_tree().get_nodes_in_group("pickups"):
		if (p as Node3D).visible:
			var mp: Vector2 = to_map.call((p as Node3D).global_position)
			if mp.distance_to(center) < size.x * 0.5:
				_minimap.draw_circle(mp, 3.0, Color(0.4, 1.0, 0.5))

	# Objective.
	if _npc_manager and _npc_manager.has_method("get_guidance_target"):
		var info: Dictionary = _npc_manager.call("get_guidance_target")
		if info.get("active", false):
			var tp: Vector2 = to_map.call(info["position"])
			var radius := size.x * 0.5 - 14.0
			var off := tp - center
			if off.length() > radius:
				tp = center + off.normalized() * radius
			var col := COLOR_GOLD if info.get("dropoff", false) else Color(0.3, 1.0, 0.45)
			var pulse := 8.0 + 3.0 * sin(_flash_t * 6.0)
			_minimap.draw_circle(tp, pulse + 3.0, Color(0, 0, 0, 0.8))
			_minimap.draw_circle(tp, pulse, col)

	# Police.
	for cop in get_tree().get_nodes_in_group("police"):
		var cp: Vector2 = to_map.call((cop as Node3D).global_position)
		var radius := size.x * 0.5 - 8.0
		var off := cp - center
		if off.length() > radius:
			cp = center + off.normalized() * radius
		var wrecked: bool = cop.call("is_wrecked")
		var col := Color(0.4, 0.4, 0.4) if wrecked else (COLOR_RED if fmod(_flash_t, 0.4) < 0.2 else COLOR_BLUE)
		_minimap.draw_circle(cp, 7.0, Color(0, 0, 0, 0.85))
		_minimap.draw_circle(cp, 5.5, col)

	# Player arrow.
	var arrow := PackedVector2Array([center + Vector2(0, -11), center + Vector2(8, 9), center + Vector2(0, 4), center + Vector2(-8, 9)])
	_minimap.draw_colored_polygon(arrow, Color(1.0, 0.85, 0.15))
	var outline := arrow.duplicate()
	outline.append(arrow[0])
	_minimap.draw_polyline(outline, Color(0, 0, 0), 2.0, true)

# ------------------------------------------------------------------ events

func _refresh_info() -> void:
	var fares: int = GameState.stats.get("fares", 0)
	var streak := GameState.streak
	var text := "Fares: %d" % fares
	if streak >= 2:
		text += "   Streak x%.1f" % GameState.get_streak_multiplier()
	_info_label.text = text
	_rank_label.text = GameState.get_rank_name()
	_strikes_control.queue_redraw()

func _on_strikes_changed(strikes: int, _max_strikes: int) -> void:
	_strikes_control.queue_redraw()
	if strikes > _last_strikes:
		var tw := create_tween()
		_strikes_control.modulate = Color(2, 0.5, 0.5)
		tw.tween_property(_strikes_control, "modulate", Color.WHITE, 0.6)
	_last_strikes = strikes
	_refresh_info()

func _on_combo_changed(chain_count: int, chain_points: int, ratio: float) -> void:
	if chain_count <= 0:
		if _combo_box.visible and _combo_box.modulate.a >= 0.99:
			var tw := create_tween()
			tw.tween_property(_combo_box, "modulate:a", 0.0, 0.35)
			tw.tween_callback(_hide_combo_box)
		return
	_combo_box.visible = true
	_combo_box.modulate.a = 1.0
	var mult := mini(chain_count, GameState.max_combo_multiplier)
	var new_text := "COMBO x%d" % mult if chain_count > 1 else "STYLE"
	if _combo_label.text != new_text:
		_combo_label.text = new_text
		_combo_box.scale = Vector2.ONE * 1.18
		create_tween().tween_property(_combo_box, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_combo_points.text = "+%d" % (chain_points * mult)
	_combo_bar.value = ratio

func _on_combo_banked(count: int, total: int) -> void:
	_combo_label.text = "BANKED!"
	_combo_points.text = "+%d" % total
	_combo_box.visible = true
	_combo_box.modulate = Color(0.6, 1.0, 0.6, 1.0)
	var tw := create_tween()
	tw.tween_interval(0.5)
	tw.tween_property(_combo_box, "modulate:a", 0.0, 0.4)
	tw.tween_callback(_hide_combo_box)
	if count >= 5:
		GameState.request_banner("SICK COMBO!", "x%d  +%d" % [mini(count, GameState.max_combo_multiplier), total], COLOR_GOLD)

func _on_combo_dropped(_count: int, lost: int) -> void:
	_combo_label.text = "WRECKED!"
	_combo_points.text = "-%d lost" % lost
	_combo_box.visible = true
	_combo_box.modulate = Color(1.0, 0.4, 0.4, 1.0)
	var tw := create_tween()
	tw.tween_interval(0.6)
	tw.tween_property(_combo_box, "modulate:a", 0.0, 0.4)
	tw.tween_callback(_hide_combo_box)

func _on_banner_requested(text: String, sub_text: String, color: Color) -> void:
	# Keep the queue short so banners never lag far behind the action.
	if _banner_queue.size() >= 2:
		_banner_queue.pop_front()
	_banner_queue.append({"text": text, "sub": sub_text, "color": color})

func _show_next_banner() -> void:
	var b: Dictionary = _banner_queue.pop_front()
	_banner_busy = true
	_banner_label.text = b["text"]
	_banner_label.label_settings.font_color = b["color"]
	_banner_sub.text = b["sub"]
	_banner_sub.visible = String(b["sub"]) != ""
	_banner.visible = true
	_banner.modulate.a = 1.0
	_banner.scale = Vector2.ONE * 0.4
	var tw := create_tween()
	tw.tween_property(_banner, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(1.3)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.35)
	tw.tween_callback(_hide_banner)

func _hide_combo_box() -> void:
	if GameState.chain_count > 0:
		return
	_combo_box.visible = false
	_combo_box.modulate = Color.WHITE

func _hide_banner() -> void:
	_banner.visible = false
	_banner_busy = false

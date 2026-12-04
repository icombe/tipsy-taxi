extends Node3D
## Runtime world polish: turns static street furniture and parked cars into
## smashable physics props, paints road markings and scatters pickups.

const Pickup := preload("res://Scripts/World/pickup.gd")

## Per-scene prop rules. Anything not listed is left untouched.
## mass, points, label, heat, metal, debris colour
const PROP_RULES := {
	"cone_2.tscn": {"mass": 0.4, "points": 6, "label": "Cone!", "heat": 0.4, "color": Color(1.0, 0.5, 0.15)},
	"box_2.tscn": {"mass": 0.8, "points": 8, "label": "Boxed!", "heat": 0.5, "color": Color(0.8, 0.6, 0.4)},
	"lightpost_single_2.tscn": {"mass": 5.0, "points": 25, "label": "Lights Out!", "heat": 2.0, "metal": true, "color": Color(0.3, 0.35, 0.3)},
	"lightpost_double_2.tscn": {"mass": 7.0, "points": 30, "label": "Lights Out!", "heat": 2.0, "metal": true, "color": Color(0.3, 0.35, 0.3)},
	"bench_2.tscn": {"mass": 3.0, "points": 15, "label": "Bench Press!", "heat": 1.0, "color": Color(0.6, 0.45, 0.3)},
	"bench_damaged_2.tscn": {"mass": 2.5, "points": 15, "label": "Bench Press!", "heat": 1.0, "color": Color(0.6, 0.45, 0.3)},
	"hay_bale_2.tscn": {"mass": 2.5, "points": 15, "label": "Hay There!", "heat": 0.5, "color": Color(0.95, 0.8, 0.35)},
	"debris_2.tscn": {"mass": 1.5, "points": 8, "label": "Debris!", "heat": 0.3, "color": Color(0.6, 0.6, 0.6)},
	"debris_wood_2.tscn": {"mass": 1.2, "points": 8, "label": "Splinters!", "heat": 0.3, "color": Color(0.7, 0.5, 0.3)},
	"grave_2.tscn": {"mass": 4.0, "points": 20, "label": "Grave Mistake!", "heat": 2.0, "color": Color(0.55, 0.55, 0.6)},
	"sedan.tscn": {"mass": 11.0, "points": 30, "label": "Fender Bender!", "heat": 2.5, "metal": true, "color": Color(0.9, 0.9, 0.9)},
	"sedan_sports.tscn": {"mass": 10.0, "points": 35, "label": "Fender Bender!", "heat": 2.5, "metal": true, "color": Color(0.9, 0.2, 0.2)},
	"suv_luxury.tscn": {"mass": 13.0, "points": 30, "label": "Fender Bender!", "heat": 2.5, "metal": true, "color": Color(0.2, 0.2, 0.25)},
	"van.tscn": {"mass": 14.0, "points": 30, "label": "Fender Bender!", "heat": 2.5, "metal": true, "color": Color(0.9, 0.9, 0.9)},
	"truck.tscn": {"mass": 16.0, "points": 35, "label": "Truck Tap!", "heat": 2.5, "metal": true, "color": Color(0.3, 0.5, 0.9)},
	"truck_flat.tscn": {"mass": 16.0, "points": 35, "label": "Truck Tap!", "heat": 2.5, "metal": true, "color": Color(0.9, 0.7, 0.2)},
	"ambulance.tscn": {"mass": 14.0, "points": 40, "label": "Ambulance Chaser!", "heat": 4.0, "metal": true, "color": Color(1, 1, 1)},
	"police.tscn": {"mass": 14.0, "points": 60, "label": "Cop Car Dent!", "heat": 9.0, "metal": true, "color": Color(0.15, 0.2, 0.5)},
}

@export var pickup_count: int = 22
@export var road_marking_min_length: float = 50.0
@export var road_marking_max_width: float = 26.0

var roads := RoadPoints.new()
var _rng := RandomNumberGenerator.new()
var _pickup_root: Node3D

func _ready() -> void:
	_rng.randomize()
	call_deferred("_dress")

func _dress() -> void:
	var game := get_parent()
	roads.build(game.get_node_or_null("Roads") as Node3D)
	_convert_props(game.get_node_or_null("Obstacles"))
	_paint_road_markings()
	_spawn_pickups()

# ------------------------------------------------------------------ props

func _convert_props(root: Node) -> void:
	if root == null:
		return
	for child in root.get_children():
		var file := child.scene_file_path.get_file()
		if not PROP_RULES.has(file):
			continue
		var rule: Dictionary = PROP_RULES[file]
		var body: RigidBody3D = null
		if child is RigidBody3D:
			body = child
		elif child is StaticBody3D:
			body = _static_to_rigid(child as StaticBody3D)
		if body == null:
			continue
		body.mass = rule["mass"]
		body.collision_layer = 4
		body.collision_mask = 1 | 2 | 4 | 8
		body.can_sleep = true
		body.sleeping = true
		body.linear_damp = 0.15
		body.angular_damp = 0.4
		body.add_to_group("smashable")
		body.set_meta("smash_points", rule["points"])
		body.set_meta("smash_label", rule["label"])
		body.set_meta("smash_heat", rule["heat"])
		body.set_meta("metal", rule.get("metal", false))
		body.set_meta("debris_color", rule["color"])

func _static_to_rigid(sb: StaticBody3D) -> RigidBody3D:
	var parent := sb.get_parent()
	var rb := RigidBody3D.new()
	rb.name = String(sb.name) + "_dyn"
	rb.transform = sb.transform
	parent.add_child(rb)
	parent.move_child(rb, sb.get_index())
	for c in sb.get_children():
		c.reparent(rb, false)
	parent.remove_child(sb)
	sb.queue_free()
	return rb

# ------------------------------------------------------------------ road markings

func _paint_road_markings() -> void:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
instance uniform float seg_len = 100.0;
uniform vec4 paint : source_color = vec4(0.95, 0.85, 0.35, 1.0);
void fragment() {
	float d = fract(UV.y * seg_len / 7.0);
	float dash = step(d, 0.5);
	float edge = smoothstep(0.0, 0.12, UV.x) * smoothstep(1.0, 0.88, UV.x);
	ALBEDO = paint.rgb;
	ROUGHNESS = 0.7;
	ALPHA = dash * edge * 0.9;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	var root := Node3D.new()
	root.name = "RoadMarkings"
	add_child(root)
	for seg in roads.segments:
		var length: float = seg["length"]
		var width: float = seg["width"]
		if length < road_marking_min_length or width > road_marking_max_width or width < 8.0:
			continue
		var plane := PlaneMesh.new()
		plane.size = Vector2(0.45, length * 0.97)
		plane.material = mat
		var mi := MeshInstance3D.new()
		mi.mesh = plane
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		var gt: Transform3D = seg["transform"]
		var axis: Vector3 = seg["axis"]
		axis.y = 0.0
		axis = axis.normalized()
		var center := gt.origin
		center.y = float(seg["top_y"]) + 0.025
		mi.global_position = center
		mi.look_at(center + axis, Vector3.UP)
		mi.set_instance_shader_parameter("seg_len", length)

# ------------------------------------------------------------------ pickups

func _spawn_pickups() -> void:
	_pickup_root = Node3D.new()
	_pickup_root.name = "Pickups"
	add_child(_pickup_root)
	var kinds := ["cash", "cash", "cash", "clock", "nitro"]
	for i in pickup_count:
		var p := Pickup.new()
		p.kind = kinds[i % kinds.size()]
		_pickup_root.add_child(p)
		p.global_position = _random_pickup_position()
		p.collected.connect(_on_pickup_collected)

func _random_pickup_position() -> Vector3:
	for attempt in 20:
		var sample := roads.random_point(_rng, 0.3)
		if sample.is_empty():
			break
		var pos: Vector3 = sample["position"] + Vector3.UP * 1.6
		var ok := true
		for other in _pickup_root.get_children():
			if (other as Node3D).global_position.distance_to(pos) < 35.0:
				ok = false
				break
		if ok:
			return pos
	var fallback := roads.random_point(_rng, 0.3)
	return (fallback.get("position", Vector3.ZERO) as Vector3) + Vector3.UP * 1.6

func _on_pickup_collected(pickup: Node3D) -> void:
	await get_tree().create_timer(18.0, false).timeout
	if is_instance_valid(pickup):
		pickup.global_position = _random_pickup_position()
		pickup.call("respawn")

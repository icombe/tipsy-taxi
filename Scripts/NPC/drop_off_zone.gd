extends Node3D

@export var npc_manager_path: NodePath

var npc_manager: Node = null
@onready var _trigger_area: Area3D = $Area3D

func _ready() -> void:
	npc_manager = get_node_or_null(npc_manager_path)
	if npc_manager == null:
		push_warning("DropOffZone: npc_manager_path is not set to a valid node.")

	if _trigger_area == null:
		push_error("DropOffZone: Missing child Area3D named 'Area3D'.")
		return

	_build_ring()
	set_zone_active(false)
	_trigger_area.body_entered.connect(_on_body_entered)

var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _t: float = 0.0

func _build_ring() -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = 6.2
	torus.outer_radius = 7.0
	torus.rings = 48
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.albedo_color = Color(1.0, 0.85, 0.3, 0.9)
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	torus.material = _ring_mat
	_ring = MeshInstance3D.new()
	_ring.mesh = torus
	_ring.scale = Vector3(1.0, 0.15, 1.0)
	_ring.position = Vector3(0, 0.6, 0)
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)

func _process(delta: float) -> void:
	if not visible or _ring == null:
		return
	_t += delta
	var pulse := 0.5 + 0.5 * sin(_t * 4.0)
	_ring.scale = Vector3(1.0 + pulse * 0.08, 0.15, 1.0 + pulse * 0.08)
	_ring_mat.albedo_color.a = 0.55 + 0.4 * pulse

func set_dropoff_position(world_position: Vector3) -> void:
	if is_inside_tree():
		global_position = world_position
	else:
		position = world_position

func set_zone_active(is_active: bool) -> void:
	visible = is_active
	if _trigger_area:
		_trigger_area.set_deferred("monitoring", is_active)
		_trigger_area.set_deferred("monitorable", is_active)

func _on_body_entered(body: Node) -> void:
	if not body.is_in_group("player_car"):
		return

	if npc_manager and npc_manager.has_method("on_player_entered_dropoff"):
		npc_manager.call("on_player_entered_dropoff", global_position)

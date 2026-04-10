extends Node3D

signal car_contacted(npc: Node3D, car: Node3D)
signal ragdoll_finished(npc: Node3D)
signal cooldown_finished(npc: Node3D)

enum NpcState {
	IDLE,
	AWAITING_PICKUP,
	IN_CAR,
	AWAITING_DROPOFF,
	RAGDOLL,
	COOLDOWN,
}

@export var face_turn_speed: float = 8.0
@export var ragdoll_fade_duration_seconds: float = 10.0
@export var ragdoll_hold_before_fade_seconds: float = 4.0
@export var dropoff_wait_before_fade_seconds: float = 5.0
@export var dropoff_fade_duration_seconds: float = 1.0
@export var dropoff_car_side_offset: Vector3 = Vector3(2.0, 0.0, 0.0)
@export var ragdoll_mass: float = 1.8
@export var ragdoll_impulse_scale: float = 14.0
@export var ragdoll_upward_impulse: float = 8.0
@export var ragdoll_torque_impulse_strength: float = 6.0
@export var arrow_anchor_bobble_speed: float = 3.0
@export var arrow_anchor_bobble_height: float = 0.4
@export var ground_snap_cast_up_distance: float = 2.0
@export var ground_snap_cast_down_distance: float = 30.0

const NPC_BODY_COLLISION_LAYER := 2
const NPC_BODY_COLLISION_MASK := 11

@onready var _visual_root: Node3D = $VisualRoot
@onready var _hitbox: Area3D = $Hitbox
@onready var _body: RigidBody3D = $Body
@onready var _respawn_timer: Timer = $RespawnTimer
@onready var _despawn_timer: Timer = $DespawnTimer
@onready var _arrow_anchor: Node3D = $ArrowAnchor
@onready var _pickup_indicator_arrow: Node3D = $ArrowAnchor.get_node_or_null("Arrow") as Node3D

var state: NpcState = NpcState.IDLE
var home_transform: Transform3D
var car_seat_offset: Vector3 = Vector3(0.45, 1.0, 0.15)

var _player_car: Node3D = null
var _is_visual_reparented_to_body: bool = false
var _fade_tween: Tween = null
var _arrow_anchor_home_y: float = 0.0
var _bobble_time: float = 0.0
var _visual_root_home_transform: Transform3D
var _body_home_transform: Transform3D

func _ready() -> void:
	global_position = _snap_position_to_ground(global_position)
	home_transform = global_transform
	_hitbox.body_entered.connect(_on_hitbox_body_entered)
	_respawn_timer.timeout.connect(_on_respawn_timer_timeout)
	_despawn_timer.timeout.connect(_on_despawn_timer_timeout)
	_body.mass = ragdoll_mass
	_ensure_player_car_reference()
	_visual_root_home_transform = _visual_root.transform
	_body_home_transform = _body.transform
	_set_body_physics_enabled(false)
	_set_visual_transparency(0.0)
	_set_pickup_indicator_visible(false)
	_arrow_anchor.visible = false
	_arrow_anchor_home_y = _arrow_anchor.position.y

func _process(delta: float) -> void:
	if not is_instance_valid(_player_car):
		_ensure_player_car_reference()

	if state == NpcState.IN_CAR and _player_car:
		global_position = _player_car.global_position + (_player_car.global_transform.basis * car_seat_offset)
		return

	if state in [NpcState.IDLE, NpcState.AWAITING_PICKUP, NpcState.AWAITING_DROPOFF, NpcState.COOLDOWN] and _player_car:
		_face_toward_car(delta)

	if state == NpcState.AWAITING_PICKUP and _arrow_anchor:
		_bobble_time += delta
		var bobble_offset := sin(_bobble_time * arrow_anchor_bobble_speed * TAU) * arrow_anchor_bobble_height
		_arrow_anchor.position.y = _arrow_anchor_home_y + bobble_offset
	else:
		_bobble_time = 0.0
		if _arrow_anchor:
			_arrow_anchor.position.y = _arrow_anchor_home_y

func _set_pickup_indicator_visible(indicator_visible: bool) -> void:
	if _pickup_indicator_arrow:
		_pickup_indicator_arrow.visible = indicator_visible

func set_player_car(car: Node3D) -> void:
	_player_car = car

func set_home_transform(transform_value: Transform3D) -> void:
	var snapped_transform := transform_value
	snapped_transform.origin = _snap_position_to_ground(transform_value.origin)
	home_transform = snapped_transform
	global_transform = snapped_transform

func set_awaiting_pickup(is_active: bool) -> void:
	if state == NpcState.IN_CAR or state == NpcState.AWAITING_DROPOFF or state == NpcState.RAGDOLL or state == NpcState.COOLDOWN:
		return

	state = NpcState.AWAITING_PICKUP if is_active else NpcState.IDLE
	_set_hitbox_active(true)
	visible = true
	_set_pickup_indicator_visible(is_active)
	if _arrow_anchor:
		# Only show arrow for the active pickup target
		_arrow_anchor.visible = (is_active and state == NpcState.AWAITING_PICKUP)
		_bobble_time = 0.0

func can_be_selected_for_pickup() -> bool:
	return (state == NpcState.IDLE or state == NpcState.AWAITING_PICKUP) and visible

func pickup_into_car(car: Node3D) -> void:
	_player_car = car
	state = NpcState.AWAITING_DROPOFF
	# TODO: later display NPC seated inside the car interior.
	visible = false
	_set_hitbox_active(false)
	_set_body_physics_enabled(false)
	_set_pickup_indicator_visible(false)

func drop_off_at(world_position: Vector3, cooldown_seconds: float, car: Node3D = null) -> void:
	var dropoff_position := world_position
	if is_instance_valid(car):
		var right_dir := car.global_transform.basis.x
		right_dir.y = 0.0
		right_dir = right_dir.normalized()
		var forward_dir := car.global_transform.basis.z
		forward_dir.y = 0.0
		forward_dir = forward_dir.normalized()

		dropoff_position = car.global_position
		dropoff_position += right_dir * dropoff_car_side_offset.x
		dropoff_position += Vector3.UP * dropoff_car_side_offset.y
		dropoff_position += forward_dir * dropoff_car_side_offset.z
		dropoff_position.y = world_position.y

	global_position = _snap_position_to_ground(dropoff_position)
	state = NpcState.COOLDOWN
	visible = true
	_set_hitbox_active(false)
	_set_body_physics_enabled(false)
	_set_visual_transparency(0.0)
	_set_pickup_indicator_visible(false)
	if _arrow_anchor:
		_arrow_anchor.visible = false

	_respawn_timer.stop()
	_despawn_timer.stop()
	if _fade_tween:
		_fade_tween.kill()
		_fade_tween = null

	var wait_before_fade_seconds := maxf(cooldown_seconds, 0.0)
	if is_equal_approx(wait_before_fade_seconds, 0.0):
		wait_before_fade_seconds = dropoff_wait_before_fade_seconds

	_fade_tween = create_tween()
	_fade_tween.tween_interval(wait_before_fade_seconds)
	_fade_tween.tween_method(_set_visual_transparency, 0.0, 1.0, dropoff_fade_duration_seconds)
	_fade_tween.tween_callback(Callable(self, "_finish_dropoff_sequence"))

func hit_by_car(car_linear_velocity: Vector3) -> void:
	if state == NpcState.IN_CAR or state == NpcState.AWAITING_PICKUP or state == NpcState.AWAITING_DROPOFF or state == NpcState.RAGDOLL or state == NpcState.COOLDOWN:
		return

	state = NpcState.RAGDOLL
	_respawn_timer.stop()
	_despawn_timer.stop()
	_set_hitbox_active(false)
	visible = true
	_set_pickup_indicator_visible(false)
	if _arrow_anchor:
		_arrow_anchor.visible = false

	if _fade_tween:
		_fade_tween.kill()
		_fade_tween = null

	var horizontal_velocity := car_linear_velocity
	horizontal_velocity.y = 0.0
	var impact_direction := horizontal_velocity.normalized()
	if impact_direction.length_squared() < 0.001:
		impact_direction = (global_position - _body.global_position).normalized()

	var impact_speed := maxf(horizontal_velocity.length(), 8.0)
	var impulse := (impact_direction * impact_speed * ragdoll_impulse_scale) + Vector3.UP * ragdoll_upward_impulse
	var torque_dir := Vector3(randf_range(-1.0, 1.0), randf_range(0.2, 1.0), randf_range(-1.0, 1.0)).normalized()

	_start_rigidbody_ragdoll(impulse, torque_dir)

	_despawn_timer.stop()
	_despawn_timer.wait_time = ragdoll_hold_before_fade_seconds + ragdoll_fade_duration_seconds
	_despawn_timer.start()

	_fade_tween = create_tween()
	_fade_tween.tween_interval(ragdoll_hold_before_fade_seconds)
	_fade_tween.tween_method(_set_visual_transparency, 0.0, 1.0, ragdoll_fade_duration_seconds)

func _face_toward_car(delta: float) -> void:
	var to_car := _player_car.global_position - global_position
	to_car.y = 0.0
	if to_car.length_squared() < 0.0001:
		return

	var target_yaw := atan2(to_car.x, to_car.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(face_turn_speed * delta, 0.0, 1.0))

func _on_hitbox_body_entered(body: Node) -> void:
	if not body:
		return

	var car_node := _resolve_player_car_node(body)
	if not car_node:
		return

	emit_signal("car_contacted", self, car_node)

func _resolve_player_car_node(body: Node) -> Node3D:
	var current := body
	while current:
		if current is Node3D and current.is_in_group("player_car"):
			return current as Node3D
		current = current.get_parent()

	return null

func _on_despawn_timer_timeout() -> void:
	if _fade_tween:
		_fade_tween.kill()
		_fade_tween = null

	_respawn_to_home()
	emit_signal("ragdoll_finished", self)

func _on_respawn_timer_timeout() -> void:
	if state == NpcState.COOLDOWN:
		_finish_dropoff_sequence()

func _finish_dropoff_sequence() -> void:
	if _fade_tween:
		_fade_tween.kill()
		_fade_tween = null
	_respawn_to_home()
	emit_signal("cooldown_finished", self)

func _respawn_to_home() -> void:
	if _is_visual_reparented_to_body:
		_visual_root.reparent(self, true)
		_is_visual_reparented_to_body = false

	_respawn_timer.stop()
	_despawn_timer.stop()
	_set_body_physics_enabled(false)

	var snapped_home_transform := home_transform
	snapped_home_transform.origin = _snap_position_to_ground(home_transform.origin)
	home_transform = snapped_home_transform
	global_transform = snapped_home_transform
	_visual_root.transform = _visual_root_home_transform
	_body.transform = _body_home_transform
	_body.linear_velocity = Vector3.ZERO
	_body.angular_velocity = Vector3.ZERO
	_set_visual_transparency(0.0)
	visible = true
	_set_hitbox_active(true)
	state = NpcState.IDLE
	_set_pickup_indicator_visible(false)
	if _arrow_anchor:
		_arrow_anchor.visible = false
		_arrow_anchor.position.y = _arrow_anchor_home_y

func _snap_position_to_ground(world_position: Vector3) -> Vector3:
	var world := get_world_3d()
	if world == null:
		return world_position

	var query_from := world_position + Vector3.UP * maxf(ground_snap_cast_up_distance, 0.0)
	var query_to := world_position + Vector3.DOWN * maxf(ground_snap_cast_down_distance, 0.0)
	var ray_query := PhysicsRayQueryParameters3D.create(query_from, query_to)
	ray_query.collide_with_areas = false

	var hit := world.direct_space_state.intersect_ray(ray_query)
	if hit.is_empty() or not hit.has("position"):
		return world_position

	var snapped_position := world_position
	snapped_position.y = (hit["position"] as Vector3).y
	return snapped_position

func _start_rigidbody_ragdoll(impulse: Vector3, torque_dir: Vector3) -> void:
	if not _is_visual_reparented_to_body:
		_visual_root.reparent(_body, true)
		_is_visual_reparented_to_body = true

	_set_body_physics_enabled(true)
	_body.apply_central_impulse(impulse)
	_body.apply_torque_impulse(torque_dir * ragdoll_torque_impulse_strength)

func _set_hitbox_active(is_active: bool) -> void:
	_hitbox.set_deferred("monitoring", is_active)
	_hitbox.set_deferred("monitorable", is_active)

func _ensure_player_car_reference() -> void:
	var cars := get_tree().get_nodes_in_group("player_car")
	if not cars.is_empty():
		_player_car = cars[0] as Node3D

func _set_body_physics_enabled(is_enabled: bool) -> void:
	if is_enabled:
		_body.collision_layer = NPC_BODY_COLLISION_LAYER
		_body.collision_mask = NPC_BODY_COLLISION_MASK
		_body.freeze = false
		_body.sleeping = false
		return

	_body.collision_layer = 0
	_body.collision_mask = 0
	_body.freeze = true
	_body.sleeping = true
	_body.linear_velocity = Vector3.ZERO
	_body.angular_velocity = Vector3.ZERO

func _set_visual_transparency(value: float) -> void:
	var clamped_value := clampf(value, 0.0, 1.0)
	for child in _visual_root.get_children():
		_set_transparency_recursive(child, clamped_value)

func _set_transparency_recursive(node: Node, transparency_value: float) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).transparency = transparency_value

	for child in node.get_children():
		_set_transparency_recursive(child, transparency_value)

extends Node

@export var npc_scene: PackedScene = preload("res://Scenes/NPC/npc.tscn")
@export var delivery_time_seconds: float = 60.0
@export var post_dropoff_cooldown_seconds: float = 5.0
@export var minimum_dropoff_distance: float = 120.0
@export var base_delivery_points: int = 200
@export var npc_hit_penalty_base_points: int = 50
@export var guidance_yaw_offset_degrees: float = 0.0
@export var guidance_turn_lerp_speed: float = 8.0
@export var debug_force_marker3d12_first: bool = true

var _npcs: Array[Node3D] = []
var _spawn_points: Array[Node3D] = []
var _active_pickup_npc: Node3D = null
var _carried_npc: Node3D = null
var _player_car: Node3D = null
var _dropoff_zone: Node3D = null
var _active_dropoff_position: Vector3 = Vector3.ZERO
var _guidance_target_position: Vector3 = Vector3.ZERO
var _guidance_arrow_pivot: Node3D = null
var _guidance_arrow_visual: Node3D = null
var _trip_elapsed_seconds: float = 0.0
var _trip_impairment_integral: float = 0.0
var _game_over: bool = false

func _ready() -> void:
	randomize()
	_find_player_car()
	_find_dropoff_zone()
	_connect_timer_signals()
	_ensure_guidance_arrow()
	_spawn_npcs_from_markers()
	_select_next_pickup_npc()
	set_process(true)

func _process(delta: float) -> void:
	if _carried_npc and not _game_over:
		_trip_elapsed_seconds += delta
		_trip_impairment_integral += GlobalActions.get_impairment_ratio() * delta

	_update_guidance_arrow(delta)

func _connect_timer_signals() -> void:
	if DeliveryTimer.has_signal("timer_expired") and not DeliveryTimer.timer_expired.is_connected(_on_delivery_timer_expired):
		DeliveryTimer.timer_expired.connect(_on_delivery_timer_expired)

func _find_dropoff_zone() -> void:
	_dropoff_zone = get_node_or_null("../DropOffZone") as Node3D
	if _dropoff_zone and _dropoff_zone.has_method("set_zone_active"):
		_dropoff_zone.call("set_zone_active", false)

func _find_player_car() -> void:
	var candidates: Array[Node3D] = []

	var fallback_car := get_node_or_null("../Car") as Node3D
	if fallback_car:
		candidates.append(fallback_car)

	var fallback_car_sphere := get_node_or_null("../CarSphere") as Node3D
	if fallback_car_sphere:
		candidates.append(fallback_car_sphere)

	var cars := get_tree().get_nodes_in_group("player_car")
	for car_node in cars:
		if car_node is Node3D:
			candidates.append(car_node as Node3D)

	for candidate in candidates:
		if not is_instance_valid(candidate):
			continue
		if candidate.get_node_or_null("ArrowAnchor") is Node3D:
			_player_car = candidate
			return

	if not candidates.is_empty():
		_player_car = candidates[0]

func _ensure_guidance_arrow() -> void:
	if not _player_car:
		_find_player_car()
	if not _player_car:
		_guidance_arrow_pivot = null
		_guidance_arrow_visual = null
		return

	var anchor := _player_car.get_node_or_null("ArrowAnchor") as Node3D
	if not anchor:
		_guidance_arrow_pivot = null
		_guidance_arrow_visual = null
		return

	var car_arrow := anchor.get_node_or_null("carArrow") as Node3D
	if not car_arrow:
		_guidance_arrow_pivot = null
		_guidance_arrow_visual = null
		return

	_guidance_arrow_pivot = anchor
	_guidance_arrow_visual = car_arrow
	_guidance_arrow_visual.visible = _guidance_target_position != Vector3.ZERO and not _game_over

func _set_guidance_target(position: Vector3, is_active: bool) -> void:
	_guidance_target_position = position
	if not is_instance_valid(_guidance_arrow_pivot) or not is_instance_valid(_guidance_arrow_visual):
		_ensure_guidance_arrow()
	if is_instance_valid(_guidance_arrow_visual):
		_guidance_arrow_visual.visible = is_active

func _update_guidance_arrow(delta: float) -> void:
	if not _player_car:
		_find_player_car()
	if not _player_car:
		return

	_ensure_guidance_arrow()
	if not is_instance_valid(_guidance_arrow_pivot) or not is_instance_valid(_guidance_arrow_visual):
		return

	if not _guidance_arrow_visual.visible:
		return

	if _carried_npc and is_instance_valid(_dropoff_zone):
		_guidance_target_position = (_dropoff_zone as Node3D).global_position

	var parent_node := _guidance_arrow_pivot.get_parent() as Node3D
	if not parent_node:
		return

	var local_target := parent_node.to_local(_guidance_target_position)
	var to_target_local := local_target - _guidance_arrow_pivot.position
	to_target_local.y = 0.0
	if to_target_local.length_squared() < 0.01:
		return

	# Keep guidance rotation planar and deterministic for stable directional feedback.
	var target_yaw := atan2(to_target_local.x, to_target_local.z) + deg_to_rad(guidance_yaw_offset_degrees)
	var lerp_weight := clampf(guidance_turn_lerp_speed * delta, 0.0, 1.0)
	_guidance_arrow_pivot.rotation.y = lerp_angle(_guidance_arrow_pivot.rotation.y, target_yaw, lerp_weight)

func _get_car_impact_velocity(car: Node3D) -> Vector3:
	if not car:
		return Vector3.ZERO

	if car.has_method("get_impact_velocity"):
		return car.call("get_impact_velocity") as Vector3

	if car is VehicleBody3D:
		return (car as VehicleBody3D).linear_velocity

	return Vector3.ZERO

func _spawn_npcs_from_markers() -> void:
	for child in get_children():
		child.queue_free()

	_npcs.clear()
	_spawn_points.clear()
	_active_pickup_npc = null
	_carried_npc = null

	var spawn_root := get_node_or_null("../SpawnZones") as Node3D
	if not spawn_root:
		push_warning("NPCManager: Missing ../SpawnZones node.")
		return

	for marker in spawn_root.get_children():
		if not marker is Node3D:
			continue

		_spawn_points.append(marker as Node3D)

		var npc := npc_scene.instantiate() as Node3D
		if not npc:
			continue

		add_child(npc)
		npc.global_transform = (marker as Node3D).global_transform
		_npcs.append(npc)

		if npc.has_method("set_home_transform"):
			npc.call("set_home_transform", (marker as Node3D).global_transform)
		if npc.has_method("set_player_car") and _player_car:
			npc.call("set_player_car", _player_car)
		if npc.has_method("set_awaiting_pickup"):
			npc.call("set_awaiting_pickup", false)

		if npc.has_signal("car_contacted"):
			npc.connect("car_contacted", _on_npc_car_contacted)
		if npc.has_signal("ragdoll_finished"):
			npc.connect("ragdoll_finished", _on_npc_available_again)
		if npc.has_signal("cooldown_finished"):
			npc.connect("cooldown_finished", _on_npc_available_again)

func _pick_dropoff_position_for(pickup_position: Vector3) -> Vector3:
	if _spawn_points.is_empty():
		return pickup_position + Vector3(0.0, 0.0, 60.0)

	var candidates: Array[Node3D] = []
	var fallback_marker: Node3D = _spawn_points[0]
	var farthest_distance_sq := -1.0

	for marker in _spawn_points:
		if not is_instance_valid(marker):
			continue

		var distance_sq := pickup_position.distance_squared_to(marker.global_position)
		if distance_sq > farthest_distance_sq:
			farthest_distance_sq = distance_sq
			fallback_marker = marker

		if distance_sq >= minimum_dropoff_distance * minimum_dropoff_distance:
			candidates.append(marker)

	if candidates.is_empty():
		return fallback_marker.global_position

	var random_marker := candidates[randi() % candidates.size()]
	return random_marker.global_position

func _select_next_pickup_npc() -> void:
	if _carried_npc or _game_over:
		return

	var eligible: Array[Node3D] = []
	for npc in _npcs:
		if not is_instance_valid(npc):
			continue
		if npc.has_method("can_be_selected_for_pickup") and npc.call("can_be_selected_for_pickup"):
			eligible.append(npc)

	if eligible.is_empty():
		_active_pickup_npc = null
		_set_guidance_target(Vector3.ZERO, false)
		return

	for npc in _npcs:
		if is_instance_valid(npc) and npc.has_method("set_awaiting_pickup"):
			npc.call("set_awaiting_pickup", false)

	if debug_force_marker3d12_first and not eligible.is_empty():
		# Debug: always pick the NPC spawned at Marker3D12 (last marker at high Y position)
		var marker3d12_npc = null
		for npc in eligible:
			if is_instance_valid(npc) and npc.global_position.y > 10.0:
				marker3d12_npc = npc
				break
		if marker3d12_npc:
			_active_pickup_npc = marker3d12_npc
			print("DEBUG: Selected NPC at Marker3D12 for pickup: ", marker3d12_npc.global_position)
		else:
			_active_pickup_npc = eligible[randi() % eligible.size()]
	else:
		_active_pickup_npc = eligible[randi() % eligible.size()]
	if _active_pickup_npc and _active_pickup_npc.has_method("set_awaiting_pickup"):
		_active_pickup_npc.call("set_awaiting_pickup", true)
		_active_dropoff_position = _pick_dropoff_position_for(_active_pickup_npc.global_position)
		_set_guidance_target(_active_pickup_npc.global_position, true)

	if _dropoff_zone and _dropoff_zone.has_method("set_zone_active"):
		_dropoff_zone.call("set_zone_active", false)

func _on_npc_car_contacted(npc: Node3D, car: Node3D) -> void:
	if _game_over:
		return

	if _carried_npc and npc != _carried_npc:
		_apply_npc_hit_penalty(npc)
		if npc and npc.has_method("hit_by_car"):
			npc.call("hit_by_car", _get_car_impact_velocity(car))
		return

	if npc == _active_pickup_npc and not _carried_npc:
		_carried_npc = npc
		_active_pickup_npc = null
		npc.call("pickup_into_car", car)
		_trip_elapsed_seconds = 0.0
		_trip_impairment_integral = 0.0
		if is_instance_valid(_dropoff_zone):
			# Use the manually placed Game child DropOffZone as the single active destination.
			_active_dropoff_position = (_dropoff_zone as Node3D).global_position
		if _dropoff_zone and _dropoff_zone.has_method("set_zone_active"):
			_dropoff_zone.call("set_zone_active", true)
		if is_instance_valid(_dropoff_zone):
			_set_guidance_target((_dropoff_zone as Node3D).global_position, true)
		else:
			_set_guidance_target(_active_dropoff_position, true)
		DeliveryTimer.start_timer(delivery_time_seconds)
	else:
		_apply_npc_hit_penalty(npc)
		if npc and npc.has_method("hit_by_car"):
			npc.call("hit_by_car", _get_car_impact_velocity(car))

func _apply_npc_hit_penalty(npc: Node3D) -> void:
	var impairment_ratio := clampf(GlobalActions.get_impairment_ratio(), 0.0, 1.0)
	var loss_multiplier := 1.0 + (impairment_ratio * 1.0)
	var truncated_multiplier = floor(loss_multiplier * 100.0) / 100.0
	var loss_points := int(floor(float(npc_hit_penalty_base_points) * truncated_multiplier))
	loss_points = maxi(loss_points, 1)

	ScoreManager.add_raw_points(-loss_points, "npc_hit_penalty", npc.global_position if npc else Vector3.ZERO, npc != null, npc_hit_penalty_base_points, truncated_multiplier)


func _on_npc_available_again(_npc: Node3D) -> void:
	if not _active_pickup_npc and not _carried_npc:
		_select_next_pickup_npc()

func on_player_entered_dropoff(_dropoff_position: Vector3) -> void:
	if not _carried_npc or _game_over:
		return

	var delivery_duration := maxf(delivery_time_seconds, 0.001)
	var time_used_ratio := clampf(_trip_elapsed_seconds / delivery_duration, 0.0, 1.0)
	var time_points := int(floor(float(base_delivery_points) * (1.0 - time_used_ratio)))
	time_points = maxi(time_points, 1)

	var average_impairment_ratio := 0.0
	if _trip_elapsed_seconds > 0.001:
		average_impairment_ratio = clampf(_trip_impairment_integral / _trip_elapsed_seconds, 0.0, 1.0)
	var impairment_multiplier := 1.0 + (average_impairment_ratio * 2.0)
	var truncated_multiplier = floor(impairment_multiplier * 100.0) / 100.0
	var awarded_points := int(floor(float(time_points) * truncated_multiplier))
	awarded_points = maxi(awarded_points, 1)

	if ScoreManager.has_method("add_raw_points"):
		ScoreManager.add_raw_points(awarded_points, "dropoff", _active_dropoff_position, true, time_points, truncated_multiplier)
	else:
		ScoreManager.add_points(awarded_points)

	_carried_npc.call("drop_off_at", _active_dropoff_position, post_dropoff_cooldown_seconds, _player_car)
	_carried_npc = null
	_trip_elapsed_seconds = 0.0
	_trip_impairment_integral = 0.0
	DeliveryTimer.stop_timer()

	if _dropoff_zone and _dropoff_zone.has_method("set_zone_active"):
		_dropoff_zone.call("set_zone_active", false)
	_set_guidance_target(Vector3.ZERO, false)
	_select_next_pickup_npc()

func _on_delivery_timer_expired() -> void:
	if _game_over:
		return

	_game_over = true
	if _dropoff_zone and _dropoff_zone.has_method("set_zone_active"):
		_dropoff_zone.call("set_zone_active", false)
	_set_guidance_target(Vector3.ZERO, false)

	for npc in _npcs:
		if is_instance_valid(npc) and npc.has_method("set_awaiting_pickup"):
			npc.call("set_awaiting_pickup", false)

	push_warning("Delivery failed: timer expired. Game loop halted.")

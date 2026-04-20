extends Node

signal game_over_requested
signal npc_picked_up(npc: Node3D)
signal npc_dropped_off(npc: Node3D)

const CASH_REGISTER_STREAM: AudioStream = preload("res://Audio/Gameplay/cash_register.mp3")
const OPENING_CAN_STREAM: AudioStream = preload("res://Audio/Gameplay/opening-can.mp3")
const SIP_STREAM: AudioStream = preload("res://Audio/Gameplay/sip.mp3")
const HEY_VOICE_STREAM: AudioStream = preload("res://Audio/Gameplay/VoiceLines/hey.mp3")
const PICKUP_VOICE_STREAMS: Array[AudioStream] = [
	preload("res://Audio/Gameplay/VoiceLines/do_you_take_credit_card.mp3"),
	preload("res://Audio/Gameplay/VoiceLines/dont_have_all_day.mp3"),
	preload("res://Audio/Gameplay/VoiceLines/hi_there.mp3"),
	preload("res://Audio/Gameplay/VoiceLines/hurry_please.mp3"),
	preload("res://Audio/Gameplay/VoiceLines/quickly_now.mp3"),
	preload("res://Audio/Gameplay/VoiceLines/take_the_fastest_route.mp3"),
]

@export var npc_scene: PackedScene = preload("res://Scenes/NPC/npc.tscn")
@export var dropoff_zone_scene: PackedScene = preload("res://Scenes/NPC/DropOffZone.tscn")
@export var delivery_time_seconds: float = 30.0 # starting delivery time; actual delivery time may be reduced by waiting at pickup and is capped by minimum_delivery_time_seconds
@export var minimum_delivery_time_seconds: float = 8.0 # cap on minimum possible delivery time
@export var max_timer_loss_per_delivery_seconds: float = 4.0 # cap on how much delivery time can be lost
@export var pickup_wait_time_for_max_loss_seconds: float = 25.0 # how long waiting at pickup contributes to max timer loss (scaled; waiting full time results in max loss)
@export var post_dropoff_cooldown_seconds: float = 5.0 # time after dropoff during which NPC is unavailable for pickup again
@export var minimum_dropoff_distance: float = 120.0 # minimum distance from pickup to dropoff; if no dropoff markers are far enough, the farthest one will be chosen
@export var minimum_dropoff_distance_from_taxi: float = 90.0 # minimum distance from taxi to dropoff; if no dropoff markers are far enough, the farthest one will be chosen
@export var dropoff_ground_snap_cast_up_distance: float = 8.0
@export var dropoff_ground_snap_cast_down_distance: float = 80.0
@export var base_delivery_points: int = 200
@export_range(0.0, 50.0, 0.1) var delivery_points_lost_per_second: float = 4.0 # base dropoff points decay by actual pickup-to-dropoff elapsed time
@export var npc_hit_penalty_base_points: int = 50
@export var guidance_yaw_offset_degrees: float = 0.0
@export var guidance_turn_lerp_speed: float = 8.0
@export var debug_force_marker3d12_first: bool = true # Make the closest NPC always first pickup target
@export var game_over_screen_delay_seconds: float = 0 # Delay before showing game over screen
@export_range(0.8, 1.2, 0.01) var sfx_pitch_min: float = 0.90
@export_range(0.8, 1.2, 0.01) var sfx_pitch_max: float = 1.10
@export_range(-40.0, 6.0, 0.1) var cash_register_volume_db: float = -8.0
@export_range(-40.0, 6.0, 0.1) var drink_sfx_volume_db: float = -9.0

var _npcs: Array[Node3D] = []
var _spawn_points: Array[Node3D] = []
var _dropoff_markers: Array[Node3D] = []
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
var _next_delivery_time_seconds: float = 0.0
var _active_trip_delivery_time_seconds: float = 0.0
var _pickup_wait_elapsed_seconds: float = 0.0
var _is_tracking_pickup_wait: bool = false
var _has_completed_first_pickup: bool = false
var _game_over: bool = false
var _is_creating_dropoff_zone: bool = false
var _dropoff_sfx_player: AudioStreamPlayer = null
var _drink_sfx_player: AudioStreamPlayer = null
var _pickup_voice_player: AudioStreamPlayer = null
var _hit_voice_player: AudioStreamPlayer = null
var _last_pickup_voice_index: int = -1
var _drink_audio_cycle_step: int = 0

func _ready() -> void:
	randomize()
	_setup_audio_players()
	_connect_gameplay_audio_signals()
	_find_player_car()
	_find_dropoff_markers()
	_find_dropoff_zone()
	_connect_timer_signals()
	_reset_delivery_timer_progression()
	_ensure_guidance_arrow()
	_spawn_npcs_from_markers()
	_select_next_pickup_npc()
	set_process(true)

func _exit_tree() -> void:
	if GlobalActions.has_signal("drink_used") and GlobalActions.drink_used.is_connected(_on_drink_used):
		GlobalActions.drink_used.disconnect(_on_drink_used)

func _setup_audio_players() -> void:
	_dropoff_sfx_player = _create_audio_player("DropoffSFXPlayer")
	_drink_sfx_player = _create_audio_player("DrinkSFXPlayer")
	_pickup_voice_player = _create_audio_player("PickupVoicePlayer")
	_hit_voice_player = _create_audio_player("HitVoicePlayer")
	_dropoff_sfx_player.volume_db = cash_register_volume_db
	_drink_sfx_player.volume_db = drink_sfx_volume_db

func _create_audio_player(player_name: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.bus = "SFX"
	add_child(player)
	return player

func _connect_gameplay_audio_signals() -> void:
	if GlobalActions.has_signal("drink_used") and not GlobalActions.drink_used.is_connected(_on_drink_used):
		GlobalActions.drink_used.connect(_on_drink_used)

func _play_stream_with_random_pitch(player: AudioStreamPlayer, stream: AudioStream) -> void:
	if player == null or not is_instance_valid(player) or stream == null:
		return

	var pitch_low := minf(sfx_pitch_min, sfx_pitch_max)
	var pitch_high := maxf(sfx_pitch_min, sfx_pitch_max)
	player.stream = stream
	player.pitch_scale = randf_range(pitch_low, pitch_high)
	player.play()

func _play_random_pickup_voice_line() -> void:
	if PICKUP_VOICE_STREAMS.is_empty():
		return

	var random_index := randi() % PICKUP_VOICE_STREAMS.size()
	if PICKUP_VOICE_STREAMS.size() > 1:
		while random_index == _last_pickup_voice_index:
			random_index = randi() % PICKUP_VOICE_STREAMS.size()
	_last_pickup_voice_index = random_index
	_play_stream_with_random_pitch(_pickup_voice_player, PICKUP_VOICE_STREAMS[random_index])

func _play_hit_voice_line() -> void:
	_play_stream_with_random_pitch(_hit_voice_player, HEY_VOICE_STREAM)

func _on_drink_used() -> void:
	var drink_stream := OPENING_CAN_STREAM if _drink_audio_cycle_step == 0 else SIP_STREAM
	_play_stream_with_random_pitch(_drink_sfx_player, drink_stream)
	_drink_audio_cycle_step = (_drink_audio_cycle_step + 1) % 3

func _reset_delivery_timer_progression() -> void:
	_next_delivery_time_seconds = delivery_time_seconds
	_active_trip_delivery_time_seconds = delivery_time_seconds
	_pickup_wait_elapsed_seconds = 0.0
	_is_tracking_pickup_wait = false
	_has_completed_first_pickup = false

func _get_minimum_delivery_time_seconds() -> float:
	return minf(minimum_delivery_time_seconds, delivery_time_seconds)

func _apply_pickup_wait_timer_progression(wait_seconds: float) -> void:
	var wait_for_max_loss := maxf(pickup_wait_time_for_max_loss_seconds, 0.001)
	var max_loss := clampf(max_timer_loss_per_delivery_seconds, 0.0, delivery_time_seconds)
	var loss_ratio := clampf(wait_seconds / wait_for_max_loss, 0.0, 1.0)
	var time_loss := max_loss * loss_ratio
	var minimum_time := _get_minimum_delivery_time_seconds()

	_next_delivery_time_seconds = maxf(_next_delivery_time_seconds - time_loss, minimum_time)

func _start_pickup_wait_tracking() -> void:
	_pickup_wait_elapsed_seconds = 0.0
	_is_tracking_pickup_wait = true

func _stop_pickup_wait_tracking() -> void:
	_pickup_wait_elapsed_seconds = 0.0
	_is_tracking_pickup_wait = false

func _process(delta: float) -> void:
	if _carried_npc and not _game_over:
		_trip_elapsed_seconds += delta
		_trip_impairment_integral += GlobalActions.get_impairment_ratio() * delta

	if _is_tracking_pickup_wait and not _game_over and not _carried_npc and is_instance_valid(_active_pickup_npc):
		_pickup_wait_elapsed_seconds += delta

	_update_guidance_arrow(delta)

func _connect_timer_signals() -> void:
	if DeliveryTimer.has_signal("timer_expired") and not DeliveryTimer.timer_expired.is_connected(_on_delivery_timer_expired):
		DeliveryTimer.timer_expired.connect(_on_delivery_timer_expired)

func _find_dropoff_zone() -> void:
	_dropoff_zone = get_node_or_null("../DropOffZone") as Node3D
	if not _dropoff_zone and dropoff_zone_scene and not _is_creating_dropoff_zone:
		_is_creating_dropoff_zone = true
		call_deferred("_create_dropoff_zone_deferred")

	if _is_dropoff_zone_ready() and _dropoff_zone.has_method("set_zone_active"):
		_dropoff_zone.call("set_zone_active", false)

func _create_dropoff_zone_deferred() -> void:
	_is_creating_dropoff_zone = false
	if is_instance_valid(_dropoff_zone):
		return
	if not dropoff_zone_scene:
		return

	var parent_node := get_parent()
	if parent_node == null:
		return

	var instantiated_zone := dropoff_zone_scene.instantiate() as Node3D
	if not instantiated_zone:
		return

	instantiated_zone.name = "DropOffZone"
	instantiated_zone.set("npc_manager_path", NodePath("../NPCContainer"))
	parent_node.add_child(instantiated_zone)
	_dropoff_zone = instantiated_zone

	if _dropoff_zone.has_method("set_zone_active"):
		_dropoff_zone.call("set_zone_active", false)
	if _active_dropoff_position != Vector3.ZERO and _dropoff_zone.has_method("set_dropoff_position"):
		_dropoff_zone.call("set_dropoff_position", _active_dropoff_position)

func _is_dropoff_zone_ready() -> bool:
	return is_instance_valid(_dropoff_zone) and _dropoff_zone.is_inside_tree()

func _find_dropoff_markers() -> void:
	_dropoff_markers.clear()
	var marker_root := get_node_or_null("../DropoffZones") as Node3D
	if not marker_root:
		return

	for marker in marker_root.get_children():
		if marker is Node3D:
			_dropoff_markers.append(marker as Node3D)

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

	if _carried_npc and _is_dropoff_zone_ready():
		_guidance_target_position = (_dropoff_zone as Node3D).global_position
	elif _carried_npc and _active_dropoff_position != Vector3.ZERO:
		_guidance_target_position = _active_dropoff_position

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
		if child is AudioStreamPlayer:
			continue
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

func _pick_dropoff_marker_position_for(car_position: Vector3) -> Vector3:
	if _dropoff_markers.is_empty():
		return _snap_dropoff_position_to_ground(_pick_dropoff_position_for(car_position))

	var candidates: Array[Node3D] = []
	var fallback_marker: Node3D = _dropoff_markers[0]
	var farthest_distance_sq := -1.0
	var minimum_distance_sq := minimum_dropoff_distance_from_taxi * minimum_dropoff_distance_from_taxi

	for marker in _dropoff_markers:
		if not is_instance_valid(marker):
			continue

		var distance_sq := car_position.distance_squared_to(marker.global_position)
		if distance_sq > farthest_distance_sq:
			farthest_distance_sq = distance_sq
			fallback_marker = marker

		if distance_sq >= minimum_distance_sq:
			candidates.append(marker)

	var chosen_marker := fallback_marker
	if not candidates.is_empty():
		chosen_marker = candidates[randi() % candidates.size()]

	return _snap_dropoff_position_to_ground(chosen_marker.global_position)

func _snap_dropoff_position_to_ground(world_position: Vector3) -> Vector3:
	var viewport := get_viewport()
	if viewport == null:
		return world_position

	var world: World3D = viewport.get_world_3d()
	if world == null:
		return world_position

	var ray_from := world_position + Vector3.UP * maxf(dropoff_ground_snap_cast_up_distance, 0.0)
	var ray_to := world_position + Vector3.DOWN * maxf(dropoff_ground_snap_cast_down_distance, 0.0)
	var ray_query := PhysicsRayQueryParameters3D.create(ray_from, ray_to)
	ray_query.collide_with_areas = false

	var hit: Dictionary = world.direct_space_state.intersect_ray(ray_query)
	if hit.is_empty() or not hit.has("position"):
		return world_position

	var snapped_position := world_position
	snapped_position.y = (hit["position"] as Vector3).y
	return snapped_position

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

	if _is_dropoff_zone_ready() and _dropoff_zone.has_method("set_zone_active"):
		_dropoff_zone.call("set_zone_active", false)

func _on_npc_car_contacted(npc: Node3D, car: Node3D) -> void:
	if _game_over:
		return

	if _carried_npc and npc != _carried_npc:
		_play_hit_voice_line()
		_apply_npc_hit_penalty(npc)
		if npc and npc.has_method("hit_by_car"):
			npc.call("hit_by_car", _get_car_impact_velocity(car))
		return

	if npc == _active_pickup_npc and not _carried_npc:
		if _has_completed_first_pickup:
			_apply_pickup_wait_timer_progression(_pickup_wait_elapsed_seconds)
		else:
			_has_completed_first_pickup = true
		_stop_pickup_wait_tracking()

		_carried_npc = npc
		_active_pickup_npc = null
		npc.call("pickup_into_car", car)
		emit_signal("npc_picked_up", npc)
		_play_random_pickup_voice_line()
		_trip_elapsed_seconds = 0.0
		_trip_impairment_integral = 0.0
		_active_trip_delivery_time_seconds = _next_delivery_time_seconds

		var car_position := car.global_position if is_instance_valid(car) else _player_car.global_position
		_active_dropoff_position = _pick_dropoff_marker_position_for(car_position)

		if not is_instance_valid(_dropoff_zone):
			_find_dropoff_zone()

		if _is_dropoff_zone_ready():
			if _dropoff_zone.has_method("set_dropoff_position"):
				_dropoff_zone.call("set_dropoff_position", _active_dropoff_position)
			else:
				(_dropoff_zone as Node3D).global_position = _active_dropoff_position
			if _dropoff_zone.has_method("set_zone_active"):
				_dropoff_zone.call("set_zone_active", true)
		elif is_instance_valid(_dropoff_zone):
			if _dropoff_zone.has_method("set_dropoff_position"):
				_dropoff_zone.call_deferred("set_dropoff_position", _active_dropoff_position)
			if _dropoff_zone.has_method("set_zone_active"):
				_dropoff_zone.call_deferred("set_zone_active", true)

		_set_guidance_target(_active_dropoff_position, true)
		DeliveryTimer.start_timer(_active_trip_delivery_time_seconds)
	else:
		_play_hit_voice_line()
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

	var time_spent_seconds := maxf(_trip_elapsed_seconds, 0.0)
	var points_lost_from_time := int(floor(time_spent_seconds * maxf(delivery_points_lost_per_second, 0.0)))
	var time_points := base_delivery_points - points_lost_from_time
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
	_play_stream_with_random_pitch(_dropoff_sfx_player, CASH_REGISTER_STREAM)

	var dropped_npc := _carried_npc
	_carried_npc.call("drop_off_at", _active_dropoff_position, post_dropoff_cooldown_seconds, _player_car)
	_carried_npc = null
	emit_signal("npc_dropped_off", dropped_npc)
	_trip_elapsed_seconds = 0.0
	_trip_impairment_integral = 0.0
	DeliveryTimer.stop_timer()

	if _is_dropoff_zone_ready() and _dropoff_zone.has_method("set_zone_active"):
		_dropoff_zone.call("set_zone_active", false)
	elif is_instance_valid(_dropoff_zone) and _dropoff_zone.has_method("set_zone_active"):
		_dropoff_zone.call_deferred("set_zone_active", false)
	_set_guidance_target(Vector3.ZERO, false)
	_start_pickup_wait_tracking()
	_select_next_pickup_npc()

func _on_delivery_timer_expired() -> void:
	if _game_over:
		return

	_game_over = true
	_stop_pickup_wait_tracking()
	if _is_dropoff_zone_ready() and _dropoff_zone.has_method("set_zone_active"):
		_dropoff_zone.call("set_zone_active", false)
	elif is_instance_valid(_dropoff_zone) and _dropoff_zone.has_method("set_zone_active"):
		_dropoff_zone.call_deferred("set_zone_active", false)
	_set_guidance_target(Vector3.ZERO, false)

	for npc in _npcs:
		if is_instance_valid(npc) and npc.has_method("set_awaiting_pickup"):
			npc.call("set_awaiting_pickup", false)

	var delay_seconds := maxf(game_over_screen_delay_seconds, 0.0)
	if delay_seconds > 0.0:
		await get_tree().create_timer(delay_seconds, false).timeout

	if is_inside_tree():
		emit_signal("game_over_requested")

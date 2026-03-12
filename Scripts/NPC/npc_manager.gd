extends Node

@export var npc_scene: PackedScene = preload("res://Scenes/NPC/npc.tscn")
@export var delivery_time_seconds: float = 60.0
@export var post_dropoff_cooldown_seconds: float = 10.0

var _npcs: Array[Node3D] = []
var _active_pickup_npc: Node3D = null
var _carried_npc: Node3D = null
var _player_car: Node3D = null

func _ready() -> void:
	randomize()
	_find_player_car()
	_spawn_npcs_from_markers()
	_select_next_pickup_npc()

func _find_player_car() -> void:
	var fallback_car := get_node_or_null("../Car") as Node3D
	if fallback_car:
		_player_car = fallback_car
		return

	var cars := get_tree().get_nodes_in_group("player_car")
	if not cars.is_empty():
		_player_car = cars[0] as Node3D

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
	_active_pickup_npc = null
	_carried_npc = null

	var spawn_root := get_node_or_null("../SpawnZones") as Node3D
	if not spawn_root:
		push_warning("NPCManager: Missing ../SpawnZones node.")
		return

	for marker in spawn_root.get_children():
		if not marker is Marker3D:
			continue

		var npc := npc_scene.instantiate() as Node3D
		if not npc:
			continue

		add_child(npc)
		npc.global_transform = (marker as Marker3D).global_transform
		_npcs.append(npc)

		if npc.has_method("set_home_transform"):
			npc.call("set_home_transform", (marker as Marker3D).global_transform)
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

func _select_next_pickup_npc() -> void:
	if _carried_npc:
		return

	var eligible: Array[Node3D] = []
	for npc in _npcs:
		if not is_instance_valid(npc):
			continue
		if npc.has_method("can_be_selected_for_pickup") and npc.call("can_be_selected_for_pickup"):
			eligible.append(npc)

	if eligible.is_empty():
		_active_pickup_npc = null
		return

	for npc in _npcs:
		if is_instance_valid(npc) and npc.has_method("set_awaiting_pickup"):
			npc.call("set_awaiting_pickup", false)

	_active_pickup_npc = eligible[randi() % eligible.size()]
	if _active_pickup_npc and _active_pickup_npc.has_method("set_awaiting_pickup"):
		_active_pickup_npc.call("set_awaiting_pickup", true)

func _on_npc_car_contacted(npc: Node3D, car: Node3D) -> void:
	if _carried_npc and npc != _carried_npc:
		if npc and npc.has_method("hit_by_car"):
			npc.call("hit_by_car", _get_car_impact_velocity(car))
		return

	if npc == _active_pickup_npc and not _carried_npc:
		_carried_npc = npc
		_active_pickup_npc = null
		npc.call("pickup_into_car", car)
		DeliveryTimer.start_timer(delivery_time_seconds)
	else:
		if npc and npc.has_method("hit_by_car"):
			npc.call("hit_by_car", _get_car_impact_velocity(car))

func _on_npc_available_again(_npc: Node3D) -> void:
	if not _active_pickup_npc and not _carried_npc:
		_select_next_pickup_npc()

func on_player_entered_dropoff(dropoff_position: Vector3) -> void:
	if not _carried_npc:
		return

	_carried_npc.call("drop_off_at", dropoff_position, post_dropoff_cooldown_seconds)
	_carried_npc = null
	DeliveryTimer.stop_timer()
	_select_next_pickup_npc()

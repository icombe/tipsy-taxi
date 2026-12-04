extends Node3D
## Chase camera: smooth follow, mouse-drag look-around, speed-based FOV/pull-back
## and trauma-based screen shake.

var direction = Vector3.FORWARD
@export_range(1, 10, 0.1) var smooth_speed: float = 3.2
@export var pan_sensitivity_degrees: float = 0.2
@export var max_pan_degrees: float = 65.0
@export var pan_reset_delay_seconds: float = 1.0
@export var pan_reset_speed: float = 120.0

@export_group("Speed feel")
@export var base_fov: float = 72.0
@export var max_speed_fov: float = 88.0
@export var boost_fov_bonus: float = 7.0
@export var fov_lerp_speed: float = 4.0
@export var speed_pullback: float = 0.14 ## fraction the camera moves back at top speed

@export_group("Shake")
@export var max_shake_offset: float = 0.55
@export var max_shake_roll_degrees: float = 3.5
@export var trauma_decay: float = 1.6

var _pan_yaw_degrees: float = 0.0
var _is_panning: bool = false
var _time_since_pan_input: float = 0.0
var _camera: Camera3D = null
var _camera_rest: Transform3D
var _trauma: float = 0.0
var _noise := FastNoiseLite.new()
var _noise_t: float = 0.0
var _car: Node = null

func _ready() -> void:
	for c in get_children():
		if c is Camera3D:
			_camera = c
			break
	if _camera:
		_camera_rest = _camera.transform
		_camera.fov = base_fov
	_noise.seed = randi()
	_noise.frequency = 2.2
	# The car script lives on the scene root two levels up (CarSphere/taxi/CameraPivot).
	_car = get_parent().get_parent() if get_parent() else null
	if not GameState.camera_shake_requested.is_connected(add_trauma):
		GameState.camera_shake_requested.connect(add_trauma)

func _exit_tree() -> void:
	if GameState.camera_shake_requested.is_connected(add_trauma):
		GameState.camera_shake_requested.disconnect(add_trauma)

func add_trauma(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)

func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseMotion):
		return
	if not Input.is_action_pressed("camera_pan"):
		return
	var motion := event as InputEventMouseMotion
	_pan_yaw_degrees -= motion.relative.x * pan_sensitivity_degrees
	_pan_yaw_degrees = clampf(_pan_yaw_degrees, -max_pan_degrees, max_pan_degrees)
	_time_since_pan_input = 0.0

func _physics_process(delta: float) -> void:
	var car = get_parent()
	var forward = -car.global_transform.basis.z
	forward.y = 0
	if forward.length_squared() < 0.0001:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	_is_panning = Input.is_action_pressed("camera_pan")

	if _is_panning:
		_time_since_pan_input = 0.0
	else:
		_time_since_pan_input += delta
		if _time_since_pan_input >= pan_reset_delay_seconds:
			_pan_yaw_degrees = move_toward(_pan_yaw_degrees, 0.0, pan_reset_speed * delta)

	var panned_forward: Vector3 = forward.rotated(Vector3.UP, deg_to_rad(_pan_yaw_degrees))
	direction = direction.slerp(panned_forward.normalized(), clampf(smooth_speed * delta, 0.0, 1.0)).normalized()
	global_transform.basis = get_rotation_from_direction(direction)

func _process(delta: float) -> void:
	if _camera == null:
		return
	var speed_ratio := 0.0
	var boosting := false
	if _car and _car.has_method("get_speed_ratio"):
		speed_ratio = clampf(_car.call("get_speed_ratio"), 0.0, 1.3)
		boosting = _car.call("is_boosting")
	var target_fov := lerpf(base_fov, max_speed_fov, clampf(speed_ratio, 0.0, 1.0))
	if boosting:
		target_fov += boost_fov_bonus
	_camera.fov = lerpf(_camera.fov, target_fov, clampf(fov_lerp_speed * delta, 0.0, 1.0))

	# Pull the camera back slightly with speed.
	var rest := _camera_rest
	rest.origin = rest.origin * (1.0 + speed_pullback * clampf(speed_ratio, 0.0, 1.0))

	# Trauma shake (squared for a nicer falloff).
	_trauma = maxf(_trauma - trauma_decay * delta, 0.0)
	var shake := _trauma * _trauma
	if shake > 0.0001:
		_noise_t += delta * 60.0
		var off := Vector3(_noise.get_noise_2d(_noise_t, 0.0), _noise.get_noise_2d(0.0, _noise_t), 0.0) * max_shake_offset * shake
		var roll := deg_to_rad(max_shake_roll_degrees) * shake * _noise.get_noise_2d(_noise_t, _noise_t)
		rest.origin += rest.basis * off
		rest.basis = rest.basis.rotated(rest.basis.z.normalized(), roll)
	_camera.transform = _camera.transform.interpolate_with(rest, clampf(20.0 * delta, 0.0, 1.0)) if shake <= 0.0001 else rest
	_resolve_camera_collision()

## Pull the camera in front of walls/trees so it never ends up inside geometry.
func _resolve_camera_collision() -> void:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3.UP * 2.0
	var to := _camera.global_position
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	if _car and _car.has_node("Ball"):
		q.exclude = [(_car.get_node("Ball") as CollisionObject3D).get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return
	var n: Vector3 = hit["normal"]
	if n.dot(Vector3.UP) > 0.7:
		return # ground / ramps: ignore
	_camera.global_position = (hit["position"] as Vector3) + (from - to).normalized() * 0.6

func get_rotation_from_direction(look_direction: Vector3) -> Basis:
	look_direction = look_direction.normalized()
	var x_axis = look_direction.cross(Vector3.UP)
	if x_axis.length_squared() < 0.0001:
		x_axis = Vector3.RIGHT
	x_axis = x_axis.normalized()
	return Basis(x_axis, Vector3.UP, -look_direction)

extends Node3D

@onready var ball: RigidBody3D = $Ball
@onready var car_mesh: Node3D = $taxi
@onready var ground_ray: RayCast3D = $taxi/RayCast3D
@onready var wheel_front_right: MeshInstance3D = $"taxi/wheel-front-right"
@onready var wheel_front_left: MeshInstance3D = $"taxi/wheel-front-left"
@onready var body_mesh: MeshInstance3D = $taxi/body
@onready var follow_camera: Camera3D = $"CameraPivot"
@onready var shader_pane: MeshInstance3D = $"CameraPivot/ShaderPane"

# CAR FEEL TUNING
@export var acceleration: float = 60.0 # forward engine force
@export var reverse_acceleration: float = 40.0 # reverse engine force
@export var brake_force: float = 90.0 # braking force when moving opposite input
@export var steering: float = 21.0 # turn ammount in degrees
@export var steering_high_speed: float = 9.0 # steering angle at top speed
@export var turn_speed: float = 5.0 # how quickly the car turns
@export var turn_stop_limit: float = 0.75 # turning radius limit
@export var body_tilt: float = 35.0 # amount the car body tilts while turning
@export var interpolation_speed: float = 10.0 # how fast animations interpolate
@export var max_speed = 35.0 # forward speed cap
@export var max_reverse_speed = 15.0 # reverse speed cap
@export var lateral_grip: float = 14.0 # higher value removes sideways sliding
@export var rolling_resistance: float = 4.0 # slows car when no throttle
@export var downforce: float = 2.0 # extra ground stickiness at speed
@export var drift_min_speed = 8.0 # minimum speed to start drifting
@export var drift_lateral_grip = 3.0 # low grip while handbrake is held
@export var drift_steer_multiplier = 1.35 # steering boost in drift mode
@export var drift_turn_speed_multiplier = 2.4 # extra chassis yaw speed while drifting
@export var drift_yaw_torque = 220.0 # extra yaw rotation while drifting
@export var drift_coast_resistance = 0.5 # lower coast drag while drifting
@export var drift_drive_multiplier = 0.85 # keep speed up while drifting
@export var drift_max_speed = 48.0 # allow slightly faster speed in long drifts
@export var drift_spin_damping = 18.0 # prevents handbrake donut spins at low speed
@export var handbrake_brake_force = 9.0 # how quickly handbrake scrubs speed when held straight
@export var drift_entry_rate = 4.0 # how quickly drift handling ramps in
@export var drift_exit_rate = 6.0 # how quickly drift handling ramps out
@export var camera_pan_sensitivity: float = 0.005 # radians per mouse pixel
@export var camera_pan_reset_delay: float = 1.2 # seconds to hold before auto-reset
@export var camera_pan_reset_speed: float = 2.6 # radians/second toward default
@export var camera_pan_max_yaw_degrees: float = 110.0
@export var drunk_steer_frequency: float = 0.4
@export var drunk_steer_amplitude: float = 0.7

var sphere_offset := Vector3(0, -1, 0)
# User input
var speed_input = 0.0
var rotate_input = 0.0
var drift_blend: float = 0.0
var _camera_default_local_position: Vector3 = Vector3.ZERO
var _camera_pan_yaw: float = 0.0
var _camera_pan_hold_timer: float = 0.0
var _is_camera_dragging: bool = false
var _camera_pan_radius: float = 0.0
var _camera_pan_height: float = 0.0
var _shader_material: ShaderMaterial = null
var _drunk_time: float = 0.0

func _ready() -> void:
	ground_ray.add_exception(ball)
	add_to_group("player_car")
	if not GlobalActions.toggle_shader_requested.is_connected(_on_toggle_shader_requested):
		GlobalActions.toggle_shader_requested.connect(_on_toggle_shader_requested)
	if is_instance_valid(follow_camera):
		_camera_default_local_position = follow_camera.position
		_camera_pan_radius = Vector2(_camera_default_local_position.x, _camera_default_local_position.z).length()
		_camera_pan_height = _camera_default_local_position.y
	if is_instance_valid(shader_pane):
		_shader_material = shader_pane.get_active_material(0) as ShaderMaterial

func _exit_tree() -> void:
	if GlobalActions.toggle_shader_requested.is_connected(_on_toggle_shader_requested):
		GlobalActions.toggle_shader_requested.disconnect(_on_toggle_shader_requested)

func _input(event: InputEvent) -> void:
	if not is_instance_valid(follow_camera):
		return

	if event.is_action_pressed("camera_pan"):
		_is_camera_dragging = true
		_camera_pan_hold_timer = camera_pan_reset_delay
		return

	if event.is_action_released("camera_pan"):
		_is_camera_dragging = false
		_camera_pan_hold_timer = camera_pan_reset_delay
		return

	if event is InputEventMouseMotion and Input.is_action_pressed("camera_pan"):
		_is_camera_dragging = true
		var mouse_motion := event as InputEventMouseMotion
		_camera_pan_yaw -= mouse_motion.relative.x * camera_pan_sensitivity
		var max_pan := deg_to_rad(camera_pan_max_yaw_degrees)
		_camera_pan_yaw = clampf(_camera_pan_yaw, -max_pan, max_pan)
		_camera_pan_hold_timer = camera_pan_reset_delay

func _physics_process(delta: float) -> void:
	# Keep the visual car and camera rig attached to the rolling physics body.
	global_position = ball.global_position + sphere_offset
	_update_follow_camera_pan(delta)
	_drunk_time += delta
	var impairment_ratio := GlobalActions.get_impairment_ratio()
	var oscillation_amount := cos(_drunk_time * drunk_steer_frequency * TAU) * drunk_steer_amplitude
	if _shader_material:
		_shader_material.set_shader_parameter("wave_amplitude", impairment_ratio * 0.02)

	# Sample controls in physics step so force + steering use the same frame.
	var throttle_input := Input.get_action_strength("forward") - Input.get_action_strength("back")
	var steer_input := Input.get_action_strength("left") - Input.get_action_strength("right")
	steer_input += oscillation_amount * impairment_ratio

	var forward_dir := car_mesh.global_transform.basis.z.normalized()
	var right_dir := car_mesh.global_transform.basis.x.normalized()
	var velocity := ball.linear_velocity
	var planar_velocity := Vector3(velocity.x, 0.0, velocity.z)
	var planar_speed := planar_velocity.length()
	var forward_speed := velocity.dot(forward_dir)
	var lateral_speed := velocity.dot(right_dir)
	var grounded := ground_ray.is_colliding()
	var handbrake_pressed := Input.get_action_strength("handbrake") > 0.1
	# Use world planar speed so drifting does not break when car heading rotates.
	var drift_target := 1.0 if handbrake_pressed and planar_speed > drift_min_speed else 0.0
	var blend_rate: float = drift_entry_rate if drift_target > drift_blend else drift_exit_rate
	drift_blend = move_toward(drift_blend, drift_target, blend_rate * delta)
	var drifting := drift_blend > 0.01
	var steer_amount := absf(steer_input)
	var drift_steer_blend := drift_blend * steer_amount

	# Steering gets softer at higher speed to reduce twitchy behavior.
	var speed_ratio := clampf(planar_speed / maxf(max_speed, 0.001), 0.0, 1.0)
	var steer_angle := lerpf(steering, steering_high_speed, speed_ratio)
	if drifting:
		steer_angle *= lerpf(1.0, drift_steer_multiplier, drift_steer_blend)
	rotate_input = steer_input * deg_to_rad(steer_angle)
	speed_input = throttle_input

	if handbrake_pressed and steer_amount < 0.1:
		# Handbrake without steering should scrub speed.
		ball.apply_central_force(-planar_velocity * handbrake_brake_force)

	# Forward/reverse drive + braking logic.
	if throttle_input > 0.0:
		if forward_speed < max_speed:
			var drive_force: float = acceleration
			if drifting:
				drive_force *= drift_drive_multiplier
			ball.apply_central_force(forward_dir * throttle_input * drive_force)
	elif throttle_input < 0.0:
		if forward_speed > 1.0:
			ball.apply_central_force(-forward_dir * absf(throttle_input) * brake_force)
		elif forward_speed > -max_reverse_speed:
			ball.apply_central_force(forward_dir * throttle_input * reverse_acceleration)
	else:
		if drifting:
			# Preserve momentum in drifts with gentle world-space drag.
			ball.apply_central_force(-planar_velocity * drift_coast_resistance)
		else:
			# No throttle: add longitudinal damping for normal coasting feel.
			ball.apply_central_force(-forward_dir * forward_speed * rolling_resistance)

	# Reduce side-slip to fake tire grip.
	var active_lateral_grip: float = lateral_grip
	if drifting:
		active_lateral_grip = drift_lateral_grip
	ball.apply_central_force(-right_dir * lateral_speed * active_lateral_grip)

	if drifting:
		# Add controlled yaw so long drifts are easier to hold.
		var yaw_strength := steer_input * clampf(planar_speed / maxf(drift_max_speed, 0.001), 0.15, 1.0) * drift_steer_blend
		ball.apply_torque(car_mesh.global_transform.basis.y * yaw_strength * drift_yaw_torque)

		# Kill low-speed spin-outs so drift exits stay smooth.
		if planar_speed < drift_min_speed * 0.85:
			ball.apply_torque(car_mesh.global_transform.basis.y * -ball.angular_velocity.y * drift_spin_damping)

	if grounded and planar_speed > turn_stop_limit:
		# Extra downward force helps reduce bouncing and improves planted feel.
		ball.apply_central_force(-car_mesh.global_transform.basis.y * planar_speed * downforce)

	# Clamp forward and reverse speeds independently.
	var active_max_speed: float = max_speed
	if drifting:
		active_max_speed = drift_max_speed

	if forward_speed > active_max_speed:
		ball.linear_velocity -= forward_dir * (forward_speed - active_max_speed)
	elif forward_speed < -max_reverse_speed:
		ball.linear_velocity -= forward_dir * (forward_speed + max_reverse_speed)

	# Rotate wheels
	wheel_front_right.rotation.y = rotate_input
	wheel_front_left.rotation.y = rotate_input
	
	# Rotate car mesh while moving so thrust direction can change.
	if planar_speed > turn_stop_limit:
		var active_turn_speed: float = turn_speed
		var turn_angle: float = rotate_input
		if drifting:
			active_turn_speed *= lerpf(1.0, drift_turn_speed_multiplier, drift_steer_blend)
			turn_angle *= lerpf(1.0, drift_steer_multiplier, drift_steer_blend)

		var new_basis = car_mesh.global_transform.basis.rotated(car_mesh.global_transform.basis.y, turn_angle)
		car_mesh.global_transform.basis = car_mesh.global_transform.basis.slerp(new_basis, active_turn_speed * delta)
		car_mesh.global_transform = car_mesh.global_transform.orthonormalized()
		
		# Tilt the car body
		var t = -rotate_input * absf(forward_speed) / maxf(body_tilt, 0.001)
		body_mesh.rotation.z = lerpf(body_mesh.rotation.z, t, interpolation_speed * delta)
	else:
		body_mesh.rotation.z = lerpf(body_mesh.rotation.z, 0.0, interpolation_speed * delta)
		
	# Align with ground only when raycast has a valid hit.
	if grounded:
		var n = ground_ray.get_collision_normal()
		var xform = align_with_y(car_mesh.global_transform, n.normalized())
		car_mesh.global_transform = car_mesh.global_transform.interpolate_with(xform, interpolation_speed * delta)

func _update_follow_camera_pan(delta: float) -> void:
	if not is_instance_valid(follow_camera):
		return

	if not _is_camera_dragging:
		if _camera_pan_hold_timer > 0.0:
			_camera_pan_hold_timer = maxf(_camera_pan_hold_timer - delta, 0.0)
		else:
			_camera_pan_yaw = move_toward(_camera_pan_yaw, 0.0, camera_pan_reset_speed * delta)

	var forward := car_mesh.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		forward = Vector3.FORWARD
	forward = forward.normalized()

	var behind_dir := -forward
	var panned_dir := behind_dir.rotated(Vector3.UP, _camera_pan_yaw)
	follow_camera.global_position = global_position + panned_dir * _camera_pan_radius + Vector3.UP * _camera_pan_height
	follow_camera.look_at(global_position + Vector3.UP * 1.2, Vector3.UP)

func get_impact_velocity() -> Vector3:
	return ball.linear_velocity

func _on_toggle_shader_requested() -> void:
	if is_instance_valid(shader_pane):
		shader_pane.visible = not shader_pane.visible
	
func align_with_y(xform, new_y):
	xform.basis.y = new_y
	xform.basis.x = -xform.basis.z.cross(new_y)
	xform.basis = xform.basis.orthonormalized()
	return xform

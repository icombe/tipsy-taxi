extends Node3D

@onready var ball: RigidBody3D = $Ball
@onready var car_mesh: Node3D = $taxi
@onready var ground_ray: RayCast3D = $taxi/RayCast3D
@onready var wheel_front_right: MeshInstance3D = $"taxi/wheel-front-right"
@onready var wheel_front_left: MeshInstance3D = $"taxi/wheel-front-left"
@onready var body_mesh: MeshInstance3D = $taxi/body

# CAR FEEL TUNING
@export var acceleration: float = 60.0 # forward engine force
@export var reverse_acceleration: float = 60.0 # reverse engine force
@export var brake_force: float = 100.0 # braking force when moving opposite input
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
@export var drift_steer_multiplier = 1.15 # steering boost in drift mode
@export var drift_turn_speed_multiplier = 2.4 # extra chassis yaw speed while drifting
@export var drift_yaw_torque = 220.0 # extra yaw rotation while drifting
@export var drift_coast_resistance = 0.5 # lower coast drag while drifting
@export var drift_drive_multiplier = 0.85 # keep speed up while drifting
@export var drift_max_speed = 48.0 # allow slightly faster speed in long drifts
@export var drift_spin_damping = 18.0 # prevents handbrake donut spins at low speed
@export var handbrake_brake_force = 6.5 # how quickly handbrake scrubs speed when held straight
@export var drift_entry_rate = 4.0 # how quickly drift handling ramps in
@export var drift_exit_rate = 6.0 # how quickly drift handling ramps out
@export var ground_align_speed: float = 10.0
@export var ground_normal_smoothing: float = 14.0
@export var drink_instant_boost_speed: float = 18.0
@export var airtime_min_seconds: float = 0.65
@export var airtime_base_points: int = 10
@export var airtime_points_per_second: float = 15.0
@export var airtime_max_points: int = 50
@export_range(-40.0, 6.0, 0.1) var airtime_sfx_volume_db: float = -8.0

@export var sphere_offset: Vector3 = Vector3(0, -1, 0)
# User input
var speed_input = 0.0
var rotate_input = 0.0
var drift_blend: float = 0.0
var _mesh_global_scale: Vector3 = Vector3.ONE
var _smoothed_ground_normal: Vector3 = Vector3.UP
var _has_ground_sample: bool = false

var total_time: float = 0.0
var frequency: float = 0.3
var amplitude: float = 0.7

var prev_steer: float = 0.0
var _was_grounded: bool = true
var _airtime_seconds: float = 0.0
var _airtime_reason_index: int = 0

const AIRTIME_REASON_LABELS: Array[String] = [
	"Airtime!",
	"Hangtime!",
	"Flight School!",
	"Big Air!",
]
const AIRTIME_CASH_REGISTER_STREAM: AudioStream = preload("res://Audio/Gameplay/cash_register.mp3")

var _airtime_sfx_player: AudioStreamPlayer = null

func _setup_airtime_sfx_player() -> void:
	_airtime_sfx_player = AudioStreamPlayer.new()
	_airtime_sfx_player.name = "AirtimeSFXPlayer"
	_airtime_sfx_player.bus = "SFX"
	_airtime_sfx_player.volume_db = airtime_sfx_volume_db
	add_child(_airtime_sfx_player)

func _play_airtime_sfx() -> void:
	if _airtime_sfx_player == null or not is_instance_valid(_airtime_sfx_player):
		return

	_airtime_sfx_player.stream = AIRTIME_CASH_REGISTER_STREAM
	_airtime_sfx_player.pitch_scale = 1.0
	_airtime_sfx_player.play()

func _award_airtime_bonus_on_landing() -> void:
	if _airtime_seconds < airtime_min_seconds:
		return

	var extra_airtime := maxf(_airtime_seconds - airtime_min_seconds, 0.0)
	var base_points := airtime_base_points + int(floor(extra_airtime * airtime_points_per_second))
	base_points = clampi(base_points, airtime_base_points, airtime_max_points)

	var impairment_ratio := clampf(GlobalActions.get_impairment_ratio(), 0.0, 1.0)
	var score_multiplier := 1.0 + (impairment_ratio * 2.0)
	var truncated_multiplier: float = floor(score_multiplier * 100.0) / 100.0
	var awarded_points := int(floor(float(base_points) * truncated_multiplier))
	awarded_points = maxi(awarded_points, 1)

	var reason_label := AIRTIME_REASON_LABELS[_airtime_reason_index]
	_airtime_reason_index = (_airtime_reason_index + 1) % AIRTIME_REASON_LABELS.size()

	if ScoreManager and ScoreManager.has_method("add_raw_points"):
		ScoreManager.add_raw_points(awarded_points, reason_label, ball.global_position, true, base_points, truncated_multiplier)
		_play_airtime_sfx()

func _current_scaled_offset() -> Vector3:
	# Keep mesh centered on the physics sphere even when the car root is scaled.
	return sphere_offset * car_mesh.global_basis.get_scale().y

func _update_smoothed_ground_normal(delta: float, grounded: bool) -> void:
	var blend := clampf(ground_normal_smoothing * delta, 0.0, 1.0)
	if grounded:
		var normal := ground_ray.get_collision_normal().normalized()
		if _has_ground_sample:
			# Use linear blend + normalize to avoid slerp axis normalization failures on edge-case normals.
			_smoothed_ground_normal = _smoothed_ground_normal.lerp(normal, blend).normalized()
		else:
			_smoothed_ground_normal = normal
			_has_ground_sample = true
	else:
		_smoothed_ground_normal = _smoothed_ground_normal.lerp(Vector3.UP, blend).normalized()
		_has_ground_sample = false

func _align_basis_with_up(current_basis: Basis, new_up: Vector3) -> Basis:
	var up := new_up.normalized()
	var forward := current_basis.z - (up * current_basis.z.dot(up))
	if forward.length_squared() < 0.0001:
		forward = current_basis.x.cross(up)
	if forward.length_squared() < 0.0001:
		forward = Vector3.FORWARD
	forward = forward.normalized()

	var right := up.cross(forward).normalized()
	forward = right.cross(up).normalized()
	return Basis(right, up, forward).orthonormalized()

func _ready() -> void:
	# Ball is top_level, so it ignores parent placement unless we place it explicitly at startup.
	var offset := _current_scaled_offset()
	ball.global_position = global_position - offset
	ball.linear_velocity = Vector3.ZERO
	ball.angular_velocity = Vector3.ZERO

	_mesh_global_scale = car_mesh.global_basis.get_scale()
	_setup_airtime_sfx_player()

	ground_ray.add_exception(ball)
	ground_ray.force_raycast_update()
	_was_grounded = ground_ray.is_colliding()

	if not GlobalActions.drink_used.is_connected(_on_drink_used):
		GlobalActions.drink_used.connect(_on_drink_used)

func _on_drink_used() -> void:
	var forward_dir := car_mesh.global_transform.basis.z
	forward_dir.y = 0.0
	if forward_dir.length_squared() < 0.0001:
		return
	forward_dir = forward_dir.normalized()

	var planar_velocity := Vector3(ball.linear_velocity.x, 0.0, ball.linear_velocity.z)
	var forward_speed := planar_velocity.dot(forward_dir)
	var target_forward_speed := maxf(forward_speed + drink_instant_boost_speed, drink_instant_boost_speed)
	ball.linear_velocity += forward_dir * (target_forward_speed - forward_speed)

func _physics_process(delta: float) -> void:
	total_time += delta
	var oscillation_amount = cos(total_time * frequency * 2.0 * PI) * amplitude
	var impairment_ratio := GlobalActions.get_impairment_ratio()
	
	# Keep the visual car and camera rig attached to the rolling physics body.
	var offset := _current_scaled_offset()
	global_position = ball.global_position + offset

	# Sample controls in physics step so force + steering use the same frame.
	var throttle_input := Input.get_action_strength("forward") - Input.get_action_strength("back")
	var raw_steer_input := Input.get_action_strength("left") - Input.get_action_strength("right")
	
	# drunk steering adjustment
	#raw_steer_input = lerp(prev_steer, raw_steer_input, (1-impairment_ratio))
	var max_delta = (1.0 - impairment_ratio) * delta * 60
	raw_steer_input = move_toward(prev_steer, raw_steer_input, max_delta)
	prev_steer = raw_steer_input
	raw_steer_input = clamp(raw_steer_input + oscillation_amount * impairment_ratio*0.5, -1, 1)
	
	
	var forward_dir := car_mesh.global_transform.basis.z.normalized()
	var right_dir := car_mesh.global_transform.basis.x.normalized()
	var velocity := ball.linear_velocity
	var planar_velocity := Vector3(velocity.x, 0.0, velocity.z)
	var planar_speed := planar_velocity.length()
	var forward_speed := velocity.dot(forward_dir)
	var drink_speed_boost_multiplier := GlobalActions.get_drink_speed_boost_multiplier()
	var steer_input := raw_steer_input
	var lateral_speed := velocity.dot(right_dir)
	var grounded := ground_ray.is_colliding()
	var handbrake_pressed := Input.get_action_strength("handbrake") > 0.1

	if not grounded:
		_airtime_seconds += delta
	elif not _was_grounded:
		_award_airtime_bonus_on_landing()
		_airtime_seconds = 0.0
	else:
		_airtime_seconds = 0.0

	_was_grounded = grounded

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
	
	if grounded:		
		if handbrake_pressed and steer_amount < 0.1:
			 #Handbrake without steering should scrub speed.
			ball.apply_central_force(-planar_velocity * handbrake_brake_force)

		# Forward/reverse drive + braking logic.
		
		if throttle_input > 0.0:
			if forward_speed < max_speed * drink_speed_boost_multiplier:
				var drive_force: float = acceleration
				if drifting:
					drive_force *= drift_drive_multiplier
				ball.apply_central_force(forward_dir * throttle_input * drive_force)
		elif throttle_input < 0.0:
			if forward_speed > 1.0:
				ball.apply_central_force(-forward_dir * absf(throttle_input) * brake_force)
			elif forward_speed > -max_reverse_speed:
				ball.apply_central_force(forward_dir * throttle_input * reverse_acceleration)
		#else:
			#if drifting:
				## Preserve momentum in drifts with gentle world-space drag.
				#ball.apply_central_force(-planar_velocity * drift_coast_resistance)
			#else:
				## No throttle: add longitudinal damping for normal coasting feel.
				#ball.apply_central_force(-forward_dir * forward_speed * rolling_resistance)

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

	#if grounded and planar_speed > turn_stop_limit:
		# Extra downward force helps reduce bouncing and improves planted feel.
		#ball.apply_central_force(-car_mesh.global_transform.basis.y * planar_speed * downforce)

	# Clamp forward and reverse speeds independently.
	var active_max_speed: float = max_speed
	if drifting:
		active_max_speed = drift_max_speed
	active_max_speed *= drink_speed_boost_multiplier

	if forward_speed > active_max_speed:
		ball.linear_velocity -= forward_dir * (forward_speed - active_max_speed)
	elif forward_speed < -max_reverse_speed:
		ball.linear_velocity -= forward_dir * (forward_speed + max_reverse_speed)

	# Rotate wheels
	wheel_front_right.rotation.y = rotate_input
	wheel_front_left.rotation.y = rotate_input

	# Always rotate using an orthonormal basis, then reapply visual scale once.
	var current_rot_basis := car_mesh.global_basis.orthonormalized()
	
	# Rotate car mesh while moving so thrust direction can change.
	if planar_speed > turn_stop_limit:
		var active_turn_speed: float = turn_speed
		var turn_angle: float = rotate_input
		if drifting:
			active_turn_speed *= lerpf(1.0, drift_turn_speed_multiplier, drift_steer_blend)
			turn_angle *= lerpf(1.0, drift_steer_multiplier, drift_steer_blend)

		var new_basis := current_rot_basis.rotated(current_rot_basis.y, turn_angle).orthonormalized()
		current_rot_basis = current_rot_basis.slerp(new_basis, clampf(active_turn_speed * delta, 0.0, 1.0)).orthonormalized()
		
		# Tilt the car body
		var t = rotate_input * absf(forward_speed) / maxf(body_tilt, 0.001)
		body_mesh.rotation.z = lerpf(body_mesh.rotation.z, t, interpolation_speed * delta)
	else:
		body_mesh.rotation.z = lerpf(body_mesh.rotation.z, 0.0, interpolation_speed * delta)
		
	# Smooth and stabilize orientation through slope transitions.
	_update_smoothed_ground_normal(delta, grounded)
	var target_basis := _align_basis_with_up(current_rot_basis, _smoothed_ground_normal)
	current_rot_basis = current_rot_basis.slerp(target_basis, clampf(ground_align_speed * delta, 0.0, 1.0)).orthonormalized()
	car_mesh.global_basis = current_rot_basis.scaled(_mesh_global_scale)

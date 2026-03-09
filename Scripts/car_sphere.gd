extends Node3D

@onready var ball: RigidBody3D = $Ball
@onready var car_mesh: Node3D = $taxi
@onready var ground_ray: RayCast3D = $taxi/RayCast3D
@onready var wheel_front_right: MeshInstance3D = $"taxi/wheel-front-right"
@onready var wheel_front_left: MeshInstance3D = $"taxi/wheel-front-left"
@onready var body_mesh: MeshInstance3D = $taxi/body

# CAR FEEL TUNING
@export var acceleration = 60 # forward engine force
@export var reverse_acceleration = 40 # reverse engine force
@export var brake_force = 90 # braking force when moving opposite input
@export var steering = 21.0 # turn ammount in degrees
@export var steering_high_speed = 9.0 # steering angle at top speed
@export var turn_speed = 5 # how quickly the car turns
@export var turn_stop_limit = 0.75 # turning radius limit
@export var body_tilt = 35 # amount the car body tilts while turning
@export var interpolation_speed = 10 # how fast animations interpolate
@export var max_speed = 35.0 # forward speed cap
@export var max_reverse_speed = 15.0 # reverse speed cap
@export var lateral_grip = 14.0 # higher value removes sideways sliding
@export var rolling_resistance = 4.0 # slows car when no throttle
@export var downforce = 2.0 # extra ground stickiness at speed

var sphere_offset := Vector3(0, -1, 0)
# User input
var speed_input = 0.0
var rotate_input = 0.0

func _ready() -> void:
	ground_ray.add_exception(ball)

func _physics_process(delta: float) -> void:
	# Keep the visual car and camera rig attached to the rolling physics body.
	global_position = ball.global_position + sphere_offset

	# Sample controls in physics step so force + steering use the same frame.
	var throttle_input := Input.get_action_strength("forward") - Input.get_action_strength("back")
	var steer_input := Input.get_action_strength("left") - Input.get_action_strength("right")

	var forward_dir := car_mesh.global_transform.basis.z.normalized()
	var right_dir := car_mesh.global_transform.basis.x.normalized()
	var velocity := ball.linear_velocity
	var forward_speed := velocity.dot(forward_dir)
	var lateral_speed := velocity.dot(right_dir)
	var grounded := ground_ray.is_colliding()

	# Steering gets softer at higher speed to reduce twitchy behavior.
	var speed_ratio := clampf(absf(forward_speed) / maxf(max_speed, 0.001), 0.0, 1.0)
	var steer_angle := lerpf(steering, steering_high_speed, speed_ratio)
	rotate_input = steer_input * deg_to_rad(steer_angle)
	speed_input = throttle_input

	# Forward/reverse drive + braking logic.
	if throttle_input > 0.0:
		if forward_speed < max_speed:
			ball.apply_central_force(forward_dir * throttle_input * acceleration)
	elif throttle_input < 0.0:
		if forward_speed > 1.0:
			ball.apply_central_force(-forward_dir * absf(throttle_input) * brake_force)
		elif forward_speed > -max_reverse_speed:
			ball.apply_central_force(forward_dir * throttle_input * reverse_acceleration)
	else:
		# No throttle: add longitudinal damping for coasting feel.
		ball.apply_central_force(-forward_dir * forward_speed * rolling_resistance)

	# Reduce side-slip to fake tire grip.
	ball.apply_central_force(-right_dir * lateral_speed * lateral_grip)

	if grounded and absf(forward_speed) > turn_stop_limit:
		# Extra downward force helps reduce bouncing and improves planted feel.
		ball.apply_central_force(-car_mesh.global_transform.basis.y * absf(forward_speed) * downforce)

	# Clamp forward and reverse speeds independently.
	if forward_speed > max_speed:
		ball.linear_velocity -= forward_dir * (forward_speed - max_speed)
	elif forward_speed < -max_reverse_speed:
		ball.linear_velocity -= forward_dir * (forward_speed + max_reverse_speed)

	# Rotate wheels
	wheel_front_right.rotation.y = rotate_input
	wheel_front_left.rotation.y = rotate_input
	
	# Rotate car mesh while moving so thrust direction can change.
	if absf(forward_speed) > turn_stop_limit:
		var new_basis = car_mesh.global_transform.basis.rotated(car_mesh.global_transform.basis.y, rotate_input)
		car_mesh.global_transform.basis = car_mesh.global_transform.basis.slerp(new_basis, turn_speed * delta)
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
	
func align_with_y(xform, new_y):
	xform.basis.y = new_y
	xform.basis.x = -xform.basis.z.cross(new_y)
	xform.basis = xform.basis.orthonormalized()
	return xform

extends Node3D


var direction = Vector3.FORWARD
@export_range (1,10,0.1) var smooth_speed: float = 2.5 
@export var pan_sensitivity_degrees: float = 0.2
@export var max_pan_degrees: float = 65.0
@export var pan_reset_delay_seconds: float = 1.0
@export var pan_reset_speed: float = 120.0

var _pan_yaw_degrees: float = 0.0
var _is_panning: bool = false
var _time_since_pan_input: float = 0.0

func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseMotion):
		return

	var drag_active := Input.is_action_pressed("camera_pan") or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if not drag_active:
		return

	var motion := event as InputEventMouseMotion
	_pan_yaw_degrees -= motion.relative.x * pan_sensitivity_degrees
	_pan_yaw_degrees = clampf(_pan_yaw_degrees, -max_pan_degrees, max_pan_degrees)
	_time_since_pan_input = 0.0

func _physics_process(delta: float) -> void:
	 #use below if we want camera to look backward when reversing
	#var current_velocity = get_parent().get_linear_velocity()
	#current_velocity.y = 0
	#if current_velocity.length_squared() > 1:
		#direction = lerp(direction, -current_velocity.normalized(),smooth_speed * delta)
	## set rotation of pivot
	#global_transform.basis = get_rotation_from_direction(direction)
	
	# --------------------------------------------------------------
	
	# use if we want camera to always look forward
	var car = get_parent()
	var forward = -car.global_transform.basis.z
	forward.y = 0
	if forward.length_squared() < 0.0001:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	_is_panning = Input.is_action_pressed("camera_pan") or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)

	if _is_panning:
		_time_since_pan_input = 0.0
	else:
		_time_since_pan_input += delta
		if _time_since_pan_input >= pan_reset_delay_seconds:
			var reset_step := pan_reset_speed * delta
			_pan_yaw_degrees = move_toward(_pan_yaw_degrees, 0.0, reset_step)

	var panned_forward: Vector3 = forward.rotated(Vector3.UP, deg_to_rad(_pan_yaw_degrees))
	direction = direction.slerp(panned_forward.normalized(), smooth_speed * delta).normalized()
	global_transform.basis = get_rotation_from_direction(direction)
	

func get_rotation_from_direction(look_direction : Vector3) -> Basis:
	look_direction = look_direction.normalized()
	var x_axis = look_direction.cross((Vector3.UP))
	if x_axis.length_squared() < 0.0001:
		x_axis = Vector3.RIGHT
	x_axis = x_axis.normalized()
	return Basis(x_axis, Vector3.UP, -look_direction)

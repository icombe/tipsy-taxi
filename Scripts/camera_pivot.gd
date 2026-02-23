extends Node3D


var direction = Vector3.FORWARD
@export_range (1,10,0.1) var smooth_speed: float = 2.5 

func _physics_process(delta: float) -> void:
	# use below if we want camera to look backward when reversing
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
	forward = forward.normalized()
	direction = direction.slerp(forward, smooth_speed * delta)
	global_transform.basis = get_rotation_from_direction(direction)
	

func get_rotation_from_direction(look_direction : Vector3) -> Basis:
	look_direction = look_direction.normalized()
	var x_axis = look_direction.cross((Vector3.UP))
	return Basis(x_axis, Vector3.UP, -look_direction)

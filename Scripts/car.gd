extends VehicleBody3D



var max_rpm = 10000 # 500 # 2000
var max_torque = 300 #1000 # 600

func _physics_process(delta: float) -> void:
	steering = lerp(steering, Input.get_axis("right", "left") * 0.3, delta * 5) # 0.4-0.5
	var acceleration = Input.get_axis("back", "forward")
	var rpm : float = 0.0
	
	if acceleration != -1.0:
		rpm = $BackLeftWheel.get_rpm()
		$BackLeftWheel.engine_force = acceleration * max_torque * (1 - rpm/max_rpm) 
		rpm = $BackRightWheel.get_rpm()
		$BackRightWheel.engine_force = acceleration * max_torque * (1 - rpm/max_rpm)
		rpm = $FrontLeftWheel.get_rpm()
		$FrontLeftWheel.engine_force = acceleration * max_torque * (1 - rpm/max_rpm) 
		rpm = $FrontRightWheel.get_rpm()
		$FrontRightWheel.engine_force = acceleration * max_torque * (1 - rpm/max_rpm)
		
		$FrontLeftWheel.brake = 0
		$FrontRightWheel.brake = 0
		$BackLeftWheel.brake = 0
		$BackRightWheel.brake = 0
	else:
		if (global_transform.basis.z.dot(linear_velocity) > 0.5):
			$FrontLeftWheel.brake = 10
			$FrontRightWheel.brake = 10
			$BackLeftWheel.brake = 10
			$BackRightWheel.brake = 10
			print("braking")
		else:
			print("reversing")
			rpm = $BackLeftWheel.get_rpm()
			$BackLeftWheel.engine_force = acceleration * max_torque * (1 - rpm/max_rpm) 
			rpm = $BackRightWheel.get_rpm()
			$BackRightWheel.engine_force = acceleration * max_torque * (1 - rpm/max_rpm)
			rpm = $FrontLeftWheel.get_rpm()
			$FrontLeftWheel.engine_force = acceleration * max_torque * (1 - rpm/max_rpm) 
			rpm = $FrontRightWheel.get_rpm()
			$FrontRightWheel.engine_force = acceleration * max_torque * (1 - rpm/max_rpm)

	print()
	
	#if $BackLeftWheel.get_skidinfo() != 1.0 && acceleration == 1.0:
		#print("guh")
		#var current_direction = global_basis.z.normalized()
		#apply_force(current_direction*2000)
	#print($BackLeftWheel.get_skidinfo())
	#$BackLeftWheel.apply_torque(Vector3(0, 100, 0))

	

#func _physics_process(delta: float) -> void:
	#steering = lerp(steering, Input.get_axis("right", "left") * 0.3, delta * 5) # 0.4-0.5
	#var acceleration = Input.get_axis("back", "forward")
	#var rpm = $BackLeftWheel.get_rpm()
	#$BackLeftWheel.engine_force = acceleration * max_torque * (1 - rpm/max_rpm) 
	#rpm = $BackRightWheel.get_rpm()
	#$BackRightWheel.engine_force = acceleration * max_torque * (1 - rpm/max_rpm)
	#
	#if acceleration != -1.0:
#
		#
		#rpm = $FrontLeftWheel.get_rpm()
		#$FrontLeftWheel.engine_force = acceleration * max_torque * (1 - rpm/max_rpm) 
		#rpm = $FrontRightWheel.get_rpm()
		#$FrontRightWheel.engine_force = acceleration * max_torque * (1 - rpm/max_rpm)
		#
		#$FrontLeftWheel.brake = 0
		#$FrontRightWheel.brake = 0
		#$BackLeftWheel.brake = 0
		#$BackRightWheel.brake = 0
		#
		##$BackRightWheel.wheel_friction_slip = 2.8
		##$BackLeftWheel.wheel_friction_slip = 2.8
		##$FrontRightWheel.wheel_friction_slip = 3.0
		##$FrontLeftWheel.wheel_friction_slip = 3.0
	#else:
		#print()
		##$FrontRightWheel.wheel_friction_slip = 2.0
		##$FrontLeftWheel.wheel_friction_slip = 2.0
		#
		#$FrontLeftWheel.brake = 10
		#$FrontRightWheel.brake = 10
		#$BackLeftWheel.brake = 10
		#$BackRightWheel.brake = 10
		##$BackRightWheel.wheel_friction_slip = 5
		##$BackLeftWheel.wheel_friction_slip = 5
	##print($FrontRightWheel.wheel_friction_slip)
	#
	#print(global_transform.basis.z.dot(linear_velocity))
	#
	##if $BackLeftWheel.get_skidinfo() != 1.0 && acceleration == 1.0:
		##print("guh")
		##var current_direction = global_basis.z.normalized()
		##apply_force(current_direction*2000)
	##print($BackLeftWheel.get_skidinfo())
	##$BackLeftWheel.apply_torque(Vector3(0, 100, 0))
#
	#

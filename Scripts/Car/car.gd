extends VehicleBody3D

var max_rpm = 10000 # 500 # 2000
var max_torque = 400 #300
var braking_power = 11

var total_time: float = 0.0
var frequency: float = 0.4
var amplitude: float = 0.7

# For tracking the jump
var was_on_floor: bool = true
var airtime: float = 0.0

func _ready():
	pass

func _exit_tree() -> void:
	pass

func _physics_process(delta: float) -> void:
	
	total_time += delta
	
	var oscillation_amount = cos(total_time * frequency * 2.0 * PI) * amplitude
	var impairment_ratio := GlobalActions.get_impairment_ratio()
	var steering_input = Input.get_axis("right", "left") + oscillation_amount * impairment_ratio
	
	steering = lerp(steering, steering_input * 0.3, delta * 5) # 0.4-0.5
	var acceleration = Input.get_axis("back", "forward")
	var rpm : float = 0.0
	var handbrake_pressed := Input.get_action_strength("handbrake") > 0.1
	
	# If testing for score use return
	if Input.is_action_just_pressed("ui_accept"):
		ScoreManager.add_delivery()
		print("Score is now: ", ScoreManager.score)
		
	# If testing for timer use 
	if Input.is_action_just_pressed("start_timer_test"):
		print("T pressed")
		DeliveryTimer.start_timer(30)
		
	if Input.is_action_just_pressed("stop_timer_test"):
		print("Y pressed")
		DeliveryTimer.stop_timer()
	
	if acceleration != -1.0 and !handbrake_pressed:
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
			if handbrake_pressed:
				$BackLeftWheel.brake = 10
				$BackRightWheel.brake = 10
				$FrontLeftWheel.brake = 10
				$FrontRightWheel.brake = 10
				$FrontLeftWheel.engine_force = 0
				$FrontRightWheel.engine_force = 0
				$BackLeftWheel.engine_force = 0
				$BackRightWheel.engine_force = 0
			else:
				if $BackLeftWheel.get_skidinfo() != 1.0:
					$BackLeftWheel.brake = 0
				else:
					$BackLeftWheel.brake = braking_power
					
				if $BackRightWheel.get_skidinfo() != 1.0:
					$BackRightWheel.brake = 0
				else:
					$BackRightWheel.brake = braking_power
					
				if $FrontLeftWheel.get_skidinfo() != 1.0:
					$FrontLeftWheel.brake = 0
				else:
					$FrontLeftWheel.brake = braking_power
					
				if $FrontRightWheel.get_skidinfo() != 1.0:
					$FrontRightWheel.brake = 0
				else:
					$FrontRightWheel.brake = braking_power
		else:
			#print("reversing")
			rpm = $BackLeftWheel.get_rpm()
			$BackLeftWheel.engine_force = acceleration * max_torque * (1 - rpm/max_rpm) 
			rpm = $BackRightWheel.get_rpm()
			$BackRightWheel.engine_force = acceleration * max_torque * (1 - rpm/max_rpm)
			rpm = $FrontLeftWheel.get_rpm()
			$FrontLeftWheel.engine_force = acceleration * max_torque * (1 - rpm/max_rpm) 
			rpm = $FrontRightWheel.get_rpm()
			$FrontRightWheel.engine_force = acceleration * max_torque * (1 - rpm/max_rpm)
	
	#if $BackLeftWheel.get_skidinfo() != 1.0 && acceleration == 1.0:
		#print("guh")
		#var current_direction = global_basis.z.normalized()
		#apply_force(current_direction*2000)
	# For jumping
	var on_floor = (
		$BackLeftWheel.is_in_contact() or
		$BackRightWheel.is_in_contact() or
		$FrontLeftWheel.is_in_contact() or
		$FrontRightWheel.is_in_contact()
	)

	# Airtime
	if !on_floor:
		airtime += delta

	# detect landing
	if on_floor and !was_on_floor:

		if airtime > 0.3:
			ScoreManager.add_stunt_bonus("jump")
			print("Jump bonus!")

		if airtime > 0.8:
			ScoreManager.add_stunt_bonus("big_jump")
			print("BIG jump bonus!")

		airtime = 0.0

	was_on_floor = on_floor

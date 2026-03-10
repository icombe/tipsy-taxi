extends VehicleBody3D

@onready var shader_pane: MeshInstance3D = $CameraPivot/Camera3D/ShaderPane

enum DrunkShaderDevMode {
	GAMEPLAY,
	FORCED_OFF,
	FORCED_ON,
}

var max_rpm = 10000 # 500 # 2000
var max_torque = 300 #1000 # 600
var material: ShaderMaterial
var drunk_amount: float = 0.0
var total_time: float = 0.0
var frequency: float = 0.4
var amplitude: float = 0.7
var drunk_shader_dev_mode: DrunkShaderDevMode = DrunkShaderDevMode.GAMEPLAY

@export_range(0.0, 1.0, 0.01) var forced_drunk_shader_amount: float = 1.0

func _ready():
	material = shader_pane.get_active_material(0) as ShaderMaterial

func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed("toggle_drunk_shader_dev"):
		drunk_shader_dev_mode = (drunk_shader_dev_mode + 1) % 3
		print("Drunk shader dev mode: ", _get_drunk_shader_mode_name())
	
	total_time += delta
	
	var oscillation_amount = cos(total_time * frequency * 2.0 * PI) * amplitude
	
	var shader_drunk_amount := drunk_amount
	if drunk_shader_dev_mode == DrunkShaderDevMode.FORCED_OFF:
		shader_drunk_amount = 0.0
	elif drunk_shader_dev_mode == DrunkShaderDevMode.FORCED_ON:
		shader_drunk_amount = forced_drunk_shader_amount

	var wave_amplitude = shader_drunk_amount * 0.02
	if material:
		material.set_shader_parameter("wave_amplitude", wave_amplitude)
	
	var steering_input = Input.get_axis("right", "left") + oscillation_amount*drunk_amount
	
	steering = lerp(steering, steering_input * 0.3, delta * 5) # 0.4-0.5
	var acceleration = Input.get_axis("back", "forward")
	var rpm : float = 0.0
	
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
	
	if Input.is_action_just_pressed("drink"):
		print("E pressed")
		drunk_amount += 0.1
	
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
			#print("braking")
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

func _get_drunk_shader_mode_name() -> String:
	match drunk_shader_dev_mode:
		DrunkShaderDevMode.FORCED_OFF:
			return "FORCED_OFF"
		DrunkShaderDevMode.FORCED_ON:
			return "FORCED_ON"
		_:
			return "GAMEPLAY"

extends Node3D
## Arcade sphere-car controller. A rolling physics ball does the collision work
## while the visible taxi follows it; all handling is velocity-based so it feels
## snappy and predictable regardless of the ball's mass.

signal impact(strength: float, world_position: Vector3, other: Node)
signal drift_boost(level: int)

@onready var ball: RigidBody3D = $Ball
@onready var car_mesh: Node3D = $taxi
@onready var ground_ray: RayCast3D = $taxi/RayCast3D
@onready var wheel_front_right: MeshInstance3D = $"taxi/wheel-front-right"
@onready var wheel_front_left: MeshInstance3D = $"taxi/wheel-front-left"
@onready var body_mesh: MeshInstance3D = $taxi/body

@export_group("Engine")
@export var engine_accel: float = 36.0 ## m/s^2 at standstill, tapers toward top speed
@export var top_speed: float = 40.0
@export var reverse_accel: float = 20.0
@export var max_reverse_speed: float = 14.0
@export var brake_decel: float = 55.0
@export var coast_decel: float = 5.0
@export var air_drag: float = 0.0035 ## quadratic drag coefficient
@export var handbrake_decel: float = 22.0

@export_group("Steering")
@export var max_yaw_rate: float = 2.5 ## rad/s at low-mid speed
@export var high_speed_yaw_rate: float = 1.55 ## rad/s at top speed
@export var full_steer_speed: float = 9.0 ## below this, yaw rate scales down to 0
@export var grip: float = 11.0 ## how fast lateral velocity is removed (1/s)
@export var air_yaw_control: float = 0.6
@export var steer_visual_angle: float = 28.0

@export_group("Drift")
@export var drift_min_speed: float = 11.0
@export var drift_grip: float = 1.5
@export var drift_yaw_multiplier: float = 1.3
@export var drift_momentum_keep: float = 0.72 ## fraction of scrubbed sideways speed fed forward
@export var drift_charge_level_1: float = 0.75
@export var drift_charge_level_2: float = 1.7
@export var drift_boost_speed_1: float = 7.0
@export var drift_boost_speed_2: float = 13.0
@export var drift_points_per_meter: float = 1.2

@export_group("Boost")
@export var boost_duration: float = 1.1
@export var boost_extra_accel: float = 30.0
@export var boost_top_speed_bonus: float = 10.0
@export var drink_instant_boost_speed: float = 7.0

@export_group("Body")
@export var body_tilt: float = 0.045 ## roll per (m/s * steer)
@export var body_pitch: float = 0.012 ## pitch per m/s^2 of longitudinal accel
@export var interpolation_speed: float = 10.0
@export var turn_stop_limit: float = 0.35
@export var ground_align_speed: float = 10.0
@export var ground_normal_smoothing: float = 14.0
@export var sphere_offset: Vector3 = Vector3(0, -1, 0)
@export var ball_mass: float = 10.0

@export_group("Stunts & impacts")
@export var airtime_min_seconds: float = 0.6
@export var airtime_base_points: int = 25
@export var airtime_points_per_second: float = 90.0
@export var airtime_max_points: int = 800
@export var impact_min_delta_v: float = 7.0
@export var big_crash_delta_v: float = 17.0

@export_group("Audio")
@export_range(-40.0, 6.0, 0.1) var engine_loop_base_volume_db: float = -18.0
@export_range(-40.0, 6.0, 0.1) var engine_loop_max_volume_db: float = -7.0
@export_range(0.5, 3.0, 0.01) var engine_loop_min_pitch: float = 0.8
@export_range(0.5, 3.0, 0.01) var engine_loop_max_pitch: float = 1.85
@export_range(0.0, 1.0, 0.001) var engine_loop_start_offset_seconds: float = 0.02
@export_range(-60.0, 6.0, 0.1) var drift_loop_silent_volume_db: float = -50.0
@export_range(-40.0, 6.0, 0.1) var drift_loop_max_volume_db: float = -14.0
@export_range(1.0, 60.0, 0.1) var drift_loop_fade_in_speed: float = 24.0
@export_range(1.0, 60.0, 0.1) var drift_loop_fade_out_speed: float = 10.0
@export_range(1.0, 30.0, 0.1) var loop_audio_lerp_speed: float = 9.0

const AIRTIME_REASON_LABELS: Array[String] = ["Airtime!", "Hangtime!", "Flight School!", "Big Air!"]
const ENGINE_LOOP_STREAM: AudioStream = preload("res://Audio/Gameplay/engine_loop.mp3")
const DRIFT_LOOP_STREAM: AudioStream = preload("res://Audio/Gameplay/drifting.mp3")

# Input / state
var speed_input: float = 0.0
var steer_value: float = 0.0
var drifting: bool = false
var drift_time: float = 0.0
var drift_distance: float = 0.0
var drift_direction: float = 0.0
var boost_remaining: float = 0.0
var grounded: bool = true
var controls_enabled: bool = true

var _prev_steer: float = 0.0
var _wobble_time: float = 0.0
var _mesh_global_scale: Vector3 = Vector3.ONE
var _smoothed_ground_normal: Vector3 = Vector3.UP
var _has_ground_sample: bool = false
var _was_grounded: bool = true
var _airtime_seconds: float = 0.0
var _airtime_reason_index: int = 0
var _post_step_velocity: Vector3 = Vector3.ZERO
var _impact_cooldown: float = 0.0
var _last_forward_speed: float = 0.0
var _safe_transform: Transform3D
var _safe_timer: float = 0.0
var _stuck_timer: float = 0.0
var _last_hit_body: Node = null

# Audio
var _engine_loop_player: AudioStreamPlayer = null
var _drift_loop_player: AudioStreamPlayer = null
var _engine_pitch_hold: float = 1.0
var _was_drifting_audio: bool = false
var _vehicle_audio_enabled: bool = true

# FX
var _smoke_left: GPUParticles3D
var _smoke_right: GPUParticles3D
var _spark_left: GPUParticles3D
var _spark_right: GPUParticles3D
var _flame: GPUParticles3D
var _spark_material: StandardMaterial3D
var _brake_light: OmniLight3D

func _ready() -> void:
	ball.mass = ball_mass
	ball.linear_damp = 0.0
	ball.contact_monitor = true
	ball.max_contacts_reported = 8
	ball.continuous_cd = true
	if not ball.body_entered.is_connected(_on_ball_body_entered):
		ball.body_entered.connect(_on_ball_body_entered)

	var offset := _current_scaled_offset()
	ball.global_position = global_position - offset
	ball.linear_velocity = Vector3.ZERO
	ball.angular_velocity = Vector3.ZERO
	_safe_transform = global_transform

	_mesh_global_scale = car_mesh.global_basis.get_scale()
	_setup_vehicle_loop_audio_players()
	_sync_vehicle_audio_active_state()
	_setup_fx()

	ground_ray.add_exception(ball)
	ground_ray.force_raycast_update()
	_was_grounded = ground_ray.is_colliding()

	if not GlobalActions.drink_used.is_connected(_on_drink_used):
		GlobalActions.drink_used.connect(_on_drink_used)

func _exit_tree() -> void:
	if GlobalActions.drink_used.is_connected(_on_drink_used):
		GlobalActions.drink_used.disconnect(_on_drink_used)

# ------------------------------------------------------------------ public API

func get_impact_velocity() -> Vector3:
	return ball.linear_velocity

func get_planar_speed() -> float:
	return Vector2(ball.linear_velocity.x, ball.linear_velocity.z).length()

func get_speed_ratio() -> float:
	return clampf(get_planar_speed() / top_speed, 0.0, 1.5)

func is_boosting() -> bool:
	return boost_remaining > 0.0

func get_forward() -> Vector3:
	var f := car_mesh.global_transform.basis.z
	f.y = 0.0
	return f.normalized() if f.length_squared() > 0.0001 else Vector3.FORWARD

func get_drift_charge_level() -> int:
	if not drifting:
		return 0
	if drift_time >= drift_charge_level_2:
		return 2
	if drift_time >= drift_charge_level_1:
		return 1
	return 0

func set_controls_enabled(enabled: bool) -> void:
	controls_enabled = enabled

func add_boost(seconds: float, instant_speed: float = 0.0) -> void:
	boost_remaining = maxf(boost_remaining, seconds)
	if instant_speed > 0.0:
		var fwd := get_forward()
		var fs := ball.linear_velocity.dot(fwd)
		var target := maxf(fs + instant_speed, instant_speed)
		ball.linear_velocity += fwd * (target - fs)
	Sfx.play("boost", -6.0, randf_range(0.95, 1.1))

## Puts the car back on the last safe spot (used for "R" and when stuck/out of bounds).
func reset_to_safe_position() -> void:
	var t := _safe_transform
	ball.global_position = t.origin - _current_scaled_offset() + Vector3.UP * 2.0
	ball.linear_velocity = Vector3.ZERO
	ball.angular_velocity = Vector3.ZERO
	global_position = ball.global_position + _current_scaled_offset()
	var yaw_basis := Basis(Vector3.UP, atan2(t.basis.z.x, t.basis.z.z))
	car_mesh.global_basis = yaw_basis.scaled(_mesh_global_scale)
	_post_step_velocity = Vector3.ZERO
	drifting = false
	drift_time = 0.0
	Fx.burst("smoke", ball.global_position, Vector3.UP, 1.5)

# ------------------------------------------------------------------ main loop

func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or get_tree().paused:
		return
	if event.is_action_pressed("reset_car"):
		reset_to_safe_position()
	elif event.is_action_pressed("horn"):
		Sfx.play("horn", -4.0)

func _physics_process(delta: float) -> void:
	var impairment := GlobalActions.get_impairment_ratio()
	var offset := _current_scaled_offset()
	global_position = ball.global_position + offset

	_detect_impacts(delta)

	# ---- input
	var throttle := 0.0
	var raw_steer := 0.0
	var handbrake := false
	if controls_enabled:
		throttle = Input.get_action_strength("forward") - Input.get_action_strength("back")
		raw_steer = Input.get_action_strength("left") - Input.get_action_strength("right")
		handbrake = Input.is_action_pressed("handbrake")

	# Drunk steering: sluggish response that worsens with impairment, plus a slow wandering pull.
	var steer_rate := lerpf(12.0, 1.6, pow(impairment, 0.8))
	steer_value = move_toward(_prev_steer, raw_steer, steer_rate * delta)
	_prev_steer = steer_value
	_wobble_time += delta
	var wobble := (sin(_wobble_time * 1.9) * 0.6 + sin(_wobble_time * 0.73 + 1.3) * 0.4) * impairment * 0.42
	var steer := clampf(steer_value + wobble, -1.0, 1.0)

	var forward := car_mesh.global_transform.basis.z.normalized()
	var right := car_mesh.global_transform.basis.x.normalized()
	var v := ball.linear_velocity
	var planar_v := Vector3(v.x, 0.0, v.z)
	var planar_speed := planar_v.length()
	var forward_speed := v.dot(forward)
	grounded = ground_ray.is_colliding()

	if boost_remaining > 0.0:
		boost_remaining = maxf(boost_remaining - delta, 0.0)
	var boosting := boost_remaining > 0.0 or GlobalActions.is_drink_speed_boost_active()

	_update_airtime(delta)
	_update_drift_state(delta, handbrake, steer, planar_speed, forward_speed)

	# ---- longitudinal
	var active_top := top_speed + (boost_top_speed_bonus if boosting else 0.0)
	var accel := 0.0
	if grounded:
		if throttle > 0.0:
			if forward_speed < -1.0:
				accel = brake_decel * throttle
			else:
				var ratio := clampf(forward_speed / active_top, 0.0, 1.0)
				accel = (engine_accel * (1.0 - ratio * ratio) + (boost_extra_accel if boosting else 0.0)) * throttle
				if forward_speed > active_top:
					accel = -coast_decel * 2.0
		elif throttle < 0.0:
			if forward_speed > 1.0:
				accel = -brake_decel * -throttle
			elif forward_speed > -max_reverse_speed:
				accel = -reverse_accel * -throttle
		else:
			accel = -signf(forward_speed) * minf(coast_decel, absf(forward_speed) / maxf(delta, 0.001))
			if boosting:
				accel = boost_extra_accel * 0.6

		if handbrake and not drifting and planar_speed > 0.5:
			accel -= signf(forward_speed) * handbrake_decel

		v += forward * accel * delta
		# Quadratic air drag keeps top speed natural.
		var drag := air_drag * planar_speed * planar_speed
		if planar_speed > 0.01:
			v -= planar_v / planar_speed * minf(drag * delta, planar_speed)

		# ---- lateral grip
		var lateral := v.dot(right)
		var active_grip := grip
		if drifting:
			active_grip = drift_grip
		var removed := lateral * (1.0 - exp(-active_grip * delta))
		v -= right * removed
		if drifting:
			v += forward * absf(removed) * drift_momentum_keep * signf(maxf(forward_speed, 0.01))
	ball.linear_velocity = v
	_post_step_velocity = v

	var long_accel := (forward_speed - _last_forward_speed) / maxf(delta, 0.001)
	_last_forward_speed = forward_speed
	speed_input = throttle

	# ---- yaw
	var current_rot_basis := car_mesh.global_basis.orthonormalized()
	var speed_ratio := clampf(planar_speed / top_speed, 0.0, 1.0)
	var yaw_rate := lerpf(max_yaw_rate, high_speed_yaw_rate, speed_ratio)
	yaw_rate *= clampf(planar_speed / full_steer_speed, 0.0, 1.0)
	if drifting:
		yaw_rate *= drift_yaw_multiplier
		# Hold the drift direction even with light counter-steer so long drifts are easy.
		steer = clampf(steer * 0.8 + drift_direction * 0.3, -1.0, 1.0)
	var direction_sign := 1.0 if forward_speed >= -0.5 else -1.0
	var yaw_delta := steer * yaw_rate * direction_sign * delta
	if not grounded:
		yaw_delta *= air_yaw_control
	if planar_speed > turn_stop_limit or not grounded:
		current_rot_basis = current_rot_basis.rotated(current_rot_basis.y, yaw_delta).orthonormalized()

	# ---- visuals: wheels & body
	var wheel_angle := steer * deg_to_rad(steer_visual_angle)
	wheel_front_right.rotation.y = lerpf(wheel_front_right.rotation.y, wheel_angle, 0.4)
	wheel_front_left.rotation.y = wheel_front_right.rotation.y
	var target_roll := -steer * forward_speed * body_tilt * (1.6 if drifting else 1.0)
	target_roll = clampf(target_roll, -0.22, 0.22)
	var target_pitch := clampf(-long_accel * body_pitch, -0.12, 0.12) if grounded else 0.0
	body_mesh.rotation.z = lerpf(body_mesh.rotation.z, target_roll, interpolation_speed * delta)
	body_mesh.rotation.x = lerpf(body_mesh.rotation.x, target_pitch, interpolation_speed * 0.6 * delta)

	_update_smoothed_ground_normal(delta, grounded)
	var target_basis := _align_basis_with_up(current_rot_basis, _smoothed_ground_normal)
	current_rot_basis = current_rot_basis.slerp(target_basis, clampf(ground_align_speed * delta, 0.0, 1.0)).orthonormalized()
	car_mesh.global_basis = current_rot_basis.scaled(_mesh_global_scale)

	_update_fx(boosting, throttle)
	_update_vehicle_loop_audio(delta, planar_speed, throttle, grounded, drifting)
	_track_safety(delta, planar_speed, throttle)
	if GameState.run_active:
		GameState.record_stat_max("top_speed", planar_speed * 3.6)

# ------------------------------------------------------------------ drift

func _update_drift_state(delta: float, handbrake: bool, steer: float, planar_speed: float, forward_speed: float) -> void:
	if not drifting:
		if handbrake and grounded and planar_speed > drift_min_speed and forward_speed > 0.0 and absf(steer) > 0.25:
			drifting = true
			drift_time = 0.0
			drift_distance = 0.0
			drift_direction = signf(steer)
		return

	var keep := handbrake and planar_speed > drift_min_speed * 0.6
	if not grounded:
		keep = handbrake
	if keep:
		if grounded:
			drift_time += delta
			drift_distance += planar_speed * delta
		return

	# Drift released: cash in charge level as a speed boost + style points.
	var level := get_drift_charge_level()
	drifting = false
	if level > 0 and planar_speed > drift_min_speed * 0.6 and handbrake == false:
		var boost_speed := drift_boost_speed_2 if level == 2 else drift_boost_speed_1
		add_boost(0.5 + 0.35 * level, boost_speed)
		emit_signal("drift_boost", level)
		GameState.shake(0.18 * level)
	if drift_time > 0.6:
		var pts := int(drift_distance * drift_points_per_meter) + 10 * level
		var label := "Drift!" if level < 2 else "Mega Drift!"
		GameState.add_style(pts, label, ball.global_position)
	drift_time = 0.0
	drift_distance = 0.0

# ------------------------------------------------------------------ airtime

func _update_airtime(delta: float) -> void:
	if not grounded:
		_airtime_seconds += delta
	elif not _was_grounded:
		_on_landed()
		_airtime_seconds = 0.0
	else:
		_airtime_seconds = 0.0
	_was_grounded = grounded

func _on_landed() -> void:
	if _airtime_seconds > 0.35:
		var strength := clampf(_airtime_seconds * 0.35, 0.05, 0.5)
		GameState.shake(strength)
		Sfx.play("land", -8.0 + strength * 10.0, randf_range(0.9, 1.1))
		Fx.burst("dust", ball.global_position + Vector3.DOWN * 1.2, Vector3.UP, 0.8 + strength * 2.0)
	if _airtime_seconds < airtime_min_seconds:
		return
	var extra := maxf(_airtime_seconds - airtime_min_seconds, 0.0)
	var base_points := airtime_base_points + int(floor(extra * airtime_points_per_second))
	base_points = clampi(base_points, airtime_base_points, airtime_max_points)
	var impairment_bonus := 1.0 + GlobalActions.get_impairment_ratio()
	var pts := int(base_points * impairment_bonus)
	var label := AIRTIME_REASON_LABELS[_airtime_reason_index]
	_airtime_reason_index = (_airtime_reason_index + 1) % AIRTIME_REASON_LABELS.size()
	GameState.add_style(pts, label, ball.global_position)
	GameState.record_stat_max("best_air", _airtime_seconds)

# ------------------------------------------------------------------ impacts

func _detect_impacts(delta: float) -> void:
	if _impact_cooldown > 0.0:
		_impact_cooldown -= delta
	var current := ball.linear_velocity
	var dv := Vector3(_post_step_velocity.x - current.x, 0.0, _post_step_velocity.z - current.z)
	var strength := dv.length()
	if strength < impact_min_delta_v or _impact_cooldown > 0.0:
		return
	_impact_cooldown = 0.25
	var hit_dir := dv.normalized()
	var contact := ball.global_position + hit_dir * 1.6
	var big := strength >= big_crash_delta_v
	GameState.shake(clampf(strength / 35.0, 0.12, 0.7))
	Sfx.play_3d("crash_big" if big else "crash_small", contact, -2.0 + minf(strength * 0.2, 6.0), randf_range(0.85, 1.1))
	Fx.burst("sparks", contact, -hit_dir + Vector3.UP * 0.6, clampf(strength / 15.0, 0.6, 2.0))
	if big:
		GameState.drop_combo()
	emit_signal("impact", strength, contact, _last_hit_body)

func _on_ball_body_entered(body: Node) -> void:
	_last_hit_body = body
	if body.is_in_group("smashable"):
		_smash_prop(body)
	if body.has_method("on_hit_by_player"):
		body.call("on_hit_by_player", ball.linear_velocity, self)

func _smash_prop(prop: Node) -> void:
	if prop.has_meta("smashed"):
		return
	var speed := get_planar_speed()
	if speed < 6.0:
		return
	prop.set_meta("smashed", true)
	var pts: int = int(prop.get_meta("smash_points", 10))
	var label: String = str(prop.get_meta("smash_label", "Smash!"))
	var pos: Vector3 = (prop as Node3D).global_position if prop is Node3D else ball.global_position
	GameState.add_style(pts, label, pos)
	GameState.add_heat(float(prop.get_meta("smash_heat", 1.5)))
	GameState.increment_stat("smashes")
	Sfx.play_3d("smash", pos, -3.0, randf_range(0.8, 1.25))
	if prop.get_meta("metal", false):
		Sfx.play_3d("metal", pos, -6.0, randf_range(0.85, 1.15))
	Fx.burst("debris", pos + Vector3.UP, Vector3.UP, 0.7, prop.get_meta("debris_color", Color(0.85, 0.7, 0.5)))

# ------------------------------------------------------------------ safety / reset

func _track_safety(delta: float, planar_speed: float, throttle: float) -> void:
	if ball.global_position.y < -25.0:
		reset_to_safe_position()
		return
	_safe_timer += delta
	if grounded and planar_speed > 4.0 and _safe_timer > 1.0 and _smoothed_ground_normal.dot(Vector3.UP) > 0.9:
		_safe_timer = 0.0
		_safe_transform = Transform3D(car_mesh.global_basis.orthonormalized(), global_position)
	# Auto-unstick when wedged with the throttle held.
	if absf(throttle) > 0.5 and planar_speed < 1.0:
		_stuck_timer += delta
		if _stuck_timer > 3.5:
			_stuck_timer = 0.0
			reset_to_safe_position()
	else:
		_stuck_timer = 0.0

# ------------------------------------------------------------------ boost hooks

func _on_drink_used() -> void:
	add_boost(GlobalActions.drink_speed_boost_duration_seconds, drink_instant_boost_speed)

# ------------------------------------------------------------------ FX

func _setup_fx() -> void:
	var smoke_mat := ParticleProcessMaterial.new()
	smoke_mat.direction = Vector3(0, 1, -0.4)
	smoke_mat.spread = 25.0
	smoke_mat.initial_velocity_min = 1.0
	smoke_mat.initial_velocity_max = 2.5
	smoke_mat.gravity = Vector3(0, 1.2, 0)
	smoke_mat.scale_min = 0.9
	smoke_mat.scale_max = 1.8
	var scale_curve := Curve.new()
	scale_curve.add_point(Vector2(0, 0.4))
	scale_curve.add_point(Vector2(1, 1.6))
	var sct := CurveTexture.new()
	sct.curve = scale_curve
	smoke_mat.scale_curve = sct
	var g := Gradient.new()
	g.set_color(0, Color(0.95, 0.95, 0.95, 0.5))
	g.set_color(1, Color(0.8, 0.8, 0.8, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	smoke_mat.color_ramp = gt
	var smoke_mesh := QuadMesh.new()
	smoke_mesh.size = Vector2(1.2, 1.2)
	var sm := StandardMaterial3D.new()
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.vertex_color_use_as_albedo = true
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_texture = _soft_circle_texture()
	smoke_mesh.material = sm

	_smoke_left = _make_emitter(smoke_mat, smoke_mesh, 40, 1.1, Vector3(0.3, 0.05, -0.75))
	_smoke_right = _make_emitter(smoke_mat, smoke_mesh, 40, 1.1, Vector3(-0.3, 0.05, -0.75))

	# Drift-charge sparks (blue at level 1, orange at level 2).
	var spark_mat := ParticleProcessMaterial.new()
	spark_mat.direction = Vector3(0, 1, -1)
	spark_mat.spread = 35.0
	spark_mat.initial_velocity_min = 3.0
	spark_mat.initial_velocity_max = 6.0
	spark_mat.gravity = Vector3(0, -12, 0)
	spark_mat.scale_min = 0.6
	spark_mat.scale_max = 1.0
	var spark_mesh := QuadMesh.new()
	spark_mesh.size = Vector2(0.12, 0.12)
	_spark_material = StandardMaterial3D.new()
	_spark_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_spark_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spark_material.albedo_color = Color(0.4, 0.7, 1.0)
	_spark_material.emission_enabled = true
	_spark_material.emission = Color(0.4, 0.7, 1.0)
	_spark_material.emission_energy_multiplier = 4.0
	spark_mesh.material = _spark_material
	_spark_left = _make_emitter(spark_mat, spark_mesh, 30, 0.35, Vector3(0.32, 0.05, -0.76))
	_spark_right = _make_emitter(spark_mat, spark_mesh, 30, 0.35, Vector3(-0.32, 0.05, -0.76))

	# Boost exhaust flame.
	var flame_mat := ParticleProcessMaterial.new()
	flame_mat.direction = Vector3(0, 0.1, -1)
	flame_mat.spread = 8.0
	flame_mat.initial_velocity_min = 4.0
	flame_mat.initial_velocity_max = 7.0
	flame_mat.gravity = Vector3.ZERO
	flame_mat.scale_min = 0.7
	flame_mat.scale_max = 1.2
	var fg := Gradient.new()
	fg.set_color(0, Color(1.0, 0.95, 0.6, 1.0))
	fg.add_point(0.4, Color(1.0, 0.45, 0.1, 0.9))
	fg.set_color(fg.get_point_count() - 1, Color(0.6, 0.1, 0.05, 0.0))
	var fgt := GradientTexture1D.new()
	fgt.gradient = fg
	flame_mat.color_ramp = fgt
	var flame_mesh := QuadMesh.new()
	flame_mesh.size = Vector2(0.35, 0.35)
	var fm := StandardMaterial3D.new()
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fm.vertex_color_use_as_albedo = true
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.albedo_texture = _soft_circle_texture()
	flame_mesh.material = fm
	_flame = _make_emitter(flame_mat, flame_mesh, 50, 0.18, Vector3(0.22, 0.22, -0.82))

	_brake_light = OmniLight3D.new()
	_brake_light.light_color = Color(1.0, 0.1, 0.05)
	_brake_light.omni_range = 3.5
	_brake_light.light_energy = 0.0
	_brake_light.position = Vector3(0, 0.6, -1.0)
	car_mesh.add_child(_brake_light)

func _make_emitter(mat: ParticleProcessMaterial, mesh: Mesh, amount: int, lifetime: float, local_pos: Vector3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.process_material = mat
	p.draw_pass_1 = mesh
	p.amount = amount
	p.lifetime = lifetime
	p.local_coords = false
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = local_pos
	car_mesh.add_child(p)
	return p

var _soft_tex: Texture2D
func _soft_circle_texture() -> Texture2D:
	if _soft_tex:
		return _soft_tex
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	_soft_tex = gt
	return gt

func _update_fx(boosting: bool, throttle: float) -> void:
	var smoking := drifting and grounded
	_smoke_left.emitting = smoking
	_smoke_right.emitting = smoking
	var level := get_drift_charge_level()
	var sparking := smoking and level > 0
	_spark_left.emitting = sparking
	_spark_right.emitting = sparking
	if sparking:
		var c := Color(0.35, 0.65, 1.0) if level == 1 else Color(1.0, 0.55, 0.1)
		_spark_material.albedo_color = c
		_spark_material.emission = c
	_flame.emitting = boosting
	var braking := throttle < -0.1 and _last_forward_speed > 1.0
	_brake_light.light_energy = lerpf(_brake_light.light_energy, 2.5 if braking else 0.0, 0.3)

# ------------------------------------------------------------------ audio

func _setup_vehicle_loop_audio_players() -> void:
	_engine_loop_player = AudioStreamPlayer.new()
	_engine_loop_player.name = "EngineLoopPlayer"
	_engine_loop_player.bus = "SFX"
	_engine_loop_player.stream = ENGINE_LOOP_STREAM.duplicate()
	if _engine_loop_player.stream is AudioStreamMP3:
		(_engine_loop_player.stream as AudioStreamMP3).loop = true
		(_engine_loop_player.stream as AudioStreamMP3).loop_offset = engine_loop_start_offset_seconds
	_engine_loop_player.volume_db = engine_loop_base_volume_db
	_engine_loop_player.pitch_scale = engine_loop_min_pitch
	add_child(_engine_loop_player)
	_engine_pitch_hold = engine_loop_min_pitch

	_drift_loop_player = AudioStreamPlayer.new()
	_drift_loop_player.name = "DriftLoopPlayer"
	_drift_loop_player.bus = "SFX"
	_drift_loop_player.stream = DRIFT_LOOP_STREAM.duplicate()
	if _drift_loop_player.stream is AudioStreamMP3:
		(_drift_loop_player.stream as AudioStreamMP3).loop = true
	_drift_loop_player.volume_db = drift_loop_silent_volume_db
	add_child(_drift_loop_player)

func set_vehicle_audio_enabled(is_enabled: bool) -> void:
	_vehicle_audio_enabled = is_enabled
	_sync_vehicle_audio_active_state()

func _is_vehicle_audio_active() -> bool:
	var tree := get_tree()
	var is_paused := tree != null and tree.paused
	return _vehicle_audio_enabled and is_visible_in_tree() and not is_paused

func _sync_vehicle_audio_active_state() -> void:
	var audio_active := _is_vehicle_audio_active()
	if is_instance_valid(_engine_loop_player):
		if audio_active and not _engine_loop_player.playing:
			_engine_loop_player.play(engine_loop_start_offset_seconds)
		elif not audio_active and _engine_loop_player.playing:
			_engine_loop_player.stop()
	if is_instance_valid(_drift_loop_player) and not audio_active and _drift_loop_player.playing:
		_drift_loop_player.stop()

func _update_vehicle_loop_audio(delta: float, planar_speed: float, throttle_input: float, is_grounded: bool, is_drifting: bool) -> void:
	if not _is_vehicle_audio_active():
		_sync_vehicle_audio_active_state()
		return
	if not _engine_loop_player.playing:
		_engine_loop_player.play(engine_loop_start_offset_seconds)

	var lerp_weight := clampf(loop_audio_lerp_speed * delta, 0.0, 1.0)
	var speed_ratio := clampf(planar_speed / maxf(top_speed, 0.001), 0.0, 1.2)
	var throttle_ratio := clampf(absf(throttle_input), 0.0, 1.0)

	var engine_drive := clampf(speed_ratio * 0.75 + throttle_ratio * 0.35, 0.0, 1.0)
	var target_volume := lerpf(engine_loop_base_volume_db, engine_loop_max_volume_db, engine_drive)
	var pitch_drive := clampf(pow(minf(speed_ratio, 1.0), 0.65) + throttle_ratio * 0.25, 0.0, 1.0)
	var target_pitch := lerpf(engine_loop_min_pitch, engine_loop_max_pitch, pitch_drive)
	if not is_grounded and throttle_ratio > 0.1:
		target_pitch = engine_loop_max_pitch * 1.05 # free-revving in the air
	if is_boosting():
		target_pitch *= 1.08
	if is_grounded and is_drifting:
		if not _was_drifting_audio:
			_engine_pitch_hold = _engine_loop_player.pitch_scale
			_was_drifting_audio = true
		target_pitch = _engine_pitch_hold
	else:
		_was_drifting_audio = false
	_engine_loop_player.volume_db = lerpf(_engine_loop_player.volume_db, target_volume, lerp_weight)
	_engine_loop_player.pitch_scale = lerpf(_engine_loop_player.pitch_scale, target_pitch, lerp_weight)

	var should_drift := is_grounded and is_drifting
	if should_drift and not _drift_loop_player.playing:
		_drift_loop_player.volume_db = drift_loop_silent_volume_db
		_drift_loop_player.play()
	if _drift_loop_player.playing:
		var target := drift_loop_max_volume_db if should_drift else drift_loop_silent_volume_db
		var fade := drift_loop_fade_in_speed if should_drift else drift_loop_fade_out_speed
		_drift_loop_player.volume_db = lerpf(_drift_loop_player.volume_db, target, clampf(fade * delta, 0.0, 1.0))
		_drift_loop_player.pitch_scale = lerpf(0.9, 1.15, clampf(planar_speed / top_speed, 0.0, 1.0))
		if not should_drift and _drift_loop_player.volume_db <= drift_loop_silent_volume_db + 0.5:
			_drift_loop_player.stop()

# ------------------------------------------------------------------ helpers

func _current_scaled_offset() -> Vector3:
	return sphere_offset * car_mesh.global_basis.get_scale().y

func _update_smoothed_ground_normal(delta: float, is_grounded: bool) -> void:
	var blend := clampf(ground_normal_smoothing * delta, 0.0, 1.0)
	if is_grounded:
		var normal := ground_ray.get_collision_normal().normalized()
		if normal.length_squared() < 0.5:
			normal = Vector3.UP
		if _has_ground_sample:
			_smoothed_ground_normal = _smoothed_ground_normal.lerp(normal, blend).normalized()
		else:
			_smoothed_ground_normal = normal
			_has_ground_sample = true
	else:
		_smoothed_ground_normal = _smoothed_ground_normal.lerp(Vector3.UP, blend * 0.5).normalized()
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

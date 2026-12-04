extends RigidBody3D
## Pursuit AI for a Kenney police car. Built entirely in code from police.glb so
## it matches the parked police cars in the city.

signal wrecked(cop: Node)

enum State { CHASE, REVERSE, WRECKED, PARKED }

const POLICE_MODEL: PackedScene = preload("res://Assets/Models/Kenney/Cars/police.glb")
const MODEL_SCALE := 0.68

@export var chase_speed: float = 33.0
@export var accel: float = 28.0
@export var grip: float = 7.0
@export var max_yaw_rate: float = 2.3
@export var max_health: float = 70.0

var state: State = State.CHASE
var target: Node3D = null ## the player's CarSphere node
var target_body: RigidBody3D = null
var health: float = 70.0
var last_touch_time: float = -10.0
var near_miss_cooldown: float = 0.0
var aggression: float = 0.0 ## 0..1, set by the manager from heat level

var _model: Node3D
var _wheels_front: Array[Node3D] = []
var _siren: AudioStreamPlayer3D
var _light_red: OmniLight3D
var _light_blue: OmniLight3D
var _bar_red: MeshInstance3D
var _bar_blue: MeshInstance3D
var _bar_red_mat: StandardMaterial3D
var _bar_blue_mat: StandardMaterial3D
var _smoke: GPUParticles3D
var _flash_t: float = 0.0
var _stuck_t: float = 0.0
var _reverse_t: float = 0.0
var _reverse_steer: float = 0.0
var _wreck_t: float = 0.0
var _ray_params := PhysicsRayQueryParameters3D.new()
var _steer_visual: float = 0.0

func _ready() -> void:
	add_to_group("police")
	mass = 12.0
	gravity_scale = 2.0
	axis_lock_angular_x = true
	axis_lock_angular_z = true
	continuous_cd = true
	angular_damp = 3.0
	collision_layer = 2
	collision_mask = 1 | 2 | 4 | 8
	var pm := PhysicsMaterial.new()
	pm.friction = 0.1
	pm.bounce = 0.15
	physics_material_override = pm
	health = max_health

	_build_visuals()
	_build_collision()
	_build_siren()

	_ray_params.collision_mask = 1 | 4 | 8
	_ray_params.exclude = [get_rid()]
	_ray_params.collide_with_areas = false

func setup(player_car: Node3D) -> void:
	target = player_car
	if player_car and player_car.has_node("Ball"):
		target_body = player_car.get_node("Ball") as RigidBody3D
		var ex: Array[RID] = [get_rid(), target_body.get_rid()]
		_ray_params.exclude = ex

func _build_visuals() -> void:
	var inst := POLICE_MODEL.instantiate()
	_model = Node3D.new()
	_model.name = "Model"
	_model.scale = Vector3.ONE * MODEL_SCALE
	add_child(_model)
	for child in inst.get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			inst.remove_child(mi)
			mi.owner = null
			_model.add_child(mi)
			if String(mi.name).begins_with("wheel-front"):
				_wheels_front.append(mi)
	inst.free()

	# Light bar on the roof (height of the Kenney police body is ~3.9 at import scale).
	var roof_y := 3.95 * MODEL_SCALE
	_bar_red_mat = _make_light_mat(Color(1.0, 0.1, 0.1))
	_bar_blue_mat = _make_light_mat(Color(0.15, 0.35, 1.0))
	_bar_red = _make_bar(Vector3(0.45, roof_y, -0.1), _bar_red_mat)
	_bar_blue = _make_bar(Vector3(-0.45, roof_y, -0.1), _bar_blue_mat)

	_light_red = OmniLight3D.new()
	_light_red.light_color = Color(1.0, 0.1, 0.1)
	_light_red.omni_range = 9.0
	_light_red.position = Vector3(0.7, roof_y + 0.4, 0)
	add_child(_light_red)
	_light_blue = OmniLight3D.new()
	_light_blue.light_color = Color(0.2, 0.4, 1.0)
	_light_blue.omni_range = 9.0
	_light_blue.position = Vector3(-0.7, roof_y + 0.4, 0)
	add_child(_light_blue)

func _make_light_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 0.2
	return m

func _make_bar(pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.8, 0.28, 0.45)
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

func _build_collision() -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.4, 2.1, 8.5) * MODEL_SCALE
	cs.shape = box
	cs.position = Vector3(0, box.size.y * 0.5 + 0.05, -0.05)
	add_child(cs)

func _build_siren() -> void:
	_siren = AudioStreamPlayer3D.new()
	_siren.stream = Sfx.get_stream("siren")
	_siren.bus = "SFX"
	_siren.volume_db = -7.0
	_siren.unit_size = 14.0
	_siren.max_distance = 190.0
	_siren.pitch_scale = randf_range(0.94, 1.06)
	_siren.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	add_child(_siren)
	_siren.play(randf() * 2.0)

func set_siren_enabled(on: bool) -> void:
	if on and not _siren.playing:
		_siren.play(randf() * 2.0)
	elif not on and _siren.playing:
		_siren.stop()

# ------------------------------------------------------------------ AI

func _physics_process(delta: float) -> void:
	_update_lights(delta)
	if near_miss_cooldown > 0.0:
		near_miss_cooldown -= delta
	if global_position.y < -30.0:
		queue_free()
		return

	match state:
		State.WRECKED:
			_wreck_t += delta
			_apply_drive(0.0, 0.0, delta, 0.0)
			return
		State.PARKED:
			_apply_drive(0.0, 0.0, delta, 0.0)
			return

	if not is_instance_valid(target):
		_apply_drive(0.0, 0.0, delta, 0.0)
		return

	var fwd := global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var my_pos := global_position
	var target_pos := target.global_position
	var target_vel := target_body.linear_velocity if target_body else Vector3.ZERO
	var to_target := target_pos - my_pos
	to_target.y = 0.0
	var dist := to_target.length()

	# Predictive intercept: aim where the player will be.
	var lead := clampf(dist / 38.0, 0.0, 1.3) * lerpf(0.6, 1.0, aggression)
	var aim := target_pos + target_vel * lead
	var to_aim := aim - my_pos
	to_aim.y = 0.0
	var desired := to_aim.normalized() if to_aim.length_squared() > 0.01 else fwd

	desired = _avoid_obstacles(desired, fwd, dist)
	var angle := fwd.signed_angle_to(desired, Vector3.UP)

	var planar_speed := Vector2(linear_velocity.x, linear_velocity.z).length()
	if state == State.REVERSE:
		_reverse_t -= delta
		_apply_drive(-12.0, _reverse_steer, delta, -1.0)
		if _reverse_t <= 0.0:
			state = State.CHASE
		return

	var top := chase_speed * lerpf(0.9, 1.25, aggression)
	var target_speed := top * lerpf(1.0, 0.42, clampf(absf(angle) / (PI * 0.6), 0.0, 1.0))
	if dist < 18.0:
		# Close in: match the player and push a bit harder to ram.
		var player_speed := Vector2(target_vel.x, target_vel.z).length()
		target_speed = minf(target_speed, player_speed + 9.0)
		target_speed = maxf(target_speed, 10.0)

	var steer := clampf(angle * 2.2, -1.0, 1.0)
	_apply_drive(target_speed, steer, delta, 1.0)

	# Stuck detection -> back up and turn away.
	if planar_speed < 2.0 and target_speed > 5.0:
		_stuck_t += delta
		if _stuck_t > 1.1:
			_stuck_t = 0.0
			state = State.REVERSE
			_reverse_t = 1.1
			_reverse_steer = -signf(angle) if absf(angle) > 0.1 else (1.0 if randf() > 0.5 else -1.0)
	else:
		_stuck_t = maxf(_stuck_t - delta, 0.0)

func _apply_drive(target_speed: float, steer: float, delta: float, direction: float) -> void:
	var space := get_world_3d().direct_space_state
	_ray_params.from = global_position + Vector3.UP * 1.0
	_ray_params.to = global_position + Vector3.DOWN * 1.2
	var grounded := not space.intersect_ray(_ray_params).is_empty()

	var fwd := global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var v := linear_velocity
	var planar_speed := Vector2(v.x, v.z).length()
	var forward_speed := v.dot(fwd)

	if grounded:
		var speed_error := target_speed - forward_speed
		var a := clampf(speed_error * 3.0, -accel * 1.6, accel)
		if direction == 0.0:
			a = clampf(-forward_speed * 3.0, -accel, accel)
		v += fwd * a * delta
		var lateral := v.dot(right)
		v -= right * lateral * (1.0 - exp(-grip * delta))
		linear_velocity = v

		var yaw_rate := steer * max_yaw_rate * clampf(planar_speed / 7.0, 0.0, 1.0)
		if forward_speed < -0.5:
			yaw_rate = -yaw_rate
		var av := angular_velocity
		av.y = lerpf(av.y, yaw_rate, clampf(10.0 * delta, 0.0, 1.0))
		angular_velocity = av

	_steer_visual = lerpf(_steer_visual, steer, 0.2)
	for w in _wheels_front:
		w.rotation.y = _steer_visual * 0.5

func _avoid_obstacles(desired: Vector3, fwd: Vector3, dist_to_target: float) -> Vector3:
	var space := get_world_3d().direct_space_state
	var speed := Vector2(linear_velocity.x, linear_velocity.z).length()
	var look := clampf(8.0 + speed * 0.55, 8.0, 26.0)
	if dist_to_target < look:
		return desired # let it ram the player
	var origin := global_position + Vector3.UP * 1.1
	var best := desired
	var hit_center := _ray_free(space, origin, desired, look)
	if hit_center >= look:
		return desired
	var left := desired.rotated(Vector3.UP, deg_to_rad(32.0))
	var rightd := desired.rotated(Vector3.UP, deg_to_rad(-32.0))
	var free_l := _ray_free(space, origin, left, look)
	var free_r := _ray_free(space, origin, rightd, look)
	var wide_l := desired.rotated(Vector3.UP, deg_to_rad(70.0))
	var wide_r := desired.rotated(Vector3.UP, deg_to_rad(-70.0))
	if free_l >= free_r:
		best = left if free_l > hit_center else wide_l
	else:
		best = rightd if free_r > hit_center else wide_r
	return best.normalized()

func _ray_free(space: PhysicsDirectSpaceState3D, origin: Vector3, dir: Vector3, length: float) -> float:
	_ray_params.from = origin
	_ray_params.to = origin + dir * length
	var hit := space.intersect_ray(_ray_params)
	if hit.is_empty():
		return length
	# Ignore small loose props (cones/boxes) - just plough through them.
	var collider = hit.get("collider")
	if collider is RigidBody3D and (collider as RigidBody3D).mass < 3.0:
		return length
	return origin.distance_to(hit["position"])

func _update_lights(delta: float) -> void:
	if state == State.WRECKED:
		_light_red.light_energy = 0.0
		_light_blue.light_energy = 0.0
		_bar_red_mat.emission_energy_multiplier = 0.1
		_bar_blue_mat.emission_energy_multiplier = 0.1
		return
	_flash_t += delta
	var phase := fmod(_flash_t, 0.5) < 0.25
	var strobe := 0.6 + 0.4 * float(fmod(_flash_t, 0.125) < 0.0625)
	_light_red.light_energy = (4.0 * strobe) if phase else 0.0
	_light_blue.light_energy = 0.0 if phase else (4.0 * strobe)
	_bar_red_mat.emission_energy_multiplier = 6.0 if phase else 0.2
	_bar_blue_mat.emission_energy_multiplier = 0.2 if phase else 6.0

# ------------------------------------------------------------------ damage

## Called by the player car when it collides with this body.
func on_hit_by_player(player_velocity: Vector3, _car: Node) -> void:
	last_touch_time = Time.get_ticks_msec() / 1000.0
	if state == State.WRECKED:
		return
	var rel := (player_velocity - linear_velocity)
	rel.y = 0.0
	var impact := rel.length()
	if impact < 9.0:
		return
	health -= impact
	GameState.add_heat(2.5 + impact * 0.12)
	Sfx.play_3d("metal", global_position, -2.0, randf_range(0.8, 1.0))
	if health <= 0.0:
		_wreck()
	elif impact > 16.0:
		GameState.add_style(int(impact * 3.0), "Cop Slam!", global_position)

func _wreck() -> void:
	state = State.WRECKED
	set_siren_enabled(false)
	GameState.add_style(350, "COP WRECKED!", global_position)
	GameState.add_heat(10.0)
	GameState.increment_stat("cops_wrecked")
	GameState.shake(0.45)
	Sfx.play_3d("crash_big", global_position, 2.0, 0.8)
	Fx.burst("sparks", global_position + Vector3.UP, Vector3.UP, 2.0)
	Fx.burst("smoke", global_position + Vector3.UP * 1.5, Vector3.UP, 2.0)
	axis_lock_angular_x = false
	axis_lock_angular_z = false
	apply_central_impulse(Vector3.UP * mass * 6.0)
	apply_torque_impulse(Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * mass * 8.0)
	_start_wreck_smoke()
	emit_signal("wrecked", self)

func _start_wreck_smoke() -> void:
	_smoke = GPUParticles3D.new()
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3.UP
	m.spread = 15.0
	m.initial_velocity_min = 2.0
	m.initial_velocity_max = 4.0
	m.gravity = Vector3(0, 1.5, 0)
	m.scale_min = 1.0
	m.scale_max = 2.4
	var g := Gradient.new()
	g.set_color(0, Color(0.25, 0.25, 0.25, 0.7))
	g.set_color(1, Color(0.4, 0.4, 0.4, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	m.color_ramp = gt
	_smoke.process_material = m
	var q := QuadMesh.new()
	q.size = Vector2(1.4, 1.4)
	var qm := StandardMaterial3D.new()
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.vertex_color_use_as_albedo = true
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	q.material = qm
	_smoke.draw_pass_1 = q
	_smoke.amount = 30
	_smoke.lifetime = 2.2
	_smoke.local_coords = false
	_smoke.position = Vector3(0, 1.8, 1.8)
	add_child(_smoke)
	_smoke.emitting = true

func is_wrecked() -> bool:
	return state == State.WRECKED

func get_wreck_time() -> float:
	return _wreck_t

func stop_chase() -> void:
	if state != State.WRECKED:
		state = State.PARKED
	set_siren_enabled(false)

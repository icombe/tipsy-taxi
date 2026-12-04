extends Node3D
## Spawns and retires police cars according to the wanted level, handles the
## bust meter, evading, near-misses and rubber-banding stragglers.

const PoliceCar := preload("res://Scripts/Police/police_car.gd")

@export var spawn_min_distance: float = 85.0
@export var spawn_max_distance: float = 150.0
@export var despawn_distance: float = 260.0
@export var chase_radius: float = 75.0
@export var bust_radius: float = 9.0
@export var bust_max_player_speed: float = 6.0
@export var bust_fill_seconds: float = 2.4
@export var bust_drain_seconds: float = 1.2
@export var evade_base_seconds: float = 6.0
@export var evade_seconds_per_star: float = 1.5
@export var spawn_interval: float = 2.5

var player_car: Node3D = null
var player_ball: RigidBody3D = null
var roads := RoadPoints.new()

var _cops: Array[Node] = []
var _rng := RandomNumberGenerator.new()
var _spawn_cooldown: float = 1.0
var _bust: float = 0.0
var _evade_t: float = 0.0
var _active: bool = true
var _busted: bool = false

func _ready() -> void:
	add_to_group("police_manager")
	_rng.randomize()
	var game := get_parent()
	roads.build(game.get_node_or_null("Roads") as Node3D)
	player_car = game.get_node_or_null("CarSphere") as Node3D
	if player_car:
		player_ball = player_car.get_node_or_null("Ball") as RigidBody3D
	if not GameState.stars_changed.is_connected(_on_stars_changed):
		GameState.stars_changed.connect(_on_stars_changed)
	if not GameState.run_ended.is_connected(_on_run_ended):
		GameState.run_ended.connect(_on_run_ended)

func _exit_tree() -> void:
	if GameState.stars_changed.is_connected(_on_stars_changed):
		GameState.stars_changed.disconnect(_on_stars_changed)
	if GameState.run_ended.is_connected(_on_run_ended):
		GameState.run_ended.disconnect(_on_run_ended)

func get_bust_ratio() -> float:
	return clampf(_bust, 0.0, 1.0)

func get_evade_ratio() -> float:
	if GameState.stars <= 0:
		return 0.0
	return clampf(_evade_t / _evade_needed(), 0.0, 1.0)

func get_cops() -> Array[Node]:
	return _cops

func _evade_needed() -> float:
	return evade_base_seconds + evade_seconds_per_star * float(GameState.stars)

func _desired_count() -> int:
	var s := GameState.stars
	if s <= 0:
		return 0
	return mini(s + (1 if s >= 4 else 0), 6)

func _physics_process(delta: float) -> void:
	if not _active or player_ball == null or not is_visible_in_tree():
		return
	var alive: Array[Node] = []
	for c in _cops:
		if is_instance_valid(c) and not c.is_queued_for_deletion():
			alive.append(c)
	_cops = alive

	var ppos := player_ball.global_position
	var pspeed := Vector2(player_ball.linear_velocity.x, player_ball.linear_velocity.z).length()
	var nearest := INF
	var live_count := 0
	var aggression := clampf(float(GameState.stars - 1) / 4.0 + GameState.get_difficulty() * 0.25, 0.0, 1.0)

	for c in _cops:
		var cop := c as PoliceCar
		var d := cop.global_position.distance_to(ppos)
		if cop.is_wrecked():
			if cop.get_wreck_time() > 9.0 and not _is_visible(cop.global_position):
				cop.queue_free()
			continue
		live_count += 1
		cop.aggression = aggression
		nearest = minf(nearest, d)
		_check_near_miss(cop, d, ppos)
		# Rubber-band: teleport far stragglers closer when off-screen.
		if d > despawn_distance and not _is_visible(cop.global_position):
			if live_count > _desired_count():
				cop.queue_free()
				live_count -= 1
			else:
				_relocate(cop)

	# Retire extras that are out of sight once heat drops.
	var desired := _desired_count()
	if live_count > desired:
		for c in _cops:
			var cop := c as PoliceCar
			if live_count <= desired:
				break
			if cop.is_wrecked() or cop.is_queued_for_deletion():
				continue
			if not _is_visible(cop.global_position) or cop.global_position.distance_to(ppos) > chase_radius * 1.3:
				cop.queue_free()
				live_count -= 1

	# Spawn reinforcements.
	_spawn_cooldown -= delta
	if live_count < desired and _spawn_cooldown <= 0.0:
		if _spawn_cop():
			_spawn_cooldown = spawn_interval * lerpf(1.0, 0.5, aggression)
		else:
			_spawn_cooldown = 0.4

	var chased := nearest < chase_radius
	GameState.set_chase_active(chased)

	# Bust meter.
	if not _busted and GameState.run_active:
		if nearest < bust_radius and pspeed < bust_max_player_speed:
			_bust += delta / bust_fill_seconds
			if _bust >= 1.0:
				_on_busted()
		else:
			_bust = maxf(_bust - delta / bust_drain_seconds, 0.0)
		GameState.emit_signal("bust_progress_changed", _bust)

	# Evasion: stay out of chase range long enough to lose a star.
	if GameState.stars > 0 and GameState.run_active:
		if chased:
			_evade_t = maxf(_evade_t - delta * 2.0, 0.0)
		else:
			_evade_t += delta
			if _evade_t >= _evade_needed():
				_evade_t = 0.0
				var lost_star := GameState.stars
				GameState.drop_heat_to_star(lost_star - 1)
				var bonus := 150 * lost_star
				ScoreManager.add_raw_points(bonus, "Lost 'em!", ppos, true, bonus, 1.0)
				GameState.increment_stat("escapes")
				GameState.request_banner("LOST 'EM!", "+%d  evasion bonus" % bonus, Color(0.4, 0.8, 1.0))
				Sfx.play("escape", -3.0)
	else:
		_evade_t = 0.0

func _check_near_miss(cop: PoliceCar, d: float, ppos: Vector3) -> void:
	if cop.near_miss_cooldown > 0.0 or d > 7.5:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - cop.last_touch_time < 1.0:
		return
	var rel := player_ball.linear_velocity - cop.linear_velocity
	rel.y = 0.0
	if rel.length() < 18.0:
		return
	cop.near_miss_cooldown = 3.0
	# Only score it if we don't touch in the next instant.
	await get_tree().create_timer(0.25, false).timeout
	if not is_instance_valid(cop):
		return
	if Time.get_ticks_msec() / 1000.0 - cop.last_touch_time > 0.35:
		GameState.add_style(60, "Close Call!", ppos)
		Sfx.play("whoop", -8.0, randf_range(0.95, 1.1))

func _spawn_cop() -> bool:
	var ppos := player_ball.global_position
	var pvel := player_ball.linear_velocity
	for attempt in 24:
		var sample := roads.random_point(_rng, 0.25)
		if sample.is_empty():
			return false
		var pos: Vector3 = sample["position"]
		var d := pos.distance_to(ppos)
		if d < spawn_min_distance or d > spawn_max_distance:
			continue
		if _is_visible(pos + Vector3.UP):
			continue
		# Prefer spawning ahead of a fast-moving player.
		if pvel.length() > 15.0 and (pos - ppos).dot(pvel) < 0.0 and attempt < 12:
			continue
		if not _space_is_clear(pos + Vector3.UP * 1.6):
			continue
		var cop := PoliceCar.new()
		cop.name = "Police"
		add_child(cop)
		var axis: Vector3 = sample["axis"]
		var to_player := (ppos - pos)
		to_player.y = 0.0
		if axis.dot(to_player) < 0.0:
			axis = -axis
		cop.global_position = pos + Vector3.UP * 0.4
		cop.look_at(cop.global_position + axis, Vector3.UP, true)
		cop.setup(player_car)
		cop.linear_velocity = axis * 15.0
		_cops.append(cop)
		return true
	return false

func _relocate(cop: PoliceCar) -> void:
	var ppos := player_ball.global_position
	for attempt in 16:
		var sample := roads.random_point(_rng, 0.25)
		if sample.is_empty():
			return
		var pos: Vector3 = sample["position"]
		var d := pos.distance_to(ppos)
		if d < spawn_min_distance or d > spawn_max_distance or _is_visible(pos + Vector3.UP):
			continue
		if not _space_is_clear(pos + Vector3.UP * 1.6):
			continue
		cop.global_position = pos + Vector3.UP * 0.4
		cop.linear_velocity = Vector3.ZERO
		var to_player := ppos - pos
		to_player.y = 0.0
		if to_player.length_squared() > 0.01:
			cop.look_at(cop.global_position + to_player.normalized(), Vector3.UP, true)
		return

func _space_is_clear(pos: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.2, 1.2, 6.0)
	q.shape = box
	q.transform = Transform3D(Basis(), pos)
	q.collision_mask = 1 | 2 | 4
	if player_ball:
		q.exclude = [player_ball.get_rid()]
	var hits := get_world_3d().direct_space_state.intersect_shape(q, 4)
	for h in hits:
		var col = h.get("collider")
		# The ground/road boxes are fine; anything else blocks.
		if col is StaticBody3D and (col as StaticBody3D).get_parent() is MeshInstance3D:
			continue
		if col is StaticBody3D and (col as Node).get_parent().name == "Ground":
			continue
		return false
	return true

func _is_visible(pos: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	if not cam.is_position_in_frustum(pos):
		return false
	return cam.global_position.distance_to(pos) < 180.0

func _on_stars_changed(previous: int, new_stars: int) -> void:
	if new_stars > previous:
		GameState.request_banner("WANTED LEVEL %d" % new_stars, "" if new_stars < 3 else "They're bringing backup!", Color(1.0, 0.35, 0.3))
		Sfx.play("whoop", -4.0, 0.9 + 0.05 * new_stars)
		_spawn_cooldown = minf(_spawn_cooldown, 0.3)
		_evade_t = 0.0

func _on_busted() -> void:
	_busted = true
	Sfx.play("busted", -2.0)
	GameState.shake(0.5)
	GameState.request_banner("BUSTED!", "The party's over.", Color(0.3, 0.5, 1.0))
	if player_car and player_car.has_method("set_controls_enabled"):
		player_car.call("set_controls_enabled", false)
	await get_tree().create_timer(1.4, false).timeout
	GameState.end_run("Busted by the cops")

func _on_run_ended(_reason: String) -> void:
	_active = false
	GameState.set_chase_active(false)
	for c in _cops:
		if is_instance_valid(c):
			(c as PoliceCar).stop_chase()

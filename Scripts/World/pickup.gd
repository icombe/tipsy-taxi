extends Area3D
## Floating collectible. kind: "cash" (style points), "clock" (+time on the
## current fare), "nitro" (instant boost).

signal collected(pickup: Node3D)

@export var kind: String = "cash"
@export var clock_seconds: float = 6.0

var _visual: Node3D
var _t: float = 0.0
var _active: bool = true
var _base_y: float = 0.0
var _light: OmniLight3D

func _ready() -> void:
	add_to_group("pickups")
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	var cs := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 2.6
	cs.shape = sphere
	add_child(cs)
	_build_visual()
	body_entered.connect(_on_body_entered)
	_t = randf() * TAU

func _build_visual() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	var color := Color(0.35, 1.0, 0.4)
	match kind:
		"cash":
			color = Color(0.35, 1.0, 0.4)
			var coin := CylinderMesh.new()
			coin.top_radius = 0.9
			coin.bottom_radius = 0.9
			coin.height = 0.22
			_add_mesh(coin, color, Vector3.ZERO, Vector3(PI * 0.5, 0, 0))
			var inner := BoxMesh.new()
			inner.size = Vector3(0.18, 1.0, 0.3)
			_add_mesh(inner, Color(1, 1, 0.85), Vector3.ZERO, Vector3.ZERO)
		"clock":
			color = Color(0.35, 0.75, 1.0)
			var ring := TorusMesh.new()
			ring.inner_radius = 0.7
			ring.outer_radius = 0.95
			_add_mesh(ring, color, Vector3.ZERO, Vector3(PI * 0.5, 0, 0))
			var hand := BoxMesh.new()
			hand.size = Vector3(0.12, 0.6, 0.12)
			_add_mesh(hand, Color.WHITE, Vector3(0, 0.25, 0), Vector3.ZERO)
			var hand2 := BoxMesh.new()
			hand2.size = Vector3(0.45, 0.12, 0.12)
			_add_mesh(hand2, Color.WHITE, Vector3(0.2, 0, 0), Vector3.ZERO)
		"nitro":
			color = Color(1.0, 0.45, 0.1)
			var can := CylinderMesh.new()
			can.top_radius = 0.45
			can.bottom_radius = 0.45
			can.height = 1.4
			_add_mesh(can, color, Vector3.ZERO, Vector3(0, 0, 0.35))
			var cap := CylinderMesh.new()
			cap.top_radius = 0.2
			cap.bottom_radius = 0.3
			cap.height = 0.35
			_add_mesh(cap, Color(0.9, 0.9, 0.95), Vector3(-0.24, 0.8, 0), Vector3(0, 0, 0.35))
	_light = OmniLight3D.new()
	_light.light_color = color
	_light.light_energy = 1.5
	_light.omni_range = 5.0
	add_child(_light)

func _add_mesh(mesh: PrimitiveMesh, color: Color, pos: Vector3, rot: Vector3) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 1.4
	m.metallic = 0.3
	m.roughness = 0.35
	mesh.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual.add_child(mi)

func _process(delta: float) -> void:
	if not _active:
		return
	_t += delta
	_visual.rotation.y = _t * 2.2
	_visual.position.y = sin(_t * 2.5) * 0.35

func _on_body_entered(body: Node) -> void:
	if not _active or not body.is_in_group("player_car"):
		return
	if not GameState.run_active:
		return
	_active = false
	visible = false
	set_deferred("monitoring", false)
	var pos := global_position
	match kind:
		"cash":
			GameState.add_style(50, "Cash!", pos)
			Fx.burst("cash", pos, Vector3.UP, 0.8)
		"clock":
			if DeliveryTimer.active:
				DeliveryTimer.time_remaining += clock_seconds
				ScoreManager.emit_signal("score_event", 0, "+%ds Time!" % int(clock_seconds), pos, true, 0, 1.0)
			else:
				GameState.add_style(40, "Time Bank!", pos)
			Fx.burst("sparks", pos, Vector3.UP, 0.8, Color(0.4, 0.8, 1.0))
		"nitro":
			var cars := get_tree().get_nodes_in_group("player_car")
			for c in cars:
				if c.has_method("add_boost"):
					c.call("add_boost", 1.6, 12.0)
					break
			GameState.add_style(20, "Nitro!", pos)
			Fx.burst("sparks", pos, Vector3.UP, 1.0, Color(1.0, 0.5, 0.1))
	Sfx.play("pickup", -5.0, randf_range(0.95, 1.08))
	emit_signal("collected", self)

func respawn() -> void:
	_active = true
	visible = true
	set_deferred("monitoring", true)

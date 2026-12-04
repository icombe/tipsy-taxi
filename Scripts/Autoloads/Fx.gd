extends Node
## One-shot particle effects (sparks, debris, confetti, smoke) built in code so
## they can be spawned from anywhere with a single call.

var _cache: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE

## Spawns a burst. kind: "sparks", "debris", "confetti", "smoke", "cash", "dust".
func burst(kind: String, world_position: Vector3, direction: Vector3 = Vector3.UP, amount_scale: float = 1.0, tint: Color = Color.WHITE) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var def: Dictionary = _get_def(kind)
	if def.is_empty():
		return
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = def["explosiveness"]
	p.amount = maxi(int(def["amount"] * amount_scale), 1)
	p.lifetime = def["lifetime"]
	p.process_material = def["material"]
	p.draw_pass_1 = def["mesh"]
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-20, -20, -20), Vector3(40, 40, 40))
	p.local_coords = false
	if tint != Color.WHITE:
		p.material_override = _tinted_material(def["mesh"], tint)
	scene.add_child(p)
	p.global_position = world_position
	var dir := direction.normalized()
	if dir.length_squared() > 0.01 and absf(dir.dot(Vector3.UP)) < 0.999:
		p.look_at(world_position + dir, Vector3.UP)
		p.rotate_object_local(Vector3.RIGHT, -PI * 0.5)
	p.emitting = true
	get_tree().create_timer(p.lifetime + 0.5, false).timeout.connect(p.queue_free)

func _tinted_material(mesh: Mesh, tint: Color) -> Material:
	var base := mesh.surface_get_material(0) as StandardMaterial3D
	if base == null:
		return null
	var m := base.duplicate() as StandardMaterial3D
	m.albedo_color = tint
	if m.emission_enabled:
		m.emission = tint
	return m

func _get_def(kind: String) -> Dictionary:
	if _cache.has(kind):
		return _cache[kind]
	var def := {}
	match kind:
		"sparks":
			def = _make_def(28, 0.55, 1.0,
				_proc_mat(Vector3.UP, 55.0, 10.0, 22.0, Vector3(0, -30, 0), 0.08, 0.16, _gradient(Color(1, 0.95, 0.6), Color(1, 0.35, 0.05, 0))),
				_quad_mesh(0.18, Color(1, 0.8, 0.3), true))
		"debris":
			def = _make_def(18, 1.3, 1.0,
				_proc_mat(Vector3.UP, 60.0, 6.0, 14.0, Vector3(0, -28, 0), 0.25, 0.6, _gradient(Color(1, 1, 1), Color(1, 1, 1, 0.0)), true),
				_box_mesh(0.35, Color(0.75, 0.6, 0.45)))
		"confetti":
			def = _make_def(90, 2.2, 0.95,
				_proc_mat(Vector3.UP, 35.0, 10.0, 20.0, Vector3(0, -9, 0), 0.25, 0.45, _rainbow_gradient(), true),
				_quad_mesh(0.22, Color.WHITE, false))
			var cm := def["material"] as ParticleProcessMaterial
			cm.color = Color(1.0, 0.25, 0.3)
			cm.hue_variation_min = -0.5
			cm.hue_variation_max = 0.5
		"smoke":
			def = _make_def(14, 1.4, 0.8,
				_proc_mat(Vector3.UP, 40.0, 1.5, 4.0, Vector3(0, 2.0, 0), 1.2, 2.6, _gradient(Color(0.85, 0.85, 0.85, 0.55), Color(0.6, 0.6, 0.6, 0.0))),
				_quad_mesh(1.0, Color(0.9, 0.9, 0.9, 0.6), false, true))
		"dust":
			def = _make_def(16, 0.9, 0.9,
				_proc_mat(Vector3.UP, 80.0, 3.0, 7.0, Vector3(0, -2.0, 0), 0.8, 1.8, _gradient(Color(0.75, 0.68, 0.55, 0.5), Color(0.7, 0.65, 0.55, 0.0))),
				_quad_mesh(1.0, Color(0.8, 0.72, 0.6, 0.5), false, true))
		"cash":
			def = _make_def(30, 1.8, 0.9,
				_proc_mat(Vector3.UP, 30.0, 8.0, 15.0, Vector3(0, -10, 0), 0.5, 0.8, _gradient(Color(0.5, 1.0, 0.45), Color(0.3, 0.9, 0.3, 0.0)), true),
				_quad_mesh(0.4, Color(0.45, 0.95, 0.4), true))
	_cache[kind] = def
	return def

func _make_def(amount: int, lifetime: float, explosiveness: float, material: ParticleProcessMaterial, mesh: Mesh) -> Dictionary:
	return {"amount": amount, "lifetime": lifetime, "explosiveness": explosiveness, "material": material, "mesh": mesh}

func _proc_mat(dir: Vector3, spread: float, vmin: float, vmax: float, gravity: Vector3, smin: float, smax: float, color_ramp: Gradient, spin: bool = false) -> ParticleProcessMaterial:
	var m := ParticleProcessMaterial.new()
	m.direction = dir
	m.spread = spread
	m.initial_velocity_min = vmin
	m.initial_velocity_max = vmax
	m.gravity = gravity
	m.scale_min = smin
	m.scale_max = smax
	m.damping_min = 1.0
	m.damping_max = 3.0
	var gt := GradientTexture1D.new()
	gt.gradient = color_ramp
	m.color_ramp = gt
	if spin:
		m.angular_velocity_min = -540.0
		m.angular_velocity_max = 540.0
		m.angle_min = 0.0
		m.angle_max = 360.0
	return m

func _gradient(a: Color, b: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, a)
	g.set_color(1, b)
	return g

func _rainbow_gradient() -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.add_point(0.8, Color(1, 1, 1, 1))
	g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0))
	return g

func _quad_mesh(size: float, color: Color, emissive: bool, soft: bool = false) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if soft:
		mat.albedo_texture = _soft_circle()
	if emissive:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 2.0
	q.material = mat
	return q

func _box_mesh(size: float, color: Color) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(size, size * 0.6, size)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	b.material = mat
	return b

var _soft_tex: Texture2D = null
func _soft_circle() -> Texture2D:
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
	gt.width = 64
	gt.height = 64
	_soft_tex = gt
	return _soft_tex

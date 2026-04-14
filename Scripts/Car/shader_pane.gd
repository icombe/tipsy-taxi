extends MeshInstance3D

var material: ShaderMaterial

var frequency: float = 0.1
var amplitude: float = 0.04 
var total_time: float = 0.0

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	material = get_active_material(0) as ShaderMaterial
	if not GlobalActions.toggle_shader_requested.is_connected(_on_toggle_shader_requested):
		GlobalActions.toggle_shader_requested.connect(_on_toggle_shader_requested)
	material.set_shader_parameter("blur_amount", 0.0)

func _exit_tree() -> void:
	if GlobalActions.toggle_shader_requested.is_connected(_on_toggle_shader_requested):
		GlobalActions.toggle_shader_requested.disconnect(_on_toggle_shader_requested)

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	total_time += delta
	var oscillation_amount = cos(total_time * frequency * 2.0 * PI) * amplitude
	var impairment_ratio := GlobalActions.get_impairment_ratio()
	
	var wave_amplitude = impairment_ratio * 0.005
	if material:
		material.set_shader_parameter("wave_amplitude", wave_amplitude)
		material.set_shader_parameter("double_offset", oscillation_amount*impairment_ratio*1.2)
	
func _on_toggle_shader_requested() -> void:
	if is_instance_valid(self):
		self.visible = not self.visible

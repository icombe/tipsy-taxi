extends ColorRect

var _material: ShaderMaterial
var frequency: float = 0.1
var amplitude: float = 0.04
var total_time: float = 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_material = material as ShaderMaterial
	if not GlobalActions.toggle_shader_requested.is_connected(_on_toggle_shader_requested):
		GlobalActions.toggle_shader_requested.connect(_on_toggle_shader_requested)

func _exit_tree() -> void:
	if GlobalActions.toggle_shader_requested.is_connected(_on_toggle_shader_requested):
		GlobalActions.toggle_shader_requested.disconnect(_on_toggle_shader_requested)

func _process(delta: float) -> void:
	total_time += delta
	var oscillation_amount := cos(total_time * frequency * 2.0 * PI) * amplitude
	var impairment_ratio := GlobalActions.get_impairment_ratio()
	var wave_amplitude := impairment_ratio * 0.01

	if _material:
		_material.set_shader_parameter("wave_amplitude", wave_amplitude)
		_material.set_shader_parameter("double_offset", oscillation_amount * impairment_ratio)

func _on_toggle_shader_requested() -> void:
	if is_instance_valid(self):
		visible = not visible

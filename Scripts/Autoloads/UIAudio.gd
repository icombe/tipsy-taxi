extends Node

@export var click_sound: AudioStream = preload("uid://cniilsfqprj3v")
@export var hover_sound: AudioStream = preload("uid://dmrrv0vthxl7c")

var _click_player: AudioStreamPlayer
var _hover_player: AudioStreamPlayer

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process_input(true)
	set_process_unhandled_input(true)

	_click_player = AudioStreamPlayer.new()
	_click_player.bus = "SFX"
	add_child(_click_player)

	_hover_player = AudioStreamPlayer.new()
	_hover_player.bus = "SFX"
	add_child(_hover_player)

	get_tree().node_added.connect(_on_node_added)
	_hook_ui_recursive(get_tree().root)

# Play click on ESC (pause/options toggle)
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_play_click()

func _on_node_added(node: Node) -> void:
	# Buttons
	if node is BaseButton:
		_hook_button(node)
	# Sliders
	elif node is Slider:
		_hook_slider(node)

func _hook_ui_recursive(node: Node) -> void:
	if node is BaseButton:
		_hook_button(node)
	elif node is Slider:
		_hook_slider(node)

	for child in node.get_children():
		_hook_ui_recursive(child)

# -------------------------
# Buttons
# -------------------------
func _hook_button(b: BaseButton) -> void:
	if not b.pressed.is_connected(_play_click):
		b.pressed.connect(_play_click)

	if hover_sound and not b.mouse_entered.is_connected(_play_hover):
		b.mouse_entered.connect(_play_hover)

# -------------------------
# Sliders (HSlider/VSlider)
# -------------------------
func _hook_slider(s: Slider) -> void:
	# Hover sound when mouse enters the slider area
	if hover_sound and not s.mouse_entered.is_connected(_play_hover):
		s.mouse_entered.connect(_play_hover)

	# Click sound when user releases the knob after dragging/clicking
	# Use gui_input so it works reliably for drag-release.
	if not s.gui_input.is_connected(_on_slider_gui_input):
		s.gui_input.connect(_on_slider_gui_input.bind(s))

func _on_slider_gui_input(event: InputEvent, _s: Slider) -> void:
	# Only play on release if the slider was actually interacted with.
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			_play_click()

# -------------------------
# Audio helpers
# -------------------------
func _play_click() -> void:
	if click_sound:
		_click_player.stream = click_sound
		_click_player.stop()
		_click_player.play()

func _play_hover() -> void:
	if hover_sound:
		_hover_player.stream = hover_sound
		_hover_player.stop()
		_hover_player.play()

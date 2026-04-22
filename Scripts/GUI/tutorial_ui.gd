extends Control

@export var movement_actions: Array[StringName] = [&"forward", &"back", &"left", &"right"]

@onready var panel: Control = $Panel
@onready var progress_label: Label = $Panel/MarginContainer/VBoxContainer/ProgressLabel
@onready var instruction_label: Label = $Panel/MarginContainer/VBoxContainer/InstructionLabel
@onready var skip_button: Button = $Panel/MarginContainer/VBoxContainer/SkipButton

var _step_index: int = 0
var _is_running: bool = false
var _npc_manager: Node = null
var _has_pressed_horizontal_move: bool = false
var _has_pressed_vertical_move: bool = false

const STEP_TEXTS: Array[String] = [
	"Use WASD to drive around.",
	"Hold Space while steering to handbrake drift.",
	"Press E or Left Mouse to drink. Drinking gives a short speed boost. The higher your impairment level, the larger your score multiplier gets.",
	"Follow the navigation arrow above your car to pick up the highlighted passenger.",
	"Follow the arrow to the dropoff zone and deliver before the timer runs out. Each delivery timer gets progressively shorter, and failing a delivery ends the game. Drive safely!",
]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE

	if skip_button and not skip_button.pressed.is_connected(_on_skip_button_pressed):
		skip_button.pressed.connect(_on_skip_button_pressed)

	var can_run := true
	if GlobalActions.has_method("should_run_tutorial"):
		can_run = GlobalActions.should_run_tutorial()

	if not can_run:
		_hide_tutorial()
		return

	if skip_button and GlobalActions.has_method("can_show_tutorial_skip_button"):
		skip_button.visible = GlobalActions.can_show_tutorial_skip_button()

	_connect_tutorial_signals()
	_is_running = true
	_step_index = 0
	_has_pressed_horizontal_move = false
	_has_pressed_vertical_move = false
	_update_step_ui()
	set_process(true)

func _exit_tree() -> void:
	_disconnect_tutorial_signals()

func _process(_delta: float) -> void:
	if not _is_running:
		return

	if _step_index == 0:
		if Input.is_action_just_pressed("left") or Input.is_action_just_pressed("right"):
			_has_pressed_horizontal_move = true

		if Input.is_action_just_pressed("forward") or Input.is_action_just_pressed("back"):
			_has_pressed_vertical_move = true

		if _has_pressed_horizontal_move and _has_pressed_vertical_move:
			_advance_step()
	elif _step_index == 1 and Input.is_action_just_pressed("handbrake"):
		_advance_step()

func _connect_tutorial_signals() -> void:
	if GlobalActions.has_signal("drink_used") and not GlobalActions.drink_used.is_connected(_on_drink_used):
		GlobalActions.drink_used.connect(_on_drink_used)

	_npc_manager = get_node_or_null("../../NPCContainer")
	if _npc_manager:
		if _npc_manager.has_signal("npc_picked_up") and not _npc_manager.npc_picked_up.is_connected(_on_npc_picked_up):
			_npc_manager.npc_picked_up.connect(_on_npc_picked_up)
		if _npc_manager.has_signal("npc_dropped_off") and not _npc_manager.npc_dropped_off.is_connected(_on_npc_dropped_off):
			_npc_manager.npc_dropped_off.connect(_on_npc_dropped_off)

func _disconnect_tutorial_signals() -> void:
	if GlobalActions.has_signal("drink_used") and GlobalActions.drink_used.is_connected(_on_drink_used):
		GlobalActions.drink_used.disconnect(_on_drink_used)

	if _npc_manager:
		if _npc_manager.has_signal("npc_picked_up") and _npc_manager.npc_picked_up.is_connected(_on_npc_picked_up):
			_npc_manager.npc_picked_up.disconnect(_on_npc_picked_up)
		if _npc_manager.has_signal("npc_dropped_off") and _npc_manager.npc_dropped_off.is_connected(_on_npc_dropped_off):
			_npc_manager.npc_dropped_off.disconnect(_on_npc_dropped_off)

func _on_drink_used() -> void:
	if _is_running and _step_index == 2:
		_advance_step()

func _on_npc_picked_up(_npc: Node3D) -> void:
	if _is_running and _step_index == 3:
		_advance_step()

func _on_npc_dropped_off(_npc: Node3D) -> void:
	if _is_running and _step_index == 4:
		_complete_tutorial()

func _on_skip_button_pressed() -> void:
	get_viewport().set_input_as_handled()
	_complete_tutorial()

func _advance_step() -> void:
	_step_index += 1
	if _step_index >= STEP_TEXTS.size():
		_complete_tutorial()
		return
	_update_step_ui()

func _update_step_ui() -> void:
	if not panel:
		return
	panel.visible = true

	if progress_label:
		progress_label.text = "Tutorial %d/%d" % [_step_index + 1, STEP_TEXTS.size()]
	if instruction_label:
		instruction_label.text = STEP_TEXTS[_step_index]

func _complete_tutorial() -> void:
	_is_running = false
	_disconnect_tutorial_signals()
	_hide_tutorial()

func _hide_tutorial() -> void:
	if panel:
		panel.visible = false
	set_process(false)

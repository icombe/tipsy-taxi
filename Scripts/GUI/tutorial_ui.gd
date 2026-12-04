extends Control

@export var movement_actions: Array[StringName] = [&"forward", &"back", &"left", &"right"]
@export_range(0.0, 15.0, 0.1) var min_step_display_seconds: float = 2.5

@onready var panel: Control = $Panel
@onready var progress_label: Label = $Panel/MarginContainer/VBoxContainer/ProgressLabel
@onready var instruction_label: Label = $Panel/MarginContainer/VBoxContainer/InstructionLabel
@onready var skip_button: Button = $Panel/MarginContainer/VBoxContainer/SkipButton

var _step_index: int = 0
var _is_running: bool = false
var _npc_manager: Node = null
var _has_pressed_horizontal_move: bool = false
var _has_pressed_vertical_move: bool = false
var _movement_intro_completion_sent: bool = false

var _step_shown_at_msec: int = 0
var _pending_advance: bool = false
var _pending_complete: bool = false
var _primed_drink: bool = false
var _primed_pickup: bool = false
var _primed_dropoff: bool = false

const STEP_TEXTS: Array[String] = [
	"Use WASD to drive. Hold Right Mouse to look around.",
	"Hold Space while steering to drift. Hold it until the sparks turn blue, then orange, and let go for a boost!",
	"Press E or Left Mouse to drink. Drinks give a speed boost and a bigger score multiplier, but drive too drunk and the cops notice.",
	"Follow the arrow above your car (green dot on the minimap) to pick up the passenger.",
	"Reach the gold beacon before the fare timer runs out. Three missed fares, or getting busted, ends your shift. Press R if you get stuck.",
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
	_movement_intro_completion_sent = false
	_reset_step_flow_state()
	_update_step_ui()
	set_process(true)

func _exit_tree() -> void:
	_disconnect_tutorial_signals()

func _process(_delta: float) -> void:
	if not _is_running:
		return

	if _pending_advance and _can_advance_for_reading():
		_pending_advance = false
		_actually_advance_step()

	if _pending_complete and _can_advance_for_reading():
		_pending_complete = false
		_complete_tutorial()

	if _step_index == 2 and _primed_drink and _can_advance_for_reading():
		_primed_drink = false
		_actually_advance_step()
		return

	if _step_index == 3 and _primed_pickup and _can_advance_for_reading():
		_primed_pickup = false
		_actually_advance_step()
		return

	if _step_index == 4 and _primed_dropoff and _can_advance_for_reading():
		_primed_dropoff = false
		_complete_tutorial()
		return

	if _step_index == 0:
		if Input.is_action_just_pressed("left") or Input.is_action_just_pressed("right"):
			_has_pressed_horizontal_move = true

		if Input.is_action_just_pressed("forward") or Input.is_action_just_pressed("back"):
			_has_pressed_vertical_move = true

		if (
			not _movement_intro_completion_sent
			and _has_pressed_horizontal_move
			and _has_pressed_vertical_move
		):
			_movement_intro_completion_sent = true
			_request_step_advance()
	elif _step_index == 1 and Input.is_action_just_pressed("handbrake"):
		_request_step_advance()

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
	if not _is_running:
		return
	if _step_index < 2:
		_primed_drink = true
	elif _step_index == 2:
		_primed_drink = false
		_request_step_advance()

func _on_npc_picked_up(_npc: Node3D) -> void:
	if not _is_running:
		return
	if _step_index < 3:
		_primed_pickup = true
	elif _step_index == 3:
		_primed_pickup = false
		_request_step_advance()

func _on_npc_dropped_off(_npc: Node3D) -> void:
	if not _is_running:
		return
	if _step_index < 4:
		_primed_dropoff = true
	elif _step_index == 4:
		_primed_dropoff = false
		_request_tutorial_complete()

func _on_skip_button_pressed() -> void:
	get_viewport().set_input_as_handled()
	_complete_tutorial()

func _min_display_msec() -> int:
	return int(maxf(min_step_display_seconds, 0.0) * 1000.0)

func _can_advance_for_reading() -> bool:
	return Time.get_ticks_msec() - _step_shown_at_msec >= _min_display_msec()

func _request_step_advance() -> void:
	if not _is_running:
		return
	if _can_advance_for_reading():
		_actually_advance_step()
	else:
		_pending_advance = true

func _request_tutorial_complete() -> void:
	if not _is_running:
		return
	if _can_advance_for_reading():
		_complete_tutorial()
	else:
		_pending_complete = true

func _actually_advance_step() -> void:
	_pending_advance = false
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

	_step_shown_at_msec = Time.get_ticks_msec()

func _complete_tutorial() -> void:
	_is_running = false
	_reset_step_flow_state()
	_disconnect_tutorial_signals()
	_hide_tutorial()

func _reset_step_flow_state() -> void:
	_pending_advance = false
	_pending_complete = false
	_primed_drink = false
	_primed_pickup = false
	_primed_dropoff = false

func _hide_tutorial() -> void:
	if panel:
		panel.visible = false
	set_process(false)

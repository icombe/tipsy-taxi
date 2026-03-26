extends Node3D

@export var npc_manager_path: NodePath

var npc_manager: Node = null
@onready var _trigger_area: Area3D = $Area3D

func _ready() -> void:
	npc_manager = get_node_or_null(npc_manager_path)
	if npc_manager == null:
		push_warning("DropOffZone: npc_manager_path is not set to a valid node.")

	if _trigger_area == null:
		push_error("DropOffZone: Missing child Area3D named 'Area3D'.")
		return

	_trigger_area.body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node) -> void:
	if not body.is_in_group("player_car"):
		return

	if npc_manager and npc_manager.has_method("on_player_entered_dropoff"):
		npc_manager.call("on_player_entered_dropoff", global_position)

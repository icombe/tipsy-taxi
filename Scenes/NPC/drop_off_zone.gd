extends Area3D

@export var npc_manager_path: NodePath

var npc_manager: Node = null

func _ready():
	npc_manager = get_node(npc_manager_path)
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node):
	if not body.is_in_group("player_car"):
		return
	
	npc_manager.on_player_entered_dropoff(global_position)

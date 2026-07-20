extends Node

@onready var players_handler: Node3D = %players_handler
@onready var fsm: Node = $"../../FSM"
@onready var skills_handler: Node = $"../skills_handler"


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass

func get_char_info_attack_range(char_info:CharInfo)->int:
	var base_range:int = char_info.get_node().attack_range
	var new_range:int = base_range+0
	var char_buffs = players_handler.buffs_handler.get_char_info_buffs(char_info)
	for skill in char_buffs:
		match skill["Name"]:
			"Attack Range Add":
				new_range+=skill.get("Power",0)
			"Attack Range Set":
				new_range=skill.get("Power",1)
	return new_range

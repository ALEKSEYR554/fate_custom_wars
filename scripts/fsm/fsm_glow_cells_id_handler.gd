extends Node

@onready var fsm: Node = $".."
@onready var field: Node3D = %GameField


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.


func handle_glow_cell_pressed(action:GameAction):
	var source_char_info = action.source_char
	var pu_id_submited_action = action.source_char.pu_id
	var net_data = action.net_data
	
	var cell_id_pressed = action.net_data["cell_id"]
	var current_char_info_cell_id = field.get_current_cell_id_for_char_info(source_char_info)
	
	var current_char_info_action = Globals.unit_uniq_id_to_action[source_char_info.get_uniq_id()]
	
	match current_char_info_action:
		Globals.Actions.Idle:
			push_error("glow cell pressed while Idle state, check code")
		Globals.Actions.Move:
			if Globals.pu_id_player_info[pu_id_submited_action].action_points >= 0:
				if field.connected[cell_id_pressed][current_char_info_cell_id]:
					field.move_char_info_from_cell_id1_to_cell_id2(
						source_char_info,
						current_char_info_cell_id,
						cell_id_pressed
					)
				else:
					push_warning("player attempted to move to wrong cell, thats suspicious")

	Globals.unit_uniq_id_to_action[source_char_info.get_uniq_id()] = Globals.Actions.Idle
	

extends Node

@onready var fsm: Node = %FSM
@onready var players_handler: Node3D = %players_handler
@onready var field: Node3D = %GameField
@onready var turns_handler: Node = %turns_handler
@onready var skills_handler: Node = %skills_handler

@onready var gui: CanvasLayer = %GUI


func char_info_requested_targets_to_attack(char_info:CharInfo,net_data:Dictionary)->void:
	var peer_id = Globals.char_info_to_peer_id(char_info)
	var damage_type = net_data.get("damage_type","")
	if damage_type == "":
		push_error("no damage type sent")
		damage_type = Globals.DAMAGE_TYPE.PHYSICAL
	
	var attack_range:int = 0
	if damage_type == Globals.DAMAGE_TYPE.PHYSICAL:
		attack_range = players_handler.stats_handler.get_char_info_attack_range(char_info)
	elif damage_type == Globals.DAMAGE_TYPE.MAGICAL:
		attack_range = 3
	else:
		push_error("wrond damage type send for regular attack = ",damage_type)
		return
	
	print(' get_cells_ids_with_enemies_available_to_attack_for_char_info_in_range = ',attack_range)
	var cells_ids = field.get_cells_ids_with_enemies_available_to_attack_for_char_info_in_range(char_info,attack_range)
	print("request_cells_to_attack_from_server_from_char_info = ",char_info)
	print('get_cells_ids_with_enemies_available_to_attack_for_char_info_in_range=',cells_ids)
	
	fsm.current_state = fsm.State.Waiting_for_attack_target_selection
	fsm.expecting_reaction_from_char_info = char_info
	Globals.unit_uniq_id_to_action[char_info.get_node().unit_unique_id] = Globals.Actions.Attack
	
	var cell_id_to_char_info_dics_available_to_attack:Dictionary = {}
	for cell_id in cells_ids:
		var char_infos_on_cell_id = field.cell_id_to_char_infos[cell_id]
		cell_id_to_char_info_dics_available_to_attack[cell_id]=[]
		for char_info_incell in char_infos_on_cell_id:
			cell_id_to_char_info_dics_available_to_attack[cell_id].append(char_info_incell.to_dictionary())
	
	gui.rpc_id(peer_id,"show_char_infos_available_to_attack",cell_id_to_char_info_dics_available_to_attack)

func send_attack_to_defender(action:GameAction):
	var defender_char_info:CharInfo = action.target_char
	
	fsm.expecting_reaction_from_char_info = defender_char_info
	
	#showing defender_char options
	gui.you_were_attacked_question_panel.rpc_id(
		defender_char_info.peer_id,
		"set_label_text_from_game_action",
		action.to_dictionary()
	)

func defender_choosed_answer_action(defender_char_info:CharInfo,action_name:String):
	
	var action:GameAction = fsm.current_action_being_handled
	var attacker_char_info:CharInfo = action.source_char
	match action_name:
		"Evade":
			fsm.unit_uniq_id_to_current_status[defender_char_info.get_uniq_id()] = ""
			handle_evade_action_for_defender_and_attacker_infos(defender_char_info,attacker_char_info)
			pass
		"Parry":
			pass
		"Defence":
			pass
	pass

func handle_evade_action_for_defender_and_attacker_infos(defender_char_info:CharInfo,attacker_char_info:CharInfo) -> void:
	
	field.GUI.rpc_id(defender_char_info.peer_id,"show_dices_panel_from_server")
	
	pass
	

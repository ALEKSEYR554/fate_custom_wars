extends Node

@onready var players_handler: Node3D = %players_handler
@onready var damage_calculation: Node = %damage_calculation
@onready var buffs_handler: Node = %buffs_handler
@onready var stats_handler: Node = %stats_handler
@onready var turns_handler: Node = %turns_handler
@onready var field: Node3D = %GameField
@onready var fsm_glow_cells_id_handler: Node = $fsm_glow_cells_id_handler
@onready var fsm_fight_handler: Node = $fsm_fight_handler
@onready var gui: CanvasLayer = %GUI

var unit_uniq_id_to_current_status:Dictionary

enum State{
	TurnStart,
	CastingTurnStartBuffs,
	TurnEnd,
	CastingTurnEndBuffs,
	
	Waiting_for_attack_responce,

	Waiting_servant_selection,
	Waiting_for_action,
	Waiting_for_cell_choosen,
	Waiting_for_attack_target_selection,
	Waiting_for_dice_roll,
	Waiting_for_defender_answer
}

var supervisor_pu_id: String = ""

#current char_info turn
var active_pu_id_turn: String = ""
var active_char_info_turn: CharInfo

#awaiting responce from this char info. ex: from attack
#can be the same as active char info
var expecting_reaction_from_char_info: CharInfo = null

var actions_stack: Array[GameAction]

var current_action_being_handled:GameAction = null

var current_state = State.Waiting_for_action:
	set(value):
		current_state=value
		broadcast_current_state()
	get:
		return current_state

func _ready() -> void:
	pass

func broadcast_current_state() -> void:
	gui.rpc("show_current_state_on_client",current_state)


func change_current_state(new_state:State):
	current_state = new_state
	pass

func _resolve_action_stack():
	# LIFO
	while actions_stack.size() > 0:
		var current_action = actions_stack.pop_back()
		print("resolving stack current_action = ",current_action)
		
		handle_game_action(current_action)


@rpc("any_peer","call_local","reliable")
func char_info_submited_action_rpc(action_data:Dictionary):
	if not multiplayer.is_server(): return
	var sender_peer_id = multiplayer.get_remote_sender_id()

	if sender_peer_id != Globals.pu_id_player_info[expecting_reaction_from_char_info.pu_id].current_peer_id:
		print("attempt of action in wrong turn from pu_id = ",Globals.peer_id_to_pu_id[sender_peer_id])
		return
	
	actions_stack.push_front(GameAction.from_dictionary(action_data))
	
	_resolve_action_stack()

func handle_game_action(action_data:GameAction):
	var action:GameAction = action_data
	var source_char_info:CharInfo = action.source_char
	var pu_id_submited_action = action.source_char.pu_id
	var net_data = action.net_data
	
	current_action_being_handled = action_data
	
	if expecting_reaction_from_char_info.get_uniq_id() != source_char_info.get_uniq_id():
		push_warning("Char info = ",source_char_info, " wanted to use action but was not expected, expecting_reaction_from_char_info= ",expecting_reaction_from_char_info)
	
	print("Recieved ",action_data)
	
	match action.action_name:
		"Glow Cell_id Clicked":
			fsm_glow_cells_id_handler.handle_glow_cell_pressed(action)
		"Skill Usage Request":
			var skill_id = net_data["skill_id"]
			var class_skill_id = net_data["class_skill_id"]
		"Attack Initiate":
			fsm_fight_handler.send_attack_to_defender(action)
		"End Turn":
			if not (active_pu_id_turn == pu_id_submited_action):
				return
			if Globals.pu_id_player_info[pu_id_submited_action].units.size() >= 2:
				#TODO check units
				pass
			else:
				players_handler.turns_handler.end_pu_id_turn(pu_id_submited_action)
		"Attack Pressed":
			fsm_fight_handler.char_info_requested_targets_to_attack(source_char_info,net_data)
		_:
			push_error("No handler for action_name = ",action.action_name)

@rpc("any_peer","call_local","reliable")
func char_info_changed_status_rpc(char_info_dic:Dictionary,status_name:String,net_data:Dictionary={}):
	var char_info:CharInfo = CharInfo.from_dictionary(char_info_dic)
	
	var new_status:PlayerStatus = PlayerStatus.new(status_name,net_data)
	
	if char_info != expecting_reaction_from_char_info:
		push_error("Not expected status sendind from ",char_info," status=",status_name)
	
	print("char_info = ",char_info," changed status to ",status_name," with net_data = ",net_data)
	match status_name:
		"Dice Rolling Before Attack":
			unit_uniq_id_to_current_status[char_info.get_uniq_id()] = new_status
		"Evade_button_pressed":
			unit_uniq_id_to_current_status[char_info.get_uniq_id()] = new_status
			fsm_fight_handler.defender_choosed_answer_action(char_info,"Evade")
		"Parry_button_pressed":
			unit_uniq_id_to_current_status[char_info.get_uniq_id()] = new_status
			fsm_fight_handler.defender_choosed_answer_action(char_info,"Parry")
		"Defence_button_pressed":
			unit_uniq_id_to_current_status[char_info.get_uniq_id()] = new_status
			fsm_fight_handler.defender_choosed_answer_action(char_info,"Defence")
		_:
			push_error("no status handler for name = ",status_name)

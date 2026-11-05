extends Node
#all rpc signals here

var field:Node3D
var fsm:Node
var players_handler: Node3D

func _ready() -> void:
	var main_node=get_tree().root.find_child("Main",false,false)
	if is_instance_valid(main_node):
	
		var main_game_holder_node3D = main_node.find_child("main_game_holder_node3d",false,false)
		
		field = main_game_holder_node3D.find_child("GameField",false,false)
		fsm = main_game_holder_node3D.find_child("FSM",false,false)
		players_handler = main_game_holder_node3D.find_child("players_handler",false,false)


func send_action(action_name:String,target:CharInfo=null,net_data:Dictionary={}):
	var action = GameAction.new(Globals.current_self_char_info,action_name,target,net_data)
	fsm.rpc_id(1,"char_info_submited_action_rpc",action.to_dictionary())

func send_status(status_name:String,net_data:Dictionary={}):
	fsm.rpc_id(1,"char_info_changed_status_rpc",Globals.current_self_char_info.to_dictionary(),status_name,net_data)

func request_cells_to_move_from_server() ->void:
	var char_info = Globals.current_self_char_info
	rpc_id(1,"request_cells_to_move_from_server_from_char_info",char_info.to_dictionary())

func request_dice_roll_result_from_server() -> void:
	var char_info = Globals.current_self_char_info
	rpc_id(1,"request_dice_roll_result_from_server_from_char_info",char_info.to_dictionary())
	

func send_initial_servant(choosen_servant):
	rpc_id(1,
	"server_get_initial_servant",
		{
			"pu_id":Globals.self_pu_id,
			"servant_data":choosen_servant
		}
	)

@rpc("any_peer","call_local","reliable")
func server_get_initial_servant(data:Dictionary):
	var pu_id = data["pu_id"]
	var servant_data = data["servant_data"]
	
	Globals.pu_id_player_info[pu_id].starting_servant_info = servant_data
	players_handler.check_if_all_players_choosed_servants()


@rpc("any_peer","call_local","reliable")
func request_cells_to_move_from_server_from_char_info(char_info_dic:Dictionary):
	if not multiplayer.is_server(): return
	var sender_peer_id = multiplayer.get_remote_sender_id()
	
	
	var char_info = CharInfo.from_dictionary(char_info_dic)
	var peer_id = Globals.char_info_to_peer_id(char_info)
	
	print("request_cells_to_move_from_server_from_char_info = ",char_info)
	
	var cells_ids = field.get_cells_ids_available_to_move_to_for_char_info(char_info)
	
	Globals.unit_uniq_id_to_action[char_info.get_node().unit_unique_id] = Globals.Actions.Move
	field.rpc_id(peer_id,"highlight_cells",cells_ids)
	
@rpc("any_peer","reliable","call_local")
func request_dice_roll_result_from_server_from_char_info(char_info_dic:Dictionary):
	if not multiplayer.is_server(): return
	var sender_peer_id = multiplayer.get_remote_sender_id()
	
	var char_info_rolling_dice = CharInfo.from_dictionary(char_info_dic)
	var peer_id = Globals.char_info_to_peer_id(char_info_rolling_dice)
	
	print("request_dice_roll_result_from_server_from_char_info = ",char_info_rolling_dice)
	
	randomize()
	var dice_roll_result_list:Dictionary={"main_dice":0,"crit_dice":0,"defence_dice":0,"additional_d6":0,"additional_d6_2":0,"additional_d100":0}
	
	#TODO return here after buff is done
	#var set_dices=players_handler.char_info_has_active_buff(get_current_self_char_info(),"Faceless Moon")
	var set_dices=false
	if set_dices:
		dice_roll_result_list=set_dices.get("Dices",{})
	
	if not set_dices:
		dice_roll_result_list["main_dice"]=randi_range(1,6)
		dice_roll_result_list["crit_dice"]=randi_range(1,6)
		dice_roll_result_list["defence_dice"]=randi_range(1,4)
		dice_roll_result_list["additional_d6"]=randi_range(1,6)
		dice_roll_result_list["additional_d6_2"]=randi_range(1,6)
		dice_roll_result_list["additional_d100"]=randi_range(1,100)
	
	match Globals.unit_uniq_id_to_action[char_info_rolling_dice.get_node().unit_unique_id]:
		Globals.Actions.Attack:
			fsm.current_state = fsm.State.Waiting_for_attack_responce
		_:
			push_warning("no action is set for char_info=",char_info_rolling_dice," before rolling dice")
	
	fsm.expecting_reaction_from_char_info = char_info_rolling_dice
	
	players_handler.gui.rpc_id(peer_id,"roll_dice_from_server",dice_roll_result_list)
	
	var current_status_of_dice_roller:PlayerStatus = fsm.unit_uniq_id_to_current_status[char_info_rolling_dice.get_uniq_id()]
	
	print("fsm.unit_uniq_id_to_current_status[char_info.get_uniq_id()] = ",current_status_of_dice_roller)
	match current_status_of_dice_roller:
		"Dice Rolling Before Attack":
			print("NetManager", )
			#player pressed button to roll dices to attack fsm is empty
			#{
			#	"char_info_dic_to_attack":char_info.to_dictionary(),
			#	"cell_id_to_char_infos_available_to_attack":cell_id_to_char_infos_available_to_attack
			#}
			var status_data:Dictionary = current_status_of_dice_roller.data
			var char_info_dic_to_attack:Dictionary = status_data.get("char_info_dic_to_attack",{})
			if char_info_dic_to_attack.is_empty():
				assert(false,str("char_info_dic_to_attack is empty for status = ",current_status_of_dice_roller))
				
			var char_info_to_attack = CharInfo.from_dictionary(char_info_dic_to_attack)
			var attack_data = {
				"dice_roll_result_list":dice_roll_result_list
			}
			fsm.actions_stack.push_front(GameAction.new(char_info_rolling_dice,"Attack Initiate",char_info_to_attack,attack_data))
			
			field.gui.rpc_id(char_info_rolling_dice.peer_id,"hide_all_windows_from_server")
			
			fsm._resolve_action_stack()
			pass
	

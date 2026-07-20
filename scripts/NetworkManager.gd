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
	var cells_ids = field.get_cells_ids_available_to_move_to_for_char_info(char_info)
	var peer_id = Globals.char_info_to_peer_id(char_info)
	
	print("request_cells_to_move_from_server_from_char_info = ",char_info)
	
	Globals.unit_uniq_id_to_action[char_info.get_node().unit_unique_id] = Globals.Actions.Move
	field.rpc_id(peer_id,"highlight_cells",cells_ids)
	

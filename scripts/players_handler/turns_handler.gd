extends Node

@onready var players_handler: Node3D = %players_handler

var turns_order:Array = []
var turns_counter:int = 0
var turn_player_id:int = 0
# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	pass

func start_turns():
	print("Starting turns loop")
	turns_order = Globals.pu_id_player_info.keys()
	turns_order.shuffle()
	start_pu_id_turn(turns_order[0])
	rpc("game_started_set")

@rpc("authority","call_local","reliable")
func game_started_set():
	Globals.is_game_started = true

@rpc("authority","call_local","reliable")
func start_turn_locally_for_player():
	Globals.is_my_turn = true
	players_handler.gui.show_info_label_with_text("Your turn has started")

@rpc("authority","call_local","reliable")
func show_info_to_user(info_text:String):
	players_handler.gui.show_info_label_with_text(info_text)

@rpc("authority","call_local","reliable")
func end_turn_locally_for_player():
	Globals.is_my_turn = false
	players_handler.gui.show_info_label_with_text("You've ended your turn")

func end_pu_id_turn(pu_id:String):
	var peer_id = Globals.pu_id_player_info[pu_id].current_peer_id
	
	players_handler.fsm.active_pu_id_turn = pu_id
	rpc_id(peer_id,"end_turn_locally_for_player")
	turns_counter += 1
	if turns_counter >= turns_order.size():
		turns_counter = 0
	var pu_id_next_turn = turns_order[turns_counter]
	
	start_pu_id_turn(pu_id_next_turn)

func start_pu_id_turn(pu_id:String):
	var peer_id = Globals.pu_id_player_info[pu_id].current_peer_id
	players_handler.fsm.active_pu_id_turn = pu_id
	
	if Globals.pu_id_player_info[pu_id].units.size()==1:
		players_handler.fsm.active_char_info_turn = Globals.pu_id_player_info[pu_id].units[0].char_info
		players_handler.fsm.expecting_reaction_from_char_info = Globals.pu_id_player_info[pu_id].units[0].char_info
	else:
		#TODO
		#choosing char-info for pu_id here
		pass
	rpc_id(peer_id,"start_turn_locally_for_player")

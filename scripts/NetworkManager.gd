extends Node

var field: Node3D
var fsm: Node
var players_handler: Node3D

func _ready() -> void:
	call_deferred("_bind_scene_nodes")

func _bind_scene_nodes() -> void:
	var main_node = get_tree().root.find_child("Main", false, false)
	if is_instance_valid(main_node):
		var main_game_holder_node3D = main_node.find_child("main_game_holder_node3d", false, false)
		field = main_game_holder_node3D.find_child("GameField", false, false)
		fsm = main_game_holder_node3D.find_child("FSM", false, false)
		players_handler = main_game_holder_node3D.find_child("players_handler", false, false)

func send_action(action_name: String, target: CharInfo = null, net_data: Dictionary = {}) -> void:
	if Globals.current_self_char_info == null or not _ensure_scene_nodes():
		return
	var action = GameAction.new(Globals.current_self_char_info, action_name, target, net_data)
	fsm.rpc_id(1, "char_info_submited_action_rpc", action.to_dictionary())

func send_input_response(request_id: String, response_data: Dictionary = {}) -> void:
	if not _ensure_scene_nodes():
		return
	fsm.rpc_id(1, "submit_input_response_rpc", request_id, response_data)

func send_initial_servant(choosen_servant: Dictionary) -> void:
	rpc_id(
		1,
		"server_get_initial_servant",
		{
			"pu_id": Globals.self_pu_id,
			"servant_data": choosen_servant
		}
	)

@rpc("any_peer", "call_local", "reliable")
func server_get_initial_servant(data: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	if Globals.is_game_started:
		push_warning("Rejected initial servant selection: game already started")
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var pu_id: String = str(data.get("pu_id", ""))
	if not Globals.pu_id_player_info.has(pu_id):
		return
	if Globals.pu_id_player_info[pu_id].current_peer_id != sender_id:
		push_warning("Rejected initial servant selection: sender_id mismatch for pu_id=", pu_id)
		return
	Globals.pu_id_player_info[pu_id].starting_servant_info = data.get("servant_data", {})
	players_handler.check_if_all_players_choosed_servants()

func send_reconnect_snapshot_to_peer(peer_id: int, client_pu_id: String) -> void:
	if not multiplayer.is_server():
		return
	var snapshot: Dictionary = {
		"is_game_started": Globals.is_game_started,
		"map_state": field.collect_map_state_for_reconnect(),
		"players_state": players_handler.collect_players_state_for_reconnect(),
		"round_number": players_handler.turns_handler.round_number,
		"time_of_day": players_handler.turns_handler.get_current_time(),
		"active_pu_id": fsm.active_pu_id_turn,
		"active_char_dic": fsm.active_char_info_turn.to_dictionary() if fsm.active_char_info_turn != null else null,
		"active_ap": players_handler.turns_handler.get_action_points(fsm.active_pu_id_turn),
		"client_ap": players_handler.turns_handler.get_action_points(client_pu_id),
		"fsm_state": fsm.current_state,
		"already_chose_servant": not Globals.pu_id_player_info[client_pu_id].starting_servant_info.is_empty(),
		"pending_input_request": null,
		"is_in_char_select": Globals.is_in_char_select,
		"last_rolled_dice": _get_player_last_dice_for_reconnect(client_pu_id),
		"active_line_cells": _get_active_line_cells_for_reconnect(),
		"is_game_over": players_handler.turns_handler.is_game_over,
	}
	if fsm.active_input_request != null and fsm.active_input_request.target_char.pu_id == client_pu_id:
		snapshot["pending_input_request"] = fsm.active_input_request.to_dictionary()
		
	rpc_id(peer_id, "receive_reconnect_snapshot_rpc", snapshot)

@rpc("authority", "call_remote", "reliable")
func receive_reconnect_snapshot_rpc(snapshot: Dictionary) -> void:
	print("NetworkManager: Applying full reconnect snapshot...")
	_ensure_scene_nodes()
	var main_node = get_tree().root.find_child("Main", false, false)
	if not is_instance_valid(main_node):
		return
	var main_menu = main_node.find_child("main_menu", false, false)
	var gui: CanvasLayer = players_handler.gui
	
	# Скрываем меню подключения и показываем игровое поле
	if is_instance_valid(main_menu):
		main_menu.hide_host_and_user_gui_and_show_main_gui()
		main_menu.main_menu_gui.visible = false
	field.visible = true
	
	field.apply_map_state_from_reconnect(snapshot.get("map_state", {}))
	
	var game_started: bool = bool(snapshot.get("is_game_started", false))
	Globals.is_game_started = game_started
	Globals.is_game_over = bool(snapshot.get("is_game_over", false))
	
	if not game_started and not bool(snapshot.get("is_in_char_select", false)):
		return
	
	if not game_started:
		var char_choose_box = gui.get_node("char_choosing_VBoxContainer")
		char_choose_box.visible = true
		var confirm_btn = char_choose_box.get_node_or_null("confirm_choosen_servant_Button")
		if confirm_btn != null:
			confirm_btn.disabled = bool(snapshot.get("already_chose_servant", false))
		return
		
	gui.get_node("char_choosing_VBoxContainer").visible = false
	players_handler.apply_players_state_from_reconnect(snapshot.get("players_state", {}))
	
	# Восстанавливаем текущий раунд, активный ход и ОД
	Globals.current_round = int(snapshot.get("round_number", 1))
	Globals.current_time_of_day = str(snapshot.get("time_of_day", "Day"))
	
	var active_pu_id: String = str(snapshot.get("active_pu_id", ""))
	Globals.is_my_turn = (active_pu_id == Globals.self_pu_id)
	Globals.self_action_points = int(snapshot.get("client_ap", 0)) if Globals.is_my_turn else 0
	
	var active_char_dic = snapshot.get("active_char_dic", null)
	if active_char_dic != null:
		var active_ci: CharInfo = CharInfo.from_dictionary(active_char_dic)
		if Globals.is_my_turn:
			Globals.current_self_char_info = active_ci
		if is_instance_valid(gui.game_hud):
			gui.game_hud.set_active_turn_info(active_ci, int(snapshot.get("active_ap", 0)))
			
	gui.show_current_state_on_client(int(snapshot.get("fsm_state", 0)))
	gui.update_turn_ui_state()
	gui.refresh_hud()
	gui.show_info_label_with_text(Loc.t("MSG_RECONNECTED"))
	
	var last_dice: Dictionary = snapshot.get("last_rolled_dice", {})
	if not last_dice.is_empty():
		gui.update_previous_roll_rpc(last_dice)
	var line_cells: Array = snapshot.get("active_line_cells", [])
	if not line_cells.is_empty():
		field.rpc_set_line_attack_cells_visual(line_cells, true)
	
	# Если сервер прямо сейчас ждал от нас ответ (например, уклонение) — открываем его снова!
	var pending_req = snapshot.get("pending_input_request", null)
	if pending_req != null:
		gui.handle_input_request_from_server(pending_req)


func _get_player_last_dice_for_reconnect(client_pu_id: String) -> Dictionary:
	if not Globals.pu_id_player_info.has(client_pu_id):
		return {}
	var peer_info: PeerInfo = Globals.pu_id_player_info[client_pu_id]
	var unit_node = peer_info.units.get(peer_info.active_unit_id, null)
	if not is_instance_valid(unit_node):
		unit_node = peer_info.units.get(0, null)
	if is_instance_valid(unit_node) and typeof(unit_node.last_rolled_dice) == TYPE_DICTIONARY:
		return unit_node.last_rolled_dice.duplicate(true)
	return {}

func _get_active_line_cells_for_reconnect() -> Array:
	if fsm.active_input_request != null:
		var ctx_cells = fsm.active_input_request.resume_context.get("line_cells", [])
		if typeof(ctx_cells) == TYPE_ARRAY and not ctx_cells.is_empty():
			return ctx_cells.duplicate()
	for action: GameAction in fsm.actions_stack:
		var stack_cells = action.net_data.get("line_cells", [])
		if typeof(stack_cells) == TYPE_ARRAY and not stack_cells.is_empty():
			return stack_cells.duplicate()
	return []

func safe_rpc_to_peer(node: Node, peer_id: int, method: String, args: Array = []) -> bool:
	if peer_id <= 0 or not is_instance_valid(node):
		return false
	node.callv("rpc_id", [peer_id, method] + args)
	return true

func safe_rpc_to_char(node: Node, char_info: CharInfo, method: String, args: Array = []) -> bool:
	if char_info == null or char_info.is_bot():
		return false
	return safe_rpc_to_peer(node, char_info.peer_id, method, args)

func _ensure_scene_nodes() -> bool:
	if not is_instance_valid(field) or not is_instance_valid(fsm) or not is_instance_valid(players_handler):
		_bind_scene_nodes()
	return is_instance_valid(field) and is_instance_valid(fsm) and is_instance_valid(players_handler)

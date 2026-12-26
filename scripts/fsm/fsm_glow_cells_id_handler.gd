extends Node

@onready var fsm: Node = $".."
@onready var field: Node3D = %GameField
@onready var gui: CanvasLayer = %GUI
@onready var turns_handler: Node = %turns_handler

func handle_move_requested(action: GameAction) -> void:
	var source_char: CharInfo = action.source_char
	if not turns_handler.can_char_info_move(source_char):
		NetworkManager.safe_rpc_to_char(gui, source_char, "show_info_label_with_text_rpc", [Loc.t("MSG_NO_AP_MOVE")])
		return
		
	var cells_ids: Array[int] = field.get_cells_ids_available_to_move_to_for_char_info(source_char)
	cells_ids = %players_handler.get_taunt_allowed_move_cells(source_char, cells_ids)
	if cells_ids.is_empty():
		NetworkManager.safe_rpc_to_char(gui, source_char, "show_info_label_with_text_rpc", [Loc.t("MSG_NO_CELLS_MOVE")])
		return
		
	fsm.request_input(
		source_char,
		InputRequest.Type.CELL_SELECT,
		{"cells": cells_ids, "prompt_text": Loc.t("PROMPT_SELECT_MOVE_CELL")},
		"Move Cell Selected",
		{},
		true
	)

func handle_move_cell_selected(action: GameAction) -> void:
	var source_char: CharInfo = action.source_char
	if not turns_handler.can_char_info_move(source_char):
		return
		
	var response: Dictionary = action.net_data.get("input_response", {})
	var cell_id_pressed: int = int(response.get("cell_id", -1))
	var current_cell_id: int = field.get_current_cell_id_for_char_info(source_char)
	if current_cell_id == -1 or cell_id_pressed == -1:
		return
	if not (field.connected.has(current_cell_id) and field.connected[current_cell_id].get(cell_id_pressed, false)):
		push_warning("Player attempted to move to unconnected cell: ", cell_id_pressed)
		return
	if field.cell_preference.get(cell_id_pressed, {}).has("Blocked"): 
		return
	var allowed_by_taunt: Array[int] = %players_handler.get_taunt_allowed_move_cells(
		source_char,
		field.get_cells_ids_available_to_move_to_for_char_info(source_char)
	)
	if not (cell_id_pressed in allowed_by_taunt):
		push_warning("Move Cell Selected rejected by Target Focus: ", cell_id_pressed)
		return
		
	var occupants: Array = field.cell_id_to_char_infos.get(cell_id_pressed, [])
	var mount_to_ride: CharInfo = null
	if not occupants.is_empty():
		if occupants.size() == 1 and field.can_char_info_ride_mount(source_char, occupants[0].get_node()):
			mount_to_ride = occupants[0]
		else:
			push_warning("Move Cell Selected: target cell is occupied")
			return
			
	turns_handler.consume_move_cost(source_char)
	var node = source_char.get_node()
	node.add_game_stat("total_kletki_moved", 1)
	node.add_game_stat("kletki_moved_this_turn", 1)
	%players_handler.broadcast_unit_state(source_char)
	field.move_char_info_from_cell_id1_to_cell_id2(source_char, current_cell_id, cell_id_pressed)
	
	# Посадка на маунта, если зашли на его клетку
	if mount_to_ride != null:
		var m_node = mount_to_ride.get_node()
		m_node.mounted_by_uniq_ids_array.append(source_char.get_uniq_id())
		node.mounts_uniq_id_array.append(mount_to_ride.get_uniq_id())
		%players_handler.broadcast_unit_state(source_char)
		%players_handler.broadcast_unit_state(mount_to_ride)
		gui.rpc("add_battle_log_rpc", "%s mounted %s!" % [source_char.servant_name, mount_to_ride.servant_name])

func handle_unmount_requested(action: GameAction) -> void:
	var rider: CharInfo = action.source_char
	var node = rider.get_node()
	var immob_reason: String = %players_handler.buffs_handler.get_immobilizing_buff_reason(rider)
	if immob_reason != "":
		NetworkManager.safe_rpc_to_char(gui, rider, "show_info_label_with_text_rpc", [Loc.t("MSG_IMMOBILIZED", {"reason": immob_reason})])
		return
	if node.mounts_uniq_id_array.is_empty():
		return
	if turns_handler.get_action_points(rider.pu_id) < 1:
		NetworkManager.safe_rpc_to_char(gui, rider, "show_info_label_with_text_rpc", [Loc.t("MSG_NO_AP_UNMOUNT")])
		return
	var free_neighbors: Array[int] = []
	var cur_cell: int = field.get_current_cell_id_for_char_info(rider)
	if cur_cell != -1 and field.connected.has(cur_cell):
		for n in field.connected[cur_cell].keys():
			if field.connected[cur_cell][n] and not field.cell_id_to_char_infos.has(n) and not field.cell_preference.get(n, {}).has("Blocked"):
				free_neighbors.append(int(n))
	if free_neighbors.is_empty():
		NetworkManager.safe_rpc_to_char(gui, rider, "show_info_label_with_text_rpc", [Loc.t("MSG_NO_CELLS_UNMOUNT")])
		return
	fsm.request_input(
		rider,
		InputRequest.Type.CELL_SELECT,
		{"cells": free_neighbors, "prompt_text": Loc.t("PROMPT_SELECT_UNMOUNT_CELL")},
		"Unmount Cell Selected",
		{},
		true
	)

func handle_unmount_cell_selected(action: GameAction) -> void:
	var rider: CharInfo = action.source_char
	var node = rider.get_node()
	var target_cell: int = int(action.net_data.get("input_response", {}).get("cell_id", -1))
	var cur_cell: int = field.get_current_cell_id_for_char_info(rider)
	if target_cell == -1 or cur_cell == -1:
		return
	if not turns_handler.consume_action_point(rider.pu_id, 1, "unmount"):
		return
	for mount_uid in node.mounts_uniq_id_array.duplicate():
		var mount_ci: CharInfo = %players_handler.get_char_info_from_uniq_id(mount_uid)
		if mount_ci != null and mount_ci.is_valid():
			mount_ci.get_node().mounted_by_uniq_ids_array.erase(rider.get_uniq_id())
			%players_handler.broadcast_unit_state(mount_ci)
	node.mounts_uniq_id_array.clear()
	field.move_char_info_from_cell_id1_to_cell_id2(rider, cur_cell, target_cell, false)
	%players_handler.broadcast_unit_state(rider)
	turns_handler.clear_mount_bonuses_for_char_info(rider)
	gui.rpc("add_battle_log_rpc", "%s dismounted!" % rider.servant_name)

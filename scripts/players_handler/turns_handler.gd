extends Node

@onready var players_handler: Node3D = %players_handler
@onready var fsm: Node = %FSM
@onready var gui: CanvasLayer = %GUI

const DEFAULT_ACTION_POINTS: int = 3

var turns_order: Array = []
var turns_counter: int = 0
var round_number: int = 1
var is_game_over: bool = false
var _empty_turn_hops: int = 0

signal match_finished(result: Dictionary)
var last_match_result: Dictionary = {}

func _ready() -> void:
	pass

func start_turns() -> void:
	if not multiplayer.is_server():
		return
	if not Globals.fast_sim: 
		print("Starting turns loop")
	turns_order = Globals.pu_id_player_info.keys()
	turns_order.shuffle()
	turns_counter = 0
	round_number = 1
	Globals.is_in_char_select = false
	is_game_over = false
	rpc("sync_game_over_rpc", false)
	
	if not Globals.fast_sim and Globals.record_matches_by_default:
		_start_default_match_recording()
	
	rpc("game_started_set")
	_broadcast_round_info()
	start_pu_id_turn(turns_order[0])

func set_game_over() -> void:
	is_game_over = true
	rpc("sync_game_over_rpc", true)

@rpc("authority", "call_local", "reliable")
func sync_game_over_rpc(flag: bool) -> void:
	Globals.is_game_over = flag
	if flag:
		Globals.is_my_turn = false
		Globals.self_action_points = 0
		gui.hide_all_gui_windows("all")
		players_handler.set_active_turn_visual(null)
	gui.update_turn_ui_state()
	gui.refresh_hud()

func clear_mount_bonuses_for_char_info(char_info: CharInfo) -> void:
	var node = char_info.get_node()
	if not is_instance_valid(node):
		return
	if node.mount_bonus_moves_left > 0:
		node.additional_moves = max(0, node.additional_moves - node.mount_bonus_moves_left)
		node.mount_bonus_moves_left = 0
	if node.mount_bonus_attacks_left > 0:
		node.additional_attack = max(0, node.additional_attack - node.mount_bonus_attacks_left)
		node.mount_bonus_attacks_left = 0
	players_handler.broadcast_unit_state(char_info)

func get_current_time() -> String:
	# 1..6 = Day (6 ходов), 7..10 = Night (4 хода), 11..16 = Day, ...
	return "Night" if ((round_number - 1) % 10) >= 6 else "Day"

func _broadcast_round_info() -> void:
	var time_of_day: String = get_current_time()
	if not Globals.fast_sim: print("=== Round ", round_number, " (", time_of_day, ") ===")
	Globals.match_recorder.set_round(round_number)
	Globals.record_event("round", {"round": round_number, "time": time_of_day})
	rpc("sync_round_info_rpc", round_number, time_of_day)
	gui.rpc("add_battle_log_rpc", "=== Round %d (%s) ===" % [round_number, time_of_day])

# ==========================================
# ОЧКИ ДЕЙСТВИЙ И ПРОВЕРКИ ДОСТУПНОСТИ
# ==========================================

func get_action_points(pu_id: String) -> int:
	if not Globals.pu_id_player_info.has(pu_id):
		return 0
	return Globals.pu_id_player_info[pu_id].action_points

func set_action_points(pu_id: String, value: int) -> void:
	if not Globals.pu_id_player_info.has(pu_id):
		return
	var peer_info: PeerInfo = Globals.pu_id_player_info[pu_id]
	peer_info.action_points = max(0, value)
	rpc("sync_active_ap_rpc", pu_id, peer_info.action_points)
	if not peer_info.is_bot and peer_info.current_peer_id > 0:
		rpc_id(peer_info.current_peer_id, "sync_action_points_rpc", peer_info.action_points)

func consume_action_point(pu_id: String, amount: int = 1, reason: String = "") -> bool:
	var current_ap: int = get_action_points(pu_id)
	if current_ap < amount:
		return false
	set_action_points(pu_id, current_ap - amount)
	if not Globals.fast_sim:
		print("AP consumed (", amount, ") for ", pu_id.substr(0, 6), " reason=", reason, " left=", get_action_points(pu_id))
	return true

func can_char_info_move(char_info: CharInfo) -> bool:
	if char_info == null or not char_info.is_valid():
		return false
	if players_handler.buffs_handler.get_immobilizing_buff_reason(char_info) != "":
		return false
	var node = char_info.get_node()
	if node.summon_check and node.additional_moves < 1:
		var move_limit: int = max(0, int(node.move_points))
		if int(node.game_stats.get("kletki_moved_this_turn", 0)) >= move_limit:
			return false
	return get_action_points(char_info.pu_id) >= 1 or node.additional_moves >= 1

func consume_move_cost(char_info: CharInfo) -> void:
	var node = char_info.get_node()
	if node.additional_moves >= 1:
		node.additional_moves -= 1
		if node.cs_bonus_moves_left > 0:
			node.cs_bonus_moves_left -= 1
		elif node.mount_bonus_moves_left > 0:
			node.mount_bonus_moves_left -= 1
		players_handler.broadcast_unit_state(char_info)
	else:
		consume_action_point(char_info.pu_id, 1, "move")

func can_char_info_attack(char_info: CharInfo) -> bool:
	if char_info == null or not char_info.is_valid():
		return false
	if players_handler.buffs_handler.get_immobilizing_buff_reason(char_info) != "":
		return false
	var node = char_info.get_node()
	if not node.can_attack:
		return false
	if not players_handler.buffs_handler.char_info_has_active_buff(char_info, "Attack Lock").is_empty():
		return false
	if node.summon_check and node.additional_attack < 1:
		var atk_limit: int = max(0, int(node.attack_points))
		if int(node.game_stats.get("attacked_this_turn", 0)) >= atk_limit:
			return false
	return get_action_points(char_info.pu_id) >= 1 or node.additional_attack >= 1

func consume_attack_cost(char_info: CharInfo) -> void:
	var node = char_info.get_node()
	if node.additional_attack >= 1:
		node.additional_attack -= 1
		if node.mount_bonus_attacks_left > 0:
			node.mount_bonus_attacks_left -= 1
		players_handler.broadcast_unit_state(char_info)
	else:
		consume_action_point(char_info.pu_id, 1, "attack")

# ==========================================
# ЦИКЛ ХОДОВ И МУЛЬТИ-ЮНИТЫ
# ==========================================

func get_unplayed_playable_char_infos(pu_id: String) -> Array[CharInfo]:
	var result: Array[CharInfo] = []
	if not Globals.pu_id_player_info.has(pu_id):
		return result
	var peer_info: PeerInfo = Globals.pu_id_player_info[pu_id]
	for unit_id in peer_info.units.keys():
		var unit_node = peer_info.units[unit_id]
		if not is_instance_valid(unit_node):
			continue
		if unit_node.total_dead or not unit_node.can_be_played:
			continue
		if unit_id in peer_info.played_unit_ids_this_turn:
			continue
		result.append(CharInfo.new(pu_id, int(unit_id)))
	return result

func start_pu_id_turn(pu_id: String) -> void:
	if is_game_over or not Globals.pu_id_player_info.has(pu_id):
		return
	var peer_info: PeerInfo = Globals.pu_id_player_info[pu_id]
	peer_info.played_unit_ids_this_turn.clear()
	fsm.active_pu_id_turn = pu_id
	
	# Тикаем баффы и таймеры жизни у неиграбельных саммонов (баррикады, маунты)
	for unit_id in peer_info.units.keys().duplicate():
		var u_node = peer_info.units[unit_id]
		if is_instance_valid(u_node) and not u_node.total_dead and not u_node.can_be_played:
			players_handler.buffs_handler.on_non_playable_unit_turn_tick(CharInfo.new(pu_id, int(unit_id)))
			
	_start_next_unit_for_pu_id(pu_id)

func _start_next_unit_for_pu_id(pu_id: String, silent_end: bool = false) -> void:
	var peer_info: PeerInfo = Globals.pu_id_player_info[pu_id]
	var available_units: Array[CharInfo] = get_unplayed_playable_char_infos(pu_id)
	
	if available_units.is_empty():
		_advance_to_next_player(pu_id, silent_end)
		return
		
	if available_units.size() == 1:
		begin_unit_turn(available_units[0])
	else:
		var dics: Array = []
		for ci in available_units:
			dics.append(ci.to_dictionary())
		fsm.request_input(
			available_units[0],
			InputRequest.Type.CHAR_SELECT,
			{"char_info_dics": dics, "prompt_text": Loc.t("PROMPT_CHOOSE_UNIT")},
			"Turn Unit Selected",
			{"pu_id": pu_id},
			false
		)

func handle_turn_unit_selected(action: GameAction) -> void:
	var response: Dictionary = action.net_data.get("input_response", {})
	var chosen_dic: Dictionary = response.get("char_info_dic", {})
	if chosen_dic.is_empty():
		return
	var chosen_char: CharInfo = CharInfo.from_dictionary(chosen_dic)
	begin_unit_turn(chosen_char)

func begin_unit_turn(char_info: CharInfo) -> void:
	if is_game_over: return
	_empty_turn_hops = 0
	var pu_id: String = char_info.pu_id
	var peer_info: PeerInfo = Globals.pu_id_player_info[pu_id]
	var node = char_info.get_node()
	
	peer_info.active_unit_id = char_info.unit_id
	fsm.active_pu_id_turn = pu_id
	fsm.active_char_info_turn = char_info
	fsm.expecting_reaction_from_char_info = char_info
	
	node.reset_turn_game_stats()
	node.mount_bonus_moves_left = 0
	node.mount_bonus_attacks_left = 0
	for mount_uid in node.mounts_uniq_id_array:
		var mount_ci: CharInfo = players_handler.get_char_info_from_uniq_id(mount_uid)
		if mount_ci != null and mount_ci.is_valid() and not mount_ci.get_node().total_dead:
			var m_node = mount_ci.get_node()
			if m_node.move_points > 0:
				node.additional_moves += m_node.move_points
				node.mount_bonus_moves_left += m_node.move_points
			if m_node.attack_points > 0:
				node.additional_attack += m_node.attack_points
				node.mount_bonus_attacks_left += m_node.attack_points
	players_handler.broadcast_unit_state(char_info)
	
	set_action_points(pu_id, 0)
	rpc("sync_active_turn_rpc", char_info.to_dictionary(), 0)
	
	fsm.push_action(GameAction.new(char_info, "Unit Turn Start"))
	fsm.resolve_action_stack()

func activate_unit_turn_for_player(char_info: CharInfo) -> void:
	if is_game_over or char_info == null or not char_info.is_valid():
		return
	var pu_id: String = char_info.pu_id
	var peer_info: PeerInfo = Globals.pu_id_player_info[pu_id]
	var node = char_info.get_node()
	var starting_ap: int = DEFAULT_ACTION_POINTS
	if node.summon_check:
		starting_ap = maxi(0, int(node.move_points)) + maxi(0, int(node.attack_points)) + (1 if node.skills_enabled else 0)
		starting_ap = maxi(1, starting_ap)
	set_action_points(pu_id, starting_ap)
	
	var buff_names: Array[String] = []
	for b in node.buffs:
		if typeof(b) == TYPE_DICTIONARY and b.has("Name"):
			buff_names.append(str(b["Name"]))
	Globals.record_event("turn_start", {
		"uid": char_info.get_uniq_id(),
		"pu_id": pu_id,
		"ap": starting_ap,
		"hp": int(node.hp),
		"max_hp": players_handler.stats_handler.get_char_info_max_hp(char_info),
		"np": int(node.phantasm_charge),
		"cs": Globals.pu_id_player_info[pu_id].command_spells if Globals.pu_id_player_info.has(pu_id) else 0,
		"cell": players_handler.game_field.get_current_cell_id_for_char_info(char_info),
		"buffs": buff_names
	})
	
	rpc("sync_active_turn_rpc", char_info.to_dictionary(), starting_ap)
	gui.rpc("add_battle_log_rpc", "Turn started: %s (AP: %d)" % [char_info.servant_name, starting_ap])
	
	if not peer_info.is_bot and peer_info.current_peer_id > 0:
		rpc_id(peer_info.current_peer_id, "start_turn_locally_for_player", char_info.to_dictionary(), starting_ap)

func finish_unit_turn(char_info: CharInfo, silent_end: bool = false) -> void:
	if is_game_over:
		return
	var pu_id: String = char_info.pu_id
	var peer_info: PeerInfo = Globals.pu_id_player_info[pu_id]
	if not (char_info.unit_id in peer_info.played_unit_ids_this_turn):
		peer_info.played_unit_ids_this_turn.append(char_info.unit_id)
	
	clear_mount_bonuses_for_char_info(char_info)
	clear_cs_move_bonuses_for_char_info(char_info)
	
	_start_next_unit_for_pu_id(pu_id, silent_end)

func _advance_to_next_player(previous_pu_id: String, silent_end: bool = false) -> void:
	if Globals.pu_id_player_info.has(previous_pu_id):
		var prev_peer_info: PeerInfo = Globals.pu_id_player_info[previous_pu_id]
		set_action_points(previous_pu_id, 0)
		if not prev_peer_info.is_bot and prev_peer_info.current_peer_id > 0:
			rpc_id(prev_peer_info.current_peer_id, "end_turn_locally_for_player", silent_end)
		
	if turns_order.is_empty():
		players_handler.teams_handler.announce_victory()
		return
		
	_empty_turn_hops += 1
	if _empty_turn_hops > turns_order.size():
		players_handler.teams_handler.announce_victory()
		return
		
	turns_counter += 1
	if turns_counter >= turns_order.size():
		turns_counter = 0
		round_number += 1
		if Globals.fast_sim and Globals.max_training_rounds > 0 and round_number > Globals.max_training_rounds:
			_finish_match_by_round_limit()
			return
		_broadcast_round_info()
		
	var next_pu_id: String = turns_order[turns_counter]
	start_pu_id_turn(next_pu_id)

func _finish_match_by_round_limit() -> void:
	var best_team: Array = []
	var best_score: float = -1.0
	var is_tie: bool = false
	var hp_by_puid: Dictionary = {}

	for team in players_handler.teams_handler.get_mutual_teams():
		var team_score: float = 0.0
		var alive_members: int = 0
		for pu_id in team:
			var main_unit = Globals.pu_id_player_info[pu_id].units.get(0, null)
			if not is_instance_valid(main_unit) or main_unit.total_dead:
				hp_by_puid[pu_id] = 0.0
				continue
			alive_members += 1
			var ci := CharInfo.new(pu_id, 0)
			var max_hp: float = maxf(1.0, float(players_handler.stats_handler.get_char_info_max_hp(ci)))
			var hp_ratio: float = float(main_unit.hp) / max_hp
			var dmg: float = float(main_unit.game_stats.get("total_damage_dealt", 0))
			hp_by_puid[pu_id] = hp_ratio
			team_score += hp_ratio * 100.0 + dmg * 0.5
		if alive_members > 0:
			team_score /= float(team.size())
			if absf(team_score - best_score) < 0.001:
				is_tie = true
			elif team_score > best_score:
				best_score = team_score
				best_team = team.duplicate()
				is_tie = false

	var winner_ids: Array[String] = []
	if not is_tie:
		for pid in best_team:
			winner_ids.append(str(pid))

	finish_match_with_result({
		"reason": "round_limit",
		"rounds": round_number - 1,
		"winner_pu_ids": winner_ids,
		"is_draw": is_tie,
		"hp_ratios": hp_by_puid
	})

func finish_match_with_result(result: Dictionary) -> void:
	if is_game_over:
		return
	last_match_result = result.duplicate(true)
	set_game_over()
	Globals.match_recorder.finish(result)
	match_finished.emit(last_match_result)

# ==========================================
# RPC ДЛЯ КЛИЕНТОВ
# ==========================================

@rpc("authority", "call_local", "reliable")
func start_turn_locally_for_player(active_char_dic: Dictionary, starting_ap: int) -> void:
	Globals.is_my_turn = true
	Globals.self_action_points = starting_ap
	Globals.current_self_char_info = CharInfo.from_dictionary(active_char_dic)
	gui.update_turn_ui_state()
	gui.refresh_hud()
	gui.show_info_label_with_text(Loc.t("MSG_YOUR_TURN", {
		"servant": Globals.current_self_char_info.servant_name,
		"round": Globals.current_round,
		"time": Globals.current_time_of_day,
		"ap": starting_ap
	}))

@rpc("authority", "call_local", "reliable")
func end_turn_locally_for_player(silent: bool = false) -> void:
	Globals.is_my_turn = false
	Globals.self_action_points = 0
	if Globals.pu_id_player_info.has(Globals.self_pu_id):
		var main_ci := CharInfo.new(Globals.self_pu_id, 0)
		if main_ci.is_valid() and not main_ci.get_node().total_dead:
			Globals.current_self_char_info = main_ci
	gui.hide_all_gui_windows("all")
	gui.update_turn_ui_state()
	gui.refresh_hud()
	if not silent:
		gui.show_info_label_with_text(Loc.t("MSG_TURN_ENDED"))


@rpc("authority", "call_local", "reliable")
func game_started_set() -> void:
	Globals.is_game_started = true
	gui.end_turn_button.disabled = true
	gui.refresh_hud()

@rpc("authority", "call_local", "reliable")
func sync_round_info_rpc(new_round: int, time_of_day: String) -> void:
	Globals.current_round = new_round
	Globals.current_time_of_day = time_of_day
	gui.refresh_hud()

@rpc("authority", "call_local", "reliable")
func sync_active_turn_rpc(active_char_dic: Dictionary, starting_ap: int) -> void:
	var ci: CharInfo = CharInfo.from_dictionary(active_char_dic)
	players_handler.set_active_turn_visual(ci)
	if is_instance_valid(gui.game_hud):
		gui.game_hud.set_active_turn_info(ci, starting_ap)

@rpc("authority", "call_local", "reliable")
func sync_active_ap_rpc(pu_id: String, new_ap: int) -> void:
	if is_instance_valid(gui.game_hud):
		gui.game_hud.set_active_turn_ap(pu_id, new_ap)

@rpc("authority", "call_local", "reliable")
func sync_action_points_rpc(new_ap: int) -> void:
	Globals.self_action_points = new_ap
	gui.update_turn_ui_state()
	gui.refresh_hud()

func on_player_eliminated(dead_pu_id: String) -> void:
	var idx: int = turns_order.find(dead_pu_id)
	if idx == -1:
		return
	turns_order.remove_at(idx)
	if idx <= turns_counter:
		turns_counter -= 1

func clear_cs_move_bonuses_for_char_info(char_info: CharInfo) -> void:
	var node = char_info.get_node()
	if not is_instance_valid(node):
		return
	if node.cs_bonus_moves_left > 0:
		node.additional_moves = max(0, node.additional_moves - node.cs_bonus_moves_left)
		node.cs_bonus_moves_left = 0
		players_handler.broadcast_unit_state(char_info)

func _start_default_match_recording() -> void:
	var field: Node3D = players_handler.game_field
	var cells_arr: Array = []
	for i in range(field.points.size()):
		cells_arr.append({
			"id": i,
			"x": snappedf(field.points[i].x, 0.01),
			"y": snappedf(field.points[i].y, 0.01)
		})
	var edges_arr: Array = []
	for e in field.connected_edges.keys():
		edges_arr.append([int(e.x), int(e.y)])

	var players_arr: Array = []
	for pid in Globals.pu_id_player_info.keys():
		var pi: PeerInfo = Globals.pu_id_player_info[pid]
		var u = pi.units.get(0, null)
		var ci := CharInfo.new(pid, 0)
		players_arr.append({
			"pu_id": pid,
			"nickname": pi.nickname,
			"is_bot": pi.is_bot,
			"bot_difficulty": pi.bot_difficulty if pi.is_bot else "",
			"bot_profile": pi.bot_profile_name,
			"bot_hash": BotWeights.compute_hash(pi.bot_weights) if not pi.bot_weights.is_empty() else "",
			"uid": u.unit_unique_id if is_instance_valid(u) else "",
			"servant": pi.starting_servant_info.get("name", ""),
			"ascension": int(pi.starting_servant_info.get("ascension", 1)),
			"cell": field.get_current_cell_id_for_char_info(ci) if ci.is_valid() else -1,
			"max_hp": players_handler.stats_handler.get_char_info_max_hp(ci) if ci.is_valid() else 0
		})

	var dt: String = Time.get_datetime_string_from_system(false, true).replace(":", "-")
	var short_id: String = str(Globals.UUID.v4()).substr(0, 6)
	var replay_path: String = Globals.get_game_root_dir().path_join("replays").path_join("match_%s_%s.jsonl" % [dt, short_id])

	Globals.match_recorder.start_recording(replay_path, {
		"game_version": Globals.GAME_VERSION,
		"timestamp": Time.get_datetime_string_from_system(true, false),
		"map_seed": field.map_seed,
		"teams": players_handler.teams_by_name.duplicate(true),
		"turns_order": turns_order.duplicate(),
		"cells": cells_arr,
		"edges": edges_arr,
		"players": players_arr
	})

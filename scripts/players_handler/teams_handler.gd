class_name TeamsHandler
extends Node

var players_handler: Node3D
var turns_handler: Node
var fsm: Node
var gui: CanvasLayer

# pu_id -> {"allies": Array[String], "neutral": Array[String]}
var relations: Dictionary = {}

func setup(_players_handler: Node3D) -> void:
	players_handler = _players_handler
	turns_handler = players_handler.turns_handler
	fsm = players_handler.fsm
	gui = players_handler.gui

func init_from_teams(teams: Dictionary) -> void:
	relations.clear()
	for pu_id in Globals.pu_id_player_info.keys():
		relations[pu_id] = {"allies": [], "neutral": []}
		
	for team_members in teams.values():
		for pu_id in team_members:
			if not relations.has(pu_id):
				relations[pu_id] = {"allies": [], "neutral": []}
			for other in team_members:
				if other != pu_id and not (other in relations[pu_id]["allies"]):
					relations[pu_id]["allies"].append(other)
					
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		rpc("sync_relations_rpc", relations)

@rpc("authority", "call_local", "reliable")
func sync_relations_rpc(new_relations: Dictionary) -> void:
	relations = new_relations.duplicate(true)
	if is_instance_valid(gui):
		gui.refresh_hud()

func get_full_relations() -> Dictionary:
	var all_ids: Array = Globals.pu_id_player_info.keys()
	var full: Dictionary = {}
	for pu_id in all_ids:
		var allies: Array = relations.get(pu_id, {}).get("allies", []).duplicate()
		var neutrals: Array = relations.get(pu_id, {}).get("neutral", []).duplicate()
		var enemies: Array = []
		for other_id in all_ids:
			if other_id == pu_id:
				continue
			if other_id in allies or other_id in neutrals:
				continue
			enemies.append(other_id)
		full[pu_id] = {"allies": allies, "enemies": enemies, "neutral": neutrals}
	return full

func get_allies_pu_ids(pu_id: String) -> Array:
	var full: Dictionary = get_full_relations()
	var out: Array = [pu_id]
	out.append_array(full.get(pu_id, {}).get("allies", []))
	return out

func get_enemies_pu_ids(pu_id: String) -> Array:
	var full: Dictionary = get_full_relations()
	return full.get(pu_id, {}).get("enemies", [])

func get_one_sided_allies(pu_id: String) -> Array:
	var full: Dictionary = get_full_relations()
	var out: Array = []
	for other_id in full.get(pu_id, {}).get("allies", []):
		var their_allies: Array = full.get(other_id, {}).get("allies", [])
		if not (pu_id in their_allies):
			out.append(other_id)
	return out

func get_mutual_teams() -> Array:
	var full: Dictionary = get_full_relations()
	var teams: Array = []
	var processed: Dictionary = {}
	for pu_id in full.keys():
		if processed.has(pu_id):
			continue
		var current_team: Array = []
		var queue: Array = [pu_id]
		var visited: Dictionary = {pu_id: true}
		while not queue.is_empty():
			var cur: String = queue.pop_front()
			current_team.append(cur)
			for pot_ally in full[cur]["allies"]:
				if visited.has(pot_ally):
					continue
				if full.has(pot_ally) and (cur in full[pot_ally]["allies"]):
					visited[pot_ally] = true
					queue.append(pot_ally)
		for m in current_team:
			processed[m] = true
		teams.append(current_team)
	return teams

func is_only_one_team_standing() -> bool:
	var all_pu_ids: Array = Globals.pu_id_player_info.keys()
	if all_pu_ids.size() <= 1:
		return false
	var alive_teams: int = 0
	for team in get_mutual_teams():
		var team_has_alive: bool = false
		for pu_id in team:
			if not players_handler.check_if_all_pu_id_units_dead(pu_id):
				team_has_alive = true
				break
		if team_has_alive:
			alive_teams += 1
	return alive_teams <= 1

func announce_victory() -> void:
	var winner_names: Array[String] = []
	for pu_id in Globals.pu_id_player_info.keys():
		if not players_handler.check_if_all_pu_id_units_dead(pu_id):
			var main_unit = Globals.pu_id_player_info[pu_id].units.get(0, null)
			if is_instance_valid(main_unit):
				winner_names.append(main_unit.name)
	var winners_str: String = ", ".join(winner_names) if not winner_names.is_empty() else "Draw"
	gui.rpc("show_info_label_with_text_rpc", Loc.t("MSG_GAME_OVER", {"winners": winners_str}))
	gui.rpc("add_battle_log_rpc", "=== GAME OVER! Winner(s): %s ===" % winners_str)
	for ci: CharInfo in players_handler.get_all_char_infos():
		if ci.is_valid():
			var st: Dictionary = ci.get_node().game_stats
			gui.rpc("add_battle_log_rpc", "Stats %s: DMG dealt=%d, taken=%d, hits=%d (crits=%d), moves=%d, skills=%d" % [
				ci.servant_name,
				st.get("total_damage_dealt", 0), st.get("total_damage_taken", 0),
				st.get("total_success_hit", 0), st.get("total_crit_hit", 0),
				st.get("total_kletki_moved", 0), st.get("total_skill_used", 0)
			])
	
	var winner_pu_ids: Array[String] = []
	var winning_teams: int = 0
	for team in get_mutual_teams():
		var team_alive: bool = false
		for pid in team:
			if not players_handler.check_if_all_pu_id_units_dead(pid):
				team_alive = true
				break
		if team_alive:
			winning_teams += 1
			for pid in team:
				if not (pid in winner_pu_ids):
					winner_pu_ids.append(pid)

	turns_handler.finish_match_with_result({
		"reason": "elimination",
		"rounds": turns_handler.round_number,
		"winner_pu_ids": winner_pu_ids,
		"is_draw": winning_teams != 1
	})

# ==========================================
# ДИПЛОМАТИЯ ЧЕРЕЗ FSM / InputRequest
# ==========================================

func _format_relations_summary(pu_id: String) -> String:
	var full: Dictionary = get_full_relations()
	var teams: Array = get_mutual_teams()
	var text := Loc.resolve("DIPLO_TEAMS_HEADER") + "\n"
	var idx: int = 1
	for team in teams:
		var names: Array[String] = []
		for pid in team:
			var u = Globals.pu_id_player_info[pid].units.get(0, null)
			names.append(u.name if is_instance_valid(u) else pid.substr(0, 6))
		text += Loc.resolve(Loc.t("DIPLO_TEAM_LINE", {"index": idx, "members": ", ".join(names)})) + "\n"
		idx += 1
	var my_rel: Dictionary = full.get(pu_id, {})
	text += "\n" + Loc.resolve(Loc.t("DIPLO_NEUTRAL_SUMMARY", {
		"neutral": my_rel.get("neutral", []).size(),
		"one_sided": get_one_sided_allies(pu_id).size()
	}))
	return text

func _get_other_players_main_char_dics(pu_id: String, filter_pu_ids: Array = []) -> Array:
	var out: Array = []
	for other_id in Globals.pu_id_player_info.keys():
		if other_id == pu_id:
			continue
		if players_handler.check_if_all_pu_id_units_dead(other_id):
			continue
		if not filter_pu_ids.is_empty() and not (other_id in filter_pu_ids):
			continue
		var ci := CharInfo.new(other_id, 0)
		if ci.is_valid():
			out.append(ci.to_dictionary())
	return out

func handle_teams_menu_requested(action: GameAction) -> void:
	var caster: CharInfo = action.source_char
	var my_rel: Dictionary = get_full_relations().get(caster.pu_id, {})
	var my_allies: Array = my_rel.get("allies", [])
	var my_neutrals: Array = my_rel.get("neutral", [])
	var non_allies: Array = []
	non_allies.append_array(my_rel.get("enemies", []))
	non_allies.append_array(my_neutrals)
	
	var choices: Array = [
		{
			"id": "propose_ally", 
			"title": "DIPLO_PROPOSE_TITLE", 
			"description": Loc.t("DIPLO_PROPOSE_DESC"), 
			"cost_text": "DIPLO_TITLE", 
			"can_use": not non_allies.is_empty()
		},
		{
			"id": "betray", 
			"title": "DIPLO_BETRAY_TITLE", 
			"description": Loc.t("DIPLO_BETRAY_DESC"), 
			"cost_text": "DIPLO_TITLE", 
			"can_use": not my_allies.is_empty()
		},
		{
			"id": "neutral", 
			"title": "DIPLO_NEUTRAL_TITLE", 
			"description": Loc.t("DIPLO_NEUTRAL_DESC"), 
			"cost_text": "DIPLO_TITLE", 
			"can_use": Globals.pu_id_player_info.size() > 1
		},
		{
			"id": "declare_enemy", 
			"title": "DIPLO_ENEMY_TITLE", 
			"description": Loc.t("DIPLO_ENEMY_DESC"), 
			"cost_text": "DIPLO_TITLE", 
			"can_use": not my_neutrals.is_empty()
		}
	]
	fsm.request_input(caster, InputRequest.Type.CHOICE_LIST, {"menu_id": "teams", "prepend_teams_summary": true, "choices": choices}, "Diplomacy Action Chosen", {}, true)

func handle_diplomacy_action_chosen(action: GameAction) -> void:
	var caster: CharInfo = action.source_char
	var choice: String = str(action.net_data.get("input_response", {}).get("choice_id", ""))
	var my_rel: Dictionary = get_full_relations().get(caster.pu_id, {})
	var target_dics: Array = []
	
	match choice:
		"propose_ally":
			var non_allies: Array = []
			non_allies.append_array(my_rel.get("enemies", []))
			non_allies.append_array(my_rel.get("neutral", []))
			target_dics = _get_other_players_main_char_dics(caster.pu_id, non_allies)
		"betray":
			target_dics = _get_other_players_main_char_dics(caster.pu_id, my_rel.get("allies", []))
		"neutral":
			target_dics = _get_other_players_main_char_dics(caster.pu_id)
		"declare_enemy":
			target_dics = _get_other_players_main_char_dics(caster.pu_id, my_rel.get("neutral", []))
		_:
			return
			
	if target_dics.is_empty():
		return
	fsm.request_input(caster, InputRequest.Type.CHAR_SELECT, {"char_info_dics": target_dics}, "Diplomacy Target Selected", {"diplomacy_mode": choice}, true)


# Обновить handle_diplomacy_target_selected и вынести общую логику в _start_diplomacy_with_target:
func handle_diplomacy_target_selected(action: GameAction) -> void:
	var caster: CharInfo = action.source_char
	var mode: String = str(action.net_data.get("diplomacy_mode", ""))
	var target_dic: Dictionary = action.net_data.get("input_response", {}).get("char_info_dic", {})
	if target_dic.is_empty():
		return
	var target_ci: CharInfo = CharInfo.from_dictionary(target_dic)
	_start_diplomacy_with_target(caster, target_ci, mode)

func _start_diplomacy_with_target(caster: CharInfo, target_ci: CharInfo, mode: String) -> void:
	var target_dic: Dictionary = target_ci.to_dictionary()
	match mode:
		"propose_ally":
			fsm.request_input(
				target_ci,
				InputRequest.Type.CONFIRM,
				{
					"question": Loc.t("DIPLO_PROPOSE_Q", {"proposer": caster.servant_name}),
					"agree_text": "BTN_ACCEPT",
					"disagree_text": "BTN_DECLINE"
				},
				"Diplomacy Alliance Answered",
				{"proposer_dic": caster.to_dictionary(), "target_dic": target_dic}
			)
		"betray":
			relations[caster.pu_id]["allies"].erase(target_ci.pu_id)
			rpc("sync_relations_rpc", relations)
			Globals.record_event("diplomacy", {"from": caster.pu_id, "to": target_ci.pu_id, "mode": mode})
			fsm.request_input(
				caster,
				InputRequest.Type.CONFIRM,
				{
					"question": Loc.t("DIPLO_PUBLIC_BETRAY_Q", {"target": target_ci.servant_name}),
					"agree_text": "BTN_PUBLIC",
					"disagree_text": "BTN_SECRET"
				},
				"Diplomacy Public Choice",
				{"public_msg": "%s betrayed %s!" % [caster.servant_name, target_ci.servant_name]}
			)
		"neutral":
			relations[caster.pu_id]["allies"].erase(target_ci.pu_id)
			if not (target_ci.pu_id in relations[caster.pu_id]["neutral"]):
				relations[caster.pu_id]["neutral"].append(target_ci.pu_id)
			rpc("sync_relations_rpc", relations)
			Globals.record_event("diplomacy", {"from": caster.pu_id, "to": target_ci.pu_id, "mode": mode})
			fsm.request_input(
				caster,
				InputRequest.Type.CONFIRM,
				{
					"question": Loc.t("DIPLO_PUBLIC_NEUTRAL_Q", {"target": target_ci.servant_name}),
					"agree_text": "BTN_PUBLIC",
					"disagree_text": "BTN_SECRET"
				},
				"Diplomacy Public Choice",
				{"public_msg": "%s is now neutral to %s" % [caster.servant_name, target_ci.servant_name]}
			)
		"declare_enemy":
			relations[caster.pu_id]["neutral"].erase(target_ci.pu_id)
			rpc("sync_relations_rpc", relations)
			Globals.record_event("diplomacy", {"from": caster.pu_id, "to": target_ci.pu_id, "mode": mode})
			fsm.request_input(
				caster,
				InputRequest.Type.CONFIRM,
				{
					"question": Loc.t("DIPLO_PUBLIC_ENEMY_Q", {"target": target_ci.servant_name}),
					"agree_text": "BTN_PUBLIC",
					"disagree_text": "BTN_SECRET"
				},
				"Diplomacy Public Choice",
				{"public_msg": "%s declared hostility to %s!" % [caster.servant_name, target_ci.servant_name]}
			)

func handle_diplomacy_alliance_answered(action: GameAction) -> void:
	var accepted: bool = action.net_data.get("input_response", {}).get("agreed", false)
	var proposer: CharInfo = CharInfo.from_dictionary(action.net_data["proposer_dic"])
	var target: CharInfo = CharInfo.from_dictionary(action.net_data["target_dic"])
	
	if accepted:
		if not (target.pu_id in relations[proposer.pu_id]["allies"]):
			relations[proposer.pu_id]["allies"].append(target.pu_id)
		if not (proposer.pu_id in relations[target.pu_id]["allies"]):
			relations[target.pu_id]["allies"].append(proposer.pu_id)
		relations[proposer.pu_id]["neutral"].erase(target.pu_id)
		relations[target.pu_id]["neutral"].erase(proposer.pu_id)
		rpc("sync_relations_rpc", relations)
		Globals.record_event("diplomacy", {"from": proposer.pu_id, "to": target.pu_id, "mode": "alliance_accepted"})
		gui.rpc("add_battle_log_rpc", "%s and %s formed an alliance!" % [proposer.servant_name, target.servant_name])
	else:
		fsm.request_input(
			proposer,
			InputRequest.Type.CONFIRM,
			{
				"question": Loc.t("DIPLO_ONE_SIDED_Q", {"target": target.servant_name}),
				"agree_text": "Yes",
				"disagree_text": "No"
			},
			"Diplomacy One Sided Choice",
			{"proposer_dic": proposer.to_dictionary(), "target_dic": target.to_dictionary()}
		)
		Globals.record_event("diplomacy", {"from": proposer.pu_id, "to": target.pu_id, "mode": "alliance_declined"})
		
	if is_only_one_team_standing():
		announce_victory()

func handle_diplomacy_one_sided_choice(action: GameAction) -> void:
	if not action.net_data.get("input_response", {}).get("agreed", false):
		return
	var proposer: CharInfo = CharInfo.from_dictionary(action.net_data["proposer_dic"])
	var target: CharInfo = CharInfo.from_dictionary(action.net_data["target_dic"])
	if not (target.pu_id in relations[proposer.pu_id]["allies"]):
		relations[proposer.pu_id]["allies"].append(target.pu_id)
	rpc("sync_relations_rpc", relations)
	Globals.record_event("diplomacy", {"from": proposer.pu_id, "to": target.pu_id, "mode": "one_sided_alliance"})
	fsm.request_input(
		proposer,
		InputRequest.Type.CONFIRM,
		{
			"question": Loc.t("DIPLO_PUBLIC_ONE_SIDED_Q", {"target": target.servant_name}),
			"agree_text": "BTN_PUBLIC",
			"disagree_text": "BTN_SECRET"
		},
		"Diplomacy Public Choice",
		{"public_msg": "%s declared alliance with %s!" % [proposer.servant_name, target.servant_name]}
	)

func handle_diplomacy_public_choice(action: GameAction) -> void:
	if action.net_data.get("input_response", {}).get("agreed", false):
		gui.rpc("add_battle_log_rpc", str(action.net_data.get("public_msg", "")))

# Добавить прямой обработчик запроса из нового окна команд:
func handle_diplomacy_direct_request(action: GameAction) -> void:
	var caster: CharInfo = action.source_char
	var mode: String = str(action.net_data.get("diplomacy_mode", ""))
	var target_pu_id: String = str(action.net_data.get("target_pu_id", ""))
	if target_pu_id == "" or target_pu_id == caster.pu_id:
		return
	if not Globals.pu_id_player_info.has(target_pu_id) or players_handler.check_if_all_pu_id_units_dead(target_pu_id):
		return
	var my_rel: Dictionary = get_full_relations().get(caster.pu_id, {})
	match mode:
		"propose_ally":
			if target_pu_id in my_rel.get("allies", []):
				return
		"betray":
			if not (target_pu_id in my_rel.get("allies", [])):
				return
		"neutral":
			pass
		"declare_enemy":
			if not (target_pu_id in my_rel.get("neutral", [])):
				return
		_:
			return
	var target_ci := CharInfo.new(target_pu_id, 0)
	if not target_ci.is_valid():
		return
	NetworkManager.safe_rpc_to_char(gui, caster, "hide_all_windows_from_server")
	_start_diplomacy_with_target(caster, target_ci, mode)

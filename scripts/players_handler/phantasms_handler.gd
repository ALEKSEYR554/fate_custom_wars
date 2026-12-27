class_name PhantasmsHandler
extends Node

var players_handler: Node3D
var buffs_handler: Node
var stats_handler: Node
var turns_handler: Node
var skills_handler: Node
var field: Node3D
var fsm: Node
var gui: CanvasLayer

func setup(_players_handler: Node3D) -> void:
	players_handler = _players_handler
	buffs_handler = players_handler.buffs_handler
	stats_handler = players_handler.stats_handler
	turns_handler = players_handler.turns_handler
	skills_handler = players_handler.find_child("skills_handler", false, false)
	field = players_handler.game_field
	fsm = players_handler.fsm
	gui = players_handler.gui

# ==========================================
# ВЫБОР OVERCHARGE (С УЧЁТОМ Overcharge Up)
# ==========================================

func _get_sorted_overcharges(overcharges: Dictionary) -> Array:
	var list: Array = []
	for tier_name in overcharges.keys():
		var cfg = overcharges[tier_name]
		if typeof(cfg) == TYPE_DICTIONARY and cfg.has("Cost"):
			list.append({"name": tier_name, "cost": int(cfg["Cost"]), "config": cfg})
	list.sort_custom(func(a, b): return a["cost"] < b["cost"])
	return list

## Возвращает {"tier_name": String, "cost_to_pay": int, "min_cost": int, "can_use": bool, "config": Dictionary}
func get_best_overcharge_for_char_info(char_info: CharInfo, overcharges: Dictionary) -> Dictionary:
	var sorted: Array = _get_sorted_overcharges(overcharges)
	if sorted.is_empty():
		return {"tier_name": "", "cost_to_pay": 0, "min_cost": 0, "can_use": false, "config": {}}
		
	var cur_np: int = int(char_info.get_node().phantasm_charge)
	var min_cost: int = int(sorted[0]["cost"])
	var best_idx: int = -1
	
	for i in range(sorted.size()):
		if int(sorted[i]["cost"]) <= cur_np:
			best_idx = i
			
	if best_idx == -1:
		return {"tier_name": "", "cost_to_pay": min_cost, "min_cost": min_cost, "can_use": false, "config": {}}
		
	var cost_to_pay: int = int(sorted[best_idx]["cost"])
	# Бафф Overcharge Up повышает ступень оверчарджа на 1 без доплаты NP
	if not buffs_handler.char_info_has_active_buff(char_info, "Overcharge Up").is_empty():
		if best_idx + 1 < sorted.size():
			best_idx += 1
			
	return {
		"tier_name": sorted[best_idx]["name"],
		"cost_to_pay": cost_to_pay,
		"min_cost": min_cost,
		"can_use": true,
		"config": sorted[best_idx]["config"].duplicate(true)
	}

# ==========================================
# ОТКРЫТИЕ МЕНЮ ФАНТАЗМОВ И АКТИВАЦИЯ
# ==========================================

func _pay_phantasm_cost_and_announce(caster: CharInfo, ctx: Dictionary) -> void:
	if ctx.get("cost_paid", false):
		return
	var cfg: Dictionary = ctx["phantasm_config"]
	var cost_to_pay: int = int(ctx["cost_to_pay"])
	var p_name: String = str(ctx["phantasm_name"])
	var tier_name: String = str(ctx["tier_name"])
	
	buffs_handler.charge_np_for_char_info(caster, -cost_to_pay, "phantasm")
	if cfg.get("Consume Action", true):
		turns_handler.consume_action_point(caster.pu_id, 1, "phantasm:" + p_name)
		
	if ctx.get("used_overcharge_up", false):
		var oc_buff: Dictionary = buffs_handler.char_info_has_active_buff(caster, "Overcharge Up")
		if not oc_buff.is_empty():
			if oc_buff.has("Uses"):
				buffs_handler.reduce_buff_param_by_name(caster, "Overcharge Up", "Uses", true)
			elif oc_buff.has("Hit Times"):
				buffs_handler.reduce_buff_param_by_name(caster, "Overcharge Up", "Hit Times", true)
			elif not oc_buff.has("Duration"):
				buffs_handler.remove_buff_by_name(caster, "Overcharge Up")
				
	ctx["cost_paid"] = true
	
	Globals.record_event("np", {"uid": caster.get_uniq_id(), "name": p_name, "tier": tier_name, "cost": cost_to_pay})
	gui.rpc("add_battle_log_rpc", "%s activated Noble Phantasm: %s (%s)!" % [caster.servant_name, p_name, tier_name])
	gui.rpc("show_info_label_with_text_rpc", Loc.t("MSG_NP_USES", {"caster": caster.servant_name, "phantasm": p_name, "tier": tier_name}))

func handle_phantasm_menu_requested(action: GameAction) -> void:
	var caster: CharInfo = action.source_char
	if caster == null or not caster.is_valid():
		return
	var node = caster.get_node()
	
	if not node.can_use_phantasm:
		NetworkManager.safe_rpc_to_char(gui, caster, "show_info_label_with_text_rpc", [Loc.t("MSG_NP_CANNOT_USE")])
		return
		
	var immob_reason: String = buffs_handler.get_immobilizing_buff_reason(caster)
	if immob_reason != "":
		NetworkManager.safe_rpc_to_char(gui, caster, "show_info_label_with_text_rpc", [Loc.t("MSG_IMMOBILIZED", {"reason": immob_reason})])
		return
	
	if not buffs_handler.char_info_has_active_buff(caster, "NP Seal").is_empty():
		NetworkManager.safe_rpc_to_char(gui, caster, "show_info_label_with_text_rpc", [Loc.t("MSG_NP_SEALED")])
		return
	if node.phantasms == null or node.phantasms.is_empty():
		NetworkManager.safe_rpc_to_char(gui, caster, "show_info_label_with_text_rpc", [Loc.t("MSG_NO_NP_AVAILABLE")])
		return
		
	var cur_np: int = int(node.phantasm_charge)
	var cur_ap: int = turns_handler.get_action_points(caster.pu_id)
	var has_oc_up: bool = not buffs_handler.char_info_has_active_buff(caster, "Overcharge Up").is_empty()
	var choices: Array = []
	
	for p_name in node.phantasms.keys():
		var p_data: Dictionary = node.phantasms[p_name]
		var act_type: String = str(p_data.get("Activation Type", "Active"))
		if (act_type in ["Reactive", "Passive"]) and not bool(p_data.get("Allow Manual Cast", false)):
			continue
		var sorted: Array = _get_sorted_overcharges(p_data.get("Overcharges", {}))
		if sorted.is_empty():
			continue
			
		var added_any_affordable: bool = false
		for i in range(sorted.size()):
			var pay_cost: int = int(sorted[i]["cost"])
			if pay_cost <= cur_np:
				added_any_affordable = true
				var eff_idx: int = min(i + 1, sorted.size() - 1) if has_oc_up else i
				var tier_cfg: Dictionary = sorted[eff_idx]["config"]
				var needs_ap: bool = tier_cfg.get("Consume Action", true)
				var ap_ok: bool = (not needs_ap) or (cur_ap >= 1)
				var tier_label: String = str(sorted[eff_idx]["name"])
				var title_txt: String = p_name if sorted.size() == 1 else "%s (%s)" % [p_name, tier_label]
				var cost_txt: Dictionary = Loc.t("COST_NP" if ap_ok else "COST_NP_NEED_AP", {"cost": pay_cost, "tier": tier_label})
				choices.append({
					"id": "%s::%d" % [p_name, i],
					"title": title_txt,
					"description": p_data.get("Description", p_name),
					"cost_text": cost_txt,
					"can_use": ap_ok
				})
		if not added_any_affordable:
			var min_cost: int = int(sorted[0]["cost"])
			choices.append({
				"id": "%s::0" % p_name,
				"title": p_name,
				"description": p_data.get("Description", p_name),
				"cost_text": Loc.t("COST_NP_MISSING", {"needed": min_cost, "current": cur_np}),
				"can_use": false
			})
			
	fsm.request_input(caster, InputRequest.Type.CHOICE_LIST, {"menu_id": "phantasm", "choices": choices}, "Phantasm Selected", {}, true)

func handle_phantasm_selected(action: GameAction) -> void:
	var caster: CharInfo = action.source_char
	var raw_choice: String = str(action.net_data.get("input_response", {}).get("choice_id", ""))
	var parts: PackedStringArray = raw_choice.split("::")
	if parts.size() < 2:
		return
	var p_name: String = parts[0]
	var tier_idx: int = int(parts[1])
	var node = caster.get_node()
	if not node.phantasms.has(p_name):
		return
		
	var sorted: Array = _get_sorted_overcharges(node.phantasms[p_name].get("Overcharges", {}))
	if tier_idx < 0 or tier_idx >= sorted.size():
		return
	var cost_to_pay: int = int(sorted[tier_idx]["cost"])
	if int(node.phantasm_charge) < cost_to_pay:
		NetworkManager.safe_rpc_to_char(gui, caster, "show_info_label_with_text_rpc", [Loc.t("MSG_NOT_ENOUGH_NP")])
		return
		
	var has_oc_up: bool = not buffs_handler.char_info_has_active_buff(caster, "Overcharge Up").is_empty()
	var eff_idx: int = min(tier_idx + 1, sorted.size() - 1) if has_oc_up else tier_idx
	var tier_name: String = str(sorted[eff_idx]["name"])
	var cfg: Dictionary = sorted[eff_idx]["config"].duplicate(true)
	
	if cfg.get("Consume Action", true) and turns_handler.get_action_points(caster.pu_id) < 1:
		NetworkManager.safe_rpc_to_char(gui, caster, "show_info_label_with_text_rpc", [Loc.t("MSG_NO_AP_SKILL")])
		return
	
	var ctx: Dictionary = {
		"phantasm_name": p_name,
		"tier_name": tier_name,
		"cost_to_pay": cost_to_pay,
		"cost_paid": false,
		"used_overcharge_up": (has_oc_up and eff_idx > tier_idx),
		"phantasm_config": cfg,
		"line_cells": []
	}
	
	var attack_type: String = str(cfg.get("Attack Type", "Buff Granting"))
	match attack_type:
		"Buff Granting":
			var has_valid_target: bool = false
			for key in ["Effect Before Attack", "Effect", "effect_after_attack"]:
				if not cfg.has(key):
					continue
				var raw = cfg[key]
				var list: Array = raw if typeof(raw) == TYPE_ARRAY else [raw]
				for eff in list:
					if typeof(eff) != TYPE_DICTIONARY:
						continue
					var cands: Array = skills_handler._collect_cast_candidates(
						caster, str(eff.get("Cast", "Self")).to_lower(), int(eff.get("Cast Range", 1)), []
					)
					cands = ConditionEvaluator.filter_char_infos_by_cast_condition(cands, eff.get("Cast Condition", {}), players_handler)
					if not cands.is_empty():
						has_valid_target = true
						break
				if has_valid_target:
					break
			if not has_valid_target:
				NetworkManager.safe_rpc_to_char(gui, caster, "show_info_label_with_text_rpc", [Loc.t("MSG_NP_NO_ENEMIES_FIELD")])
				return
			_pay_phantasm_cost_and_announce(caster, ctx)
			_execute_buff_granting_phantasm(caster, cfg)
		"Single In Range":
			var rng_val: int = int(cfg.get("Range", 1))
			var enemies: Array[CharInfo] = players_handler.get_enemies_in_range(caster, rng_val).filter(
				func(e): return players_handler.can_char_info_attack_char_info(caster, e)
			)
			enemies = players_handler.get_active_taunt_targets_for_attacker(caster, enemies)
			if enemies.is_empty():
				NetworkManager.safe_rpc_to_char(gui, caster, "show_info_label_with_text_rpc", [Loc.t("MSG_NP_NO_ENEMIES_RANGE", {"phantasm": p_name})])
				return
			var dics: Array = []
			for e in enemies:
				dics.append(e.to_dictionary())
			fsm.request_input(caster, InputRequest.Type.CHAR_SELECT, {"char_info_dics": dics}, "Phantasm Target Selected", ctx, true)
		"All Enemies In Range":
			var rng_val: int = int(cfg.get("Range", 1))
			var enemies: Array[CharInfo] = players_handler.get_enemies_in_range(caster, rng_val).filter(
				func(e): return players_handler.can_char_info_attack_char_info(caster, e)
			)
			if enemies.is_empty():
				NetworkManager.safe_rpc_to_char(gui, caster, "show_info_label_with_text_rpc", [Loc.t("MSG_NP_NO_ENEMIES_RANGE", {"phantasm": p_name})])
				return
			var dics: Array = []
			for e in enemies:
				dics.append(e.to_dictionary())
			ctx["target_dics"] = dics
			fsm.push_action(GameAction.new(caster, "Phantasm Targets Resolved", null, ctx))
		"All Field Enemies":
			var enemies: Array[CharInfo] = players_handler.get_enemies_char_infos(caster).filter(
				func(e): return players_handler.can_char_info_attack_char_info(caster, e)
			)
			if enemies.is_empty():
				NetworkManager.safe_rpc_to_char(gui, caster, "show_info_label_with_text_rpc", [Loc.t("MSG_NP_NO_ENEMIES_FIELD")])
				return
			var dics: Array = []
			for e in enemies:
				dics.append(e.to_dictionary())
			ctx["target_dics"] = dics
			fsm.push_action(GameAction.new(caster, "Phantasm Targets Resolved", null, ctx))
		"Bomb":
			var rng_val: int = int(cfg.get("Range", 1))
			var enemies: Array[CharInfo] = players_handler.get_enemies_in_range(caster, rng_val).filter(
				func(e): return players_handler.can_char_info_attack_char_info(caster, e)
			)
			if enemies.is_empty():
				NetworkManager.safe_rpc_to_char(gui, caster, "show_info_label_with_text_rpc", [Loc.t("MSG_NP_NO_ENEMIES_RANGE", {"phantasm": p_name})])
				return
			var dics: Array = []
			for e in enemies:
				dics.append(e.to_dictionary())
			fsm.request_input(caster, InputRequest.Type.CHAR_SELECT, {"char_info_dics": dics}, "Phantasm Bomb Center Selected", ctx, true)
		"Line", "Dash":
			ctx["is_dash"] = (attack_type == "Dash")
			ctx["steps_left"] = max(1, int(cfg.get("Range", 3)))
			ctx["start_cell_id"] = field.get_current_cell_id_for_char_info(caster)
			ctx["last_cell_id"] = ctx["start_cell_id"]
			fsm.push_action(GameAction.new(caster, "Phantasm Line Step", null, ctx))
		_:
			push_error("PhantasmsHandler: unknown Attack Type = ", attack_type)

func _execute_buff_granting_phantasm(caster: CharInfo, cfg: Dictionary) -> void:
	var actions: Array[GameAction] = []
	for key in ["Effect Before Attack", "Effect", "effect_after_attack"]:
		if not cfg.has(key):
			continue
		var raw = cfg[key]
		var list: Array = raw if typeof(raw) == TYPE_ARRAY else [raw]
		for single_eff in list:
			actions.append(GameAction.new(caster, "Execute Skill Effect", null, {"single_skill_effect": single_eff.duplicate(true)}))
	if not actions.is_empty():
		fsm.push_actions_in_order(actions)

# ==========================================
# СБОР ЦЕЛЕЙ (Single / Bomb / Line / Dash)
# ==========================================

func handle_phantasm_target_selected(action: GameAction) -> void:
	var ctx: Dictionary = action.net_data.duplicate(true)
	var chosen_dic: Dictionary = ctx.get("input_response", {}).get("char_info_dic", {})
	ctx.erase("input_response")
	ctx["target_dics"] = [chosen_dic] if not chosen_dic.is_empty() else []
	fsm.push_action(GameAction.new(action.source_char, "Phantasm Targets Resolved", null, ctx))

func handle_phantasm_bomb_center_selected(action: GameAction) -> void:
	var ctx: Dictionary = action.net_data.duplicate(true)
	var center_dic: Dictionary = ctx.get("input_response", {}).get("char_info_dic", {})
	ctx.erase("input_response")
	if center_dic.is_empty():
		return
	var center_ci: CharInfo = CharInfo.from_dictionary(center_dic)
	var aoe_range: int = int(ctx["phantasm_config"].get("AOE_Range", 1))
	
	var target_dics: Array = [center_dic]
	var added_uids: Dictionary = {center_ci.get_uniq_id(): true}
	var around_all: Array[CharInfo] = players_handler.get_char_infos_in_range(center_ci, aoe_range, false)
	var caster_enemies: Array[CharInfo] = players_handler.get_enemies_char_infos(action.source_char)
	for ci in around_all:
		var is_enemy: bool = false
		
		for enemy in caster_enemies:
			if ci.equals(enemy):
				is_enemy = true
				break
		if is_enemy and players_handler.can_char_info_attack_char_info(action.source_char, ci):
			var uid: String = ci.get_uniq_id()
			if not added_uids.has(uid):
				added_uids[uid] = true
				target_dics.append(ci.to_dictionary())
	ctx["target_dics"] = target_dics
	fsm.push_action(GameAction.new(action.source_char, "Phantasm Targets Resolved", null, ctx))


func handle_phantasm_line_step(action: GameAction) -> void:
	var ctx: Dictionary = action.net_data.duplicate(true)
	var steps_left: int = int(ctx.get("steps_left", 0))
	var last_cell: int = int(ctx.get("last_cell_id", -1))
	var start_cell: int = int(ctx.get("start_cell_id", -1))
	var line_cells: Array = ctx.get("line_cells", [])
	
	var next_cells: Array[int] = []
	if steps_left > 0 and last_cell != -1:
		for neighbor in field.get_cell_neighbors(last_cell):
			if neighbor == start_cell or (neighbor in line_cells):
				continue
			if field.cell_preference.get(neighbor, {}).has("Blocked"):
				continue
			next_cells.append(neighbor)
		if not line_cells.is_empty():
			next_cells.append(last_cell)
			
	if steps_left <= 0 or next_cells.is_empty() or ctx.get("finish_line_early", false):
		var target_dics: Array = []
		var seen_uids: Dictionary = {}
		var caster_enemies: Array[CharInfo] = players_handler.get_enemies_char_infos(action.source_char)
		for cid in line_cells:
			if not field.cell_id_to_char_infos.has(int(cid)):
				continue
			for ci: CharInfo in field.cell_id_to_char_infos[int(cid)]:
				if not ci.is_valid() or ci.get_node().total_dead:
					continue
				var is_enemy: bool = false
				for e in caster_enemies:
					if ci.equals(e):
						is_enemy = true
						break
				if is_enemy and players_handler.can_char_info_attack_char_info(action.source_char, ci):
					var uid: String = ci.get_uniq_id()
					if not seen_uids.has(uid):
						seen_uids[uid] = true
						target_dics.append(ci.to_dictionary())
						
		if target_dics.is_empty() and not ctx.get("is_dash", false):
			NetworkManager.safe_rpc_to_char(gui, action.source_char, "show_info_label_with_text_rpc", [Loc.t("MSG_NP_NO_ENEMIES_LINE")])
			fsm.push_action(GameAction.new(action.source_char, "Phantasm Cleanup", null, ctx))
			return
			
			
		ctx["target_dics"] = target_dics
		fsm.push_action(GameAction.new(action.source_char, "Phantasm Targets Resolved", null, ctx))
		return
		
	var prompt: Dictionary = Loc.t("PROMPT_LINE_NEXT" if line_cells.is_empty() else "PROMPT_LINE_NEXT_EARLY", {"left": steps_left})
	fsm.request_input(
		action.source_char,
		InputRequest.Type.CELL_SELECT,
		{"cells": next_cells, "prompt_text": prompt},
		"Phantasm Line Cell Selected",
		ctx,
		line_cells.is_empty()
	)

func handle_phantasm_line_cell_selected(action: GameAction) -> void:
	var ctx: Dictionary = action.net_data.duplicate(true)
	var chosen_cell: int = int(ctx.get("input_response", {}).get("cell_id", -1))
	ctx.erase("input_response")
	if chosen_cell != -1 and chosen_cell == int(ctx.get("last_cell_id", -1)) and not ctx["line_cells"].is_empty():
		ctx["finish_line_early"] = true
	elif chosen_cell != -1:
		ctx["line_cells"].append(chosen_cell)
		ctx["last_cell_id"] = chosen_cell
		field.rpc("rpc_set_line_attack_cells_visual", [chosen_cell], true)
		ctx["steps_left"] = int(ctx.get("steps_left", 1)) - 1
	fsm.push_action(GameAction.new(action.source_char, "Phantasm Line Step", null, ctx))

func handle_phantasm_targets_resolved(action: GameAction) -> void:
	var ctx: Dictionary = action.net_data.duplicate(true)
	var target_dics: Array = ctx.get("target_dics", [])
	var is_dash: bool = bool(ctx.get("is_dash", false))
	if target_dics.is_empty() and not is_dash:
		gui.rpc("add_battle_log_rpc", "%s hit no targets!" % ctx.get("phantasm_name", "Noble Phantasm"))
		fsm.push_action(GameAction.new(action.source_char, "Phantasm Cleanup", null, ctx))
		return
		
	_pay_phantasm_cost_and_announce(action.source_char, ctx)
	
	if not ctx.get("np_interrupt_checked", false):
		ctx["np_interrupt_checked"] = true
		ctx["interrupt_id"] = Globals.UUID.v4()
		var resume_act := GameAction.new(action.source_char, "Phantasm Targets Resolved", null, ctx)
		if fsm.try_open_interrupt_window("ON_ENEMY_NP_CAST", action.source_char, target_dics, ctx["interrupt_id"], resume_act):
			return
			
	if fsm.consume_interrupt_cancelled(str(ctx.get("interrupt_id", ""))):
		gui.rpc("show_info_label_with_text_rpc", Loc.t("MSG_NP_CANCELLED", {
			"caster": action.source_char.servant_name,
			"phantasm": ctx.get("phantasm_name", "Noble Phantasm")
		}))
		fsm.push_action(GameAction.new(action.source_char, "Phantasm Cleanup", null, ctx))
		return
		
	# Выполняем рывок Dash ТОЛЬКО после того, как окно прерываний пройдено
	var line_cells: Array = ctx.get("line_cells", [])
	if is_dash and not ctx.get("dash_moved", false) and not line_cells.is_empty():
		ctx["dash_moved"] = true
		var start_cell: int = int(ctx.get("start_cell_id", -1))
		var dest: int = field.find_nearest_free_cell(int(line_cells[-1]))
		if dest != -1 and start_cell != -1:
			field.move_char_info_from_cell_id1_to_cell_id2(action.source_char, start_cell, dest)
			
	if target_dics.is_empty():
		gui.rpc("add_battle_log_rpc", "%s hit no targets!" % ctx.get("phantasm_name", "Noble Phantasm"))
		fsm.push_action(GameAction.new(action.source_char, "Phantasm Cleanup", null, ctx))
		return
		
	fsm.request_input(
		action.source_char,
		InputRequest.Type.DICE_ROLL,
		{"label": Loc.t("PROMPT_ROLL_NP", {"phantasm": ctx.get("phantasm_name", "Noble Phantasm")}), "dice_action_type": "Attack"},
		"Phantasm Dice Rolled",
		ctx
	)

# ==========================================
# БРОСОК КУБА И ПОСТАНОВКА СЕРИИ АТАК В LIFO-СТЕК
# ==========================================



func handle_phantasm_dice_rolled(action: GameAction) -> void:
	var caster: CharInfo = action.source_char
	var ctx: Dictionary = action.net_data.duplicate(true)
	var rolled_dices: Dictionary = ctx.get("input_response", {}).get("dice_result", {})
	var cfg: Dictionary = ctx.get("phantasm_config", {})
	var target_dics: Array = ctx.get("target_dics", [])
	
	var sequence: Array[GameAction] = []
	
	# 1. Effect Before Attack (например, Def Down 2 у Хокусай)
	if cfg.has("Effect Before Attack"):
		var raw = cfg["Effect Before Attack"]
		var list: Array = raw if typeof(raw) == TYPE_ARRAY else [raw]
		for single_eff in list:
			sequence.append(GameAction.new(caster, "Execute Skill Effect", null, {
				"single_skill_effect": single_eff.duplicate(true),
				"custom_cast_dics": target_dics
			}))
			
	# 2. Атака по каждой цели через единый боевой конвейер Execute Attack
	for t_dic in target_dics:
		var target_ci: CharInfo = CharInfo.from_dictionary(t_dic)
		sequence.append(GameAction.new(caster, "Execute Attack", target_ci, {
			"attacker_char_dic": caster.to_dictionary(),
			"defender_char_dic": t_dic,
			"damage_type": Globals.DAMAGE_TYPE.PHANTASM,
			"consume_action_point": false,
			"is_counter_attack": false,
			"is_parry_retry": false,
			"parry_left": 0,
			"phantasm_config": cfg.duplicate(true),
			"attacker_dices": rolled_dices.duplicate(true)
		}))
		
	# 3. effect_after_attack (например, NP Charge у Грей, Def Down у Грей, NP Discharge у Summer BB)
	if cfg.has("effect_after_attack"):
		var raw = cfg["effect_after_attack"]
		var list: Array = raw if typeof(raw) == TYPE_ARRAY else [raw]
		for single_eff in list:
			sequence.append(GameAction.new(caster, "Execute Skill Effect", null, {
				"single_skill_effect": single_eff.duplicate(true),
				"custom_cast_dics": target_dics
			}))
			
	# 4. Очистка визуала линии атаки
	sequence.append(GameAction.new(caster, "Phantasm Cleanup", null, ctx))
	fsm.push_actions_in_order(sequence)

func handle_phantasm_cleanup(action: GameAction) -> void:
	var line_cells: Array = action.net_data.get("line_cells", [])
	if not line_cells.is_empty():
		field.rpc("rpc_set_line_attack_cells_visual", line_cells, false)

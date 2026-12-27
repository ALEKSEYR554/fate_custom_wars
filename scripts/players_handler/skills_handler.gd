extends Node

@onready var players_handler: Node3D = %players_handler
@onready var damage_calculation: Node = %damage_calculation
@onready var buffs_handler: Node = %buffs_handler
@onready var stats_handler: Node = %stats_handler
@onready var turns_handler: Node = %turns_handler
@onready var field: Node3D = %GameField
@onready var fsm: Node = %FSM
@onready var gui: CanvasLayer = %GUI

# ==========================================
# УТИЛИТЫ НАВЫКОВ И ВАЛЮТ (HP / NP)
# ==========================================

func _get_skill_cooldown_index(skill_id: int, class_skill_id: int = 0) -> int:
	if skill_id == 3:
		return 2 + class_skill_id
	return skill_id

func _get_skill_name_by_ids(skill_id: int, class_skill_id: int = 0) -> String:
	match skill_id:
		0: return "First Skill"
		1: return "Second Skill"
		2: return "Third Skill"
		3: return "Class Skill " + str(class_skill_id)
		_: return ""

func check_if_char_info_has_skill_currency(char_info: CharInfo, currency: String, amount: int) -> bool:
	if amount <= 0 or currency == "":
		return true
	var node = char_info.get_node()
	match currency.to_upper():
		"NP":
			return int(node.phantasm_charge) >= amount
		"HP":
			return int(node.hp) > amount # нельзя убить себя стоимостью навыка
		_:
			push_warning("SkillsHandler: unknown currency = ", currency)
			return false

func consume_skill_currency(char_info: CharInfo, currency: String, amount: int) -> void:
	if amount <= 0 or currency == "":
		return
	match currency.to_upper():
		"NP":
			buffs_handler.charge_np_for_char_info(char_info, -amount, "cost")
		"HP":
			damage_calculation.apply_damage_to_char_info(char_info, amount, false, null)
		_:
			push_warning("SkillsHandler: unknown currency to consume = ", currency)

func _format_cost_text(cost_dict: Dictionary) -> Dictionary:
	if cost_dict.is_empty():
		return Loc.t("COST_FREE")
	return Loc.t("COST_CURRENCY", {"amount": int(cost_dict.get("Amount", 0)), "currency": str(cost_dict.get("Currency", ""))})

## Рекурсивно заменяет строковый плейсхолдер (например "UNIQ_VALUE") на числовое значение внутри любого словаря/массива
func _replace_placeholder_recursive(data, placeholder: String, replacement_value):
	match typeof(data):
		TYPE_DICTIONARY:
			var out: Dictionary = {}
			for k in data.keys():
				out[k] = _replace_placeholder_recursive(data[k], placeholder, replacement_value)
			return out
		TYPE_ARRAY:
			var out: Array = []
			for item in data:
				out.append(_replace_placeholder_recursive(item, placeholder, replacement_value))
			return out
		TYPE_STRING:
			if data == placeholder:
				return replacement_value
			return data
		_:
			return data

# ==========================================
# ПРОВЕРКА И ЗАПУСК СКИЛЛА
# ==========================================

func _effect_contains_buff_name(effects: Array, target_buff_name: String) -> bool:
	for eff in effects:
		if typeof(eff) != TYPE_DICTIONARY or not eff.has("Buffs"):
			continue
		var buffs_raw = eff["Buffs"]
		var list: Array = buffs_raw if typeof(buffs_raw) == TYPE_ARRAY else [buffs_raw]
		for b in list:
			if typeof(b) == TYPE_DICTIONARY and str(b.get("Name", "")) == target_buff_name:
				return true
	return false

func check_if_char_info_can_use_skill(char_info: CharInfo, skill_id: int, class_skill_id: int = 0) -> bool:
	if char_info == null or not char_info.is_valid():
		return false
	var node = char_info.get_node()
	
	if not node.skills_enabled:
		NetworkManager.safe_rpc_to_char(gui, char_info, "show_info_label_with_text_rpc", [Loc.t("MSG_NO_SKILLS_UNIT")])
		return false
	
	if node.summon_check and int(node.game_stats.get("skill_used_this_turn", 0)) >= 1:
		NetworkManager.safe_rpc_to_char(gui, char_info, "show_info_label_with_text_rpc", [Loc.t("MSG_MAX_SKILLS_TURN")])
		return false
	
	var immob_reason: String = buffs_handler.get_immobilizing_buff_reason(char_info)
	if immob_reason != "":
		NetworkManager.safe_rpc_to_char(gui, char_info, "show_info_label_with_text_rpc", [Loc.t("MSG_IMMOBILIZED", {"reason": immob_reason})])
		return false
	
	var skill_name: String = _get_skill_name_by_ids(skill_id, class_skill_id)
	if skill_name == "" or not node.skills.has(skill_name):
		push_warning("SkillsHandler: skill not found: ", skill_name)
		return false
	var skill_info: Dictionary = node.skills[skill_name]
	
	# Для Weapon Change с free_unequip разрешаем открыть выбор оружия даже на КД (чтобы снять оружие)
	var is_free_unequip_weapon: bool = (skill_info.get("Type", "") == "Weapon Change" and skill_info.get("free_unequip", false))
	
	var cd_idx: int = _get_skill_cooldown_index(skill_id, class_skill_id)
	if cd_idx < 0 or cd_idx >= node.skill_cooldowns.size():
		push_warning("SkillsHandler: invalid cooldown index ", cd_idx)
		return false
	var cd_val = node.skill_cooldowns[cd_idx]
	if not is_free_unequip_weapon and (is_nan(cd_val) or cd_val > 0):
		NetworkManager.safe_rpc_to_char(gui, char_info, "show_info_label_with_text_rpc", [Loc.t("MSG_SKILL_ON_CD", {"cooldown": str(cd_val)})])
		return false
		
	if skill_info.get("Consume Action", true) and turns_handler.get_action_points(char_info.pu_id) < 1:
		NetworkManager.safe_rpc_to_char(gui, char_info, "show_info_label_with_text_rpc", [Loc.t("MSG_NO_AP_SKILL")])
		return false
		
	if not buffs_handler.char_info_has_active_buff(char_info, "Skill Seal").is_empty():
		NetworkManager.safe_rpc_to_char(gui, char_info, "show_info_label_with_text_rpc", [Loc.t("MSG_SKILLS_SEALED")])
		return false
		
	var max_skills_buff: Dictionary = buffs_handler.char_info_has_active_buff(char_info, "Maximum Skills Per Turn")
	if not max_skills_buff.is_empty():
		if node.game_stats.get("skill_used_this_turn", 0) >= int(max_skills_buff.get("Power", 1)):
			NetworkManager.safe_rpc_to_char(gui, char_info, "show_info_label_with_text_rpc", [Loc.t("MSG_MAX_SKILLS_TURN")])
			return false
	
	var max_skills_total: Dictionary = buffs_handler.char_info_has_active_buff(char_info, "Maximum Skills Total")
	if not max_skills_total.is_empty() and int(max_skills_total.get("Power", 0)) <= 0:
		NetworkManager.safe_rpc_to_char(gui, char_info, "show_info_label_with_text_rpc", [Loc.t("MSG_MAX_SKILLS_TOTAL")])
		return false
	
	if skill_info.has("Cost"):
		var curr: String = str(skill_info["Cost"].get("Currency", ""))
		var amt: int = int(skill_info["Cost"].get("Amount", 0))
		if not check_if_char_info_has_skill_currency(char_info, curr, amt):
			NetworkManager.safe_rpc_to_char(gui, char_info, "show_info_label_with_text_rpc", [Loc.t("MSG_NO_CURRENCY", {"currency": curr, "amount": amt})])
			return false
			
	var effs: Array = skill_info.get("Effect", [])
	var me_buff: Dictionary = _find_buff_in_effects(effs, "Madness Enhancement")
	if not me_buff.is_empty():
		if not buffs_handler.can_char_info_use_madness_enhancement(char_info, me_buff):
			NetworkManager.safe_rpc_to_char(gui, char_info, "show_info_label_with_text_rpc", [Loc.t("MSG_ME_CONDITIONS")])
			return false
			
	if _effect_contains_buff_name(effs, "Field Creation"):
		var cur_cell: int = field.get_current_cell_id_for_char_info(char_info)
		if cur_cell == -1 or not field.cell_preference.get(cur_cell, {}).is_empty():
			NetworkManager.safe_rpc_to_char(gui, char_info, "show_info_label_with_text_rpc", [Loc.t("MSG_TERRITORY_OCCUPIED")])
			return false
	
	var pot_buff: Dictionary = _find_buff_in_effects(effs, "Potion creation")
	if not pot_buff.is_empty():
		var max_potions: int = int(pot_buff.get("Max Limit", 2))
		if node.items_owned.size() >= max_potions:
			NetworkManager.safe_rpc_to_char(gui, char_info, "show_info_label_with_text_rpc", [Loc.t("MSG_POTION_LIMIT", {"limit": max_potions})])
			return false
	
	if _effect_contains_buff_name(effs, "Faceless Moon") and node.last_rolled_dice.is_empty():
		NetworkManager.safe_rpc_to_char(gui, char_info, "show_info_label_with_text_rpc", [Loc.t("MSG_NO_PREV_ROLL")])
		return false
		
	var has_choose_buff: bool = false
	var any_effect_has_targets: bool = false
	for eff in effs:
		if typeof(eff) != TYPE_DICTIONARY:
			continue
		if eff.has("Choose Buff"):
			has_choose_buff = true
			break
		var cands: Array = _collect_cast_candidates(
			char_info, str(eff.get("Cast", "Self")).to_lower(), int(eff.get("Cast Range", 1)), []
		)
		cands = ConditionEvaluator.filter_char_infos_by_cast_condition(cands, eff.get("Cast Condition", {}), players_handler)
		if not cands.is_empty():
			any_effect_has_targets = true
			break
	if not has_choose_buff and not effs.is_empty() and not any_effect_has_targets:
		NetworkManager.safe_rpc_to_char(gui, char_info, "show_info_label_with_text_rpc", [Loc.t("MSG_NO_SKILL_TARGETS")])
		return false
	
	# Проверка Choose Buff до списания ОД и КД
	for eff in effs:
		if typeof(eff) == TYPE_DICTIONARY and eff.has("Choose Buff"):
			var choose_dict: Dictionary = eff["Choose Buff"]
			var any_affordable: bool = false
			for opt in choose_dict.values():
				if typeof(opt) != TYPE_DICTIONARY:
					continue
				var opt_cost: Dictionary = opt.get("Cost", {})
				if opt_cost.is_empty() or check_if_char_info_has_skill_currency(
					char_info, str(opt_cost.get("Currency", "")), int(opt_cost.get("Amount", 0))
				):
					any_affordable = true
					break
			if not any_affordable:
				NetworkManager.safe_rpc_to_char(gui, char_info, "show_info_label_with_text_rpc", [Loc.t("MSG_NO_OPTION_RESOURCES")])
				return false
				
	return true


func char_info_requested_skill_id_usage(action: GameAction) -> void:
	var source_char_info: CharInfo = action.source_char
	var skill_id: int = int(action.net_data.get("skill_id", -1))
	var class_skill_id: int = int(action.net_data.get("class_skill_id", 0))
	if check_if_char_info_can_use_skill(source_char_info, skill_id, class_skill_id):
		use_skill_id_for_char_info_from_action(action)

func use_skill_id_for_char_info_from_action(action: GameAction) -> void:
	var source_char_info: CharInfo = action.source_char
	var node = source_char_info.get_node()
	var skill_id: int = int(action.net_data.get("skill_id", -1))
	var class_skill_id: int = int(action.net_data.get("class_skill_id", 0))
	var skill_name: String = _get_skill_name_by_ids(skill_id, class_skill_id)
	var skill_info: Dictionary = node.skills.get(skill_name, {})
	if skill_info.is_empty():
		return
		
	# Особый тип навыка: Смена оружия (как у Грей)
	if skill_info.get("Type", "") == "Weapon Change":
		_start_weapon_change_choice(source_char_info, skill_id, class_skill_id, skill_name, skill_info)
		return
		
	var skill_effects: Array = skill_info.get("Effect", []).duplicate(true)
	if skill_effects.is_empty():
		push_warning("SkillsHandler: empty Effect for ", skill_name)
		return
		
	if skill_info.has("Cost"):
		consume_skill_currency(source_char_info, str(skill_info["Cost"].get("Currency", "")), int(skill_info["Cost"].get("Amount", 0)))
		
	if skill_info.get("Consume Action", true):
		turns_handler.consume_action_point(source_char_info.pu_id, 1, "skill:" + skill_name)
		
	var cd_idx: int = _get_skill_cooldown_index(skill_id, class_skill_id)
	var cooldown_val = NAN if (node.summon_check and node.one_time_skills) else skill_info.get("Cooldown", 0)
	node.skill_cooldowns[cd_idx] = cooldown_val
	node.add_game_stat("skill_used_this_turn", 1)
	node.add_game_stat("total_skill_used", 1)
	
	if _find_buff_in_effects(skill_effects, "Madness Enhancement").is_empty():
		_consume_skill_limit_after_cast(source_char_info)
	
	Globals.record_event("skill", {"uid": source_char_info.get_uniq_id(), "skill": skill_name})
	gui.rpc("add_battle_log_rpc", "%s used %s" % [source_char_info.servant_name, skill_name])
	gui.rpc("show_info_label_with_text_rpc", Loc.t("MSG_USED_SKILL", {"servant": source_char_info.servant_name, "skill": skill_name}))
	NetworkManager.safe_rpc_to_char(gui, source_char_info, "hide_all_windows_from_server")
	players_handler.broadcast_unit_state(source_char_info)
	
	var usage_id: String = Globals.UUID.v4()
	var actions_to_push: Array[GameAction] = []
	for single_effect in skill_effects:
		actions_to_push.append(GameAction.new(
			source_char_info,
			"Execute Skill Effect",
			null,
			{
				"skill_usage_id": usage_id,
				"single_skill_effect": single_effect
			}
		))
	fsm.push_actions_in_order(actions_to_push)

# ==========================================
# СМЕНА ОРУЖИЯ (Weapon Change — Грей и любые кастомные слуги)
# ==========================================

func _start_weapon_change_choice(char_info: CharInfo, skill_id: int, class_skill_id: int, skill_name: String, skill_info: Dictionary) -> void:
	var node = char_info.get_node()
	var weapons: Dictionary = skill_info.get("weapons", {})
	if weapons.is_empty():
		return
		
	var base_weapon_name: String = weapons.keys()[0]
	var cd_idx: int = _get_skill_cooldown_index(skill_id, class_skill_id)
	var on_cd: bool = is_nan(node.skill_cooldowns[cd_idx]) or node.skill_cooldowns[cd_idx] > 0
	var free_unequip: bool = skill_info.get("free_unequip", false)
	
	var choices: Array = []
	for weapon_name in weapons.keys():
		var w_info: Dictionary = weapons[weapon_name]
		var is_base: bool = (weapon_name == base_weapon_name)
		var is_current: bool = (weapon_name == node.current_weapon)
		var can_pick: bool = (not is_current) and ((not on_cd) or (free_unequip and is_base))
		var cost_txt: Dictionary = Loc.t("COST_EQUIPPED") if is_current else (Loc.t("COST_FREE_UNEQUIP") if (free_unequip and is_base) else Loc.t("COST_COOLDOWN", {"cooldown": str(skill_info.get("Cooldown", 0))}))
		choices.append({
			"id": weapon_name,
			"title": weapon_name,
			"description": w_info.get("Description", ""),
			"cost_text": cost_txt,
			"can_use": can_pick
		})
		
	fsm.request_input(
		char_info,
		InputRequest.Type.CHOICE_LIST,
		{
			"choices": choices,
			"menu_id": "weapon_change",
		},
		"Skill Weapon Selected",
		{
			"skill_id": skill_id,
			"class_skill_id": class_skill_id,
			"skill_name": skill_name
		},
		true
	)

func handle_weapon_selected(action: GameAction) -> void:
	var char_info: CharInfo = action.source_char
	var node = char_info.get_node()
	var weapon_name: String = str(action.net_data.get("input_response", {}).get("choice_id", ""))
	var skill_name: String = str(action.net_data.get("skill_name", ""))
	var skill_id: int = int(action.net_data.get("skill_id", 3))
	var class_skill_id: int = int(action.net_data.get("class_skill_id", 1))
	
	var skill_info: Dictionary = node.skills.get(skill_name, {})
	var weapons: Dictionary = skill_info.get("weapons", {})
	if not weapons.has(weapon_name):
		return
	
	var base_weapon_name: String = weapons.keys()[0]
	var is_base: bool = (weapon_name == base_weapon_name)
	var cd_idx: int = _get_skill_cooldown_index(skill_id, class_skill_id)
	var on_cd: bool = is_nan(node.skill_cooldowns[cd_idx]) or node.skill_cooldowns[cd_idx] > 0
	var free_unequip: bool = skill_info.get("free_unequip", false)
	
	if weapon_name == node.current_weapon:
		return
	if on_cd and not (free_unequip and is_base):
		NetworkManager.safe_rpc_to_char(gui, char_info, "show_info_label_with_text_rpc", [Loc.t("MSG_SKILL_ON_CD", {"cooldown": str(node.skill_cooldowns[cd_idx])})])
		return
	if skill_info.get("Consume Action", true) and turns_handler.get_action_points(char_info.pu_id) < 1:
		NetworkManager.safe_rpc_to_char(gui, char_info, "show_info_label_with_text_rpc", [Loc.t("MSG_NO_AP_SKILL")])
		return
		
	var old_weapon_name: String = node.current_weapon
	if old_weapon_name != "" and weapons.has(old_weapon_name):
		var old_w: Dictionary = weapons[old_weapon_name]
		if old_w.has("Buff"):
			var old_uid: String = players_handler.get_uniq_string_from_object(old_w)
			buffs_handler.remove_buffs_by_group_uniq_id(char_info, old_uid)
			
	var new_w: Dictionary = weapons[weapon_name]
	node.current_weapon = weapon_name
	node.attack_range = int(new_w.get("Range", node.attack_range))
	node.attack_power = int(new_w.get("Damage", node.attack_power))
	
	# Ограничение "1 удар за ход" (например, Молот Грей)
	buffs_handler.remove_buff_by_name(char_info, "Maximum Hits Per Turn", true, true)
	if new_w.get("Is One Hit Per Turn", false):
		node.buffs.append({"Name": "Maximum Hits Per Turn", "Type": "Passive", "Power": 1})
		
	# Баффы нового оружия
	if new_w.has("Buff"):
		var w_buffs = new_w["Buff"].duplicate(true)
		if typeof(w_buffs) != TYPE_ARRAY:
			w_buffs = [w_buffs]
		var new_uid: String = players_handler.get_uniq_string_from_object(new_w)
		for b in w_buffs:
			b["group_uniq_id"] = new_uid
			node.buffs.append(b)
			
	# Смена 3D-спрайта (ищем sprite_stage_<asc>_<weapon>.png, fallback на базовый sprite_stage_<asc>.png)
	var asc: int = max(1, int(node.ascension_stage)) if node.ascension_stage != null else 1
	var costume_suffix: String = ("_costume_" + str(node.costume_stage)) if (node.costume_stage != null and int(node.costume_stage) > 0) else ""
	var weapon_sprite_path: String = "%s/sprite_stage_%d_%s.png" % [node.servant_name, asc, weapon_name.to_lower()]
	var base_sprite_path: String = "%s/sprite_stage_%d%s.png" % [node.servant_name, asc, costume_suffix]
	if Globals._servant_file_exists(Globals.servants_folder + weapon_sprite_path):
		players_handler.rpc("change_char_info_sprite_from_local_path_rpc", char_info.to_dictionary(), weapon_sprite_path)
	elif weapon_name == base_weapon_name and Globals._servant_file_exists(Globals.servants_folder + base_sprite_path):
		players_handler.rpc("change_char_info_sprite_from_local_path_rpc", char_info.to_dictionary(), base_sprite_path)
		
	# Кулдаун и ОД
	var set_cd: bool = not (skill_info.get("free_unequip", false) and weapon_name == base_weapon_name)
	if set_cd:
		node.skill_cooldowns[cd_idx] = skill_info.get("Cooldown", 0)
	if skill_info.get("Consume Action", true):
		turns_handler.consume_action_point(char_info.pu_id, 1, "weapon_change:" + weapon_name)
	node.add_game_stat("skill_used_this_turn", 1)
	node.add_game_stat("total_skill_used", 1)
	_consume_skill_limit_after_cast(char_info)
	
	gui.rpc("add_battle_log_rpc", "%s switched weapon to %s (DMG: %d, Range: %d)" % [
		char_info.servant_name, weapon_name, node.attack_power, node.attack_range
	])
	gui.rpc("show_info_label_with_text_rpc", 
		Loc.t("MSG_SWITCHED_WEAPON", 
		{"servant": char_info.servant_name, "weapon": weapon_name})
	)
	players_handler.broadcast_unit_state(char_info)

# ==========================================
# УНИВЕРСАЛЬНЫЙ КОНВЕЙЕР ЭФФЕКТА (Effect Pipeline)
# ==========================================

func execute_single_skill_effect(action: GameAction) -> void:
	var source_char: CharInfo = action.source_char
	var ctx: Dictionary = action.net_data.duplicate(true)
	if source_char == null or not source_char.is_valid():
		return
	if source_char.get_node().total_dead and not bool(ctx.get("allow_dead_caster", false)):
		return
	var single_effect: Dictionary = ctx.get("single_skill_effect", {})
	if single_effect.is_empty():
		return
		
	# 1. Проверка и списание стоимости эффекта (Cost)
	if single_effect.has("Cost") and not ctx.get("cost_paid", false):
		var curr: String = str(single_effect["Cost"].get("Currency", ""))
		var amt: int = int(single_effect["Cost"].get("Amount", 0))
		if not check_if_char_info_has_skill_currency(source_char, curr, amt):
			NetworkManager.safe_rpc_to_char(gui, source_char, "show_info_label_with_text_rpc", [Loc.t("MSG_NO_CURRENCY", {"currency": curr, "amount": amt})])
			return
		consume_skill_currency(source_char, curr, amt)
		ctx["cost_paid"] = true
		
	# 2. Выбор варианта из Choose Buff (например, Хокусай / Медб)
	if single_effect.has("Choose Buff"):
		var choose_dict: Dictionary = single_effect["Choose Buff"]
		var any_affordable: bool = false
		var choices: Array = []
		for opt_key in choose_dict.keys():
			var opt: Dictionary = choose_dict[opt_key]
			var opt_cost: Dictionary = opt.get("Cost", {})
			var can_afford: bool = true
			if not opt_cost.is_empty():
				can_afford = check_if_char_info_has_skill_currency(
					source_char, str(opt_cost.get("Currency", "")), int(opt_cost.get("Amount", 0))
				)
			if can_afford:
				any_affordable = true
			choices.append({
				"id": opt_key,
				"title": opt_key,
				"description": opt.get("Description", ""),
				"cost_text": _format_cost_text(opt_cost),
				"can_use": can_afford
			})
		if not any_affordable:
			NetworkManager.safe_rpc_to_char(gui, source_char, "show_info_label_with_text_rpc", [Loc.t("MSG_NO_OPTION_RESOURCES")])
			return
		fsm.request_input(
			source_char,
			InputRequest.Type.CHOICE_LIST,
			{"choices": choices},
			"Skill Choose Buff Selected",
			ctx,
			false
		)
		return
		
	# 3. Замена значения результатом броска куба (Replace Value With Dice Result)
	var replace_rules: Array = single_effect.get("Replace Value With Dice Result", [])
	if not replace_rules.is_empty():
		var rule: Dictionary = replace_rules[0]
		var remaining_rules: Array = replace_rules.slice(1)
		single_effect["Replace Value With Dice Result"] = remaining_rules
		ctx["single_skill_effect"] = single_effect
		ctx["active_replace_rule"] = rule
		
		var prompt_label: Variant = rule.get("Description", Loc.t("PROMPT_ROLL_SKILL"))
		fsm.request_input(
			source_char,
			InputRequest.Type.DICE_ROLL,
			{"label": prompt_label, "dice_action_type": "Skill"},
			"Skill Replace Dice Rolled",
			ctx
		)
		return
		
	# 4. Разрешение целей (TargetResolver)
	if not ctx.has("resolved_target_dics"):
		var cast_str: String = str(single_effect.get("Cast", "Self")).to_lower()
		var cast_range: int = int(single_effect.get("Cast Range", 1))
		var cast_condition: Dictionary = single_effect.get("Cast Condition", {})
		var custom_cast_dics: Array = ctx.get("custom_cast_dics", [])
		
		var interactive_casts: Array[String] = [
			"single allie", "single ally",
			"single allie in range", "single ally in range",
			"single enemie", "single enemy",
			"single enemie in range", "single enemy in range",
			"single in range"
		]
		
		var candidates: Array = _collect_cast_candidates(source_char, cast_str, cast_range, custom_cast_dics, bool(ctx.get("allow_dead_targets", false)))
		candidates = ConditionEvaluator.filter_char_infos_by_cast_condition(candidates, cast_condition, players_handler)
		
		if candidates.is_empty():
			gui.rpc("add_battle_log_rpc", "Skill effect skipped: no valid targets for '%s'" % cast_str)
			return
			
		if cast_str in interactive_casts:
			var cand_dics: Array = []
			for c: CharInfo in candidates:
				cand_dics.append(c.to_dictionary())
			fsm.request_input(
				source_char,
				InputRequest.Type.CHAR_SELECT,
				{"char_info_dics": cand_dics},
				"Skill Target Selected",
				ctx,
				false
			)
			return
		else:
			var resolved_dics: Array = []
			for c: CharInfo in candidates:
				resolved_dics.append(c.to_dictionary())
			ctx["resolved_target_dics"] = resolved_dics
			
	# 5. Применение списка Buffs по одному в стеке (LIFO)
	var buffs_raw = single_effect.get("Buffs", [])
	var buffs_list: Array = buffs_raw if typeof(buffs_raw) == TYPE_ARRAY else [buffs_raw]
	var buff_actions: Array[GameAction] = []
	for buff_dict in buffs_list:
		if typeof(buff_dict) == TYPE_DICTIONARY:
			buff_actions.append(GameAction.new(
				source_char,
				"Execute Single Buff Entry",
				null,
				{
					"buff_dict": buff_dict,
					"target_dics": ctx["resolved_target_dics"]
				}
			))
	if not buff_actions.is_empty():
		fsm.push_actions_in_order(buff_actions)

func _is_hidden_from_caster(candidate: CharInfo, caster: CharInfo) -> bool:
	if candidate.equals(caster):
		return false
	return not buffs_handler.char_info_has_active_buff(candidate, "Presence Concealment").is_empty()

func _collect_cast_candidates(source_char: CharInfo, cast_str: String, cast_range: int, custom_cast_dics: Array, allow_dead_targets: bool = false) -> Array:
	match cast_str:
		"self":
			return [source_char]
		"all allies", "single allie", "single ally":
			return players_handler.get_allies_char_infos(source_char)
		"all allies except self":
			return players_handler.get_allies_char_infos(source_char).filter(func(c): return not c.equals(source_char))
		"all allies in range", "single allie in range", "single ally in range":
			return players_handler.get_allies_in_range(source_char, cast_range, true)
		"all allies in range except self":
			return players_handler.get_allies_in_range(source_char, cast_range, false)
		"all enemies", "single enemie", "single enemy":
			return players_handler.get_enemies_char_infos(source_char).filter(func(c): return not _is_hidden_from_caster(c, source_char))
		"all enemies in range", "single enemie in range", "single enemy in range":
			return players_handler.get_enemies_in_range(source_char, cast_range)
		"everyone":
			return players_handler.get_all_char_infos().filter(
				func(c): return c.is_valid() and not c.get_node().total_dead and not _is_hidden_from_caster(c, source_char)
			)
		"everyone in range", "single in range":
			return players_handler.get_char_infos_in_range(source_char, cast_range, true)
		"trigger initiator", "phantasm attacked", "targets":
			var out: Array = []
			for dic in custom_cast_dics:
				var ci = CharInfo.from_dictionary(dic)
				if ci != null and ci.is_valid() and (allow_dead_targets or not ci.get_node().total_dead) and not _is_hidden_from_caster(ci, source_char):
					out.append(ci)
			return out
		_:
			push_warning("SkillsHandler: unknown Cast = '", cast_str, "'")
			return []

func handle_choose_buff_selected(action: GameAction) -> void:
	var ctx: Dictionary = action.net_data.duplicate(true)
	var chosen_key: String = str(ctx.get("input_response", {}).get("choice_id", ""))
	var choose_dict: Dictionary = ctx.get("single_skill_effect", {}).get("Choose Buff", {})
	if not choose_dict.has(chosen_key):
		return
	var chosen_effect: Dictionary = choose_dict[chosen_key].duplicate(true)
	fsm.push_action(GameAction.new(
		action.source_char,
		"Execute Skill Effect",
		null,
		{
			"single_skill_effect": chosen_effect,
			"custom_cast_dics": ctx.get("custom_cast_dics", [])
		}
	))

func handle_replace_dice_rolled(action: GameAction) -> void:
	var ctx: Dictionary = action.net_data.duplicate(true)
	var dice_result: Dictionary = ctx.get("input_response", {}).get("dice_result", {})
	var rule: Dictionary = ctx.get("active_replace_rule", {})
	ctx.erase("input_response")
	ctx.erase("active_replace_rule")
	
	var dice_name: String = str(rule.get("Dice Name", "main_dice"))
	var placeholder: String = str(rule.get("What To Replace", ""))
	var value: float = float(dice_result.get(dice_name, dice_result.get("main_dice", 1)))
	
	for calc in rule.get("Calculations", []):
		var op: String = str(calc.get("Operation", ""))
		var arg: float = float(calc.get("Value", 0))
		match op:
			"Add": value += arg
			"Substract", "Subtract": value -= arg
			"Multiply": value *= arg
			"Divide":
				if arg != 0.0:
					value = floor(value / arg)
					
	var min_val: float = float(rule.get("Limit Minimum Value", 0))
	var max_val: float = float(rule.get("Limit Maximum Value", 100))
	var final_val: int = int(clamp(value, min_val, max_val))
	
	if placeholder != "":
		ctx["single_skill_effect"] = _replace_placeholder_recursive(ctx["single_skill_effect"], placeholder, final_val)
		gui.rpc("add_battle_log_rpc", "%s rolled %s -> value set to %d" % [action.source_char.servant_name, dice_name, final_val])
		
	fsm.push_action(GameAction.new(action.source_char, "Execute Skill Effect", null, ctx))

func handle_skill_target_selected(action: GameAction) -> void:
	var ctx: Dictionary = action.net_data.duplicate(true)
	var chosen_dic: Dictionary = ctx.get("input_response", {}).get("char_info_dic", {})
	ctx.erase("input_response")
	if chosen_dic.is_empty():
		return
	ctx["resolved_target_dics"] = [chosen_dic]
	fsm.push_action(GameAction.new(action.source_char, "Execute Skill Effect", null, ctx))

# ==========================================
# ОБРАБОТЧИК ОТДЕЛЬНЫХ БАФФОВ И СПЕЦ-ЭФФЕКТОВ
# ==========================================

func execute_single_buff_entry(action: GameAction) -> void:
	var source_char: CharInfo = action.source_char
	var buff_dict: Dictionary = action.net_data.get("buff_dict", {})
	var target_dics: Array = action.net_data.get("target_dics", [])
	var buff_name: String = str(buff_dict.get("Name", ""))
	
	match buff_name:
		"Roll dice for effect":
			_start_roll_dice_for_effect(source_char, buff_dict, target_dics)
		"Potion creation":
			_start_potion_creation(source_char, buff_dict)
		"Appearance Change":
			_start_appearance_change(source_char, buff_dict)
		"Attacking Phantasm Absorb":
			_apply_attacking_phantasm_absorb(source_char, target_dics)
		"Summon":
			_start_summon(source_char, buff_dict)
		"Field Change":
			_apply_field_change(source_char, buff_dict)
		"Field Creation":
			_start_field_creation(source_char, buff_dict)
		"Field Manipulation":
			_start_field_manipulation(source_char, buff_dict)
		"Create New Field Cell":
			_start_create_new_field_cell(source_char, buff_dict)
		"Presence Concealment":
			_apply_presence_concealment(source_char, buff_dict)
		"Instant-Kill":
			_start_instant_kill(source_char, buff_dict, target_dics)
		_:
			for dic in target_dics:
				var target_ci: CharInfo = CharInfo.from_dictionary(dic)
				if target_ci != null and target_ci.is_valid():
					buffs_handler.apply_buff_to_char_info(target_ci, buff_dict, source_char)

# --- Roll dice for effect ---
func _start_roll_dice_for_effect(caster: CharInfo, buff_dict: Dictionary, target_dics: Array, reroll_count: int = 0) -> void:
	fsm.request_input(
		caster,
		InputRequest.Type.DICE_ROLL,
		{"label": Loc.t("PROMPT_ROLL_DEBUFF_APPLY"), "dice_action_type": "Skill"},
		"Skill Roll Dice Effect Attacker Rolled",
		{"buff_dict": buff_dict, "target_dics": target_dics, "reroll_count": reroll_count}
	)

func handle_roll_dice_effect_attacker_rolled(action: GameAction) -> void:
	var attacker_dices: Dictionary = action.net_data.get("input_response", {}).get("dice_result", {})
	var buff_dict: Dictionary = action.net_data.get("buff_dict", {})
	var target_dics: Array = action.net_data.get("target_dics", [])
	var reroll_count: int = int(action.net_data.get("reroll_count", 0))
	
	var steps: Array[GameAction] = []
	for t_dic in target_dics:
		steps.append(GameAction.new(
			action.source_char,
			"Skill Roll Dice Effect Defender Step",
			CharInfo.from_dictionary(t_dic),
			{
				"caster_dic": action.source_char.to_dictionary(),
				"target_dic": t_dic,
				"attacker_dices": attacker_dices,
				"buff_dict": buff_dict,
				"reroll_count": reroll_count
			}
		))
	fsm.push_actions_in_order(steps)

func handle_roll_dice_effect_defender_step(action: GameAction) -> void:
	var target_ci: CharInfo = CharInfo.from_dictionary(action.net_data["target_dic"])
	if target_ci == null or not target_ci.is_valid() or target_ci.get_node().total_dead:
		return
	var atk_roll: int = int(action.net_data["attacker_dices"].get("main_dice", 1))
	fsm.request_input(
		target_ci,
		InputRequest.Type.DICE_ROLL,
		{"label": Loc.t("PROMPT_ROLL_RESIST_DEBUFF", {"roll": atk_roll}), "dice_action_type": "Resist"},
		"Skill Roll Dice Effect Defender Rolled",
		action.net_data.duplicate(true)
	)

func handle_roll_dice_effect_defender_rolled(action: GameAction) -> void:
	var ctx: Dictionary = action.net_data.duplicate(true)
	var def_dices: Dictionary = ctx.get("input_response", {}).get("dice_result", {})
	var atk_dices: Dictionary = ctx.get("attacker_dices", {})
	var def_roll: int = int(def_dices.get("main_dice", 1))
	var atk_roll: int = int(atk_dices.get("main_dice", 1))
	var target_ci: CharInfo = CharInfo.from_dictionary(ctx["target_dic"])
	var caster_ci: CharInfo = CharInfo.from_dictionary(ctx["caster_dic"])
	var reroll_count: int = int(ctx.get("reroll_count", 0))
	
	if def_roll > atk_roll or def_roll == 6:
		gui.rpc("add_battle_log_rpc", "%s resisted bad status (%d vs %d)" % [target_ci.servant_name, def_roll, atk_roll])
	elif def_roll == atk_roll:
		var both_locked: bool = bool(atk_dices.get("is_locked", false)) and bool(def_dices.get("is_locked", false))
		if both_locked or reroll_count >= 10:
			gui.rpc("add_battle_log_rpc", "Tie (%d vs %d) on locked dice — status effect cancelled!" % [def_roll, atk_roll])
		else:
			gui.rpc("add_battle_log_rpc", "Tie (%d vs %d) — rerolling for status!" % [def_roll, atk_roll])
			_start_roll_dice_for_effect(caster_ci, ctx["buff_dict"], [ctx["target_dic"]], reroll_count + 1)
	else:
		gui.rpc("add_battle_log_rpc", "%s failed resist (%d vs %d) — applying debuff!" % [target_ci.servant_name, def_roll, atk_roll])
		var to_add = ctx["buff_dict"].get("Buff To Add", [])
		var list: Array = to_add if typeof(to_add) == TYPE_ARRAY else [to_add]
		for b in list:
			if typeof(b) == TYPE_DICTIONARY:
				buffs_handler.apply_buff_to_char_info(target_ci, b, caster_ci)

# --- Potion creation ---
func _start_potion_creation(caster: CharInfo, buff_dict: Dictionary) -> void:
	var max_potions: int = int(buff_dict.get("Max Limit", 2))
	if caster.get_node().items_owned.size() >= max_potions:
		NetworkManager.safe_rpc_to_char(gui, caster, "show_info_label_with_text_rpc", [Loc.t("MSG_POTION_LIMIT", {"limit": max_potions})])
		return
	var potions: Dictionary = buff_dict.get("Potions", {})
	if potions.is_empty():
		return
	var choices: Array = []
	for p_name in potions.keys():
		var p_info: Dictionary = potions[p_name]
		choices.append({
			"id": p_name,
			"title": p_name,
			"description": p_info.get("Description", ""),
			"cost_text": "COST_CRAFT_ITEM",
			"can_use": true
		})
	fsm.request_input(caster, InputRequest.Type.CHOICE_LIST, {"choices": choices}, "Skill Potion Created", {"potions": potions}, false)

func handle_potion_created(action: GameAction) -> void:
	var p_name: String = str(action.net_data.get("input_response", {}).get("choice_id", ""))
	var potions: Dictionary = action.net_data.get("potions", {})
	if not potions.has(p_name):
		return
	var node = action.source_char.get_node()
	var final_name: String = p_name
	var idx: int = 1
	while node.items_owned.has(final_name):
		final_name = p_name + " " + str(idx)
		idx += 1
	node.items_owned[final_name] = potions[p_name].duplicate(true)
	gui.rpc("add_battle_log_rpc", "%s created item: %s" % [node.name, final_name])
	players_handler.broadcast_unit_state(action.source_char)

# --- Appearance Change ---
func _start_appearance_change(caster: CharInfo, buff_dict: Dictionary) -> void:
	var choices: Array = []
	for ch in Globals.characters:
		for asc in ch.get("ascensions", []):
			for local_path in asc:
				choices.append({
					"id": local_path,
					"title": local_path,
					"description": "Change appearance to: " + local_path,
					"cost_text": "",
					"can_use": true
				})
	if choices.is_empty():
		return
	fsm.request_input(caster, InputRequest.Type.CHOICE_LIST, {"choices": choices}, "Skill Appearance Selected", {"buff_dict": buff_dict.duplicate(true)}, true)

func handle_appearance_selected(action: GameAction) -> void:
	var chosen_path: String = str(action.net_data.get("input_response", {}).get("choice_id", ""))
	if chosen_path == "":
		return
	var node = action.source_char.get_node()
	var orig_path: String = node.image_path
	
	# Если уже активен Appearance Change — сохраняем САМЫЙ первый оригинальный спрайт и обновляем бафф
	for i in range(node.buffs.size() - 1, -1, -1):
		if node.buffs[i].get("Name", "") == "Appearance Change":
			if node.buffs[i].has("Original Image Path"):
				orig_path = str(node.buffs[i]["Original Image Path"])
			node.buffs.remove_at(i)
			
	var buff_dict: Dictionary = action.net_data.get("buff_dict", {}).duplicate(true)
	if buff_dict.has("Duration"):
		buff_dict["Type"] = "Status"
		buff_dict["Original Image Path"] = orig_path
		node.buffs.append(buff_dict)
		players_handler.broadcast_unit_state(action.source_char)
		
	players_handler.rpc("change_char_info_sprite_from_local_path_rpc", action.source_char.to_dictionary(), chosen_path)
	gui.rpc("add_battle_log_rpc", "%s changed appearance!" % action.source_char.servant_name)

# --- Attacking Phantasm Absorb ---
func _apply_attacking_phantasm_absorb(caster: CharInfo, target_dics: Array) -> void:
	var absorbed: Dictionary = {}
	for dic in target_dics:
		var t_ci: CharInfo = CharInfo.from_dictionary(dic)
		if t_ci == null or not t_ci.is_valid():
			continue
		var t_node = t_ci.get_node()
		if t_node.phantasms != null:
			for p_name in t_node.phantasms.keys():
				absorbed["%s's %s" % [t_node.name, p_name]] = t_node.phantasms[p_name].duplicate(true)
	if not absorbed.is_empty():
		players_handler.rpc("sync_char_info_phantasms_rpc", caster.to_dictionary(), absorbed)
		gui.rpc("add_battle_log_rpc", "%s absorbed phantasms: %s" % [caster.servant_name, ", ".join(absorbed.keys())])

# --- Pull Enemy (Бумеранг Грей) ---
func handle_pull_enemy_requested(action: GameAction) -> void:
	var caster: CharInfo = action.source_char
	var enemy: CharInfo = action.target_char
	if enemy == null or not enemy.is_valid() or enemy.get_node().total_dead:
		return
	var caster_cell: int = field.get_current_cell_id_for_char_info(caster)
	var enemy_cell: int = field.get_current_cell_id_for_char_info(enemy)
	var path: Array[int] = field.get_shortest_path(caster_cell, enemy_cell)
	path.erase(caster_cell)
	path.erase(enemy_cell)
	var free_cells: Array[int] = []
	for cell_id in path:
		if not field.cell_id_to_char_infos.has(cell_id) or field.cell_id_to_char_infos[cell_id].is_empty():
			free_cells.append(cell_id)
	if free_cells.is_empty():
		return
	fsm.request_input(
		caster,
		InputRequest.Type.CELL_SELECT,
		{"cells": free_cells, "prompt_text": Loc.t("PROMPT_PULL_ENEMY", {"target": enemy.servant_name})},
		"Pull Enemy Cell Selected",
		{"enemy_char_dic": enemy.to_dictionary()},
		true
	)

func handle_pull_enemy_cell_selected(action: GameAction) -> void:
	var enemy: CharInfo = CharInfo.from_dictionary(action.net_data.get("enemy_char_dic", {}))
	var target_cell: int = int(action.net_data.get("input_response", {}).get("cell_id", -1))
	if enemy == null or not enemy.is_valid() or target_cell == -1:
		return
	var old_cell: int = field.get_current_cell_id_for_char_info(enemy)
	if old_cell != -1:
		field.move_char_info_from_cell_id1_to_cell_id2(enemy, old_cell, target_cell)
		gui.rpc("add_battle_log_rpc", "%s pulled %s to cell %d!" % [action.source_char.servant_name, enemy.servant_name, target_cell])


# ==========================================
# СПЕЦ-ЭФФЕКТЫ ЭТАПА 6B (Summon / Field / Presence Concealment)
# ==========================================

# --- Summon ---
func _start_summon(summoner: CharInfo, buff_dict: Dictionary, remaining_override: int = -1) -> void:
	var limit: int = int(buff_dict.get("Limit", 3))
	var summon_name: String = str(buff_dict.get("Summon Name", ""))
	var data_location: String = str(buff_dict.get("Servant Data Location", "Main"))
	var full_folder_name: String = (summoner.get_node().servant_name + "/" + summon_name) if data_location == "Sub" else summon_name
	var limit_key: String = str(buff_dict.get("Limit Group", full_folder_name))
	
	var count: int = 0
	for unit_id in Globals.pu_id_player_info[summoner.pu_id].units.keys():
		var u_node = Globals.pu_id_player_info[summoner.pu_id].units[unit_id]
		if is_instance_valid(u_node) and not u_node.total_dead and u_node.skill_uniq_summon_id == limit_key:
			count += 1
	if count >= limit:
		NetworkManager.safe_rpc_to_char(gui, summoner, "show_info_label_with_text_rpc", [Loc.t("MSG_SUMMON_LIMIT", {"count": count, "limit": limit})])
		return
		
	var amount: int = remaining_override if remaining_override > 0 else max(1, int(buff_dict.get("Amount", 1)))
	var summoner_cell: int = field.get_current_cell_id_for_char_info(summoner)
	var free_cells: Array[int] = field.get_nearest_unoccupied_cells(summoner_cell)
	if free_cells.is_empty():
		NetworkManager.safe_rpc_to_char(gui, summoner, "show_info_label_with_text_rpc", [Loc.t("MSG_NO_SUMMON_CELLS")])
		return
		
	fsm.request_input(
		summoner,
		InputRequest.Type.CELL_SELECT,
		{"cells": free_cells, "prompt_text": Loc.t("PROMPT_SUMMON_CELL", {"summon": summon_name, "left": amount})},
		"Skill Summon Cell Selected",
		{"summon_buff_info": buff_dict.duplicate(true), "remaining": amount},
		false
	)

func handle_summon_cell_selected(action: GameAction) -> void:
	var summoner: CharInfo = action.source_char
	var cell_id: int = int(action.net_data.get("input_response", {}).get("cell_id", -1))
	var summon_info: Dictionary = action.net_data.get("summon_buff_info", {})
	var remaining: int = int(action.net_data.get("remaining", 1)) - 1
	if cell_id != -1:
		players_handler.spawn_summon_for_char_info(summoner, summon_info, cell_id)
	if remaining > 0:
		_start_summon(summoner, summon_info, remaining)

# --- Field Change ---
func _apply_field_change(caster: CharInfo, buff_dict: Dictionary) -> void:
	var entry: Dictionary = buff_dict.duplicate(true)
	entry["OwnerUniqId"] = caster.get_uniq_id()
	field.field_status["Field Buffs"].append(entry)
	gui.rpc("add_battle_log_rpc", "%s changed field to %s!" % [caster.servant_name, str(entry.get("Field Name", "Custom"))])

# --- Field Creation (Захват территории) ---
func _start_field_creation(caster: CharInfo, buff_dict: Dictionary) -> void:
	var cur_cell: int = field.get_current_cell_id_for_char_info(caster)
	if cur_cell == -1 or not field.cell_preference.get(cur_cell, {}).is_empty():
		NetworkManager.safe_rpc_to_char(gui, caster, "show_info_label_with_text_rpc", [Loc.t("MSG_TERRITORY_OCCUPIED")])
		return
		
	var owner_uid: String = caster.get_uniq_id()
	var color: Color = Globals.pu_id_player_info[caster.pu_id].territory_color
	var base_cfg: Dictionary = buff_dict.get("Config", {}).duplicate(true)
	base_cfg["Owner"] = owner_uid
	base_cfg["Turn Casted"] = turns_handler.round_number
	base_cfg["Color"] = color
	
	# Захватываем текущую клетку под собой
	field.capture_cell_with_config(cur_cell, base_cfg)
		
	var amount: int = int(buff_dict.get("Amount", 1))
	if amount > 0:
		fsm.push_action(GameAction.new(caster, "Skill Field Creation Step", null, {
			"remaining": amount,
			"cell_config": base_cfg
		}))

func handle_field_creation_step(action: GameAction) -> void:
	var caster: CharInfo = action.source_char
	var remaining: int = int(action.net_data.get("remaining", 0))
	var cell_cfg: Dictionary = action.net_data.get("cell_config", {})
	if remaining <= 0:
		return
		
	var owner_uid: String = caster.get_uniq_id()
	var candidates: Array[int] = []
	for cid in field.cell_preference.keys():
		if field.cell_preference[cid].get("Owner", "") == owner_uid:
			for neighbor in field.get_cell_neighbors(int(cid)):
				if field.cell_preference.get(neighbor, {}).is_empty() and not (neighbor in candidates):
					candidates.append(neighbor)
	if candidates.is_empty():
		return
		
	fsm.request_input(
		caster,
		InputRequest.Type.CELL_SELECT,
		{"cells": candidates, "prompt_text": Loc.t("PROMPT_CAPTURE_CELL", {"left": remaining})},
		"Skill Field Creation Cell Selected",
		{"remaining": remaining, "cell_config": cell_cfg},
		false
	)

func handle_field_creation_cell_selected(action: GameAction) -> void:
	var cell_id: int = int(action.net_data.get("input_response", {}).get("cell_id", -1))
	var remaining: int = int(action.net_data.get("remaining", 1)) - 1
	var cell_cfg: Dictionary = action.net_data.get("cell_config", {})
	if cell_id != -1:
		field.capture_cell_with_config(cell_id, cell_cfg)
		gui.rpc("add_battle_log_rpc", "%s captured cell %d" % [action.source_char.servant_name, cell_id])
	if remaining > 0:
		fsm.push_action(GameAction.new(action.source_char, "Skill Field Creation Step", null, {
			"remaining": remaining,
			"cell_config": cell_cfg
		}))

# --- Field Manipulation (Summer BB: захват или блокировка клеток) ---
func _start_field_manipulation(caster: CharInfo, buff_dict: Dictionary) -> void:
	var amount: int = max(1, int(buff_dict.get("Amount", 1)))
	var rng_val: int = max(1, int(buff_dict.get("Range", 3)))
	var cfg: Dictionary = buff_dict.get("Config", {}).duplicate(true)
	cfg["Owner"] = caster.get_uniq_id()
	cfg["Turn Casted"] = turns_handler.round_number
	cfg["Color"] = Globals.pu_id_player_info[caster.pu_id].territory_color
	fsm.push_action(GameAction.new(caster, "Skill Field Manipulation Step", null, {
		"remaining": amount,
		"range": rng_val,
		"cell_config": cfg
	}))

func handle_field_manipulation_step(action: GameAction) -> void:
	var remaining: int = int(action.net_data.get("remaining", 0))
	if remaining <= 0:
		return
	fsm.request_input(
		action.source_char,
		InputRequest.Type.CONFIRM,
		{
			"question": Loc.t("PROMPT_FIELD_MANIP_MODE", {"left": remaining}),
			"agree_text": "BTN_CAPTURE",
			"disagree_text": "BTN_BLOCK"
		},
		"Skill Field Manipulation Mode Chosen",
		action.net_data.duplicate(true)
	)

func handle_field_manipulation_mode_chosen(action: GameAction) -> void:
	var is_capture: bool = action.net_data.get("input_response", {}).get("agreed", true)
	var caster: CharInfo = action.source_char
	var cur_cell: int = field.get_current_cell_id_for_char_info(caster)
	var cells: Array[int] = field.get_cells_in_range(cur_cell, int(action.net_data.get("range", 3)), true)
	if not is_capture:
		# Нельзя заблокировать клетку, на которой кто-то стоит
		cells = cells.filter(func(c): return not field.cell_id_to_char_infos.has(c) or field.cell_id_to_char_infos[c].is_empty())
	if cells.is_empty():
		NetworkManager.safe_rpc_to_char(gui, caster, "show_info_label_with_text_rpc", [Loc.t("MSG_NO_BLOCK_CELLS")])
		if not is_capture and not field.get_cells_in_range(cur_cell, int(action.net_data.get("range", 3)), true).is_empty():
			var retry_ctx: Dictionary = action.net_data.duplicate(true)
			retry_ctx.erase("input_response")
			fsm.push_action(GameAction.new(caster, "Skill Field Manipulation Step", null, retry_ctx))
		return
	var next_ctx: Dictionary = action.net_data.duplicate(true)
	next_ctx.erase("input_response")
	next_ctx["is_capture"] = is_capture
	fsm.request_input(
		caster,
		InputRequest.Type.CELL_SELECT,
		{"cells": cells, "prompt_text": Loc.t("PROMPT_FIELD_MANIP_CELL_CAPTURE" if is_capture else "PROMPT_FIELD_MANIP_CELL_BLOCK")},
		"Skill Field Manipulation Cell Selected",
		next_ctx,
		false
	)

func handle_field_manipulation_cell_selected(action: GameAction) -> void:
	var cell_id: int = int(action.net_data.get("input_response", {}).get("cell_id", -1))
	var is_capture: bool = action.net_data.get("is_capture", true)
	var cfg: Dictionary = action.net_data.get("cell_config", {}).duplicate(true)
	if cell_id != -1:
		if not is_capture:
			cfg["Blocked"] = true
			cfg["Color"] = Color.FUCHSIA
		field.capture_cell_with_config(cell_id, cfg)
		gui.rpc("add_battle_log_rpc", "%s %s cell %d" % [action.source_char.servant_name, "captured" if is_capture else "blocked", cell_id])
	var remaining: int = int(action.net_data.get("remaining", 1)) - 1
	if remaining > 0:
		fsm.push_action(GameAction.new(action.source_char, "Skill Field Manipulation Step", null, {
			"remaining": remaining,
			"range": action.net_data.get("range", 3),
			"cell_config": action.net_data.get("cell_config", {})
		}))

# --- Create New Field Cell (Создание новой 3D-клетки) ---
func _start_create_new_field_cell(caster: CharInfo, buff_dict: Dictionary) -> void:
	var cfg: Dictionary = buff_dict.get("Config", {}).duplicate(true)
	if not cfg.is_empty():
		cfg["Owner"] = caster.get_uniq_id()
		cfg["Turn Casted"] = turns_handler.round_number
	var connections: int = int(buff_dict.get("Min Connections", 2))
	fsm.request_input(
		caster,
		InputRequest.Type.NEW_CELL_PLACE,
		{"prompt_text": Loc.t("PROMPT_NEW_CELL"), "connections": connections},
		"Skill New Cell Placed",
		{"cell_config": cfg, "connections": connections},
		false
	)
	


func handle_new_cell_placed(action: GameAction) -> void:
	var resp: Dictionary = action.net_data.get("input_response", {})
	var pos_2d := Vector2(float(resp.get("pos_x", 0.0)), float(resp.get("pos_y", 0.0)))
	var new_id: int = field.spawn_new_cell_at_position(
		pos_2d,
		action.net_data.get("cell_config", {}),
		int(action.net_data.get("connections", 2))
	)
	gui.rpc("add_battle_log_rpc", "%s created new field cell #%d!" % [action.source_char.servant_name, new_id])

# --- Presence Concealment ---
func _apply_presence_concealment(caster: CharInfo, buff_dict: Dictionary) -> void:
	if not buffs_handler.can_char_info_get_buff(caster, buff_dict, caster):
		gui.rpc("add_battle_log_rpc", "%s cannot activate Presence Concealment (blocked)!" % caster.servant_name)
		NetworkManager.safe_rpc_to_char(gui, caster, "show_info_label_with_text_rpc", [Loc.t("MSG_PC_BLOCKED")])
		return
		
	# Если юнит верхом на маунте — спешиваем, чтобы маунт не продублировался после выхода из невидимости
	var node = caster.get_node()
	if not node.mounts_uniq_id_array.is_empty():
		for mount_uid in node.mounts_uniq_id_array.duplicate():
			var mount_ci: CharInfo = players_handler.get_char_info_from_uniq_id(mount_uid)
			if mount_ci != null and mount_ci.is_valid():
				mount_ci.get_node().mounted_by_uniq_ids_array.erase(caster.get_uniq_id())
				players_handler.broadcast_unit_state(mount_ci)
		node.mounts_uniq_id_array.clear()
		turns_handler.clear_mount_bonuses_for_char_info(caster)
		
	var pc_copy: Dictionary = buff_dict.duplicate(true)
	pc_copy["Turn Casted"] = turns_handler.round_number
	pc_copy["Type"] = "Status"
	node.buffs.append(pc_copy)
	field.remove_char_info_from_field(caster)
	players_handler.rpc("set_unit_visibility_rpc", caster.to_dictionary(), false)
	players_handler.broadcast_unit_state(caster)
	gui.rpc("add_battle_log_rpc", "%s vanished with Presence Concealment!" % caster.servant_name)

func handle_presence_concealment_choice(action: GameAction) -> void:
	var agreed: bool = action.net_data.get("input_response", {}).get("agreed", false)
	if agreed:
		fsm.push_action(GameAction.new(action.source_char, "Presence Concealment Emerge", null, {"apply_paralysis": true}))
	else:
		var skip_actions: Array[GameAction] = [
			GameAction.new(action.source_char, "Unit Turn End"),
			GameAction.new(action.source_char, "Finish Unit Turn", null, {"silent": true})
		]
		fsm.push_actions_in_order(skip_actions)

func handle_presence_concealment_emerge(action: GameAction) -> void:
	var free_cells: Array[int] = field.get_unoccupied_cells()
	fsm.request_input(
		action.source_char,
		InputRequest.Type.CELL_SELECT,
		{"cells": free_cells, "prompt_text": Loc.t("PROMPT_PC_CELL")},
		"Presence Concealment Cell Selected",
		{"apply_paralysis": action.net_data.get("apply_paralysis", false)},
		false
	)

func handle_presence_concealment_cell_selected(action: GameAction) -> void:
	var ci: CharInfo = action.source_char
	var cell_id: int = int(action.net_data.get("input_response", {}).get("cell_id", -1))
	if cell_id == -1:
		return
	var node = ci.get_node()
	for i in range(node.buffs.size() - 1, -1, -1):
		if str(node.buffs[i].get("Name", "")).to_lower() == "presence concealment":
			node.buffs.remove_at(i)
	field.move_char_info_from_cell_id1_to_cell_id2(ci, -1, cell_id, false)
	players_handler.rpc("set_unit_visibility_rpc", ci.to_dictionary(), true)
	gui.rpc("add_battle_log_rpc", "%s emerged on cell %d!" % [ci.servant_name, cell_id])
	
	# По rules.tex: при досрочном выходе игрок получает 3 действия СЕЙЧАС, а пропускает СЛЕДУЮЩИЙ ход
	if action.net_data.get("apply_paralysis", false):
		buffs_handler.apply_buff_to_char_info(ci, {
			"Name": "Paralysis",
			"Display Name": "Presence Concealment (Skip Next Turn)",
			"Type": "Status",
			"Duration": 1,
			"Power": 1,
			"is_new": true,
			"skip_next_turn_only": true
		}, ci)
	players_handler.broadcast_unit_state(ci)
	
	turns_handler.activate_unit_turn_for_player(ci)
	var immob_reason: String = buffs_handler.get_immobilizing_buff_reason(ci)
	if immob_reason != "":
		gui.rpc("add_battle_log_rpc", "%s is immobilized (%s) — only Command Spells & End Turn available!" % [ci.servant_name, immob_reason])
		NetworkManager.safe_rpc_to_char(gui, ci, 
			"show_info_label_with_text_rpc", 
			[Loc.t("MSG_IMMOBILIZED", {"reason": immob_reason})]
		)

func _find_buff_in_effects(effects: Array, target_buff_name: String) -> Dictionary:
	for eff in effects:
		if typeof(eff) != TYPE_DICTIONARY or not eff.has("Buffs"):
			continue
		var buffs_raw = eff["Buffs"]
		var list: Array = buffs_raw if typeof(buffs_raw) == TYPE_ARRAY else [buffs_raw]
		for b in list:
			if typeof(b) == TYPE_DICTIONARY and str(b.get("Name", "")) == target_buff_name:
				return b
	return {}

func _consume_skill_limit_after_cast(char_info: CharInfo) -> void:
	var node = char_info.get_node()
	if not is_instance_valid(node):
		return
	for i in range(node.buffs.size() - 1, -1, -1):
		var b = node.buffs[i]
		if typeof(b) != TYPE_DICTIONARY or str(b.get("Name", "")) != "Maximum Skills Total":
			continue
		b["Power"] = int(b.get("Power", 1)) - 1
		if int(b["Power"]) <= 0:
			var seal: Dictionary = {"Name": "Skill Seal", "Type": "Status"}
			if b.has("Duration"):
				seal["Duration"] = b["Duration"]
			node.buffs.remove_at(i)
			node.buffs.append(seal)
		players_handler.broadcast_unit_state(char_info)
		break

# ==========================================
# КОМАНДНЫЕ ЗАКЛИНАНИЯ (Command Spells)
# ==========================================

func handle_command_spell_menu_requested(action: GameAction) -> void:
	var caster: CharInfo = action.source_char
	var peer_info: PeerInfo = Globals.pu_id_player_info.get(caster.pu_id, null)
	if peer_info == null or peer_info.command_spells <= 0:
		NetworkManager.safe_rpc_to_char(gui, caster, "show_info_label_with_text_rpc", [Loc.t("MSG_NO_CS_LEFT")])
		return
		
	var choices: Array = [
		{"id": "Heal", "title": "CS_HEAL_TITLE", "description": "CS_HEAL_DESC", "cost_text": "CS_COST", "can_use": true},
		{"id": "NP Charge", "title": "CS_NP_TITLE", "description": "CS_NP_DESC", "cost_text": "CS_COST", "can_use": true},
		{"id": "Add Moves", "title": "CS_MOVES_TITLE", "description": "CS_MOVES_DESC", "cost_text": "CS_COST", "can_use": true},
		{"id": "Transfer", "title": "CS_TRANSFER_TITLE", "description": "CS_TRANSFER_DESC", "cost_text": "CS_COST", "can_use": Globals.pu_id_player_info.size() > 1}
	]
	fsm.request_input(caster, InputRequest.Type.CHOICE_LIST, {"menu_id": "command_spells", "choices": choices}, "Command Spell Selected", {}, true)

func handle_command_spell_selected(action: GameAction) -> void:
	var caster: CharInfo = action.source_char
	var cs_type: String = str(action.net_data.get("input_response", {}).get("choice_id", ""))
	if cs_type == "":
		return
		
	if cs_type == "Transfer":
		var targets: Array = []
		for other_pu in Globals.pu_id_player_info.keys():
			var other_peer: PeerInfo = Globals.pu_id_player_info[other_pu]
			if other_pu != caster.pu_id and other_peer.command_spells < other_peer.max_command_spells:
				var ci := CharInfo.new(other_pu, 0)
				if ci.is_valid() and not ci.get_node().total_dead:
					targets.append(ci.to_dictionary())
		if targets.is_empty():
			NetworkManager.safe_rpc_to_char(gui, caster, "show_info_label_with_text_rpc", [Loc.t("MSG_NO_CS_TRANSFER_TARGETS")])
			return
		fsm.request_input(caster, InputRequest.Type.CHAR_SELECT, {"char_info_dics": targets}, "Command Spell Target Selected", {"cs_type": cs_type}, true)
		return
		
	# Если есть бафф Code Cast — можно кастовать КЗ на любого союзника
	if not buffs_handler.char_info_has_active_buff(caster, "Code Cast").is_empty():
		var ally_dics: Array = []
		for a in players_handler.get_allies_char_infos(caster):
			ally_dics.append(a.to_dictionary())
		fsm.request_input(caster, InputRequest.Type.CHAR_SELECT, {"char_info_dics": ally_dics}, "Command Spell Target Selected", {"cs_type": cs_type}, true)
		return
		
	_execute_command_spell(caster, caster, cs_type)

func handle_command_spell_target_selected(action: GameAction) -> void:
	var caster: CharInfo = action.source_char
	var cs_type: String = str(action.net_data.get("cs_type", ""))
	var target_dic: Dictionary = action.net_data.get("input_response", {}).get("char_info_dic", {})
	if target_dic.is_empty():
		return
	_execute_command_spell(caster, CharInfo.from_dictionary(target_dic), cs_type)

func _execute_command_spell(caster: CharInfo, target: CharInfo, cs_type: String) -> void:
	var peer_info: PeerInfo = Globals.pu_id_player_info.get(caster.pu_id, null)
	if peer_info == null or peer_info.command_spells <= 0:
		return
	players_handler.change_command_spells(caster.pu_id, -1)
	
	match cs_type:
		"Heal":
			buffs_handler.heal_char_info(target, 0, "command_spell")
		"NP Charge":
			buffs_handler.charge_np_for_char_info(target, 6, "command_spell")
		"Add Moves":
			var t_node = target.get_node()
			t_node.additional_moves += 3
			t_node.cs_bonus_moves_left += 3
			players_handler.broadcast_unit_state(target)
		"Transfer":
			players_handler.change_command_spells(target.pu_id, 1, false)
	
	
	Globals.record_event("cs", {
		"pu_id": caster.pu_id,
		"caster_uid": caster.get_uniq_id(),
		"target_uid": target.get_uniq_id(),
		"spell": cs_type,
		"cs_left": peer_info.command_spells
	})
	
	gui.rpc("add_battle_log_rpc", "%s used Command Spell: %s on %s" % [caster.servant_name, cs_type, target.servant_name])
	gui.rpc("show_info_label_with_text_rpc", 
		Loc.t("MSG_USED_CS", 
		{"servant": caster.servant_name, "spell": cs_type, "target": target.servant_name})
	)


# ==========================================
# ИСПОЛЬЗОВАНИЕ СОЗДАННЫХ ПРЕДМЕТОВ / ЗЕЛИЙ
# ==========================================

func handle_use_item_requested(action: GameAction) -> void:
	var caster: CharInfo = action.source_char
	var items: Dictionary = caster.get_node().items_owned
	var immob_reason: String = buffs_handler.get_immobilizing_buff_reason(caster)
	if immob_reason != "":
		NetworkManager.safe_rpc_to_char(gui, caster, "show_info_label_with_text_rpc", [Loc.t("MSG_IMMOBILIZED", {"reason": immob_reason})])
		return
	if items.is_empty():
		NetworkManager.safe_rpc_to_char(gui, caster, "show_info_label_with_text_rpc", [Loc.t("MSG_NO_ITEMS")])
		return
	var cur_ap: int = turns_handler.get_action_points(caster.pu_id)
	var choices: Array = []
	for item_name in items.keys():
		var info: Dictionary = items[item_name]
		var needs_ap: bool = info.get("Consume Action", true)
		var can_use: bool = (not needs_ap) or (cur_ap >= 1)
		choices.append({
			"id": item_name,
			"title": item_name,
			"description": info.get("Description", item_name),
			"cost_text": "COST_ITEM_AP" if needs_ap else "COST_ITEM_FREE",
			"can_use": can_use
		})
	fsm.request_input(caster, InputRequest.Type.CHOICE_LIST, 
		{"choices": choices, "menu_id": "items"}, "Item Selected", {}, true
	)

func handle_item_selected(action: GameAction) -> void:
	var caster: CharInfo = action.source_char
	var item_name: String = str(action.net_data.get("input_response", {}).get("choice_id", ""))
	var node = caster.get_node()
	if not node.items_owned.has(item_name):
		return
	var item_data: Dictionary = node.items_owned[item_name].duplicate(true)
	var needs_ap: bool = item_data.get("Consume Action", true)
	if needs_ap and turns_handler.get_action_points(caster.pu_id) < 1:
		NetworkManager.safe_rpc_to_char(gui, caster, "show_info_label_with_text_rpc", [Loc.t("MSG_NO_AP_ITEM")])
		return
		
	var effs = item_data.get("Buff", item_data.get("Effect", []))
	var list: Array = effs if typeof(effs) == TYPE_ARRAY else [effs]
	var valid_buffs: Array = []
	var cast_range: int = int(item_data.get("Range", 2))
	for eff in list:
		if typeof(eff) == TYPE_DICTIONARY:
			valid_buffs.append(eff)
			if eff.has("Range"):
				cast_range = max(cast_range, int(eff["Range"]))
				
	if valid_buffs.is_empty():
		return
		
	var cast_str: String = str(item_data.get("Cast", "Single In Range"))
	var candidates: Array = _collect_cast_candidates(caster, cast_str.to_lower(), cast_range, [])
	if candidates.is_empty():
		NetworkManager.safe_rpc_to_char(gui, caster, "show_info_label_with_text_rpc", [Loc.t("MSG_NO_TARGETS_ITEM", {"item": item_name})])
		return
		
	if needs_ap:
		turns_handler.consume_action_point(caster.pu_id, 1, "item:" + item_name)
	node.items_owned.erase(item_name)
	players_handler.broadcast_unit_state(caster)
	gui.rpc("show_info_label_with_text_rpc", 
		Loc.t("MSG_USED_ITEM", {"servant": caster.servant_name, "item": item_name})
	)
	
	# Все эффекты предмета применяются на выбранную цель
	fsm.push_action(GameAction.new(caster, "Execute Skill Effect", null, {
		"single_skill_effect": {"Buffs": valid_buffs, "Cast": cast_str, "Cast Range": cast_range}
	}))


# ==========================================
# МГНОВЕННАЯ СМЕРТЬ (Instant-Kill по rules.tex)
# ==========================================

func _get_instant_kill_roll_modifier(char_info: CharInfo, is_attacker: bool) -> int:
	var total: int = 0
	if not is_attacker:
		total += stats_handler.get_luck_instant_kill_bonus(stats_handler.get_char_info_luck(char_info))
	for b in buffs_handler.get_char_info_buffs(char_info):
		if typeof(b) != TYPE_DICTIONARY:
			continue
		if b.has("Condition") and not ConditionEvaluator.check_condition(b["Condition"], char_info, players_handler):
			continue
		var p: int = int(b.get("Power", 1))
		match str(b.get("Name", "")):
			"Instant-Kill Success Rate Up" when is_attacker:
				total += p
			"Instant-Kill Success Rate Down" when is_attacker:
				total -= p
			"Instant-Kill Resist Up" when not is_attacker:
				total += p
			"Instant-Kill Resist Down" when not is_attacker:
				total -= p
	return total

func _execute_instant_kill_death(target_ci: CharInfo, caster_ci: CharInfo, disable_revive: bool) -> void:
	if target_ci == null or not target_ci.is_valid() or target_ci.get_node().total_dead:
		return
	var node = target_ci.get_node()
	gui.rpc("add_battle_log_rpc", "%s was slain by Instant-Kill from %s!" % [node.name, caster_ci.servant_name])
	gui.rpc("show_info_label_with_text_rpc", Loc.t("MSG_IK_FELL", {"target": node.name}))
	players_handler.rpc(
		"play_unit_feedback_rpc",
		target_ci.to_dictionary(),
		"INSTANT-KILL!",
		Color(0.85, 0.15, 0.95), Color(2.0, 0.3, 2.2, 1.0)
	)
	node.hp = 0
	damage_calculation.handle_unit_death(target_ci, caster_ci, disable_revive)

func _start_instant_kill(caster: CharInfo, buff_dict: Dictionary, target_dics: Array, reroll_count: int = 0) -> void:
	var ignore_immunity: bool = bool(buff_dict.get("Ignore Immunity", false)) \
		or not buffs_handler.char_info_has_active_buff(caster, "Ignore Instant-Kill Immunity").is_empty()
	var disable_revive: bool = bool(buff_dict.get("Disable Revive", false))
	
	var vulnerable_dics: Array = []
	for t_dic in target_dics:
		var t_ci: CharInfo = CharInfo.from_dictionary(t_dic)
		if t_ci == null or not t_ci.is_valid() or t_ci.get_node().total_dead:
			continue
		if not ignore_immunity and not buffs_handler.char_info_has_active_buff(t_ci, "Instant-Kill Immunity", caster).is_empty():
			gui.rpc("add_battle_log_rpc", "%s is immune to Instant-Kill!" % t_ci.servant_name)
			continue
		vulnerable_dics.append(t_dic)
		
	if vulnerable_dics.is_empty():
		return
		
	var mode: String = str(buff_dict.get("Mode", "Opposed")).to_lower()
	match mode:
		"guaranteed":
			for t_dic in vulnerable_dics:
				_execute_instant_kill_death(CharInfo.from_dictionary(t_dic), caster, disable_revive)
		"d100":
			var rolls: int = max(1, int(buff_dict.get("Rolls", 2)))
			var threshold: int = int(buff_dict.get("Threshold", 98))
			var rolled_vals: Array[String] = []
			var triggered: bool = false
			for _i in range(rolls):
				var r: int = randi_range(1, 100)
				rolled_vals.append(str(r))
				if r >= threshold:
					triggered = true
			gui.rpc("add_battle_log_rpc", "%s Instant-Kill d100 (%s, need >=%d)" % [caster.servant_name, ", ".join(rolled_vals), threshold])
			if triggered:
				for t_dic in vulnerable_dics:
					_execute_instant_kill_death(CharInfo.from_dictionary(t_dic), caster, disable_revive)
		"fixed":
			fsm.request_input(
				caster,
				InputRequest.Type.DICE_ROLL,
				{"label": Loc.t("PROMPT_ROLL_IK_ATTACK"), "dice_action_type": "Instant-Kill"},
				"Instant Kill Fixed Rolled",
				{"buff_dict": buff_dict, "target_dics": vulnerable_dics}
			)
		_:
			# Стандартный встречный бросок d6 по rules.tex
			fsm.request_input(
				caster,
				InputRequest.Type.DICE_ROLL,
				{"label": Loc.t("PROMPT_ROLL_IK_ATTACK"), "dice_action_type": "Instant-Kill"},
				"Instant Kill Attacker Rolled",
				{"buff_dict": buff_dict, "target_dics": vulnerable_dics, "reroll_count": reroll_count}
			)

func handle_instant_kill_fixed_rolled(action: GameAction) -> void:
	var dice_res: Dictionary = action.net_data.get("input_response", {}).get("dice_result", {})
	var buff_dict: Dictionary = action.net_data.get("buff_dict", {})
	var target_dics: Array = action.net_data.get("target_dics", [])
	var roll_val: int = int(dice_res.get("main_dice", 0))
	var success_rolls: Array = buff_dict.get("Success Rolls", [1])
	var disable_revive: bool = bool(buff_dict.get("Disable Revive", false))
	
	if roll_val in success_rolls:
		for t_dic in target_dics:
			_execute_instant_kill_death(CharInfo.from_dictionary(t_dic), action.source_char, disable_revive)
	else:
		gui.rpc("add_battle_log_rpc", "%s's Instant-Kill missed (rolled %d, needed %s)" % [action.source_char.servant_name, roll_val, str(success_rolls)])

func handle_instant_kill_attacker_rolled(action: GameAction) -> void:
	var attacker_dices: Dictionary = action.net_data.get("input_response", {}).get("dice_result", {})
	var buff_dict: Dictionary = action.net_data.get("buff_dict", {})
	var target_dics: Array = action.net_data.get("target_dics", [])
	var reroll_count: int = int(action.net_data.get("reroll_count", 0))
	
	var steps: Array[GameAction] = []
	for t_dic in target_dics:
		steps.append(GameAction.new(
			action.source_char,
			"Instant Kill Defender Step",
			CharInfo.from_dictionary(t_dic),
			{
				"caster_dic": action.source_char.to_dictionary(),
				"target_dic": t_dic,
				"attacker_dices": attacker_dices,
				"buff_dict": buff_dict,
				"reroll_count": reroll_count
			}
		))
	fsm.push_actions_in_order(steps)

func handle_instant_kill_defender_step(action: GameAction) -> void:
	var target_ci: CharInfo = CharInfo.from_dictionary(action.net_data["target_dic"])
	if target_ci == null or not target_ci.is_valid() or target_ci.get_node().total_dead:
		return
	var caster_ci: CharInfo = CharInfo.from_dictionary(action.net_data["caster_dic"])
	var buff_dict: Dictionary = action.net_data.get("buff_dict", {})
	var atk_roll: int = int(action.net_data["attacker_dices"].get("main_dice", 1))
	var atk_total: int = atk_roll + int(buff_dict.get("Bonus", 0)) + _get_instant_kill_roll_modifier(caster_ci, true)
	var def_bonus: int = _get_instant_kill_roll_modifier(target_ci, false)
	
	fsm.request_input(
		target_ci,
		InputRequest.Type.DICE_ROLL,
		{
			"label": Loc.t("PROMPT_ROLL_IK_DEFEND", {"target_roll": atk_total, "bonus": "%+d" % def_bonus}),
			"dice_action_type": "Instant-Kill"
		},
		"Instant Kill Defender Rolled",
		action.net_data.duplicate(true)
	)

func handle_instant_kill_defender_rolled(action: GameAction) -> void:
	var ctx: Dictionary = action.net_data.duplicate(true)
	var def_dices: Dictionary = ctx.get("input_response", {}).get("dice_result", {})
	var atk_dices: Dictionary = ctx.get("attacker_dices", {})
	var buff_dict: Dictionary = ctx.get("buff_dict", {})
	var target_ci: CharInfo = CharInfo.from_dictionary(ctx["target_dic"])
	var caster_ci: CharInfo = CharInfo.from_dictionary(ctx["caster_dic"])
	var reroll_count: int = int(ctx.get("reroll_count", 0))
	var disable_revive: bool = bool(buff_dict.get("Disable Revive", false))
	
	var atk_bonus: int = int(buff_dict.get("Bonus", 0)) + _get_instant_kill_roll_modifier(caster_ci, true)
	var def_bonus: int = _get_instant_kill_roll_modifier(target_ci, false)
	var atk_total: int = int(atk_dices.get("main_dice", 1)) + atk_bonus
	var def_total: int = int(def_dices.get("main_dice", 1)) + def_bonus
	
	gui.rpc("add_battle_log_rpc", "Instant-Kill: %s rolled %d (%+d = %d) vs %s rolled %d (%+d = %d)" % [
		caster_ci.servant_name, int(atk_dices.get("main_dice", 1)), atk_bonus, atk_total,
		target_ci.servant_name, int(def_dices.get("main_dice", 1)), def_bonus, def_total
	])
	
	if def_total < atk_total:
		_execute_instant_kill_death(target_ci, caster_ci, disable_revive)
	elif def_total > atk_total:
		gui.rpc("add_battle_log_rpc", "%s survived Instant-Kill!" % target_ci.servant_name)
		gui.rpc("show_info_label_with_text_rpc", Loc.t("MSG_IK_SURVIVED", {"target": target_ci.servant_name}))
	else:
		# Ничья: переброс, но при зафиксированных кубах обоих — отмена (rules.tex)
		var both_locked: bool = bool(atk_dices.get("is_locked", false)) and bool(def_dices.get("is_locked", false))
		if both_locked or reroll_count >= 10:
			gui.rpc("add_battle_log_rpc", "Instant-Kill tie (%d == %d) on locked dice — cancelled!" % [atk_total, def_total])
			gui.rpc("show_info_label_with_text_rpc", Loc.t("MSG_IK_LOCKED_CANCEL"))
		else:
			gui.rpc("add_battle_log_rpc", "Instant-Kill tie (%d == %d) — rerolling!" % [atk_total, def_total])
			_start_instant_kill(caster_ci, buff_dict, [ctx["target_dic"]], reroll_count + 1)

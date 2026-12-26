class_name BotController
extends Node

const THINK_DELAY_TURN: float = 1.05
const THINK_DELAY_INPUT: float = 0.70

var fsm: Node
var players_handler: Node3D
var damage_calculation: Node
var buffs_handler: Node
var stats_handler: Node
var turns_handler: Node
var phantasms_handler: Node
var field: Node3D
var gui: CanvasLayer

var _turn_token: int = 0
var _input_token: int = 0
var _non_progress_steps: int = 0
var _used_cs_this_turn: bool = false
var _planned_choice_id: String = ""
var _planned_target_uid: String = ""
var _planned_damage_type: String = ""

var _last_state_signature: String = ""



func setup(_fsm: Node) -> void:
	fsm = _fsm
	players_handler = fsm.players_handler
	damage_calculation = fsm.damage_calculation
	buffs_handler = fsm.buffs_handler
	stats_handler = fsm.stats_handler
	turns_handler = fsm.turns_handler
	phantasms_handler = players_handler.phantasms_handler
	field = fsm.field
	gui = fsm.gui

func _get_difficulty(char_info: CharInfo) -> String:
	if char_info != null and Globals.pu_id_player_info.has(char_info.pu_id):
		return str(Globals.pu_id_player_info[char_info.pu_id].bot_difficulty)
	return "Normal"

func reset_turn_memory() -> void:
	_non_progress_steps = 0
	_last_state_signature = ""
	_used_cs_this_turn = false
	_planned_choice_id = ""
	_planned_target_uid = ""
	_planned_damage_type = ""

func _has_offensive_np_in_range(bot_char: CharInfo, enemies: Array[CharInfo]) -> Dictionary:
	var node = bot_char.get_node()
	if not node.can_use_phantasm or node.phantasms == null or node.phantasms.is_empty():
		return {}
	if not buffs_handler.char_info_has_active_buff(bot_char, "NP Seal").is_empty():
		return {}
	var best_dmg: int = 0
	var can_kill: bool = false
	for p_name in node.phantasms.keys():
		var p_data: Dictionary = node.phantasms[p_name]
		var act_type: String = str(p_data.get("Activation Type", "Active"))
		if (act_type in ["Reactive", "Passive"]) and not bool(p_data.get("Allow Manual Cast", false)):
			continue
		var sorted: Array = phantasms_handler._get_sorted_overcharges(p_data.get("Overcharges", {}))
		if sorted.is_empty():
			continue
		var cfg: Dictionary = sorted[0]["config"]
		var at: String = str(cfg.get("Attack Type", "Buff Granting"))
		if at == "Buff Granting":
			continue
		var rng_val: int = 999 if at == "All Field Enemies" else int(cfg.get("Range", 1))
		var in_rng: Array[CharInfo] = enemies if at == "All Field Enemies" else players_handler.get_enemies_in_range(bot_char, rng_val)
		if in_rng.is_empty():
			continue
		var dmg: int = int(cfg.get("Damage", 0))
		if dmg > best_dmg:
			best_dmg = dmg
		for e in in_rng:
			if e.is_valid() and int(e.get_node().hp) <= dmg:
				can_kill = true
	return {"has_offensive": best_dmg > 0, "can_kill": can_kill}

func _make_state_signature(bot_char: CharInfo) -> String:
	var node = bot_char.get_node()
	var ap: int = turns_handler.get_action_points(bot_char.pu_id)
	var cell: int = field.get_current_cell_id_for_char_info(bot_char)
	var unit_cnt: int = Globals.pu_id_player_info[bot_char.pu_id].units.size() if Globals.pu_id_player_info.has(bot_char.pu_id) else 0
	return "%d|%d|%d|%d|%d|%d|%d|%d" % [
		ap, int(node.additional_moves), int(node.additional_attack),
		int(node.hp), int(node.phantasm_charge), cell, node.buffs.size(), unit_cnt
	]

# ==========================================
# 1. ПЛАНИРОВЩИК ХОДА БОТА (Waiting_for_action)
# ==========================================

func schedule_next_turn_action(bot_char: CharInfo) -> void:
	if not multiplayer.is_server() or bot_char == null or not bot_char.is_valid():
		return
	_turn_token += 1
	var my_token: int = _turn_token
	
	await get_tree().create_timer(THINK_DELAY_TURN).timeout
	
	if my_token != _turn_token or turns_handler.is_game_over:
		return
	if fsm.active_input_request != null or fsm.is_waiting_animation:
		return
	if fsm.active_char_info_turn == null or not fsm.active_char_info_turn.equals(bot_char):
		return
	if not bot_char.is_valid() or bot_char.get_node().total_dead:
		return
		
	var action: GameAction = _decide_turn_action(bot_char)
	if action == null:
		action = GameAction.new(bot_char, "End Turn")
	fsm.submit_action_from_server(action)

func _decide_turn_action(bot_char: CharInfo) -> GameAction:
	var diff: String = _get_difficulty(bot_char)
	var node = bot_char.get_node()
	var ap: int = turns_handler.get_action_points(bot_char.pu_id)
	var can_move: bool = turns_handler.can_char_info_move(bot_char)
	var can_attack: bool = turns_handler.can_char_info_attack(bot_char)
	
	# Сравниваем снимок состояния — сбрасываем счётчик ТОЛЬКО при реальном прогрессе
	var cur_sig: String = _make_state_signature(bot_char)
	if cur_sig == _last_state_signature:
		_non_progress_steps += 1
	else:
		_last_state_signature = cur_sig
		_non_progress_steps = 0
		
	if ap <= 0 and node.additional_moves <= 0 and node.additional_attack <= 0:
		return GameAction.new(bot_char, "End Turn")
		
	var enemies: Array[CharInfo] = players_handler.get_enemies_char_infos(bot_char)
	if enemies.is_empty():
		return GameAction.new(bot_char, "End Turn")
	
	if buffs_handler.get_immobilizing_buff_reason(bot_char) != "":
		if diff != "Easy":
			var cs_plan: String = _pick_command_spell(bot_char, diff, 999, true)
			if cs_plan != "":
				_planned_choice_id = cs_plan
				return GameAction.new(bot_char, "Command Spell Menu Requested")
		return GameAction.new(bot_char, "End Turn")
		
	# Страховка от зацикливания: если 3 попытки подряд не изменили состояние — пропускаем навыки/НФ
	var skip_complex: bool = (_non_progress_steps >= 2)
	if _non_progress_steps >= 4:
		var taunt_ok: Dictionary = players_handler.can_char_info_end_turn_under_taunt(bot_char)
		if taunt_ok.get("allowed", true):
			return GameAction.new(bot_char, "End Turn")
			
	var nearest_dist: int = _get_distance_to_nearest_enemy(bot_char, enemies)
	
	if not skip_complex:
		# 1) Командные Заклинания (Normal / Hard)
		if diff != "Easy":
			var cs_plan: String = _pick_command_spell(bot_char, diff, nearest_dist)
			if cs_plan != "":
				_planned_choice_id = cs_plan
				return GameAction.new(bot_char, "Command Spell Menu Requested")
				
		# 2) Навыки
		var skill_pick: Dictionary = _pick_best_skill(bot_char, diff, enemies, nearest_dist)
		if not skill_pick.is_empty():
			return GameAction.new(bot_char, "Skill Usage Request", null, skill_pick)
			
		# 3) Небесный Фантазм
		var np_choice_id: String = _pick_best_phantasm(bot_char, diff, enemies)
		if np_choice_id != "":
			_planned_choice_id = np_choice_id
			return GameAction.new(bot_char, "Phantasm Menu Requested")
			
	# 4) Обычная атака (физ или маг)
	if can_attack and _can_hit_this_turn(bot_char):
		var atk_plan: Dictionary = _pick_best_attack(bot_char, diff)
		if not atk_plan.is_empty():
			_planned_target_uid = atk_plan["target_uid"]
			_planned_damage_type = atk_plan["damage_type"]
			return GameAction.new(bot_char, "Attack Requested", null, {"damage_type": atk_plan["damage_type"]})
			
	# 5) Перемещение
	if can_move:
		var move_cells: Array[int] = field.get_cells_ids_available_to_move_to_for_char_info(bot_char)
		move_cells = players_handler.get_taunt_allowed_move_cells(bot_char, move_cells)
		if not move_cells.is_empty():
			var desired_cell: int = _pick_best_move_cell(bot_char, move_cells, diff, enemies)
			if desired_cell != -1:
				return GameAction.new(bot_char, "Move Requested")
				
	return GameAction.new(bot_char, "End Turn")

func _can_hit_this_turn(char_info: CharInfo) -> bool:
	var max_hits: Dictionary = buffs_handler.char_info_has_active_buff(char_info, "Maximum Hits Per Turn")
	if max_hits.is_empty():
		return true
	return char_info.get_node().game_stats.get("attacked_this_turn", 0) < int(max_hits.get("Power", 1))

func _get_distance_to_nearest_enemy(bot_char: CharInfo, enemies: Array[CharInfo]) -> int:
	var my_cell: int = field.get_current_cell_id_for_char_info(bot_char)
	if my_cell == -1:
		return 999
	var best: int = 999
	for e in enemies:
		var d: int = field.get_shortest_distance(my_cell, field.get_current_cell_id_for_char_info(e))
		if d >= 0 and d < best:
			best = d
	return best

func _pick_command_spell(bot_char: CharInfo, diff: String, nearest_dist: int, only_heal: bool = false) -> String:
	if _used_cs_this_turn:
		return ""
	var peer_info: PeerInfo = Globals.pu_id_player_info.get(bot_char.pu_id, null)
	if peer_info == null or peer_info.command_spells <= 0:
		return ""
	var node = bot_char.get_node()
	var max_hp: int = stats_handler.get_char_info_max_hp(bot_char)
	var hp_ratio: float = float(node.hp) / max(1.0, float(max_hp))
	var enemies: Array[CharInfo] = players_handler.get_enemies_char_infos(bot_char)
	
	var preserve_revive: bool = (peer_info.command_spells == 3 and not node.summon_check)
	
	if hp_ratio <= 0.35 and not preserve_revive:
		_used_cs_this_turn = true
		return "Heal"
		
	if only_heal:
		return ""
		
	if turns_handler.get_action_points(bot_char.pu_id) >= 1 and int(node.phantasm_charge) < 6:
		var off_info: Dictionary = _has_offensive_np_in_range(bot_char, enemies)
		if off_info.get("has_offensive", false):
			var worth_spending: bool = (not preserve_revive) or (diff == "Hard" and off_info.get("can_kill", false))
			if worth_spending and (diff == "Hard" or randf() < 0.35):
				_used_cs_this_turn = true
				return "NP Charge"
				
	if diff == "Hard" and not preserve_revive and nearest_dist >= 3 and nearest_dist <= 5 and node.additional_moves == 0:
		if turns_handler.get_action_points(bot_char.pu_id) >= 1:
			_used_cs_this_turn = true
			return "Add Moves"
			
	return ""

func _score_buff_granting_np(bot_char: CharInfo, cfg: Dictionary, nearest_dist: int) -> float:
	var node = bot_char.get_node()
	var max_hp: int = stats_handler.get_char_info_max_hp(bot_char)
	var hp_ratio: float = float(node.hp) / max(1.0, float(max_hp))
	var has_active_cd: bool = false
	for cd in node.skill_cooldowns:
		if not is_nan(cd) and cd >= 2:
			has_active_cd = true
			break
	var skills_handler: Node = players_handler.skills_handler
	var score: float = 0.0
	var has_valid_eff: bool = false
	
	for eff in cfg.get("Effect", []):
		if typeof(eff) != TYPE_DICTIONARY:
			continue
		var cands: Array = skills_handler._collect_cast_candidates(
			bot_char, str(eff.get("Cast", "Self")).to_lower(), int(eff.get("Cast Range", 1)), []
		)
		cands = ConditionEvaluator.filter_char_infos_by_cast_condition(cands, eff.get("Cast Condition", {}), players_handler)
		if cands.is_empty():
			continue
		has_valid_eff = true
		var b_raw = eff.get("Buffs", [])
		var b_list: Array = b_raw if typeof(b_raw) == TYPE_ARRAY else [b_raw]
		for b in b_list:
			if typeof(b) != TYPE_DICTIONARY:
				continue
			match str(b.get("Name", "")):
				"Heal":
					if hp_ratio < 0.72:
						score += 11.0 * (1.0 - hp_ratio)
				"Reduce Skills Cooldown":
					if has_active_cd:
						score += 5.0
				"ATK Up", "ATK Up X", "Def Up X", "Attack Range Set":
					if nearest_dist <= 4:
						score += 8.0
				"Charm", "Paralysis", "Def Down X", "NP Discharge":
					score += 9.0
				"NP Charge":
					# Не сливаем 6 НФ ради +3 НФ самому себе, если союзников нет или некому лечиться
					if players_handler.get_allies_char_infos(bot_char).size() > 1:
						score += 4.0
				_:
					score += 3.0
	return score if has_valid_eff else 0.0

func _pick_best_skill(bot_char: CharInfo, diff: String, _enemies: Array[CharInfo], nearest_dist: int) -> Dictionary:
	var node = bot_char.get_node()
	if not node.skills_enabled or node.skills == null or node.skills.is_empty():
		return {}
	if diff == "Easy" and randf() > 0.35:
		return {}
		
	var max_hp: int = stats_handler.get_char_info_max_hp(bot_char)
	var hp_ratio: float = float(node.hp) / max(1.0, float(max_hp))
	var cur_np: int = int(node.phantasm_charge)
	var skills_handler: Node = players_handler.skills_handler
	
	var best_score: float = 0.0
	var best_pick: Dictionary = {}
	
	var slot_entries: Array[Dictionary] = [
		{"name": "First Skill", "skill_id": 0, "class_skill_id": 0},
		{"name": "Second Skill", "skill_id": 1, "class_skill_id": 0},
		{"name": "Third Skill", "skill_id": 2, "class_skill_id": 0}
	]
	for cls_i in range(1, 6):
		var cname: String = "Class Skill " + str(cls_i)
		if node.skills.has(cname):
			slot_entries.append({"name": cname, "skill_id": 3, "class_skill_id": cls_i})
			
	for slot in slot_entries:
		var s_name: String = slot["name"]
		if not node.skills.has(s_name):
			continue
		var s_info: Dictionary = node.skills[s_name]
		if s_info.get("Type", "") == "Weapon Change":
			continue # бот держит базовое оружие, чтобы не тратить ходы на переключение туда-сюда
		if not _can_bot_cast_skill_silently(bot_char, slot["skill_id"], slot["class_skill_id"], skills_handler):
			continue
			
		var score: float = _score_skill(bot_char, s_info, diff, hp_ratio, cur_np, nearest_dist)
		if diff == "Easy":
			score = randf_range(0.5, 5.0) if score > 0.0 else 0.0
		if score > best_score:
			best_score = score
			best_pick = {"skill_id": slot["skill_id"], "class_skill_id": slot["class_skill_id"]}
			
	return best_pick

func _can_bot_cast_skill_silently(bot_char: CharInfo, skill_id: int, class_skill_id: int, skills_handler: Node) -> bool:
	var node = bot_char.get_node()
	var s_name: String = skills_handler._get_skill_name_by_ids(skill_id, class_skill_id)
	if s_name == "" or not node.skills.has(s_name):
		return false
	var s_info: Dictionary = node.skills[s_name]
	var cd_idx: int = skills_handler._get_skill_cooldown_index(skill_id, class_skill_id)
	if cd_idx < 0 or cd_idx >= node.skill_cooldowns.size():
		return false
	var cd_val = node.skill_cooldowns[cd_idx]
	if is_nan(cd_val) or cd_val > 0:
		return false
	if node.summon_check and int(node.game_stats.get("skill_used_this_turn", 0)) >= 1:
		return false
	if s_info.get("Consume Action", true) and turns_handler.get_action_points(bot_char.pu_id) < 1:
		return false
	if not buffs_handler.char_info_has_active_buff(bot_char, "Skill Seal").is_empty():
		return false
	var max_s_turn: Dictionary = buffs_handler.char_info_has_active_buff(bot_char, "Maximum Skills Per Turn")
	if not max_s_turn.is_empty() and node.game_stats.get("skill_used_this_turn", 0) >= int(max_s_turn.get("Power", 1)):
		return false
	var max_s_total: Dictionary = buffs_handler.char_info_has_active_buff(bot_char, "Maximum Skills Total")
	if not max_s_total.is_empty() and int(max_s_total.get("Power", 0)) <= 0:
		return false
	if s_info.has("Cost"):
		if not skills_handler.check_if_char_info_has_skill_currency(bot_char, str(s_info["Cost"].get("Currency", "")), int(s_info["Cost"].get("Amount", 0))):
			return false
	var effs: Array = s_info.get("Effect", [])
	var me_buff: Dictionary = skills_handler._find_buff_in_effects(effs, "Madness Enhancement")
	if not me_buff.is_empty() and not buffs_handler.can_char_info_use_madness_enhancement(bot_char, me_buff):
		return false
	if skills_handler._effect_contains_buff_name(effs, "Field Creation"):
		var cur_cell: int = field.get_current_cell_id_for_char_info(bot_char)
		if cur_cell == -1 or not field.cell_preference.get(cur_cell, {}).is_empty():
			return false
	if skills_handler._effect_contains_buff_name(effs, "Faceless Moon") and node.last_rolled_dice.is_empty():
		return false
	for eff in effs:
		if typeof(eff) == TYPE_DICTIONARY and eff.has("Choose Buff"):
			var any_ok: bool = false
			for opt in eff["Choose Buff"].values():
				if typeof(opt) != TYPE_DICTIONARY:
					continue
				var opt_cost: Dictionary = opt.get("Cost", {})
				if opt_cost.is_empty() or skills_handler.check_if_char_info_has_skill_currency(
					bot_char, str(opt_cost.get("Currency", "")), int(opt_cost.get("Amount", 0))
				):
					any_ok = true
					break
			if not any_ok:
				return false
	return true

func _score_skill(bot_char: CharInfo, s_info: Dictionary, diff: String, hp_ratio: float, cur_np: int, nearest_dist: int) -> float:
	var score: float = 0.0
	var ap: int = turns_handler.get_action_points(bot_char.pu_id)
	var effs: Array = s_info.get("Effect", [])
	
	for eff in effs:
		if typeof(eff) != TYPE_DICTIONARY:
			continue
		if eff.has("Choose Buff"):
			# Не тратим ОД впустую на сложный Choose Buff, если враг далеко и нет хила
			score += 3.0 if nearest_dist <= 4 else 1.5
			continue
		var cast_low: String = str(eff.get("Cast", "Self")).to_lower()
		var buffs_raw = eff.get("Buffs", [])
		var b_list: Array = buffs_raw if typeof(buffs_raw) == TYPE_ARRAY else [buffs_raw]
		
		# Проверяем, есть ли вообще цели для направленного вражеского дебаффа
		if "enemie" in cast_low or "enemy" in cast_low:
			var rng_val: int = int(eff.get("Cast Range", 99))
			if "in range" in cast_low and players_handler.get_enemies_in_range(bot_char, rng_val).is_empty():
				return 0.0
				
		for b in b_list:
			if typeof(b) != TYPE_DICTIONARY:
				continue
			var b_name: String = str(b.get("Name", ""))
			match b_name:
				"Heal", "Restore HP Each Turn":
					if hp_ratio < 0.72:
						score += 10.0 * (1.0 - hp_ratio)
				"NP Charge", "Charge NP":
					var gain: int = int(b.get("Power", 1))
					if cur_np < 6 and cur_np + gain >= 6:
						score += 9.0
					elif cur_np < 12:
						score += 4.5
				"ATK Up", "ATK Up X", "ATK UP X", "Critical Hit Rate Up", "Critical Strength Up", "Critical Strength Up X", "NP Strength Up", "NP Strength Up X":
					if nearest_dist <= max(3, stats_handler.get_char_info_attack_range(bot_char) + 1) and (ap >= 2 or not s_info.get("Consume Action", true)):
						score += 6.5 if diff == "Hard" else 4.5
				"Madness Enhancement":
					if nearest_dist <= 2 and ap >= 2:
						score += 7.5
				"Evade", "Invincible", "Invincibility", "Anti-Purge Defense", "Def Up", "Def Up X", "Damage Cut", "Guts":
					if nearest_dist <= 4:
						score += 5.0 + (3.0 if hp_ratio < 0.6 else 0.0)
				"Paralysis", "Stun", "Charm", "Def Down", "DEF Down", "Def Down X", "NP Discharge", "Instant-Kill":
					score += 6.5
				"Field Creation":
					score += 8.0
				"Additional Move":
					if nearest_dist > stats_handler.get_char_info_attack_range(bot_char):
						score += 5.5
				"Create New Field Cell", "Appearance Change", "Faceless Moon":
					# Не спамим ситуативные/дебаг навыки без надобности
					if b_name == "Faceless Moon" and int(bot_char.get_node().last_rolled_dice.get("main_dice", 0)) >= 5:
						score += 7.0
				_:
					score += 1.5
					
	return score

func _pick_best_phantasm(bot_char: CharInfo, diff: String, enemies: Array[CharInfo]) -> String:
	var node = bot_char.get_node()
	if not node.can_use_phantasm or node.phantasms == null or node.phantasms.is_empty():
		return ""
	if not buffs_handler.char_info_has_active_buff(bot_char, "NP Seal").is_empty():
		return ""
	var cur_np: int = int(node.phantasm_charge)
	var cur_ap: int = turns_handler.get_action_points(bot_char.pu_id)
	var has_oc_up: bool = not buffs_handler.char_info_has_active_buff(bot_char, "Overcharge Up").is_empty()
	var nearest_dist: int = _get_distance_to_nearest_enemy(bot_char, enemies)
	
	var best_id: String = ""
	var best_score: float = 0.0
	
	for p_name in node.phantasms.keys():
		var p_data: Dictionary = node.phantasms[p_name]
		var act_type: String = str(p_data.get("Activation Type", "Active"))
		if (act_type in ["Reactive", "Passive"]) and not bool(p_data.get("Allow Manual Cast", false)):
			continue
		var sorted: Array = phantasms_handler._get_sorted_overcharges(p_data.get("Overcharges", {}))
		if sorted.is_empty():
			continue
			
		var best_tier_idx: int = -1
		for i in range(sorted.size()):
			if int(sorted[i]["cost"]) <= cur_np:
				best_tier_idx = i
		if best_tier_idx == -1:
			continue
			
		var eff_idx: int = min(best_tier_idx + 1, sorted.size() - 1) if has_oc_up else best_tier_idx
		var cfg: Dictionary = sorted[eff_idx]["config"]
		if cfg.get("Consume Action", true) and cur_ap < 1:
			continue
			
		if diff == "Hard" and sorted.size() > 1 and best_tier_idx == 0 and cur_np >= 10 and cur_np < int(sorted[1]["cost"]):
			var max_hp: int = stats_handler.get_char_info_max_hp(bot_char)
			if float(node.hp) / max(1.0, float(max_hp)) > 0.55:
				continue
				
		var attack_type: String = str(cfg.get("Attack Type", "Buff Granting"))
		var score: float = 0.0
		match attack_type:
			"Buff Granting":
				score = _score_buff_granting_np(bot_char, cfg, nearest_dist)
			"Single In Range":
				var rng_val: int = int(cfg.get("Range", 1))
				var in_rng: Array[CharInfo] = players_handler.get_enemies_in_range(bot_char, rng_val).filter(
					func(e): return players_handler.can_char_info_attack_char_info(bot_char, e)
				)
				in_rng = players_handler.get_active_taunt_targets_for_attacker(bot_char, in_rng)
				if not in_rng.is_empty():
					score = 12.0 + float(in_rng.size()) * 2.5 + float(eff_idx) * 4.0
			"All Enemies In Range", "Bomb":
				var rng_val: int = int(cfg.get("Range", 1))
				var in_rng: Array[CharInfo] = players_handler.get_enemies_in_range(bot_char, rng_val).filter(
					func(e): return players_handler.can_char_info_attack_char_info(bot_char, e)
				)
				if not in_rng.is_empty():
					score = 12.0 + float(in_rng.size()) * 2.5 + float(eff_idx) * 4.0
			"All Field Enemies":
				if not enemies.is_empty():
					score = 12.0 + float(enemies.size()) * 2.0 + float(eff_idx) * 4.0
			"Line", "Dash":
				var rng_val: int = int(cfg.get("Range", 3))
				var line_enemies: Array[CharInfo] = players_handler.get_enemies_in_range(bot_char, rng_val).filter(
					func(e): return players_handler.can_char_info_attack_char_info(bot_char, e)
				)
				if not line_enemies.is_empty():
					score = 11.0 + float(eff_idx) * 4.0
					
		if score > best_score:
			best_score = score
			best_id = "%s::%d" % [p_name, best_tier_idx]
			
	return best_id

func _pick_best_attack(bot_char: CharInfo, diff: String) -> Dictionary:
	var can_magic: bool = stats_handler.can_char_info_use_magic_attack(bot_char)
	var types_to_try: Array[String] = [Globals.DAMAGE_TYPE.PHYSICAL]
	if can_magic:
		types_to_try.append(Globals.DAMAGE_TYPE.MAGICAL)
		
	var best_score: float = -1.0
	var best_plan: Dictionary = {}
	
	for dmg_type in types_to_try:
		var rng_val: int = 3 if dmg_type == Globals.DAMAGE_TYPE.MAGICAL else stats_handler.get_char_info_attack_range(bot_char)
		var cells_ids: Array = field.get_cells_ids_with_enemies_available_to_attack_for_char_info_in_range(bot_char, rng_val)
		var cands: Array = []
		var enemies_pu_ids: Array = players_handler.teams_handler.get_enemies_pu_ids(bot_char.pu_id)
		for cid in cells_ids:
			for ci: CharInfo in field.cell_id_to_char_infos[cid]:
				# Бот атакует только врагов (не союзников)
				if (ci.pu_id in enemies_pu_ids) and players_handler.can_char_info_attack_char_info(bot_char, ci):
					cands.append(ci)
		var final_targets: Array[CharInfo] = players_handler.get_active_taunt_targets_for_attacker(bot_char, cands)
		
		for target in final_targets:
			var score: float = _score_attack_target(bot_char, target, dmg_type, diff)
			if score > best_score:
				best_score = score
				best_plan = {"target_uid": target.get_uniq_id(), "damage_type": dmg_type}
				
	return best_plan

func _score_attack_target(bot_char: CharInfo, target: CharInfo, dmg_type: String, diff: String) -> float:
	if diff == "Easy":
		return randf_range(1.0, 10.0) + (2.0 if dmg_type == Globals.DAMAGE_TYPE.PHYSICAL else 0.0)
		
	var t_node = target.get_node()
	var est_calc: Dictionary = damage_calculation.calculate_damage_to_take(
		bot_char, target, {"main_dice": 4, "crit_dice": 1}, {"defence_dice": 2}, dmg_type, "regular", {}
	)
	var est_dmg: float = float(est_calc.get("damage", 1))
	var score: float = est_dmg * 4.5
	
	# Бонус приоритета для врага на территории кастера с игнором маг. защиты
	if dmg_type == Globals.DAMAGE_TYPE.MAGICAL:
		var atk_cell: int = field.get_current_cell_id_for_char_info(bot_char)
		var def_cell: int = field.get_current_cell_id_for_char_info(target)
		var my_uid: String = bot_char.get_uniq_id()
		var atk_cfg: Dictionary = field.cell_preference.get(atk_cell, {})
		var def_cfg: Dictionary = field.cell_preference.get(def_cell, {})
		if atk_cfg.get("Owner", "") == my_uid and atk_cfg.get("Ignore Magical Defence", false) \
		and def_cfg.get("Owner", "") == my_uid and def_cfg.get("Ignore Magical Defence", false):
			score += 8.0
			
	if diff == "Normal":
		score += max(0.0, 40.0 - float(t_node.hp)) * 0.35
		return score
		
	# Hard: добивание, избегание щитов, приоритет реального урона и высоких НФ
	if est_calc.get("evaded_by_buff", false):
		score *= 0.2
	elif est_calc.get("zero_by_invincible", false):
		score *= 0.3
	if est_dmg >= float(t_node.hp) and not est_calc.get("evaded_by_buff", false) and not est_calc.get("zero_by_invincible", false):
		score += 50.0
	score += float(t_node.phantasm_charge) * 1.2
	score += max(0.0, 40.0 - float(t_node.hp)) * 0.25
	return score

func _pick_best_move_cell(bot_char: CharInfo, move_cells: Array[int], diff: String, enemies: Array[CharInfo]) -> int:
	if move_cells.is_empty():
		return -1
	if diff == "Easy" and randf() < 0.35:
		return move_cells[randi() % move_cells.size()]
		
	var atk_range: int = stats_handler.get_char_info_attack_range(bot_char)
	if stats_handler.can_char_info_use_magic_attack(bot_char):
		atk_range = max(atk_range, 3)
	var my_cell: int = field.get_current_cell_id_for_char_info(bot_char)
	var my_uid: String = bot_char.get_uniq_id()
	
	# Выбираем целевого врага (приоритет провокаторам, иначе ближайший/раненный)
	var taunters: Array[CharInfo] = players_handler.get_active_taunting_enemies(bot_char)
	var focus_list: Array[CharInfo] = taunters if not taunters.is_empty() else enemies
	var focus_enemy: CharInfo = focus_list[0]
	var best_enemy_d: int = 999
	for e in focus_list:
		var d: int = field.get_shortest_distance(my_cell, field.get_current_cell_id_for_char_info(e))
		if d >= 0 and d < best_enemy_d:
			best_enemy_d = d
			focus_enemy = e
			
	var focus_cell: int = field.get_current_cell_id_for_char_info(focus_enemy)
	var cur_dist: int = field.get_shortest_distance(my_cell, focus_cell)
	
	# На Hard дальнобойный слуга не подходит вплотную, если уже на идеальной дистанции (кроме Taunt)
	if diff == "Hard" and taunters.is_empty() and atk_range >= 2 and cur_dist == atk_range:
		return -1
		
	var best_cell: int = move_cells[0]
	var best_score: float = -9999.0
	for cid in move_cells:
		var d: int = field.get_shortest_distance(cid, focus_cell)
		if d < 0:
			continue
		var score: float = 0.0
		if diff == "Hard" and taunters.is_empty() and atk_range >= 2:
			score = -float(abs(d - atk_range)) * 5.0
		else:
			score = -float(d) * 5.0
			
		# На Hard ценим стояние на своей захваченной территории
		if diff == "Hard" and field.cell_preference.get(cid, {}).get("Owner", "") == my_uid:
			score += 3.0
		if score > best_score:
			best_score = score
			best_cell = cid
	return best_cell

# ==========================================
# 2. ОБРАБОТКА InputRequest ДЛЯ БОТА
# ==========================================

func on_input_requested(req: InputRequest) -> void:
	if not multiplayer.is_server() or req == null or req.target_char == null:
		return
	_input_token += 1
	var my_token: int = _input_token
	var req_id: String = req.request_id
	
	await get_tree().create_timer(THINK_DELAY_INPUT).timeout
	
	if my_token != _input_token or turns_handler.is_game_over:
		return
	if fsm.active_input_request == null or fsm.active_input_request.request_id != req_id:
		return
		
	var response: Dictionary = _build_input_response(req)
	fsm.submit_bot_input_response(req_id, response)

func _build_input_response(req: InputRequest) -> Dictionary:
	var bot_char: CharInfo = req.target_char
	var diff: String = _get_difficulty(bot_char)
	var payload: Dictionary = req.payload
	
	match req.type:
		InputRequest.Type.DICE_ROLL:
			return {"roll_requested": true}
			
		InputRequest.Type.DEFENSE_REACTION:
			return {"reaction": _choose_defense_reaction(bot_char, payload, diff)}
			
		InputRequest.Type.DAMAGE_TYPE:
			var can_magic: bool = bool(payload.get("can_magic", false))
			if not can_magic:
				return {"damage_type": Globals.DAMAGE_TYPE.PHYSICAL}
			if _planned_damage_type != "":
				var chosen_dt: String = _planned_damage_type
				_planned_damage_type = ""
				return {"damage_type": chosen_dt}
			if diff == "Easy":
				return {"damage_type": Globals.DAMAGE_TYPE.PHYSICAL if randf() < 0.7 else Globals.DAMAGE_TYPE.MAGICAL}
			var mag_p: int = stats_handler.get_char_info_magical_attack(bot_char)
			var phys_p: int = stats_handler.get_char_info_attack_power(bot_char)
			return {"damage_type": Globals.DAMAGE_TYPE.MAGICAL if mag_p > phys_p else Globals.DAMAGE_TYPE.PHYSICAL}
			
		InputRequest.Type.CELL_SELECT:
			var cells: Array = payload.get("cells", [])
			if cells.is_empty():
				return {"cancelled": true}
			var typed_cells: Array[int] = []
			for c in cells:
				typed_cells.append(int(c))
			if req.resume_action_name == "Phantasm Line Cell Selected":
				return {"cell_id": _choose_phantasm_line_cell(bot_char, typed_cells, req.resume_context)}
			var enemies: Array[CharInfo] = players_handler.get_enemies_char_infos(bot_char)
			var picked: int = _pick_best_move_cell(bot_char, typed_cells, diff, enemies)
			return {"cell_id": picked if picked != -1 else typed_cells[0]}
			
		InputRequest.Type.CHAR_SELECT:
			var dics: Array = payload.get("char_info_dics", [])
			if dics.is_empty():
				return {"cancelled": true}
			return {"char_info_dic": _choose_char_target(bot_char, dics, req.resume_action_name, diff, req.resume_context)}
			
		InputRequest.Type.CONFIRM:
			return {"agreed": _choose_confirm(bot_char, req, diff)}
			
		InputRequest.Type.CHOICE_LIST:
			return _choose_from_list(payload, req.allow_cancel)
			
		InputRequest.Type.NEW_CELL_PLACE:
			var pos: Vector2 = _find_valid_new_cell_pos(bot_char)
			return {"pos_x": pos.x, "pos_y": pos.y}
			
		_:
			return {"agreed": true}

func _choose_defense_reaction(defender: CharInfo, payload: Dictionary, diff: String) -> String:
	var can_evade: bool = bool(payload.get("can_evade", false))
	var can_parry: bool = bool(payload.get("can_parry", false))
	var can_defence: bool = bool(payload.get("can_defence", false))
	var ignores_evade: bool = bool(payload.get("attacker_ignores_evade", false))
	
	var available: Array[String] = []
	if can_defence: available.append("Defence")
	if can_evade: available.append("Evade")
	if can_parry: available.append("Parry")
	if available.is_empty():
		return "None"
	if diff == "Easy":
		return available[randi() % available.size()]
		
	var atk_dices: Dictionary = payload.get("attacker_dices", {})
	var atk_main: int = int(atk_dices.get("main_dice", 3))
	
	# Если атака игнорирует уклонение — на Normal/Hard не тратим реакцию на Evade
	if ignores_evade:
		if can_parry and atk_main >= 2 and atk_main <= 5:
			return "Parry"
		return "Defence" if can_defence else available[0]
		
	if diff == "Hard":
		if not buffs_handler.char_info_has_active_buff(defender, "Evade").is_empty():
			return "Evade" if can_evade else available[0]
		if not buffs_handler.char_info_has_active_buff(defender, "Anti-Purge Defense").is_empty() \
		or not buffs_handler.char_info_has_active_buff(defender, "Invincible").is_empty():
			return "Evade" if can_evade else ("Defence" if can_defence else available[0])
			
	if can_evade and atk_main <= 3:
		return "Evade"
	if can_parry and atk_main >= 2 and atk_main <= 5:
		if diff == "Hard" and atk_main >= 4:
			return "Parry"
		elif diff == "Normal" and randf() < 0.45:
			return "Parry"
	if can_evade and atk_main <= 4:
		return "Evade"
	return "Defence" if can_defence else available[0]

func _choose_char_target(bot_char: CharInfo, dics: Array, resume_name: String, diff: String, ctx: Dictionary) -> Dictionary:
	# 1) Если заранее запланировали цель — берём её
	if _planned_target_uid != "":
		var want_uid: String = _planned_target_uid
		_planned_target_uid = ""
		for d in dics:
			var ci: CharInfo = CharInfo.from_dictionary(d)
			if ci != null and ci.get_uniq_id() == want_uid:
				return d
				
	# 2) Выбор юнита для хода — основной слуга (unit_id == 0) в приоритете
	if resume_name == "Turn Unit Selected":
		for d in dics:
			if int(d.get("unit_id", -1)) == 0:
				return d
		return dics[0]
		
	# 3) Центр AoE-бомбы (максимум ВРАГОВ бота в AOE_Range вокруг выбранной цели)
	if resume_name == "Phantasm Bomb Center Selected":
		var aoe_r: int = int(ctx.get("phantasm_config", {}).get("AOE_Range", 1))
		var enemies_pu: Array = players_handler.teams_handler.get_enemies_pu_ids(bot_char.pu_id)
		var best_dic: Dictionary = dics[0]
		var best_cnt: int = -1
		for d in dics:
			var ci: CharInfo = CharInfo.from_dictionary(d)
			var cnt: int = 0
			for other: CharInfo in players_handler.get_char_infos_in_range(ci, aoe_r, true):
				if other.pu_id in enemies_pu:
					cnt += 1
			if cnt > best_cnt:
				best_cnt = cnt
				best_dic = d
		return best_dic
		
	# 4) Для союзных навыков — выбираем самого раненого (меньше всего ОЗ)
	var allies_pu: Array = players_handler.teams_handler.get_allies_pu_ids(bot_char.pu_id)
	var all_are_allies: bool = true
	for d in dics:
		if not (str(d.get("pu_id", "")) in allies_pu):
			all_are_allies = false
			break
	if all_are_allies:
		var lowest_dic: Dictionary = dics[0]
		var lowest_hp: int = 9999
		for d in dics:
			var ci: CharInfo = CharInfo.from_dictionary(d)
			if ci != null and ci.is_valid() and int(ci.get_node().hp) < lowest_hp:
				lowest_hp = int(ci.get_node().hp)
				lowest_dic = d
		return lowest_dic
		
	# 5) Для врагов — приоритет по очкам с учётом реального типа урона (Physical/Magical)
	var eval_dmg_type: String = str(ctx.get("damage_type", Globals.DAMAGE_TYPE.PHYSICAL))
	var best_dic: Dictionary = dics[0]
	var best_score: float = -9999.0
	for d in dics:
		var ci: CharInfo = CharInfo.from_dictionary(d)
		if ci == null or not ci.is_valid():
			continue
		var s: float = _score_attack_target(bot_char, ci, eval_dmg_type, diff)
		if s > best_score:
			best_score = s
			best_dic = d
	return best_dic

# Заменить _choose_phantasm_line_cell полностью:
func _choose_phantasm_line_cell(bot_char: CharInfo, next_cells: Array[int], ctx: Dictionary) -> int:
	var last_cell: int = int(ctx.get("last_cell_id", -1))
	var start_cell: int = int(ctx.get("start_cell_id", -1))
	var line_cells: Array = ctx.get("line_cells", [])
	var steps_left: int = int(ctx.get("steps_left", 1))
	
	var enemies: Array[CharInfo] = players_handler.get_enemies_char_infos(bot_char).filter(
		func(e): return players_handler.can_char_info_attack_char_info(bot_char, e)
	)
	var all_enemy_cells: Array[int] = []
	var unhit_enemy_cells: Array[int] = []
	var already_hit_count: int = 0
	for e in enemies:
		var ec: int = field.get_current_cell_id_for_char_info(e)
		if ec == -1:
			continue
		if not (ec in all_enemy_cells):
			all_enemy_cells.append(ec)
		if ec in line_cells:
			already_hit_count += 1
		elif not (ec in unhit_enemy_cells):
			unhit_enemy_cells.append(ec)
			
	var forward_cells: Array[int] = []
	for cid in next_cells:
		if cid != last_cell or line_cells.is_empty():
			forward_cells.append(cid)
			
	if forward_cells.is_empty():
		return last_cell if (last_cell in next_cells) else next_cells[0]
		
	var max_extra_reach: int = max(0, steps_left - 1)
	var best_cell: int = forward_cells[0]
	var best_score: float = -999999.0
	var any_can_reach_unhit: bool = false
	
	for cand in forward_cells:
		# BFS от cand в пределах оставшихся шагов, не заходя на start_cell и уже пройденную линию
		var visited: Dictionary = {start_cell: true}
		for lc in line_cells:
			visited[int(lc)] = true
		visited[cand] = true
		
		var queue: Array = [[cand, 0]]
		var reachable_unhit: int = 1 if (cand in unhit_enemy_cells) else 0
		var hit_set: Dictionary = {}
		if cand in unhit_enemy_cells:
			hit_set[cand] = true
			
		while not queue.is_empty():
			var cur: Array = queue.pop_front()
			var c_id: int = cur[0]
			var depth: int = cur[1]
			if depth >= max_extra_reach:
				continue
			for nb in field.get_cell_neighbors(c_id):
				if visited.has(nb) or field.cell_preference.get(nb, {}).has("Blocked"):
					continue
				visited[nb] = true
				if (nb in unhit_enemy_cells) and not hit_set.has(nb):
					hit_set[nb] = true
					reachable_unhit += 1
				queue.append([nb, depth + 1])
				
		if reachable_unhit > 0:
			any_can_reach_unhit = true
			
		var min_dist: int = 999
		var target_pool: Array[int] = unhit_enemy_cells if not unhit_enemy_cells.is_empty() else all_enemy_cells
		for ec in target_pool:
			var d: int = field.get_shortest_distance(cand, ec)
			if d >= 0 and d < min_dist:
				min_dist = d
				
		var score: float = (100.0 if (cand in unhit_enemy_cells) else 0.0) + float(reachable_unhit) * 25.0 - float(min_dist) * 2.0
		if score > best_score:
			best_score = score
			best_cell = cand
			
	# Досрочно завершаем линию только если уже задели врага и новых врагов в остатке шагов не достать
	if already_hit_count > 0 and not any_can_reach_unhit and (last_cell in next_cells) and not line_cells.is_empty():
		return last_cell
	return best_cell

func _choose_confirm(bot_char: CharInfo, req: InputRequest, diff: String) -> bool:
	match req.resume_action_name:
		"Attack Confirmed":
			return true
		"Counter Attack Confirmed":
			var target: CharInfo = CharInfo.from_dictionary(req.resume_context.get("counter_defender_dic", {}))
			if target != null and not (target.pu_id in players_handler.teams_handler.get_enemies_pu_ids(bot_char.pu_id)):
				return false # не контратакуем союзника
			return true if diff != "Easy" else (randf() < 0.5)
		"Dice Reroll Confirmed":
			if diff == "Easy":
				return false
			var rolled: int = int(req.resume_context.get("dice_result", {}).get("main_dice", 3))
			return rolled <= (3 if diff == "Hard" else 2)
		"Skill Field Manipulation Mode Chosen":
			return true # Capture
		"Presence Concealment Choice":
			return false # ждём полный срок, чтобы не терять ход
		"Interrupt Prompt Answered":
			return diff != "Easy"
		"Diplomacy Alliance Answered":
			return false
		_:
			return true

func _choose_from_list(payload: Dictionary, allow_cancel: bool) -> Dictionary:
	var choices: Array = payload.get("choices", [])
	var usable: Array = choices.filter(func(c): return bool(c.get("can_use", true)))
	if usable.is_empty():
		return {"cancelled": true} if allow_cancel else {"choice_id": ""}
		
	if _planned_choice_id != "":
		var want: String = _planned_choice_id
		_planned_choice_id = ""
		for ch in usable:
			if str(ch.get("id", "")) == want:
				return {"choice_id": want}
				
	return {"choice_id": str(usable[0].get("id", ""))}

func _find_valid_new_cell_pos(bot_char: CharInfo) -> Vector2:
	var cur_cell: int = field.get_current_cell_id_for_char_info(bot_char)
	var base: Vector2 = field.points[cur_cell] if (cur_cell >= 0 and cur_cell < field.points.size()) else Vector2(15.0, 10.0)
	for attempt in range(24):
		var angle: float = attempt * (TAU / 24.0)
		var cand: Vector2 = base + Vector2(cos(angle), sin(angle)) * 3.0
		var ok: bool = true
		for p in field.points:
			if p.distance_to(cand) < field.NEW_CELL_MIN_DISTANCE + 0.2:
				ok = false
				break
		if ok:
			return cand
	return Vector2(1.0, 1.0)

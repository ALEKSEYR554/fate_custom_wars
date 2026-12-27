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
var _summon_stats_cache: Dictionary = {}

var _default_weights: Dictionary = BotWeights.get_default_weights()

func _get_weights(char_info: CharInfo) -> Dictionary:
	if char_info != null and Globals.pu_id_player_info.has(char_info.pu_id):
		var p_info: PeerInfo = Globals.pu_id_player_info[char_info.pu_id]
		if not p_info.bot_weights.is_empty():
			return p_info.bot_weights
	return _default_weights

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
	if Globals.fast_sim:
		call_deferred("_execute_turn_action", bot_char, my_token)
		return
	await get_tree().create_timer(THINK_DELAY_TURN).timeout
	_execute_turn_action(bot_char, my_token)

func _execute_turn_action(bot_char: CharInfo, my_token: int) -> void:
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
	var w: Dictionary = _get_weights(bot_char)
	
	if hp_ratio <= float(w["cs_heal_hp_ratio"]) and not preserve_revive:
		_used_cs_this_turn = true
		return "Heal"
		
	if only_heal:
		return ""
		
	if turns_handler.get_action_points(bot_char.pu_id) >= 1 and int(node.phantasm_charge) < 6:
		var off_info: Dictionary = _has_offensive_np_in_range(bot_char, enemies)
		if off_info.get("has_offensive", false):
			var worth_spending: bool = (not preserve_revive) or (diff == "Hard" and off_info.get("can_kill", false))
			if worth_spending and (diff == "Hard" or randf() < float(w["cs_np_normal_chance"])):
				_used_cs_this_turn = true
				return "NP Charge"
				
	if diff == "Hard" and not preserve_revive and nearest_dist >= int(w["cs_moves_min_dist"]) and nearest_dist <= int(w["cs_moves_max_dist"]) and node.additional_moves == 0:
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
	var w: Dictionary = _get_weights(bot_char)
	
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
					var min_hp_ratio: float = hp_ratio
					for c: CharInfo in cands:
						if c.is_valid() and not c.get_node().total_dead:
							var c_max: float = maxf(1.0, float(stats_handler.get_char_info_max_hp(c)))
							min_hp_ratio = minf(min_hp_ratio, float(c.get_node().hp) / c_max)
					if min_hp_ratio < float(w["heal_hp_threshold"]):
						score += float(w["np_heal_score_mult"]) * (1.0 - min_hp_ratio)
				"Reduce Skills Cooldown":
					if has_active_cd:
						score += float(w["np_cd_reduce_score"])
				"ATK Up", "ATK Up X", "Def Up X", "Attack Range Set":
					if nearest_dist <= int(w["np_buff_close_dist"]):
						score += float(w["np_buff_atk_def_score"])
				"Charm", "Paralysis", "Def Down X", "NP Discharge":
					score += float(w["np_debuff_score"])
				"Dice +", "Dice Reroll":
					score += 2.0
				"NP Charge":
					# Не сливаем 6 НФ ради +3 НФ самому себе, если союзников нет или некому лечиться
					if players_handler.get_allies_char_infos(bot_char).size() > 1:
						score += float(w["np_team_charge_score"])
				_:
					score += float(w["np_other_buff_score"])
	return score if has_valid_eff else 0.0

func _get_summon_preview_stats(bot_char: CharInfo, summon_buff: Dictionary) -> Dictionary:
	var summon_name: String = str(summon_buff.get("Summon Name", ""))
	if summon_name == "":
		return {}
	var data_loc: String = str(summon_buff.get("Servant Data Location", "Main"))
	var full_folder: String = (bot_char.get_node().servant_name + "/" + summon_name) if data_loc == "Sub" else summon_name
	if _summon_stats_cache.has(full_folder):
		return _summon_stats_cache[full_folder]

	var just_name: String = full_folder.get_file()
	var full_path: String = Globals.servants_folder + full_folder + "/" + just_name + ".gd"
	var disk_path: String = ProjectSettings.globalize_path(full_path) if full_path.begins_with("res://") else full_path
	var resolved: Dictionary = {}
	if FileAccess.file_exists(disk_path):
		var src: String = FileAccess.get_file_as_string(disk_path)
		var compiled := GDScript.new()
		compiled.set_source_code(src)
		if compiled.reload() == OK:
			var inst = compiled.new()
			var const_map: Dictionary = compiled.get_script_constant_map()
			var raw_ds: Dictionary = const_map["default_stats"] if const_map.has("default_stats") else (inst.default_stats if "default_stats" in inst and inst.default_stats != null else {})
			resolved = ServantStatsResolver.resolve_stats(raw_ds)
			if inst is Object and not (inst is RefCounted):
				inst.free()
	_summon_stats_cache[full_folder] = resolved
	return resolved

func _can_summon_more(bot_char: CharInfo, summon_buff: Dictionary) -> bool:
	var summon_name: String = str(summon_buff.get("Summon Name", ""))
	if summon_name == "":
		return false
	var data_loc: String = str(summon_buff.get("Servant Data Location", "Main"))
	var full_folder: String = (bot_char.get_node().servant_name + "/" + summon_name) if data_loc == "Sub" else summon_name
	var limit_key: String = str(summon_buff.get("Limit Group", full_folder))
	var limit: int = int(summon_buff.get("Limit", 3))
	var count: int = 0
	for uid in Globals.pu_id_player_info[bot_char.pu_id].units.keys():
		var u = Globals.pu_id_player_info[bot_char.pu_id].units[uid]
		if is_instance_valid(u) and not u.total_dead and u.skill_uniq_summon_id == limit_key:
			count += 1
	if count >= limit:
		return false
	var my_cell: int = field.get_current_cell_id_for_char_info(bot_char)
	return not field.get_nearest_unoccupied_cells(my_cell).is_empty()

func _score_weapon_option(bot_char: CharInfo, w_info: Dictionary, enemies: Array[CharInfo], nearest_dist: int) -> float:
	var w_dmg: int = int(w_info.get("Damage", 4))
	var w_rng: int = int(w_info.get("Range", 1))
	var one_hit: bool = bool(w_info.get("Is One Hit Per Turn", false))
	var ap: int = turns_handler.get_action_points(bot_char.pu_id)
	var hits_if_kept: int = 1 if one_hit else maxi(1, ap)

	# Учитываем реальный урон за ход (2 удара Косой по 4 = 8 лучше, чем 1 удар Молотом на 6)
	var score: float = float(w_dmg) * (1.0 + 0.65 * float(hits_if_kept - 1))
	if nearest_dist <= w_rng:
		score += 3.0
	else:
		# Шаг сближения стоит мало — не повод бросать Косу ради Лука с 2 урона и 8 КД
		score -= float(nearest_dist - w_rng) * 1.2

	if w_dmg <= 0:
		score -= 8.0

	var w_buffs_raw = w_info.get("Buff", [])
	var w_buffs: Array = w_buffs_raw if typeof(w_buffs_raw) == TYPE_ARRAY else ([w_buffs_raw] if typeof(w_buffs_raw) == TYPE_DICTIONARY else [])
	for b in w_buffs:
		if typeof(b) != TYPE_DICTIONARY:
			continue
		match str(b.get("Name", "")):
			"Ignore Defence", "Ignore Defense", "Ignore DEF Buffs":
				score += 1.0
				for e in enemies:
					if not buffs_handler.char_info_has_active_buff(e, "Def Up").is_empty() \
					or not buffs_handler.char_info_has_active_buff(e, "Def Up X").is_empty():
						score += 2.5
						break
			"Agility Set":
				score += 1.5
			"Magical Defence Set":
				for e in enemies:
					if stats_handler.can_char_info_use_magic_attack(e):
						score += 2.5
						break
	return score

func _pick_best_weapon_change(bot_char: CharInfo, s_info: Dictionary, cd_val: float, enemies: Array[CharInfo], nearest_dist: int) -> Dictionary:
	# Не тратим последнее 1 ОД на смену оружия, если не сможем ударить в этот ход
	if bool(s_info.get("Consume Action", true)) and turns_handler.get_action_points(bot_char.pu_id) < 2:
		return {}
	var weapons: Dictionary = s_info.get("weapons", {})
	if weapons.is_empty():
		return {}
	var node = bot_char.get_node()
	var base_w: String = str(weapons.keys()[0])
	var cur_w: String = str(node.current_weapon)
	if cur_w == "" or not weapons.has(cur_w):
		cur_w = base_w

	var cur_score: float = _score_weapon_option(bot_char, weapons[cur_w], enemies, nearest_dist)
	var on_cd: bool = is_nan(cd_val) or cd_val > 0.0
	var free_unequip: bool = bool(s_info.get("free_unequip", false))

	var best_w: String = ""
	var best_score: float = -9999.0
	for w_name in weapons.keys():
		if str(w_name) == cur_w:
			continue
		if on_cd and not (free_unequip and str(w_name) == base_w):
			continue
		var s: float = _score_weapon_option(bot_char, weapons[w_name], enemies, nearest_dist)
		if s > best_score:
			best_score = s
			best_w = str(w_name)

	var margin: float = 1.5 if (free_unequip and best_w == base_w) else 3.0
	if best_w != "" and best_score >= cur_score + margin:
		return {"weapon": best_w, "score": best_score - cur_score + 4.0}
	return {}


func _pick_best_skill(bot_char: CharInfo, diff: String, enemies: Array[CharInfo], nearest_dist: int) -> Dictionary:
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
	var best_choice_id: String = ""

	var slot_entries: Array[Dictionary] = [
		{"name": "First Skill", "skill_id": 0, "class_skill_id": 0},
		{"name": "Second Skill", "skill_id": 1, "class_skill_id": 0},
		{"name": "Third Skill", "skill_id": 2, "class_skill_id": 0}
	]
	for cls_i in range(1, 100):
		var cname: String = "Class Skill " + str(cls_i)
		if node.skills.has(cname):
			slot_entries.append({"name": cname, "skill_id": 3, "class_skill_id": cls_i})

	for slot in slot_entries:
		var s_name: String = slot["name"]
		if not node.skills.has(s_name):
			continue
		var s_info: Dictionary = node.skills[s_name]
		if not _can_bot_cast_skill_silently(bot_char, slot["skill_id"], slot["class_skill_id"], skills_handler):
			continue

		var eval_res: Dictionary = _evaluate_skill_with_choice(bot_char, s_info, slot, diff, hp_ratio, cur_np, enemies, nearest_dist)
		var score: float = float(eval_res["score"])
		if diff == "Easy":
			score = randf_range(0.5, 5.0) if score > 0.0 else 0.0
		if score > best_score:
			best_score = score
			best_pick = {"skill_id": slot["skill_id"], "class_skill_id": slot["class_skill_id"]}
			best_choice_id = str(eval_res.get("choice_id", ""))

	if not best_pick.is_empty() and best_choice_id != "":
		_planned_choice_id = best_choice_id
	return best_pick

func _evaluate_skill_with_choice(
	bot_char: CharInfo,
	s_info: Dictionary,
	slot: Dictionary,
	diff: String,
	hp_ratio: float,
	cur_np: int,
	enemies: Array[CharInfo],
	nearest_dist: int
) -> Dictionary:
	if s_info.get("Type", "") == "Weapon Change":
		var node = bot_char.get_node()
		var cd_idx: int = players_handler.skills_handler._get_skill_cooldown_index(slot["skill_id"], slot["class_skill_id"])
		var cd_val: float = float(node.skill_cooldowns[cd_idx]) if cd_idx >= 0 and cd_idx < node.skill_cooldowns.size() else 0.0
		var w_pick: Dictionary = _pick_best_weapon_change(bot_char, s_info, cd_val, enemies, nearest_dist)
		if w_pick.is_empty():
			return {"score": 0.0}
		return {"score": float(w_pick["score"]), "choice_id": str(w_pick["weapon"])}

	var score: float = 0.0
	var chosen_id: String = ""
	var consumes_ap: bool = bool(s_info.get("Consume Action", true))
	var effs: Array = s_info.get("Effect", [])

	for eff in effs:
		if typeof(eff) != TYPE_DICTIONARY:
			continue
		if eff.has("Choose Buff"):
			var opt_res: Dictionary = _score_choose_buff_effect(bot_char, eff["Choose Buff"], diff, hp_ratio, cur_np, nearest_dist, consumes_ap)
			score += float(opt_res["score"])
			if chosen_id == "" and str(opt_res.get("choice_id", "")) != "":
				chosen_id = str(opt_res["choice_id"])
		else:
			score += _score_single_effect_block(bot_char, eff, diff, hp_ratio, cur_np, nearest_dist, consumes_ap)

	# Штраф, если навык забирает 1 НФ прямо перед порогом Фантазма (например, Хакуно С2 при 6 НФ)
	if s_info.has("Cost") and str(s_info["Cost"].get("Currency", "")).to_upper() == "NP":
		var np_cost: int = int(s_info["Cost"].get("Amount", 0))
		if cur_np >= 6 and cur_np - np_cost < 6:
			score -= 6.0

	return {"score": maxf(0.0, score), "choice_id": chosen_id}


func _score_choose_buff_effect(
	bot_char: CharInfo,
	choose_dict: Dictionary,
	diff: String,
	hp_ratio: float,
	cur_np: int,
	nearest_dist: int,
	consumes_ap: bool
) -> Dictionary:
	var best_id: String = ""
	var best_score: float = 0.0
	var node = bot_char.get_node()
	var skills_handler: Node = players_handler.skills_handler

	for opt_key in choose_dict.keys():
		var opt = choose_dict[opt_key]
		if typeof(opt) != TYPE_DICTIONARY:
			continue
		var opt_cost: Dictionary = opt.get("Cost", {})
		if not opt_cost.is_empty():
			var curr: String = str(opt_cost.get("Currency", "")).to_upper()
			var amt: int = int(opt_cost.get("Amount", 0))
			if not skills_handler.check_if_char_info_has_skill_currency(bot_char, curr, amt):
				continue
			if curr == "HP" and int(node.hp) - amt <= 6:
				continue
		var opt_score: float = _score_single_effect_block(bot_char, opt, diff, hp_ratio, cur_np, nearest_dist, consumes_ap)
		if opt_score > best_score:
			best_score = opt_score
			best_id = str(opt_key)

	return {"score": best_score, "choice_id": best_id}

func _score_single_effect_block(
	bot_char: CharInfo,
	eff: Dictionary,
	diff: String,
	hp_ratio: float,
	cur_np: int,
	nearest_dist: int,
	consumes_ap: bool
) -> float:
	var skills_handler: Node = players_handler.skills_handler
	var cast_str: String = str(eff.get("Cast", "Self")).to_lower()
	var cands: Array = skills_handler._collect_cast_candidates(bot_char, cast_str, int(eff.get("Cast Range", 1)), [])
	cands = ConditionEvaluator.filter_char_infos_by_cast_condition(cands, eff.get("Cast Condition", {}), players_handler)
	if cands.is_empty():
		return 0.0

	var buffs_raw = eff.get("Buffs", [])
	var b_list: Array = buffs_raw if typeof(buffs_raw) == TYPE_ARRAY else [buffs_raw]
	var total: float = 0.0
	for b in b_list:
		if typeof(b) == TYPE_DICTIONARY:
			total += _score_single_buff_for_bot(bot_char, b, diff, hp_ratio, cur_np, nearest_dist, consumes_ap, cast_str, cands.size(), cands)
	return total

func _score_single_buff_for_bot(
	bot_char: CharInfo,
	b: Dictionary,
	diff: String,
	hp_ratio: float,
	cur_np: int,
	nearest_dist: int,
	consumes_ap: bool,
	cast_str: String = "self",
	target_count: int = 1,
	cands: Array = [] 
) -> float:
	var w: Dictionary = _get_weights(bot_char)
	var ap: int = turns_handler.get_action_points(bot_char.pu_id)
	var atk_range: int = stats_handler.get_char_info_attack_range(bot_char)
	if stats_handler.can_char_info_use_magic_attack(bot_char):
		atk_range = max(atk_range, 3)
	var b_name: String = str(b.get("Name", ""))

	# Если это триггерный бафф (напр. Evade/NP/Crit/Def Down on Attack, Restore NP Each Turn) — оцениваем внутренний эффект
	if b.has("Effect On Trigger") and typeof(b["Effect On Trigger"]) in [TYPE_DICTIONARY, TYPE_ARRAY]:
		var trig: String = str(b.get("Trigger", ""))
		var trig_mult: float = 0.85 if ("Attack" in trig) else 1.0
		if ("Attack" in trig) and nearest_dist > atk_range + 2:
			trig_mult = 0.35
		var eot = b["Effect On Trigger"]
		var eot_list: Array = eot if typeof(eot) == TYPE_ARRAY else [eot]
		var inner_sum: float = 0.0
		for sub_eff in eot_list:
			if typeof(sub_eff) != TYPE_DICTIONARY:
				continue
			var sb_raw = sub_eff.get("Buffs", [])
			var sb_list: Array = sb_raw if typeof(sb_raw) == TYPE_ARRAY else [sb_raw]
			for sb in sb_list:
				if typeof(sb) == TYPE_DICTIONARY:
					inner_sum += _score_single_buff_for_bot(bot_char, sb, diff, hp_ratio, cur_np, nearest_dist, consumes_ap, str(sub_eff.get("Cast", "Self")).to_lower(), 1)
		return inner_sum * trig_mult

	match b_name:
		"Heal", "Restore HP Each Turn":
			var thresh: float = float(w["heal_hp_threshold"])
			var mult: float = float(w["skill_heal_score_mult"])
			if cands.is_empty():
				return mult * (1.0 - hp_ratio) if hp_ratio < thresh else 0.0
			if "single" in cast_str:
				var min_ratio: float = 1.0
				for c: CharInfo in cands:
					if c.is_valid() and not c.get_node().total_dead:
						var m_hp: float = maxf(1.0, float(stats_handler.get_char_info_max_hp(c)))
						min_ratio = minf(min_ratio, float(c.get_node().hp) / m_hp)
				return mult * (1.0 - min_ratio) if min_ratio < thresh else 0.0
			var heal_sum: float = 0.0
			for c: CharInfo in cands:
				if c.is_valid() and not c.get_node().total_dead:
					var m_hp: float = maxf(1.0, float(stats_handler.get_char_info_max_hp(c)))
					var r: float = float(c.get_node().hp) / m_hp
					if r < thresh:
						heal_sum += mult * (1.0 - r)
			return heal_sum
		"NP Charge", "Charge NP":
			var gain: int = int(b.get("Power", 1))
			
			if cands.is_empty() or cast_str == "self":
				if cur_np < 6 and cur_np + gain >= 6:
					return float(w["skill_np_reach_6_score"])
				elif cur_np < 12:
					return float(w["skill_np_charge_score"])
				return 0.0
			
			var np_sum: float = 0.0
			for c: CharInfo in cands:
				if not c.is_valid() or c.get_node().total_dead:
					continue
				var c_np: int = int(c.get_node().phantasm_charge)
				if c_np < 6 and c_np + gain >= 6:
					np_sum += float(w["skill_np_reach_6_score"])
				elif c_np < 12:
					np_sum += float(w["skill_np_charge_score"])
			
			return np_sum
		"ATK Up", "ATK Up X", "ATK UP X", "Critical Hit Rate Up", "Critical Strength Up", "Critical Strength Up X", "NP Strength Up", "NP Strength Up X", "ATK Up Against Trait", "ATK Up X Against Trait", "Damage Plus", "Sure Hit", "Ignore Evade", "Ignore Defence", "Ignore Defense", "Ignore DEF Buffs", "Ignore Invincible", "Ignore Anti-Purge Defense":
			var atk_mult: float = 1.0 + (0.25 if target_count > 1 else 0.0)
			if nearest_dist <= max(3, atk_range + 1) and (ap >= 2 or not consumes_ap or bot_char.get_node().additional_attack > 0):
				var base_s: float = float(w["skill_atk_buff_score"]) if diff == "Hard" else float(w["skill_atk_buff_score"]) * 0.7
				return base_s * atk_mult
			return 0.0
		"Madness Enhancement":
			if nearest_dist <= 2 and ap >= 2:
				return float(w["skill_madness_score"])
			return 0.0
		"Evade", "Invincible", "Invincibility", "Anti-Purge Defense", "Def Up", "Def Up X", "Damage Cut", "Guts", "Debuff Immune", "Nullify Debuff", "Buff Removal Resist", "Removal Resist Up", "HP Recovery Up", "HP Recovery Up X", "Max HP Plus":
			if nearest_dist <= 4:
				return float(w["skill_def_buff_base"]) + (float(w["skill_def_low_hp_bonus"]) if hp_ratio < float(w["skill_def_low_hp_ratio"]) else 0.0)
			return 0.0
		"Paralysis", "Stun", "Charm", "Def Down", "DEF Down", "Def Down X", "NP Discharge", "Instant-Kill", "Poison", "Burn", "Curse", "Attack Lock":
			return float(w["skill_cc_debuff_score"])
		"Field Creation":
			return float(w["skill_field_creation_score"])
		"Additional Move":
			if nearest_dist > atk_range and (ap >= 1 or bot_char.get_node().additional_attack > 0):
				return float(w["skill_extra_move_score"])
			return 0.0
		"Summon":
			if not _can_summon_more(bot_char, b):
				return 0.0
			if bool(b.get("Can Be Played", true)) and bool(b.get("Can Attack", true)):
				if hp_ratio < 0.42:
					return 0.0
				var preview: Dictionary = _get_summon_preview_stats(bot_char, b)
				var s_atk: int = maxi(int(preview.get("attack_power", 2)), int(preview.get("magic", {}).get("Power", 0)))
				var rng_bonus: float = 1.5 if bool(preview.get("can_magic_attack", false)) else 0.0
				return 5.0 + float(s_atk) * 1.1 + rng_bonus
			if bool(b.get("Mount", false)) and bot_char.get_node().mounts_uniq_id_array.is_empty() and nearest_dist > atk_range + 1:
				return 3.5
			return 0.0
		"Create New Field Cell", "Appearance Change":
			return 0.0
		"Faceless Moon":
			if int(bot_char.get_node().last_rolled_dice.get("main_dice", 0)) >= int(w["skill_faceless_moon_min_dice"]):
				return float(w["skill_faceless_moon_score"])
			return 0.0
		"NP Gain Up", "NP Gain Up X", "Reduce Skills Cooldown":
			return 3.5
		"Buff Removal", "Debuff Removal":
			return 4.0 if ("all" in cast_str or "enem" in cast_str) else 2.5
		_:
			return float(w["skill_other_score"])

func _can_bot_cast_skill_silently(bot_char: CharInfo, skill_id: int, class_skill_id: int, skills_handler: Node) -> bool:
	var node = bot_char.get_node()
	if node.summon_check and int(node.game_stats.get("skill_used_this_turn", 0)) >= 1:
		return false
	var s_name: String = skills_handler._get_skill_name_by_ids(skill_id, class_skill_id)
	if s_name == "" or not node.skills.has(s_name):
		return false
	var s_info: Dictionary = node.skills[s_name]
	var cd_idx: int = skills_handler._get_skill_cooldown_index(skill_id, class_skill_id)
	if cd_idx < 0 or cd_idx >= node.skill_cooldowns.size():
		return false
	var cd_val = node.skill_cooldowns[cd_idx]

	var is_weapon_change: bool = (s_info.get("Type", "") == "Weapon Change")
	var is_free_unequip: bool = is_weapon_change and bool(s_info.get("free_unequip", false))
	if not is_free_unequip and (is_nan(cd_val) or cd_val > 0):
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
	if is_weapon_change:
		return true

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

	var has_any_valid_target: bool = false
	for eff in effs:
		if typeof(eff) != TYPE_DICTIONARY:
			continue
		if eff.has("Choose Buff"):
			for opt in eff["Choose Buff"].values():
				if typeof(opt) != TYPE_DICTIONARY:
					continue
				var opt_cost: Dictionary = opt.get("Cost", {})
				if not opt_cost.is_empty() and not skills_handler.check_if_char_info_has_skill_currency(
					bot_char, str(opt_cost.get("Currency", "")), int(opt_cost.get("Amount", 0))
				):
					continue
				var sum_ok: bool = true
				for b in (opt.get("Buffs", []) if typeof(opt.get("Buffs", [])) == TYPE_ARRAY else [opt.get("Buffs", {})]):
					if typeof(b) == TYPE_DICTIONARY and str(b.get("Name", "")) == "Summon" and not _can_summon_more(bot_char, b):
						sum_ok = false
						break
				if sum_ok:
					has_any_valid_target = true
					break
		else:
			var cands: Array = skills_handler._collect_cast_candidates(
				bot_char, str(eff.get("Cast", "Self")).to_lower(), int(eff.get("Cast Range", 1)), []
			)
			cands = ConditionEvaluator.filter_char_infos_by_cast_condition(cands, eff.get("Cast Condition", {}), players_handler)
			if not cands.is_empty():
				has_any_valid_target = true
	return has_any_valid_target

func _score_skill(bot_char: CharInfo, s_info: Dictionary, diff: String, hp_ratio: float, cur_np: int, nearest_dist: int) -> float:
	var score: float = 0.0
	var ap: int = turns_handler.get_action_points(bot_char.pu_id)
	var effs: Array = s_info.get("Effect", [])
	var w: Dictionary = _get_weights(bot_char)
	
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
					if hp_ratio < float(w["heal_hp_threshold"]):
						score += float(w["skill_heal_score_mult"]) * (1.0 - hp_ratio)
				"NP Charge", "Charge NP":
					var gain: int = int(b.get("Power", 1))
					if cur_np < 6 and cur_np + gain >= 6:
						score += float(w["skill_np_reach_6_score"])
					elif cur_np < 12:
						score += float(w["skill_np_charge_score"])
				"ATK Up", "ATK Up X", "ATK UP X", "Critical Hit Rate Up", "Critical Strength Up", "Critical Strength Up X", "NP Strength Up", "NP Strength Up X":
					if nearest_dist <= max(3, stats_handler.get_char_info_attack_range(bot_char) + 1) and (ap >= 2 or not s_info.get("Consume Action", true)):
						if diff == "Hard":
							score += float(w["skill_atk_buff_score"]) 
						else:
							score += float(w["skill_atk_buff_score"]) * 0.7
				"Madness Enhancement":
					if nearest_dist <= 2 and ap >= 2:
						score += float(w["skill_madness_score"])
				"Evade", "Invincible", "Invincibility", "Anti-Purge Defense", "Def Up", "Def Up X", "Damage Cut", "Guts":
					if nearest_dist <= 4:
						score += float(w["skill_def_buff_base"]) + (float(w["skill_def_low_hp_bonus"]) if hp_ratio < float(w["skill_def_low_hp_ratio"]) else 0.0)
				"Paralysis", "Stun", "Charm", "Def Down", "DEF Down", "Def Down X", "NP Discharge", "Instant-Kill":
					score += float(w["skill_cc_debuff_score"])
				"Field Creation":
					score += float(w["skill_field_creation_score"])
				"Additional Move":
					if nearest_dist > stats_handler.get_char_info_attack_range(bot_char):
						score += float(w["skill_extra_move_score"])
				"Create New Field Cell", "Appearance Change", "Faceless Moon":
					# Не спамим ситуативные/дебаг навыки без надобности
					if b_name == "Faceless Moon" and int(bot_char.get_node().last_rolled_dice.get("main_dice", 0)) >= int(w["skill_faceless_moon_min_dice"]):
						score += float(w["skill_faceless_moon_score"])
				_:
					score += float(w["skill_other_score"])
					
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
	var w: Dictionary = _get_weights(bot_char)
	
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
			
		if diff == "Hard" and sorted.size() > 1 and best_tier_idx == 0 and cur_np >= int(w["np_hold_min_charge"]) and cur_np < int(sorted[1]["cost"]):
			var max_hp: int = stats_handler.get_char_info_max_hp(bot_char)
			if float(node.hp) / max(1.0, float(max_hp)) > float(w["np_hold_hp_ratio"]):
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
					score = float(w["np_offense_base"]) + float(in_rng.size()) * float(w["np_target_count_bonus"]) + float(eff_idx) * float(w["np_overcharge_bonus"])
			"All Enemies In Range", "Bomb":
				var rng_val: int = int(cfg.get("Range", 1))
				var in_rng: Array[CharInfo] = players_handler.get_enemies_in_range(bot_char, rng_val).filter(
					func(e): return players_handler.can_char_info_attack_char_info(bot_char, e)
				)
				if not in_rng.is_empty():
					score = float(w["np_offense_base"]) + float(in_rng.size()) * float(w["np_target_count_bonus"]) + float(eff_idx) * float(w["np_overcharge_bonus"])
			"All Field Enemies":
				if not enemies.is_empty():
					score = float(w["np_offense_base"]) + float(enemies.size()) * float(w["np_target_count_bonus"]) + float(eff_idx) * float(w["np_overcharge_bonus"])
			"Line", "Dash":
				var rng_val: int = int(cfg.get("Range", 3))
				var line_enemies: Array[CharInfo] = players_handler.get_enemies_in_range(bot_char, rng_val).filter(
					func(e): return players_handler.can_char_info_attack_char_info(bot_char, e)
				)
				if not line_enemies.is_empty():
					score = float(w["np_line_base"]) + float(eff_idx) * float(w["np_overcharge_bonus"])
		
		if attack_type == "Buff Granting" and score < 8.0:
			var has_near_offense: bool = false
			for other_np in node.phantasms.values():
				var o_sorted: Array = phantasms_handler._get_sorted_overcharges(other_np.get("Overcharges", {}))
				if o_sorted.is_empty():
					continue
				var o_cfg: Dictionary = o_sorted[0]["config"]
				if str(o_cfg.get("Attack Type", "Buff Granting")) != "Buff Granting" and int(o_sorted[0]["cost"]) <= cur_np + 2:
					has_near_offense = true
					break
			if has_near_offense:
				score = 0.0
		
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

	var w: Dictionary = _get_weights(bot_char)
	var t_node = target.get_node()
	var est_calc: Dictionary = damage_calculation.calculate_damage_to_take(
		bot_char, target, {"main_dice": 4, "crit_dice": 1}, {"defence_dice": 2}, dmg_type, "regular", {}
	)
	var est_dmg: float = float(est_calc.get("damage", 1))
	var score: float = est_dmg * float(w["atk_est_dmg_mult"])

	# Бонус приоритета для врага на территории кастера с игнором маг. защиты
	if dmg_type == Globals.DAMAGE_TYPE.MAGICAL:
		var atk_cell: int = field.get_current_cell_id_for_char_info(bot_char)
		var def_cell: int = field.get_current_cell_id_for_char_info(target)
		var my_uid: String = bot_char.get_uniq_id()
		var atk_cfg: Dictionary = field.cell_preference.get(atk_cell, {})
		var def_cfg: Dictionary = field.cell_preference.get(def_cell, {})
		if atk_cfg.get("Owner", "") == my_uid and atk_cfg.get("Ignore Magical Defence", false) \
		and def_cfg.get("Owner", "") == my_uid and def_cfg.get("Ignore Magical Defence", false):
			score += float(w["atk_territory_mag_bonus"])

	if diff == "Normal":
		score += max(0.0, 40.0 - float(t_node.hp)) * 0.35
		return score

	# Hard: добивание, избегание щитов, приоритет реального урона и высоких НФ
	if est_calc.get("evaded_by_buff", false):
		score *= float(w["atk_evade_mult"])
	elif est_calc.get("zero_by_invincible", false):
		score *= float(w["atk_invul_mult"])
	if est_dmg >= float(t_node.hp) and not est_calc.get("evaded_by_buff", false) and not est_calc.get("zero_by_invincible", false):
		score += float(w["atk_lethal_bonus"])
	score += float(t_node.phantasm_charge) * float(w["atk_enemy_np_mult"])
	score += max(0.0, 40.0 - float(t_node.hp)) * float(w["atk_low_hp_mult"])
	return score

func _pick_best_move_cell(bot_char: CharInfo, move_cells: Array[int], diff: String, enemies: Array[CharInfo]) -> int:
	if move_cells.is_empty():
		return -1
	if diff == "Easy" and randf() < 0.35:
		return move_cells[randi() % move_cells.size()]

	var w: Dictionary = _get_weights(bot_char)
	var keep_range: bool = int(w["kite_at_max_range"]) > 0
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
	if diff == "Hard" and keep_range and taunters.is_empty() and atk_range >= 2 and cur_dist == atk_range:
		return -1

	var dist_weight: float = float(w["move_dist_weight"])
	var territory_bonus: float = float(w["move_own_territory_bonus"])
	var best_cell: int = move_cells[0]
	var best_score: float = -9999.0
	for cid in move_cells:
		var d: int = field.get_shortest_distance(cid, focus_cell)
		if d < 0:
			continue
		var score: float = 0.0
		if diff == "Hard" and keep_range and taunters.is_empty() and atk_range >= 2:
			score = -float(abs(d - atk_range)) * dist_weight
		else:
			score = -float(d) * dist_weight

		# На Hard ценим стояние на своей захваченной территории
		if diff == "Hard" and field.cell_preference.get(cid, {}).get("Owner", "") == my_uid:
			score += territory_bonus
		if score > best_score:
			best_score = score
			best_cell = cid
	
	if cur_dist <= atk_range:
		var stay_score: float = -float(abs(cur_dist - atk_range)) * dist_weight if (diff == "Hard" and keep_range and taunters.is_empty() and atk_range >= 2) else -float(cur_dist) * dist_weight
		if diff == "Hard" and field.cell_preference.get(my_cell, {}).get("Owner", "") == my_uid:
			stay_score += territory_bonus
		if stay_score >= best_score:
			return -1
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
	if Globals.fast_sim:
		call_deferred("_execute_input_response", req, req_id, my_token)
		return
	await get_tree().create_timer(THINK_DELAY_INPUT).timeout
	_execute_input_response(req, req_id, my_token)

func _execute_input_response(req: InputRequest, req_id: String, my_token: int) -> void:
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

	var w: Dictionary = _get_weights(defender)
	var atk_dices: Dictionary = payload.get("attacker_dices", {})
	var atk_main: int = int(atk_dices.get("main_dice", 3))
	var parry_min: int = int(w["def_parry_min_atk"])
	var parry_max: int = int(w["def_parry_max_atk"])

	# Если атака игнорирует уклонение — на Normal/Hard не тратим реакцию на Evade
	if ignores_evade:
		if can_parry and atk_main >= parry_min and atk_main <= parry_max:
			return "Parry"
		return "Defence" if can_defence else available[0]

	if diff == "Hard":
		if not buffs_handler.char_info_has_active_buff(defender, "Evade").is_empty():
			return "Evade" if can_evade else available[0]
		if not buffs_handler.char_info_has_active_buff(defender, "Anti-Purge Defense").is_empty() \
		or not buffs_handler.char_info_has_active_buff(defender, "Invincible").is_empty():
			return "Evade" if can_evade else ("Defence" if can_defence else available[0])

	if can_evade and atk_main <= int(w["def_evade_max_atk"]):
		return "Evade"
	if can_parry and atk_main >= parry_min and atk_main <= parry_max:
		if diff == "Hard" and atk_main >= int(w["def_parry_hard_min_atk"]):
			return "Parry"
		elif diff == "Normal" and randf() < 0.45:
			return "Parry"
	if can_evade and atk_main <= int(w["def_evade_fallback_max_atk"]):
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
		var eff_raw = ctx.get("single_skill_effect", {})
		var b_raw = eff_raw.get("Buffs", []) if typeof(eff_raw) == TYPE_DICTIONARY else []
		var b_arr: Array = b_raw if typeof(b_raw) == TYPE_ARRAY else [b_raw]
		var wants_heal: bool = false
		var wants_np: bool = false
		for b in b_arr:
			if typeof(b) == TYPE_DICTIONARY:
				if str(b.get("Name", "")) == "Heal": wants_heal = true
				if str(b.get("Name", "")) in ["NP Charge", "Charge NP"]: wants_np = true

		var best_dic: Dictionary = dics[0]
		var best_val: float = -99999.0
		for d in dics:
			var ci: CharInfo = CharInfo.from_dictionary(d)
			if ci == null or not ci.is_valid():
				continue
			var u = ci.get_node()
			var max_hp_u: float = maxf(1.0, float(stats_handler.get_char_info_max_hp(ci)))
			var ratio: float = float(u.hp) / max_hp_u
			var val: float = 0.0
			if wants_heal:
				val = (1.0 - ratio) * 100.0 + (20.0 if not u.summon_check else 0.0)
			elif wants_np:
				val = (15.0 if int(u.phantasm_charge) < 6 else 5.0) + float(12 - int(u.phantasm_charge)) + (30.0 if not u.summon_check else 0.0)
			else:
				var off_power: float = float(maxi(stats_handler.get_char_info_attack_power(ci), stats_handler.get_char_info_magical_attack(ci)))
				val = off_power * 4.0 + ratio * 10.0 + (40.0 if not u.summon_check else 0.0)
			if val > best_val:
				best_val = val
				best_dic = d
		return best_dic
		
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
			var w: Dictionary = _get_weights(bot_char)
			var rolled: int = int(req.resume_context.get("dice_result", {}).get("main_dice", 3))
			var thresh: int = int(w["reroll_max_dice"]) if diff == "Hard" else maxi(1, int(w["reroll_max_dice"]) - 1)
			return rolled <= thresh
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

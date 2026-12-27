extends Node

@onready var fsm: Node = %FSM
@onready var players_handler: Node3D = %players_handler
@onready var damage_calculation: Node = %damage_calculation
@onready var buffs_handler: Node = %buffs_handler
@onready var stats_handler: Node = %stats_handler
@onready var turns_handler: Node = %turns_handler
@onready var field: Node3D = %GameField
@onready var gui: CanvasLayer = %GUI

# ==========================================
# 1. ИНИЦИАЦИЯ ОБЫЧНОЙ АТАКИ
# ==========================================

func handle_attack_requested(action: GameAction) -> void:
	var attacker_char: CharInfo = action.source_char
	if not turns_handler.can_char_info_attack(attacker_char):
		NetworkManager.safe_rpc_to_char(gui, attacker_char, "show_info_label_with_text_rpc", [Loc.t("MSG_NO_AP_ATTACK")])
		return
		
	var max_hits_buff: Dictionary = buffs_handler.char_info_has_active_buff(attacker_char, "Maximum Hits Per Turn")
	if not max_hits_buff.is_empty():
		if attacker_char.get_node().game_stats.get("attacked_this_turn", 0) >= int(max_hits_buff.get("Power", 1)):
			NetworkManager.safe_rpc_to_char(gui, attacker_char, "show_info_label_with_text_rpc", [Loc.t("MSG_MAX_ATTACKS_TURN")])
			return
			
	var damage_type: String = action.net_data.get("damage_type", Globals.DAMAGE_TYPE.PHYSICAL)
	var attack_range: int = 0
	if damage_type == Globals.DAMAGE_TYPE.PHYSICAL:
		attack_range = stats_handler.get_char_info_attack_range(attacker_char)
	elif damage_type == Globals.DAMAGE_TYPE.MAGICAL:
		if not stats_handler.can_char_info_use_magic_attack(attacker_char):
			NetworkManager.safe_rpc_to_char(gui, attacker_char, "show_info_label_with_text_rpc", [Loc.t("MSG_NO_MAGIC_ATTACK")])
			return
		attack_range = 3
	else:
		push_error("Wrong damage type for regular attack = ", damage_type)
		return
		
	var cells_ids: Array = field.get_cells_ids_with_enemies_available_to_attack_for_char_info_in_range(attacker_char, attack_range)
	var candidate_chars: Array = []
	for cell_id in cells_ids:
		for char_in_cell: CharInfo in field.cell_id_to_char_infos[cell_id]:
			if players_handler.can_char_info_attack_char_info(attacker_char, char_in_cell):
				candidate_chars.append(char_in_cell)
				
	var final_targets: Array[CharInfo] = players_handler.get_active_taunt_targets_for_attacker(attacker_char, candidate_chars)
	var target_char_dics: Array = []
	for t_ci in final_targets:
		target_char_dics.append(t_ci.to_dictionary())
				
	if target_char_dics.is_empty():
		NetworkManager.safe_rpc_to_char(gui, attacker_char, "show_info_label_with_text_rpc", [Loc.t("MSG_NO_TARGETS_ATTACK")])
		return
		
	fsm.request_input(
		attacker_char,
		InputRequest.Type.CHAR_SELECT,
		{"char_info_dics": target_char_dics},
		"Attack Target Selected",
		{
			"damage_type": damage_type,
			"skip_confirm": bool(action.net_data.get("skip_confirm", false))
		},
		true
	)


func handle_attack_target_selected(action: GameAction) -> void:
	var attacker_char: CharInfo = action.source_char
	var response: Dictionary = action.net_data.get("input_response", {})
	var target_char_dic: Dictionary = response.get("char_info_dic", {})
	if target_char_dic.is_empty():
		return
		
	var target_char: CharInfo = CharInfo.from_dictionary(target_char_dic)
	var damage_type: String = action.net_data.get("damage_type", Globals.DAMAGE_TYPE.PHYSICAL)
	
	# Если игрок отключил подтверждение атаки в своих настройках — сразу запускаем бой
	if bool(action.net_data.get("skip_confirm", false)):
		fsm.push_action(GameAction.new(
			attacker_char,
			"Attack Confirmed",
			target_char,
			{
				"damage_type": damage_type,
				"target_char_dic": target_char_dic,
				"input_response": {"agreed": true}
			}
		))
		return
		
	NetworkManager.safe_rpc_to_char(players_handler, attacker_char, "highlight_enemies_rpc", [[target_char_dic]])
	
	fsm.request_input(
		attacker_char,
		InputRequest.Type.CONFIRM,
		{
			"question": Loc.t("PROMPT_CONFIRM_ATTACK", {"target": target_char.servant_name}),
			"agree_text": "Yes",
			"disagree_text": "No"
		},
		"Attack Confirmed",
		{
			"damage_type": damage_type,
			"target_char_dic": target_char_dic
		}
	)


func handle_attack_confirmed(action: GameAction) -> void:
	var attacker_char: CharInfo = action.source_char
	NetworkManager.safe_rpc_to_char(players_handler, attacker_char, "clear_enemies_highlight_rpc")
	
	var response: Dictionary = action.net_data.get("input_response", {})
	if not response.get("agreed", false):
		return
		
	var atk_end: String = stats_handler.get_char_info_endurance(attacker_char)
	var parry_max: int = stats_handler.get_agility_in_numbers(atk_end)
	
	fsm.push_action(GameAction.new(
		attacker_char,
		"Execute Attack",
		CharInfo.from_dictionary(action.net_data["target_char_dic"]),
		{
			"attacker_char_dic": attacker_char.to_dictionary(),
			"defender_char_dic": action.net_data["target_char_dic"],
			"damage_type": action.net_data.get("damage_type", Globals.DAMAGE_TYPE.PHYSICAL),
			"consume_action_point": true,
			"is_counter_attack": false,
			"is_parry_retry": false,
			"parry_left": parry_max,
			"phantasm_config": {},
			"attacker_dices": {}
		}
	))

# ==========================================
# 2. УНИВЕРСАЛЬНЫЙ КОНВЕЙЕР АТАКИ (Обычная / Парирование / Контратака / Фантазм)
# ==========================================

func handle_execute_attack(action: GameAction) -> void:
	var ctx: Dictionary = action.net_data.duplicate(true)
	var was_cancelled: bool = fsm.consume_interrupt_cancelled(str(ctx.get("interrupt_id", "")))
	var attacker: CharInfo = CharInfo.from_dictionary(ctx["attacker_char_dic"])
	var defender: CharInfo = CharInfo.from_dictionary(ctx["defender_char_dic"])
	if attacker == null or defender == null or not attacker.is_valid() or not defender.is_valid():
		return
	if attacker.get_node().total_dead or defender.get_node().total_dead:
		return
		
	if not ctx.get("pre_attack_checked", false) and not ctx.get("is_parry_retry", false):
		ctx["pre_attack_checked"] = true
		ctx["interrupt_id"] = Globals.UUID.v4()
		var resume_act := GameAction.new(attacker, "Execute Attack", defender, ctx)
		if fsm.try_open_interrupt_window("PRE_ATTACK", attacker, [ctx["defender_char_dic"]], ctx["interrupt_id"], resume_act):
			return
			
	if was_cancelled:
		if ctx.get("consume_action_point", true) and ctx.get("damage_type", Globals.DAMAGE_TYPE.PHYSICAL) != Globals.DAMAGE_TYPE.PHANTASM:
			turns_handler.consume_attack_cost(attacker)
		gui.rpc("show_info_label_with_text_rpc", Loc.t("MSG_ATTACK_INTERRUPTED", {"attacker": attacker.servant_name}))
		return
		
	if not ctx.get("attacker_dices", {}).is_empty():
		fsm.push_action(GameAction.new(attacker, "Attack Send To Defender", defender, ctx))
		return
		
	var label_txt: Dictionary = Loc.t("PROMPT_ROLL_PARRY_RETRY", {"stamina": int(ctx.get("parry_left", 0))}) \
		if ctx.get("is_parry_retry", false) \
		else Loc.t("PROMPT_ROLL_ATTACK", {"damage_type": ctx.get("damage_type", "Physical")})
		
	fsm.request_input(
		attacker,
		InputRequest.Type.DICE_ROLL,
		{"label": label_txt, "dice_action_type": "Attack"},
		"Attack Attacker Rolled",
		ctx
	)

func handle_attack_attacker_rolled(action: GameAction) -> void:
	var ctx: Dictionary = action.net_data.duplicate(true)
	var attacker_dices: Dictionary = ctx.get("input_response", {}).get("dice_result", {})
	ctx.erase("input_response")
	ctx["attacker_dices"] = attacker_dices
	
	var attacker: CharInfo = CharInfo.from_dictionary(ctx["attacker_char_dic"])
	var defender: CharInfo = CharInfo.from_dictionary(ctx["defender_char_dic"])
	fsm.push_action(GameAction.new(attacker, "Attack Send To Defender", defender, ctx))

func _get_defender_reaction_options(defender: CharInfo, attacker: CharInfo, damage_type: String) -> Dictionary:
	var def_node = defender.get_node()
	var can_evade: bool = def_node.can_evade
	var can_defence: bool = def_node.can_defence
	var can_parry: bool = def_node.can_parry
	
	if can_parry:
		if damage_type == Globals.DAMAGE_TYPE.PHANTASM:
			can_parry = false
		else:
			var dist: int = field.get_shortest_distance(
				field.get_current_cell_id_for_char_info(defender),
				field.get_current_cell_id_for_char_info(attacker)
			)
			var phys_range: int = stats_handler.get_char_info_attack_range(defender)
			var can_phys_parry: bool = (dist > 0 and dist <= phys_range)
			var can_mag_parry: bool = (stats_handler.can_char_info_use_magic_attack(defender) and dist > 0 and dist <= 3)
			if not (can_phys_parry or can_mag_parry):
				can_parry = false
				
	return {"can_evade": can_evade, "can_parry": can_parry, "can_defence": can_defence}

func handle_attack_send_to_defender(action: GameAction) -> void:
	var ctx: Dictionary = action.net_data.duplicate(true)
	var attacker: CharInfo = CharInfo.from_dictionary(ctx["attacker_char_dic"])
	var defender: CharInfo = CharInfo.from_dictionary(ctx["defender_char_dic"])
	var damage_type: String = ctx.get("damage_type", Globals.DAMAGE_TYPE.PHYSICAL)
	
	var opts: Dictionary = _get_defender_reaction_options(defender, attacker, damage_type)
	if not opts["can_evade"] and not opts["can_parry"] and not opts["can_defence"]:
		ctx["reaction"] = "None"
		ctx["defender_dices"] = {}
		_resolve_combat_exchange(ctx)
		return
		
	fsm.request_input(
		defender,
		InputRequest.Type.DEFENSE_REACTION,
		{
			"attacker_name": attacker.servant_name,
			"attacker_dices": ctx["attacker_dices"],
			"can_evade": opts["can_evade"],
			"can_parry": opts["can_parry"],
			"can_defence": opts["can_defence"],
			"attacker_ignores_evade": _does_attacker_ignore_evade(attacker, defender, ctx.get("phantasm_config", {}))
		},
		"Attack Defender Reacted",
		ctx
	)

func handle_attack_defender_reacted(action: GameAction) -> void:
	var ctx: Dictionary = action.net_data.duplicate(true)
	var reaction: String = ctx.get("input_response", {}).get("reaction", "Defence")
	ctx.erase("input_response")
	ctx["reaction"] = reaction
	
	if reaction == "None":
		_resolve_combat_exchange(ctx)
		return
	
	var defender: CharInfo = CharInfo.from_dictionary(ctx["defender_char_dic"])
	fsm.request_input(
		defender,
		InputRequest.Type.DICE_ROLL,
		{"label": Loc.t("PROMPT_ROLL_DEFENSE", {"reaction": reaction}), "dice_action_type": reaction},
		"Attack Defender Rolled",
		ctx
	)

func handle_attack_defender_rolled(action: GameAction) -> void:
	var ctx: Dictionary = action.net_data.duplicate(true)
	var defender_dices: Dictionary = ctx.get("input_response", {}).get("dice_result", {})
	ctx.erase("input_response")
	ctx["defender_dices"] = defender_dices
	_resolve_combat_exchange(ctx)

# ==========================================
# 3. РАЗРЕШЕНИЕ СТОЛКНОВЕНИЯ (Evade / Parry / Defence)
# ==========================================

func _resolve_combat_exchange(ctx: Dictionary) -> void:
	var attacker: CharInfo = CharInfo.from_dictionary(ctx["attacker_char_dic"])
	var defender: CharInfo = CharInfo.from_dictionary(ctx["defender_char_dic"])
	var attacker_dices: Dictionary = ctx.get("attacker_dices", {})
	var defender_dices: Dictionary = ctx.get("defender_dices", {})
	var damage_type: String = ctx.get("damage_type", Globals.DAMAGE_TYPE.PHYSICAL)
	var reaction: String = ctx.get("reaction", "None")
	var phantasm_config: Dictionary = ctx.get("phantasm_config", {})
	
	var atk_main: int = int(attacker_dices.get("main_dice", 0))
	var def_main: int = int(defender_dices.get("main_dice", 0))
	var outcome: String = "damaged"
	var hitted: bool = false
	var is_crit: bool = false
	var trigger_counter_attack: bool = false
	
	match reaction:
		"Parry":
			if abs(def_main - atk_main) <= 1:
				var parry_left: int = int(ctx.get("parry_left", 1)) - 1
				gui.rpc("add_battle_log_rpc", "%s parried %s! (Attacker stamina left: %d)" % [defender.servant_name, attacker.servant_name, parry_left])
				gui.rpc("show_info_label_with_text_rpc", Loc.t("MSG_PARRIED", {"defender": defender.servant_name, "stamina": parry_left}))
				buffs_handler.trigger_buffs_on(attacker, "enemy parried", defender)
				
				if parry_left > 0:
					var retry_ctx: Dictionary = ctx.duplicate(true)
					retry_ctx["parry_left"] = parry_left
					retry_ctx["is_parry_retry"] = true
					retry_ctx["attacker_dices"] = {}
					retry_ctx.erase("defender_dices")
					retry_ctx.erase("reaction")
					fsm.push_action(GameAction.new(attacker, "Execute Attack", defender, retry_ctx))
					return
				else:
					outcome = "parried"
					hitted = false
			else:
				var dmg_res: Dictionary = _apply_calculated_hit(attacker, defender, attacker_dices, defender_dices, damage_type, "regular", phantasm_config)
				outcome = dmg_res["outcome"]
				hitted = dmg_res["hitted"]
				is_crit = dmg_res["is_crit"]
				
		"Evade":
			var raw_main: int = int(defender_dices.get("raw_main_dice", def_main))
			if raw_main == int(defender_dices.get("crit_dice", -1)):
				trigger_counter_attack = true
				gui.rpc("add_battle_log_rpc", "%s rolled critical Evade (%d == %d, Counter-attack ready!)" % [
					defender.servant_name, raw_main, int(defender_dices.get("crit_dice", -1))
				])
				
			var def_agi: String = stats_handler.get_char_info_agility_rank(defender)
			var atk_agi: String = stats_handler.get_char_info_agility_rank(attacker)
			var agi_bonus: int = stats_handler.calculate_agility_bonus(def_agi, atk_agi)
			var effective_evade: int = min(6, def_main + agi_bonus)
			
			gui.rpc("add_battle_log_rpc", "%s Evade: %d + AGI(%d) = %d vs ATK %d" % [
				defender.servant_name, def_main, agi_bonus, effective_evade, atk_main
			])
			
			var ignores_evade: bool = _does_attacker_ignore_evade(attacker, defender, phantasm_config)
			
			if effective_evade > atk_main and not ignores_evade:
				outcome = "evaded"
				hitted = false
				gui.rpc("add_battle_log_rpc", "%s EVADED %s's attack! (%d vs %d)" % [defender.servant_name, attacker.servant_name, effective_evade, atk_main])
				players_handler.rpc("play_unit_feedback_rpc", defender.to_dictionary(), Loc.t("FLOAT_EVADED"), Color(0.35, 0.95, 1.0), Color(1.0, 2.0, 2.5, 1.0))
				gui.rpc("show_info_label_with_text_rpc", Loc.t("MSG_EVADED_ATTACK_DETAIL", {"defender": defender.servant_name, "evade": effective_evade, "atk": atk_main}))
				NetworkManager.safe_rpc_to_char(gui, attacker, "show_combat_alert_rpc", [Loc.t("MSG_YOUR_ATTACK_EVADED", {"defender": defender.servant_name, "evade": effective_evade, "atk": atk_main})])
			elif effective_evade == atk_main and not ignores_evade:
				var dmg_res: Dictionary = _apply_calculated_hit(attacker, defender, attacker_dices, defender_dices, damage_type, "Halfed Damage", phantasm_config)
				outcome = "Halfed Damage" if dmg_res["hitted"] else dmg_res["outcome"]
				hitted = dmg_res["hitted"]
				is_crit = dmg_res["is_crit"]
			else:
				var dmg_res: Dictionary = _apply_calculated_hit(attacker, defender, attacker_dices, defender_dices, damage_type, "regular", phantasm_config)
				outcome = dmg_res["outcome"]
				hitted = dmg_res["hitted"]
				is_crit = dmg_res["is_crit"]
				
		"Defence":
			var dmg_res: Dictionary = _apply_calculated_hit(attacker, defender, attacker_dices, defender_dices, damage_type, "Defence", phantasm_config)
			outcome = "defending" if dmg_res["hitted"] else dmg_res["outcome"]
			hitted = dmg_res["hitted"]
			is_crit = dmg_res["is_crit"]
			
		_:
			var dmg_res: Dictionary = _apply_calculated_hit(attacker, defender, attacker_dices, defender_dices, damage_type, "regular", phantasm_config)
			outcome = dmg_res["outcome"]
			hitted = dmg_res["hitted"]
			is_crit = dmg_res["is_crit"]
			
	ctx["outcome"] = outcome
	ctx["hitted"] = hitted
	ctx["is_crit"] = is_crit
	
	# Кладём финализацию атаки и (если нужно) контратаку по порядку в LIFO-стек
	var follow_up: Array[GameAction] = [GameAction.new(attacker, "Attack Finalize", defender, ctx)]
	if trigger_counter_attack:
		follow_up.append(GameAction.new(defender, "Counter Attack Prompt", attacker, {
			"counter_attacker_dic": defender.to_dictionary(),
			"counter_defender_dic": attacker.to_dictionary()
		}))
	fsm.push_actions_in_order(follow_up)

func _apply_calculated_hit(
	attacker: CharInfo,
	defender: CharInfo,
	attacker_dices: Dictionary,
	defender_dices: Dictionary,
	damage_type: String,
	special: String,
	phantasm_config: Dictionary
) -> Dictionary:
	var calc: Dictionary = damage_calculation.calculate_damage_to_take(
		attacker, defender, attacker_dices, defender_dices, damage_type, special, phantasm_config
	)
	for line in calc["logs"]:
		gui.rpc("add_battle_log_rpc", "  " + line)
		
	if calc["evaded_by_buff"]:
		var ev_idx: int = int(calc.get("evade_buff_idx", -1))
		if ev_idx >= 0:
			buffs_handler.reduce_buff_params_at_indices(defender, [ev_idx] as Array[int], "Power")
		else:
			buffs_handler.reduce_buff_param_by_name(defender, "Evade", "Power", true)
		gui.rpc("add_battle_log_rpc", "%s EVADED %s's attack (Evade buff)!" % [defender.servant_name, attacker.servant_name])
		players_handler.rpc("play_unit_feedback_rpc", defender.to_dictionary(), Loc.t("FLOAT_EVADED"), Color(0.35, 0.95, 1.0), Color(1.0, 2.0, 2.5, 1.0))
		gui.rpc("show_info_label_with_text_rpc", Loc.t("MSG_EVADED_BUFF", {"defender": defender.servant_name}))
		NetworkManager.safe_rpc_to_char(gui, attacker, "show_combat_alert_rpc", [Loc.t("MSG_YOUR_ATTACK_EVADED_BUFF", {"defender": defender.servant_name})])
		return {"outcome": "evaded", "hitted": false, "is_crit": calc["is_crit"]}
		
	if calc["is_crit"]:
		var uses_idx: Array[int] = calc.get("crit_consume_uses_indices", [])
		var trig_idx: Array[int] = calc.get("crit_consume_trigger_indices", [])
		if not uses_idx.is_empty():
			buffs_handler.reduce_buff_params_at_indices(attacker, uses_idx, "Uses")
		if not trig_idx.is_empty():
			buffs_handler.reduce_buff_params_at_indices(attacker, trig_idx, "Total Trigger Uses")
			
	if calc["zero_by_invincible"]:
		var inv_idx: int = int(calc.get("blocking_invul_buff_idx", -1))
		var shield_label: String = str(calc.get("blocking_invul_buff_name", "Invincible"))
		var def_node = defender.get_node()
		if inv_idx >= 0 and is_instance_valid(def_node) and inv_idx < def_node.buffs.size():
			var inv_buff: Dictionary = def_node.buffs[inv_idx]
			if inv_buff.has("Hit Times"):
				buffs_handler.reduce_buff_params_at_indices(defender, [inv_idx] as Array[int], "Hit Times")
			elif inv_buff.has("Power"):
				buffs_handler.reduce_buff_params_at_indices(defender, [inv_idx] as Array[int], "Power")
		else:
			var fallback_buff: Dictionary = buffs_handler.char_info_has_active_buff(defender, shield_label)
			if not fallback_buff.is_empty():
				if fallback_buff.has("Hit Times"):
					buffs_handler.reduce_buff_param_by_name(defender, fallback_buff["Name"], "Hit Times", true)
				elif fallback_buff.has("Power"):
					buffs_handler.reduce_buff_param_by_name(defender, fallback_buff["Name"], "Power", true)
		players_handler.rpc("play_unit_feedback_rpc", defender.to_dictionary(), Loc.t("FLOAT_BLOCKED"), Color(0.95, 0.85, 0.3), Color(2.0, 1.8, 0.8, 1.0))
		gui.rpc("show_info_label_with_text_rpc", Loc.t("MSG_BLOCKED_SHIELD", {"defender": defender.servant_name, "shield": shield_label}))
		return {"outcome": "damaged", "hitted": true, "is_crit": calc["is_crit"]}
		
	var dmg: int = int(calc["damage"])
	damage_calculation.apply_damage_to_char_info(defender, dmg, true, attacker)
	var dmg_key: String = "MSG_DEALT_DAMAGE_CRIT" if calc["is_crit"] else "MSG_DEALT_DAMAGE"
	gui.rpc("show_info_label_with_text_rpc", Loc.t(dmg_key, {
		"attacker": attacker.servant_name,
		"damage": dmg,
		"damage_type": damage_type,
		"defender": defender.servant_name
	}))
	return {"outcome": "damaged", "hitted": true, "is_crit": calc["is_crit"]}

func handle_attack_finalize(action: GameAction) -> void:
	var ctx: Dictionary = action.net_data
	var attacker: CharInfo = CharInfo.from_dictionary(ctx["attacker_char_dic"])
	var defender: CharInfo = CharInfo.from_dictionary(ctx["defender_char_dic"])
	var damage_type: String = ctx.get("damage_type", Globals.DAMAGE_TYPE.PHYSICAL)
	var outcome: String = ctx.get("outcome", "")
	var hitted: bool = ctx.get("hitted", false)
	var is_crit: bool = ctx.get("is_crit", false)
	var phantasm_config: Dictionary = ctx.get("phantasm_config", {})
	
	if not ctx.get("is_counter_attack", false) and damage_type != Globals.DAMAGE_TYPE.PHANTASM:
		attacker.get_node().add_game_stat("attacked_this_turn", 1)
		
	if ctx.get("consume_action_point", true) and damage_type != Globals.DAMAGE_TYPE.PHANTASM:
		turns_handler.consume_attack_cost(attacker)
		
	if hitted:
		attacker.get_node().add_game_stat("total_success_hit", 1)
		if is_crit:
			attacker.get_node().add_game_stat("total_crit_hit", 1)
		if damage_type != Globals.DAMAGE_TYPE.PHANTASM:
			buffs_handler.charge_np_for_char_info(attacker, 1, "damage")
			
		# Триггеры успешной атаки и получения урона
		buffs_handler.trigger_buffs_on(attacker, "Success Attack", defender)
		if outcome == "Halfed Damage":
			buffs_handler.trigger_buffs_on(attacker, "enemy halfed damage", defender)
		elif outcome == "defending":
			buffs_handler.trigger_buffs_on(attacker, "enemy defended", defender)
			
		if not defender.get_node().total_dead:
			buffs_handler.trigger_buffs_on(defender, "Damage Taken", attacker)
			buffs_handler.trigger_buffs_on(defender, damage_type + " Damage Taken", attacker)
			
		if phantasm_config.has("effect_on_success_attack"):
			var effs = phantasm_config["effect_on_success_attack"]
			var eff_arr: Array = effs if typeof(effs) == TYPE_ARRAY else [effs]
			var push_arr: Array[GameAction] = []
			for single_eff in eff_arr:
				push_arr.append(GameAction.new(attacker, "Execute Skill Effect", defender, {
					"single_skill_effect": single_eff,
					"custom_cast_dics": [defender.to_dictionary()]
				}))
			fsm.push_actions_in_order(push_arr)
	elif outcome == "evaded":
		buffs_handler.trigger_buffs_on(attacker, "enemy evaded", defender)
	
	
	Globals.record_event("combat", {
	 	"attacker": attacker.get_uniq_id(),
	 	"defender": defender.get_uniq_id(),
	 	"dmg_type": damage_type,
	 	"reaction": ctx.get("reaction", "None"),
	 	"outcome": outcome,
	 	"hitted": hitted,
	 	"crit": is_crit
	 })
	
	players_handler.broadcast_unit_state(attacker)
	if defender.is_valid():
		players_handler.broadcast_unit_state(defender)


# ==========================================
# 4. КОНТРАТАКА (при крите на уклонении)
# ==========================================

func handle_counter_attack_prompt(action: GameAction) -> void:
	var counter_attacker: CharInfo = CharInfo.from_dictionary(action.net_data["counter_attacker_dic"])
	var counter_defender: CharInfo = CharInfo.from_dictionary(action.net_data["counter_defender_dic"])
	
	if not players_handler.can_char_info_attack_char_info(counter_attacker, counter_defender):
		return
	if counter_attacker.get_node().total_dead or counter_defender.get_node().total_dead:
		return
		
	var dist: int = field.get_shortest_distance(
		field.get_current_cell_id_for_char_info(counter_attacker),
		field.get_current_cell_id_for_char_info(counter_defender)
	)
	var phys_ok: bool = (dist > 0 and dist <= stats_handler.get_char_info_attack_range(counter_attacker))
	var mag_ok: bool = (stats_handler.can_char_info_use_magic_attack(counter_attacker) and dist > 0 and dist <= 3)
	if not phys_ok and not mag_ok:
		return
		
	fsm.request_input(
		counter_attacker,
		InputRequest.Type.CONFIRM,
		{
			"question": Loc.t("PROMPT_COUNTER_ATTACK", {"target": counter_defender.servant_name}),
			"agree_text": "Yes",
			"disagree_text": "No"
		},
		"Counter Attack Confirmed",
		{
			"counter_attacker_dic": counter_attacker.to_dictionary(),
			"counter_defender_dic": counter_defender.to_dictionary(),
			"phys_ok": phys_ok,
			"mag_ok": mag_ok
		}
	)

func handle_counter_attack_confirmed(action: GameAction) -> void:
	if not action.net_data.get("input_response", {}).get("agreed", false):
		return
		
	var counter_attacker: CharInfo = CharInfo.from_dictionary(action.net_data["counter_attacker_dic"])
	var phys_ok: bool = action.net_data.get("phys_ok", true)
	var mag_ok: bool = action.net_data.get("mag_ok", false)
	
	if phys_ok and mag_ok:
		fsm.request_input(
			counter_attacker,
			InputRequest.Type.DAMAGE_TYPE,
			{"can_magic": true},
			"Counter Attack Damage Type Chosen",
			action.net_data.duplicate(true),
			false
		)
	else:
		var chosen_type: String = Globals.DAMAGE_TYPE.PHYSICAL if phys_ok else Globals.DAMAGE_TYPE.MAGICAL
		_launch_counter_attack(action.net_data, chosen_type)

func handle_counter_attack_damage_type_chosen(action: GameAction) -> void:
	var chosen_type: String = action.net_data.get("input_response", {}).get("damage_type", Globals.DAMAGE_TYPE.PHYSICAL)
	_launch_counter_attack(action.net_data, chosen_type)

func _launch_counter_attack(data: Dictionary, damage_type: String) -> void:
	var counter_attacker: CharInfo = CharInfo.from_dictionary(data["counter_attacker_dic"])
	var counter_defender: CharInfo = CharInfo.from_dictionary(data["counter_defender_dic"])
	
	var atk_end: String = stats_handler.get_char_info_endurance(counter_attacker)
	var parry_max: int = stats_handler.get_agility_in_numbers(atk_end)
	
	gui.rpc("add_battle_log_rpc", "%s launches a Counter-Attack against %s!" % [counter_attacker.servant_name, counter_defender.servant_name])
	fsm.push_action(GameAction.new(
		counter_attacker,
		"Execute Attack",
		counter_defender,
		{
			"attacker_char_dic": counter_attacker.to_dictionary(),
			"defender_char_dic": counter_defender.to_dictionary(),
			"damage_type": damage_type,
			"consume_action_point": false,
			"is_counter_attack": true,
			"is_parry_retry": false,
			"parry_left": parry_max,
			"phantasm_config": {},
			"attacker_dices": {}
		}
	))

func _does_attacker_ignore_evade(attacker: CharInfo, defender: CharInfo, phantasm_config: Dictionary) -> bool:
	if not buffs_handler.char_info_has_active_buff(attacker, "Ignore Evade", defender).is_empty():
		return true
	for pb in phantasm_config.get("Phantasm Buffs", []):
		if typeof(pb) == TYPE_DICTIONARY and str(pb.get("Name", "")).to_lower() == "ignore evade":
			return true
	if ConditionEvaluator.intersect(phantasm_config.get("Ignore", []), ["Evade", "Ignore Evade"]) \
	or ConditionEvaluator.intersect(phantasm_config.get("ignore", []), ["Evade", "Ignore Evade"]):
		return true
	return false

extends Node

@onready var players_handler: Node3D = %players_handler
@onready var buffs_handler: Node = %buffs_handler
@onready var stats_handler: Node = %stats_handler
@onready var turns_handler: Node = %turns_handler
@onready var field: Node3D = %GameField
@onready var gui: CanvasLayer = %GUI

const BUFF_IGNORING_NAMES: Array[String] = [
	"Ignore Defence",
	"Ignore Defense",
	"Ignore DEF Buffs",
	"Ignore Invincible",
	"Sure Hit",
	"Ignore Evade"
]

enum DefenseTier {
	BASE_DEF = 0,
	DEF_BUFFS = 1,
	EVADE = 2,
	INVINCIBLE = 3,
	ANTI_PURGE = 4,
	ABSOLUTE_OVERRIDE = 5
}

const SEVEN_BASE_CLASSES: Array[String] = [
	"saber", "archer", "lancer", "rider", "caster", "assassin", "berserker"
]

func check_if_char_info_got_crit(attacker: CharInfo, dice_results: Dictionary) -> bool:
	var crit_removed: bool = false
	var is_crit: bool = (int(dice_results.get("main_dice", -1)) == int(dice_results.get("crit_dice", -2)))
	
	for buff in buffs_handler.get_char_info_buffs(attacker):
		if typeof(buff) != TYPE_DICTIONARY:
			continue
		if buff.has("Condition") and not ConditionEvaluator.check_condition(buff["Condition"], attacker, players_handler):
			continue
		match buff.get("Name", ""):
			"Critical Remove":
				crit_removed = true
			"Critical Hit Rate Up":
				var crit_chances: Array = buff.get("Crit Chances", [])
				if int(dice_results.get("crit_dice", -1)) in crit_chances:
					is_crit = true
					
	return false if crit_removed else is_crit

func calculate_crit_damage(attacker: CharInfo, damage: float) -> Dictionary:
	var new_damage: float = damage * 2.0
	var crit_mult: float = 1.0
	var consume_uses_indices: Array[int] = []
	var consume_trigger_indices: Array[int] = []
	var node = attacker.get_node()
	
	if is_instance_valid(node):
		for i in range(node.buffs.size()):
			var buff = node.buffs[i]
			if typeof(buff) != TYPE_DICTIONARY:
				continue
			if buff.has("Condition") and not ConditionEvaluator.check_condition(buff["Condition"], attacker, players_handler):
				continue
			var b_name: String = str(buff.get("Name", ""))
			match b_name:
				"Critical Strength Up":
					new_damage += _get_scaled_buff_power(attacker, buff, 1.0)
					if buff.has("Uses"):
						consume_uses_indices.append(i)
					elif buff.has("Total Trigger Uses"):
						consume_trigger_indices.append(i)
				"Critical Strength Up X":
					crit_mult *= max(0.01, float(buff.get("Power", 1)))
					if buff.has("Uses"):
						consume_uses_indices.append(i)
					elif buff.has("Total Trigger Uses"):
						consume_trigger_indices.append(i)
						
	for buff in field.get_field_buffs_under_char_info(attacker):
		if typeof(buff) != TYPE_DICTIONARY:
			continue
		if buff.has("Condition") and not ConditionEvaluator.check_condition(buff["Condition"], attacker, players_handler):
			continue
		match str(buff.get("Name", "")):
			"Critical Strength Up":
				new_damage += _get_scaled_buff_power(attacker, buff, 1.0)
			"Critical Strength Up X":
				crit_mult *= max(0.01, float(buff.get("Power", 1)))
				
	return {
		"damage": new_damage * crit_mult,
		"consume_uses_indices": consume_uses_indices,
		"consume_trigger_indices": consume_trigger_indices
	}

func calculate_attack_power(
	attacker: CharInfo,
	defender: CharInfo,
	damage_type: String,
	phantasm_config: Dictionary = {}
) -> float:
	var attack_total: float = 1.0
	match damage_type:
		Globals.DAMAGE_TYPE.PHANTASM:
			attack_total = float(phantasm_config.get("Damage", 1))
		Globals.DAMAGE_TYPE.MAGICAL:
			attack_total = float(stats_handler.get_char_info_magical_attack(attacker))
		Globals.DAMAGE_TYPE.PHYSICAL:
			attack_total = float(stats_handler.get_char_info_attack_power(attacker))
		_:
			push_error("Wrong damage type in calculate_attack_power: ", damage_type)
			
	var has_defender: bool = (defender != null and defender.is_valid())
	var def_node = defender.get_node() if has_defender else null
	var def_traits: Array = stats_handler.get_char_info_traits(defender) if has_defender else []
	var def_gender: String = stats_handler.get_char_info_gender(defender) if has_defender else ""
	var def_class: String = stats_handler.get_char_info_class(defender) if has_defender else ""
	var def_attr: String = str(def_node.attribute) if has_defender else ""
	var def_ideology: Array = (def_node.ideology if typeof(def_node.ideology) == TYPE_ARRAY else [def_node.ideology]) if has_defender else []
	
	var attacker_buffs: Array = buffs_handler.get_char_info_buffs(attacker)
	attacker_buffs.append_array(phantasm_config.get("Phantasm Buffs", []))
	
	var active_buffs: Array = []
	for buff in attacker_buffs:
		if typeof(buff) != TYPE_DICTIONARY:
			continue
		if buff.has("Condition"):
			if not ConditionEvaluator.check_condition(buff["Condition"], attacker, players_handler, defender):
				continue
		active_buffs.append(buff)
		
	# Проход 1: Аддитивные баффы атаки
	for buff in active_buffs:
		var power: float = _get_scaled_buff_power(attacker, buff, 0.0)
		match buff.get("Name", ""):
			"ATK Up":
				attack_total += power
			"ATK Down":
				attack_total -= power
			"NP Strength Up" when damage_type == Globals.DAMAGE_TYPE.PHANTASM:
				attack_total += power
			"NP Strength Down" when damage_type == Globals.DAMAGE_TYPE.PHANTASM:
				attack_total -= power
			"Magic ATK Up" when damage_type == Globals.DAMAGE_TYPE.MAGICAL:
				attack_total += power
			"ATK Up Against Attribute" when has_defender:
				if str(buff.get("Attribute", "")).to_lower() == def_attr.to_lower():
					attack_total += power
			"ATK Up Against Gender" when has_defender:
				if str(buff.get("Gender", "")).to_lower() == def_gender.to_lower():
					attack_total += power
			"ATK Up Against Trait" when has_defender:
				if ConditionEvaluator.intersect([buff.get("Trait", "")], def_traits):
					attack_total += power
			"ATK Down Against Trait" when has_defender:
				if ConditionEvaluator.intersect([buff.get("Trait", "")], def_traits):
					attack_total -= power
			"ATK Up Against Class" when has_defender:
				if str(buff.get("Class", "")).to_lower() == def_class.to_lower():
					attack_total += power
			"ATK Up Against Alignment" when has_defender:
				if ConditionEvaluator.intersect([buff.get("Alignment", "")], def_ideology):
					attack_total += power
					
	attack_total = max(0.0, attack_total)
	
	# Проход 2: Мультипликативные баффы атаки
	for buff in active_buffs:
		var power: float = max(0.01, float(buff.get("Power", 1)))
		match buff.get("Name", ""):
			"ATK Up X", "ATK UP X", "Madness Enhancement":
				attack_total *= power
			"ATK Down X":
				attack_total = floor(attack_total / power)
			"NP Strength Up X" when damage_type == Globals.DAMAGE_TYPE.PHANTASM:
				attack_total *= power
			"NP Strength Down X" when damage_type == Globals.DAMAGE_TYPE.PHANTASM:
				attack_total = floor(attack_total / power)
			"Magic ATK Up X" when damage_type == Globals.DAMAGE_TYPE.MAGICAL:
				attack_total *= power
			"ATK Up X Against Attribute" when has_defender:
				if str(buff.get("Attribute", "")).to_lower() == def_attr.to_lower():
					attack_total *= power
			"ATK Up X Against Gender" when has_defender:
				if str(buff.get("Gender", "")).to_lower() == def_gender.to_lower():
					attack_total *= power
			"ATK Up X Against Trait", "ATK UP X Against Trait" when has_defender:
				if ConditionEvaluator.intersect([buff.get("Trait", "")], def_traits):
					attack_total *= power
			"ATK Down X Against Trait" when has_defender:
				if ConditionEvaluator.intersect([buff.get("Trait", "")], def_traits):
					attack_total = floor(attack_total / power)
			"ATK Up X Against Class" when has_defender:
				if str(buff.get("Class", "")).to_lower() == def_class.to_lower():
					attack_total *= power
			"ATK Up X Against Alignment" when has_defender:
				if ConditionEvaluator.intersect([buff.get("Alignment", "")], def_ideology):
					attack_total *= power
					
	return ceil(attack_total)

func calculate_damage_to_take(
	attacker: CharInfo,
	defender: CharInfo,
	attacker_dices: Dictionary,
	defender_dices: Dictionary,
	damage_type: String = Globals.DAMAGE_TYPE.PHYSICAL,
	special: String = "regular",
	phantasm_config: Dictionary = {}
) -> Dictionary:
	var result: Dictionary = {
		"evaded_by_buff": false,
		"evade_buff_idx": -1,
		"zero_by_invincible": false,
		"blocking_invul_buff_name": "",
		"blocking_invul_buff_idx": -1,
		"is_crit": false,
		"damage": 0,
		"logs": [],
		"crit_consume_uses_indices": [] as Array[int],
		"crit_consume_trigger_indices": [] as Array[int]
	}
	
	# 1. Базовый урон атакующего с учётом его баффов
	var damage_to_take: float = calculate_attack_power(attacker, defender, damage_type, phantasm_config)
	var base_atk_power: float = damage_to_take
	result["logs"].append("Base+Buffs ATK: %d (%s)" % [int(damage_to_take), damage_type])
	
	# 2. Критический удар (чистый расчёт — заряды спишутся только при попадании)
	var is_crit: bool = check_if_char_info_got_crit(attacker, attacker_dices)
	result["is_crit"] = is_crit
	if is_crit:
		var crit_res: Dictionary = calculate_crit_damage(attacker, damage_to_take)
		damage_to_take = float(crit_res["damage"])
		result["crit_consume_uses_indices"] = crit_res["consume_uses_indices"]
		result["crit_consume_trigger_indices"] = crit_res["consume_trigger_indices"]
		result["logs"].append("CRIT! Damage -> %d" % int(damage_to_take))
	
	# 3. Собираем пробития (DefenseTier 0..5 + независимый канал Evade)
	var buff_types_to_ignore: Array = []
	var pierce_tier: int = int(phantasm_config.get("Pierce Tier", 0))
	var final_damage_plus: float = 0.0
	
	for key in ["Ignore", "ignore"]:
		if phantasm_config.has(key):
			for ig in phantasm_config[key]:
				var ig_str: String = str(ig)
				if ig_str == "defensive_buffs":
					buff_types_to_ignore.append("Buff Increase Defence")
				elif ig_str == "Buff Anti-Purge Defense" or ig_str == "Anti-Purge Defense":
					pierce_tier = max(pierce_tier, DefenseTier.ABSOLUTE_OVERRIDE)
					buff_types_to_ignore.append("Buff Anti-Purge Defense")
					buff_types_to_ignore.append("Buff Invincible")
					buff_types_to_ignore.append("Buff Increase Defence")
					buff_types_to_ignore.append("Defence")
				else:
					buff_types_to_ignore.append(ig_str)
					if ig_str == "Buff Invincible":
						pierce_tier = max(pierce_tier, DefenseTier.INVINCIBLE)
						
	var ignore_sources: Array = buffs_handler.get_char_info_buffs(attacker)
	ignore_sources.append_array(phantasm_config.get("Phantasm Buffs", []))
	for b in ignore_sources:
		if typeof(b) != TYPE_DICTIONARY:
			continue
		if b.get("On Crit Only", false) and not is_crit:
			continue
		if b.has("Condition") and not ConditionEvaluator.check_condition(b["Condition"], attacker, players_handler, defender):
			continue
		if b.has("Pierce Tier"):
			pierce_tier = max(pierce_tier, int(b["Pierce Tier"]))
		match str(b.get("Name", "")):
			"Ignore Defence", "Ignore Defense":
				buff_types_to_ignore.append("Defence")
			"Ignore DEF Buffs":
				buff_types_to_ignore.append("Buff Increase Defence")
			"Ignore Invincible":
				pierce_tier = max(pierce_tier, DefenseTier.INVINCIBLE)
				buff_types_to_ignore.append("Buff Invincible")
			"Ignore Anti-Purge Defense":
				pierce_tier = max(pierce_tier, DefenseTier.ABSOLUTE_OVERRIDE)
				buff_types_to_ignore.append("Buff Anti-Purge Defense")
				buff_types_to_ignore.append("Buff Invincible")
				buff_types_to_ignore.append("Buff Increase Defence")
				buff_types_to_ignore.append("Defence")
				if b.get("Pierce Evade", false):
					buff_types_to_ignore.append("Buff Evade")
			"Sure Hit":
				buff_types_to_ignore.append("Buff Evade")
			"Ignore Evade":
				buff_types_to_ignore.append("Evade")
			"Damage Plus":
				final_damage_plus += _get_scaled_buff_power(attacker, b, 0.0)
				
	if pierce_tier >= DefenseTier.ABSOLUTE_OVERRIDE:
		buff_types_to_ignore.append("Buff Anti-Purge Defense")
		buff_types_to_ignore.append("Buff Invincible")
		buff_types_to_ignore.append("Buff Increase Defence")
		buff_types_to_ignore.append("Defence")
		
	# 4. Разбираем защитные баффы цели с сохранением точных индексов в node.buffs
	var attacker_traits: Array = stats_handler.get_char_info_traits(attacker)
	var flat_def_reduction: float = 0.0
	var defence_multiplier: float = 1.0
	var damage_cuts: Array[Dictionary] = []
	var best_blocking_tier: int = -1
	
	var def_entries: Array[Dictionary] = []
	var def_node = defender.get_node()
	if is_instance_valid(def_node):
		for i in range(def_node.buffs.size()):
			def_entries.append({"buff": def_node.buffs[i], "idx": i})
	for fb in field.get_field_buffs_under_char_info(defender):
		def_entries.append({"buff": fb, "idx": -1})
		
	for entry in def_entries:
		var buff = entry["buff"]
		var b_idx: int = int(entry["idx"])
		if typeof(buff) != TYPE_DICTIONARY:
			continue
		if buff.has("Condition") and not ConditionEvaluator.check_condition(buff["Condition"], defender, players_handler, attacker):
			continue
		var b_name: String = str(buff.get("Name", ""))
		var b_types: Array = buffs_handler.get_buff_types(buff)
		
		# Anti-Purge Defense (Tier 4) и Invincible (Tier 3+) проверяем строго по DefenseTier ДО buff_types_to_ignore
		if b_name == "Anti-Purge Defense":
			var eff_tier: int = int(buff.get("Defense Tier", DefenseTier.ANTI_PURGE))
			if pierce_tier <= eff_tier:
				result["zero_by_invincible"] = true
				if eff_tier > best_blocking_tier:
					best_blocking_tier = eff_tier
					result["blocking_invul_buff_name"] = b_name
					result["blocking_invul_buff_idx"] = b_idx
				result["logs"].append("Blocked by Anti-Purge Defense!")
			else:
				result["logs"].append("Anti-Purge Defense pierced (Tier %d)!" % pierce_tier)
			continue
			
		if b_name in ["Invincible", "Invincibility"]:
			var eff_tier: int = int(buff.get("Defense Tier", DefenseTier.INVINCIBLE))
			if pierce_tier < eff_tier:
				result["zero_by_invincible"] = true
				if eff_tier > best_blocking_tier:
					best_blocking_tier = eff_tier
					result["blocking_invul_buff_name"] = b_name
					result["blocking_invul_buff_idx"] = b_idx
				result["logs"].append("Blocked by Invincible!")
			continue
			
		if ConditionEvaluator.intersect(b_types, buff_types_to_ignore):
			continue
			
		var power: float = _get_scaled_buff_power(defender, buff, 1.0)
		match b_name:
			"Evade":
				result["evaded_by_buff"] = true
				result["evade_buff_idx"] = b_idx
				result["damage"] = 0
				result["logs"].append("Evaded by buff!")
				return result
			"Def Down", "DEF Down":
				flat_def_reduction -= power
			"Def Up":
				flat_def_reduction += power
			"NP Damage Def Up" when damage_type == Globals.DAMAGE_TYPE.PHANTASM:
				flat_def_reduction += power
			"Def Up Against Trait":
				if ConditionEvaluator.intersect([buff.get("Trait", "")], attacker_traits):
					flat_def_reduction += power
			"Def Down Against Trait":
				if ConditionEvaluator.intersect([buff.get("Trait", "")], attacker_traits):
					flat_def_reduction -= power
			"Def Down X":
				defence_multiplier *= max(0.01, power)
			"Def Up X":
				defence_multiplier /= max(0.01, power)
			"NP Damage Def Up X" when damage_type == Globals.DAMAGE_TYPE.PHANTASM:
				defence_multiplier /= max(0.01, power)
			"Def Up X Against Trait":
				if ConditionEvaluator.intersect([buff.get("Trait", "")], attacker_traits):
					defence_multiplier /= max(0.01, power)
			"Def Down X Against Trait":
				if ConditionEvaluator.intersect([buff.get("Trait", "")], attacker_traits):
					defence_multiplier *= max(0.01, power)
			"Damage Cut":
				damage_cuts.append(buff)
			"Damage Cut Against Trait":
				if ConditionEvaluator.intersect([buff.get("Trait", "")], attacker_traits):
					damage_cuts.append(buff)
				
	# --- СТАДИЯ 1 (rules.tex): Def Up/Down + Magic Resistance + d4 ---
	if flat_def_reduction != 0.0:
		damage_to_take -= flat_def_reduction
		result["logs"].append("Flat Def %+d -> %d" % [int(-flat_def_reduction), int(damage_to_take)])
		
	if damage_type == Globals.DAMAGE_TYPE.MAGICAL:
		var field_ignores_magic_def: bool = false
		var def_cell: int = field.get_current_cell_id_for_char_info(defender)
		var atk_cell: int = field.get_current_cell_id_for_char_info(attacker)
		var def_cfg: Dictionary = field.cell_preference.get(def_cell, {})
		var atk_cfg: Dictionary = field.cell_preference.get(atk_cell, {})
		var atk_uid: String = attacker.get_uniq_id()
		if def_cfg.get("Owner", "") == atk_uid and def_cfg.get("Ignore Magical Defence", false) \
		and atk_cfg.get("Owner", "") == atk_uid and atk_cfg.get("Ignore Magical Defence", false):
			field_ignores_magic_def = true
			result["logs"].append("Territory ignores Magic Resistance")
			
		if not field_ignores_magic_def:
			var m_res: int = stats_handler.get_char_info_magical_defence(defender)
			damage_to_take -= float(m_res)
			result["logs"].append("Magic Resistance -%d -> %d" % [m_res, int(damage_to_take)])
			
	if special == "Defence":
		if ConditionEvaluator.intersect(["Defence"], buff_types_to_ignore):
			result["logs"].append("Attacker ignores Defence roll!")
		else:
			var def_roll: int = int(defender_dices.get("defence_dice", 0))
			damage_to_take -= float(def_roll)
			result["logs"].append("Defence roll -%d -> %d" % [def_roll, int(damage_to_take)])
			
	damage_to_take = max(0.0, damage_to_take)
	
	# --- СТАДИЯ 2 (rules.tex): Def Up/Down X + Halfed Damage + Saber ÷2 + Ruler ×0.5 ---
	if abs(defence_multiplier - 1.0) > 0.0001:
		damage_to_take = floor(damage_to_take * defence_multiplier)
		result["logs"].append("Def Multiplier x%.2f -> %d" % [defence_multiplier, int(damage_to_take)])
		
	if special == "Halfed Damage":
		damage_to_take = floor(damage_to_take / 2.0)
		result["logs"].append("Halfed Damage -> %d" % int(damage_to_take))
		
	if damage_type == Globals.DAMAGE_TYPE.MAGICAL:
		if stats_handler.get_char_info_class(defender).to_lower() == "saber":
			if not buffs_handler.char_info_has_active_buff(defender, "Magic Resistance").is_empty():
				damage_to_take = floor(damage_to_take / 2.0)
				result["logs"].append("Saber Magic Resistance -> %d" % int(damage_to_take))
				
	var def_class_low: String = stats_handler.get_char_info_class(defender).to_lower()
	var atk_class_low: String = stats_handler.get_char_info_class(attacker).to_lower()
	if def_class_low == "ruler" and (atk_class_low in SEVEN_BASE_CLASSES):
		damage_to_take = floor(damage_to_take * 0.5)
		result["logs"].append("Ruler Class Advantage (x0.5) -> %d" % int(damage_to_take))
		
	# --- СТАДИЯ 3 (rules.tex): FGO Damage Cut / Damage Plus ---
	for cut_cfg in damage_cuts:
		if cut_cfg.get("Ignore Phantasm", false) and damage_type == Globals.DAMAGE_TYPE.PHANTASM:
			continue
		var cut_val: float = _get_scaled_buff_power(defender, cut_cfg, 0.0)
		var min_thresh: float = float(cut_cfg.get("Min Damage Threshold", 1))
		if cut_val > 0.0 and damage_to_take > min_thresh:
			damage_to_take = max(min_thresh, damage_to_take - cut_val)
			result["logs"].append("Damage Cut -%d -> %d" % [int(cut_val), int(damage_to_take)])
			
	if final_damage_plus != 0.0:
		damage_to_take += final_damage_plus
		result["logs"].append("Damage Plus +%d -> %d" % [int(final_damage_plus), int(damage_to_take)])
		
	if result["zero_by_invincible"]:
		result["damage"] = 0
	elif base_atk_power <= 0.0 and final_damage_plus <= 0.0:
		result["damage"] = 0
	else:
		result["damage"] = max(1, int(damage_to_take))
		
	return result

# ==========================================
# НАНЕСЕНИЕ УРОНА И СМЕРТЬ ЮНИТА
# ==========================================

func apply_damage_to_char_info(
	defender: CharInfo,
	damage_amount: int,
	can_kill: bool = true,
	attacker: CharInfo = null
) -> void:
	if defender == null or not defender.is_valid():
		return
	var node = defender.get_node()
	if node.total_dead:
		return
	var max_hp: int = stats_handler.get_char_info_max_hp(defender)
	var new_hp: int = int(node.hp) - damage_amount
	if not can_kill and new_hp <= 0:
		new_hp = 1
	node.hp = max(0, new_hp)
	node.add_game_stat("total_damage_taken", damage_amount)
	if attacker != null and attacker.is_valid():
		attacker.get_node().add_game_stat("total_damage_dealt", damage_amount)
	
	Globals.record_event("damage", {"target": defender.get_uniq_id(), "attacker": attacker.get_uniq_id() if attacker != null else "", "amount": damage_amount, "hp": node.hp})
	gui.rpc("add_battle_log_rpc", "%s took %d damage (HP: %d/%d)" % [node.name, damage_amount, node.hp, max_hp])
	players_handler.broadcast_unit_state(defender)
	players_handler.rpc(
		"play_unit_feedback_rpc", 
		defender.to_dictionary(), 
		"-%d HP" % damage_amount, 
		Color(1.0, 0.25, 0.25), Color(2.0, 0.4, 0.4, 1.0)
	)
	
	if node.hp <= 0:
		handle_unit_death(defender, attacker)

func handle_unit_death(dead_char: CharInfo, killer_char: CharInfo = null, bypass_revives: bool = false) -> void:
	var node = dead_char.get_node()
	if not is_instance_valid(node) or node.total_dead:
		return
		
	if not bypass_revives:
		# 1. Проверка Guts (списываем напрямую, чтобы работало и для неснимаемых Type == "Status")
		var guts_idx: int = -1
		for i in range(node.buffs.size()):
			var b = node.buffs[i]
			if typeof(b) != TYPE_DICTIONARY or str(b.get("Name", "")).to_lower() != "guts":
				continue
			if b.has("Condition") and not ConditionEvaluator.check_condition(b["Condition"], dead_char, players_handler, killer_char):
				continue
			guts_idx = i
			break
		if guts_idx != -1:
			var guts_buff: Dictionary = node.buffs[guts_idx]
			var hp_recover: int = int(guts_buff.get("HP To Recover", 1))
			node.hp = hp_recover
			if guts_buff.has("Uses") and int(guts_buff["Uses"]) > 1:
				guts_buff["Uses"] = int(guts_buff["Uses"]) - 1
			else:
				node.buffs.remove_at(guts_idx)
			gui.rpc("add_battle_log_rpc", "%s revived with Guts (%d HP)!" % [node.name, hp_recover])
			buffs_handler.trigger_buffs_on(dead_char, "Guts Used", killer_char)
			players_handler.broadcast_unit_state(dead_char)
			return
			
		# 2. Авто-воскрешение за 3 КЗ
		var peer_info: PeerInfo = Globals.pu_id_player_info.get(dead_char.pu_id, null)
		if peer_info != null and peer_info.command_spells >= 3 and not node.summon_check:
			var max_hp: int = stats_handler.get_char_info_max_hp(dead_char)
			node.hp = max_hp
			peer_info.command_spells -= 3
			players_handler.rpc("sync_command_spells_rpc", dead_char.pu_id, peer_info.command_spells)
			gui.rpc("add_battle_log_rpc", "%s revived with 3 Command Spells (%d/%d HP)!" % [node.name, max_hp, max_hp])
			buffs_handler.trigger_buffs_on(dead_char, "Command Spell Revive", killer_char)
			players_handler.broadcast_unit_state(dead_char)
			return
			
	# 3. Полная смерть
	node.total_dead = true
	node.hp = 0
	Globals.record_event("death", {"uid": dead_char.get_uniq_id(), "killer": killer_char.get_uniq_id() if killer_char != null else ""})
	gui.rpc("add_battle_log_rpc", "%s has been defeated!" % node.name)
	players_handler.rpc("play_unit_death_visual_rpc", dead_char.to_dictionary())
	
	if killer_char != null and killer_char.is_valid():
		buffs_handler.trigger_buffs_on(killer_char, "Total Kill", dead_char)
		
	var dead_uid: String = dead_char.get_uniq_id()
	
	# Очищаем захваченные территории и полевые эффекты погибшего
	field.clear_captured_cells_for_owner(dead_uid)
	field.clear_field_buffs_for_owner(dead_uid)
	
	# Если погиб всадник — освобождаем маунта
	if not node.mounts_uniq_id_array.is_empty():
		for mount_uid in node.mounts_uniq_id_array.duplicate():
			var mount_ci: CharInfo = players_handler.get_char_info_from_uniq_id(mount_uid)
			if mount_ci != null and mount_ci.is_valid():
				mount_ci.get_node().mounted_by_uniq_ids_array.erase(dead_uid)
				players_handler.broadcast_unit_state(mount_ci)
		node.mounts_uniq_id_array.clear()
		
	# Если погиб маунт — спешиваем всадников
	if node.mount:
		for rider_uid in node.mounted_by_uniq_ids_array.duplicate():
			var rider_ci: CharInfo = players_handler.get_char_info_from_uniq_id(rider_uid)
			if rider_ci != null and rider_ci.is_valid():
				rider_ci.get_node().mounts_uniq_id_array.erase(dead_uid)
				players_handler.broadcast_unit_state(rider_ci)
			turns_handler.clear_mount_bonuses_for_char_info(rider_ci)
		node.mounted_by_uniq_ids_array.clear()
		
	# Убиваем саммонов, привязанных к этому хозяину
	for ci: CharInfo in players_handler.get_all_char_infos():
		if not ci.is_valid() or ci.get_node().total_dead:
			continue
		var unit_node = ci.get_node()
		if unit_node.disappear_after_summoner_death and not unit_node.summoner_char_infodic.is_empty():
			var summoner_ci: CharInfo = CharInfo.from_dictionary(unit_node.summoner_char_infodic)
			if summoner_ci != null and summoner_ci.get_uniq_id() == dead_uid:
				handle_unit_death(ci, killer_char, true)
				
	field.remove_char_info_from_field(dead_char)
	players_handler.broadcast_unit_state(dead_char)
	
	if players_handler.check_if_all_pu_id_units_dead(dead_char.pu_id):
		turns_handler.on_player_eliminated(dead_char.pu_id)
		gui.rpc("add_battle_log_rpc", "All units of player %s are defeated!" % dead_char.pu_id.substr(0, 6))
		if players_handler.teams_handler.is_only_one_team_standing():
			players_handler.teams_handler.announce_victory()

func _get_scaled_buff_power(owner_char: CharInfo, buff: Dictionary, default_val: float = 0.0) -> float:
	var base_val: float = float(buff.get("Power", default_val))
	if buff.has("Scale By Counter") and owner_char != null and owner_char.is_valid():
		var c_name: String = str(buff["Scale By Counter"])
		base_val *= float(owner_char.get_node().get_counter(c_name, 0))
	return base_val

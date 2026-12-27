extends Node

@onready var players_handler: Node3D = %players_handler
@onready var stats_handler: Node = %stats_handler
@onready var turns_handler: Node = %turns_handler
@onready var field: Node3D = %GameField
@onready var fsm: Node = %FSM
@onready var gui: CanvasLayer = %GUI
@onready var damage_calculation: Node = %damage_calculation

# ==========================================
# ИНИЦИАЛИЗАЦИЯ ПАССИВОК И БАЗОВОГО ОРУЖИЯ
# ==========================================

func apply_initial_passives_and_weapon_buffs(servant_node: Node) -> void:
	if not is_instance_valid(servant_node):
		return
		
	# 1. Пассивные навыки
	if servant_node.passive_skills != null and typeof(servant_node.passive_skills) == TYPE_ARRAY:
		for passive in servant_node.passive_skills:
			var copy: Dictionary = passive.duplicate(true)
			if not copy.has("Type"):
				copy["Type"] = "Status"
			servant_node.buffs.append(copy)
			
	# 2. Баффы базового оружия (например, коса Грей)
	if servant_node.skills != null and typeof(servant_node.skills) == TYPE_DICTIONARY:
		for skill_name in servant_node.skills.keys():
			var skill: Dictionary = servant_node.skills[skill_name]
			if skill.get("Type", "") != "Weapon Change":
				continue
			var weapons: Dictionary = skill.get("weapons", {})
			if weapons.is_empty():
				continue
			var base_weapon_name = weapons.keys()[0]
			var base_weapon: Dictionary = weapons[base_weapon_name]
			servant_node.set("current_weapon", base_weapon_name)
			if base_weapon.has("Buff"):
				var weapon_buffs = base_weapon["Buff"].duplicate(true)
				if typeof(weapon_buffs) != TYPE_ARRAY:
					weapon_buffs = [weapon_buffs]
				var weapon_uniq_id: String = players_handler.get_uniq_string_from_object(base_weapon)
				for buff in weapon_buffs:
					buff["group_uniq_id"] = weapon_uniq_id
					servant_node.buffs.append(buff)

# ==========================================
# ЧТЕНИЕ И ПРОВЕРКА БАФФОВ
# ==========================================

func get_char_info_buffs(char_info: CharInfo) -> Array:
	if char_info == null or not char_info.is_valid():
		return []
	var out: Array = char_info.get_node().buffs.duplicate(true)
	out.append_array(field.get_field_buffs_under_char_info(char_info))
	return out

func get_buff_types(buff: Dictionary) -> Array:
	var specific = buff.get("Types", [])
	if typeof(specific) == TYPE_ARRAY and not specific.is_empty():
		return specific
	var b_name: String = str(buff.get("Name", ""))
	if b_name != "" and BuffDatabase.TYPES.has(b_name):
		return BuffDatabase.TYPES[b_name]
	return []

func char_info_has_buff(char_info: CharInfo, buff_name: String) -> Dictionary:
	var low: String = buff_name.to_lower()
	for buff in get_char_info_buffs(char_info):
		if typeof(buff) == TYPE_DICTIONARY and str(buff.get("Name", "")).to_lower() == low:
			return buff
	return {}

func char_info_has_active_buff(char_info: CharInfo, buff_name: String, target_char: CharInfo = null) -> Dictionary:
	var low: String = buff_name.to_lower()
	for buff in get_char_info_buffs(char_info):
		if typeof(buff) != TYPE_DICTIONARY:
			continue
		if str(buff.get("Name", "")).to_lower() != low:
			continue
		if buff.has("Condition"):
			if not ConditionEvaluator.check_condition(buff["Condition"], char_info, players_handler, target_char):
				continue
		return buff
	return {}

func get_all_buffs_with_name(char_info: CharInfo, buff_name: String, active_only: bool = true) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var low: String = buff_name.to_lower()
	for buff in get_char_info_buffs(char_info):
		if typeof(buff) != TYPE_DICTIONARY:
			continue
		if str(buff.get("Name", "")).to_lower() != low:
			continue
		if active_only and buff.has("Condition"):
			if not ConditionEvaluator.check_condition(buff["Condition"], char_info, players_handler):
				continue
		out.append(buff)
	return out

func can_char_info_use_madness_enhancement(char_info: CharInfo, me_buff: Dictionary = {}) -> bool:
	var block_if_buffs: bool = bool(me_buff.get("Block If Active Buffs", true))
	if me_buff.get("Force Clear Buffs", false):
		block_if_buffs = false
	if block_if_buffs:
		for buff in get_char_info_buffs(char_info):
			if typeof(buff) != TYPE_DICTIONARY:
				continue
			if buff.get("Type", "") != "":
				continue
			if "Buff Positive Effect" in get_buff_types(buff):
				return false
				
	if bool(me_buff.get("Block If Active Cooldowns", false)):
		var node = char_info.get_node()
		if is_instance_valid(node):
			for cd in node.skill_cooldowns:
				if not is_nan(cd) and cd > 0:
					return false
	return true

func can_char_info_get_buff(char_info: CharInfo, buff_info: Dictionary, caster_char: CharInfo = null) -> bool:
	if buff_info.get("Type", "") != "":
		return true
		
	if buff_info.has("Cast Condition"):
		var valid_targets: Array = ConditionEvaluator.filter_char_infos_by_cast_condition([char_info], buff_info["Cast Condition"], players_handler)
		if valid_targets.is_empty():
			return false
			
	var buff_types: Array = get_buff_types(buff_info)
	if not char_info_has_active_buff(char_info, "Presence Concealment").is_empty():
		if caster_char != null and not caster_char.equals(char_info) and ("Buff Negative Effect" in buff_types):
			return false
			
	var entries: Array[Dictionary] = []
	var node = char_info.get_node()
	if is_instance_valid(node):
		for i in range(node.buffs.size()):
			entries.append({"buff": node.buffs[i], "idx": i})
	for fb in field.get_field_buffs_under_char_info(char_info):
		entries.append({"buff": fb, "idx": -1})
		
	for entry in entries:
		var buff = entry["buff"]
		var b_idx: int = int(entry["idx"])
		if typeof(buff) != TYPE_DICTIONARY:
			continue
		var b_name: String = str(buff.get("Name", ""))
		if not (b_name in ["Nullify Buff", "Nullify Debuff", "Debuff Immune"]):
			continue
		if buff.has("Condition") and not ConditionEvaluator.check_condition(buff["Condition"], char_info, players_handler):
			continue
		match b_name:
			"Nullify Buff":
				var blocked_types: Array = buff.get("Types To Block", ["Buff Positive Effect"])
				if ConditionEvaluator.intersect(blocked_types, buff_types):
					if buff.has("Uses") and b_idx >= 0:
						reduce_buff_params_at_indices(char_info, [b_idx] as Array[int], "Uses")
					return false
			"Nullify Debuff", "Debuff Immune":
				var blocked_types: Array = buff.get("Types To Block", ["Buff Negative Effect"])
				if ConditionEvaluator.intersect(blocked_types, buff_types):
					if buff.has("Uses") and b_idx >= 0:
						reduce_buff_params_at_indices(char_info, [b_idx] as Array[int], "Uses")
					return false
					
	var has_resistance: bool = false
	var res_idx: int = -1
	var resistance_disabled: bool = false
	for entry in entries:
		var buff = entry["buff"]
		var b_idx: int = int(entry["idx"])
		if typeof(buff) != TYPE_DICTIONARY:
			continue
		var b_name: String = str(buff.get("Name", ""))
		if not (b_name in ["Resistance For Buff", "Disable Resistance For Buff"]):
			continue
		if buff.has("Condition") and not ConditionEvaluator.check_condition(buff["Condition"], char_info, players_handler):
			continue
		match b_name:
			"Resistance For Buff":
				if ConditionEvaluator.intersect(buff.get("Types", []), buff_types):
					has_resistance = true
					if buff.has("Uses") and res_idx == -1:
						res_idx = b_idx
			"Disable Resistance For Buff":
				if ConditionEvaluator.intersect(buff.get("Types", []), buff_types):
					resistance_disabled = true
					
	if has_resistance and not resistance_disabled:
		if res_idx >= 0:
			reduce_buff_params_at_indices(char_info, [res_idx] as Array[int], "Uses")
		return false
		
	return true

func _find_buff_absorber(buff_name: String, caster_char: CharInfo = null) -> CharInfo:
	for ci: CharInfo in players_handler.get_all_char_infos():
		if not ci.is_valid() or ci.get_node().total_dead:
			continue
		var absorb_buff: Dictionary = char_info_has_active_buff(ci, "Absorb Buffs")
		if absorb_buff.is_empty():
			continue
		if not (buff_name in absorb_buff.get("Buffs Names", [])):
			continue
		# По умолчанию перехватываем только навыки противников (если не задан Include Allies)
		if caster_char != null and not absorb_buff.get("Include Allies", false):
			var enemies_pu_ids: Array = players_handler.teams_handler.get_enemies_pu_ids(ci.pu_id)
			if not (caster_char.pu_id in enemies_pu_ids):
				continue
		return ci
	return null


# ==========================================
# НАЛОЖЕНИЕ И СНЯТИЕ БАФФОВ
# ==========================================

func apply_buff_to_char_info(target_char: CharInfo, buff_info_raw: Dictionary, caster_char: CharInfo = null) -> bool:
	if target_char == null or not target_char.is_valid():
		return false
		
	var buff_info: Dictionary = buff_info_raw.duplicate(true)
	var buff_name: String = str(buff_info.get("Name", ""))
	if buff_name == "":
		push_warning("BuffsHandler: buff has no Name: ", buff_info)
		return false
		
	# Проверка перехвата баффа (например, Absorb Buffs у Тамамо)
	if buff_info.get("Type", "") == "":
		var absorber: CharInfo = _find_buff_absorber(buff_name, caster_char)
		if absorber != null and not absorber.equals(target_char):
			gui.rpc("add_battle_log_rpc", "%s absorbed %s from %s" % [absorber.servant_name, buff_name, target_char.servant_name])
			target_char = absorber
			
	if not can_char_info_get_buff(target_char, buff_info, caster_char):
		gui.rpc("add_battle_log_rpc", "%s resisted %s" % [target_char.servant_name, buff_name])
		return false
		
	buff_info.erase("Cast Condition")
	var node = target_char.get_node()
	
	# Правило «нового баффа» (rules.tex): целая длительность от другого игрока не тикает на первом ходе.
	# Для контроля (Stun/Paralysis/Charm) в свой ход тоже ставим is_new, чтобы 1-ходовый контроль пропустил следующий ход.
	if buff_info.has("Duration") and (typeof(buff_info["Duration"]) == TYPE_INT or typeof(buff_info["Duration"]) == TYPE_FLOAT):
		var dur_f: float = float(buff_info["Duration"])
		var is_integer_dur: bool = (dur_f > 0.0 and abs(dur_f - round(dur_f)) <= 0.001)
		if is_integer_dur and not buff_info.has("is_new"):
			var applied_by_other: bool = (caster_char != null and not caster_char.equals(target_char))
			var is_self_immobilize: bool = (buff_name in ["Stun", "Paralysis", "Charm"])
			if applied_by_other or is_self_immobilize:
				buff_info["is_new"] = true
	
	if buff_name in ["Poison", "Burn", "Curse"]:
		if not buff_info.has("Trigger"):
			buff_info["Trigger"] = "End Turn"
		if not buff_info.has("Effect On Trigger"):
			buff_info["Effect On Trigger"] = "Take Damage By Power"
	
	match buff_name:
		"Heal":
			heal_char_info(target_char, int(buff_info.get("Power", 5)), "normal", caster_char)
		"HP Drain":
			heal_char_info(target_char, -int(buff_info.get("Power", 5)), "drain")
		"NP Charge", "Charge NP":
			charge_np_for_char_info(target_char, int(buff_info.get("Power", 1)), "skill")
		"NP Discharge":
			charge_np_for_char_info(target_char, -int(buff_info.get("Power", 1)), "skill")
		"Multiply NP":
			var cur_np: int = node.phantasm_charge
			var mult_add: int = int(ceil(cur_np * (float(buff_info.get("Power", 1)) - 1.0)))
			charge_np_for_char_info(target_char, mult_add, "skill")
		"Reduce Skills Cooldown":
			reduce_skill_cooldowns_for_char_info(target_char, int(buff_info.get("Power", 1)))
		"Buff Removal", "Debuff Removal":
			remove_buffs_by_filter(target_char, buff_info)
		"Additional Move":
			node.additional_moves += int(buff_info.get("Power", 1))
		"Additional Attack":
			node.additional_attack += int(buff_info.get("Power", 1))
		"Madness Enhancement":
			_apply_madness_enhancement(target_char, buff_info)
		"Faceless Moon":
			buff_info["Dices"] = node.last_rolled_dice.duplicate(true)
			node.buffs.append(buff_info)
		"Delayed Effect":
			buff_info["Turn Casted"] = turns_handler.round_number
			node.buffs.append(buff_info)
		"Attack Restrict Against Player":
			if caster_char != null:
				buff_info["player_id"] = caster_char.get_uniq_id()
			node.buffs.append(buff_info)
		"Guaranteed Death":
			node.buffs.clear()
			node.hp = 0
			damage_calculation.handle_unit_death(target_char, caster_char, true)
			return true
		"Modify Counter":
			var c_name: String = str(buff_info.get("Counter Name", "Stack"))
			var c_mode: String = str(buff_info.get("Mode", "Add"))
			var c_val: int = int(buff_info.get("Power", 1))
			var c_min: int = int(buff_info.get("Min", 0))
			var c_max: int = int(buff_info.get("Max", 9999))
			var new_val: int = node.modify_counter(c_name, c_val, c_mode, c_min, c_max)
			gui.rpc("add_battle_log_rpc", "%s counter %s -> %d" % [node.name, c_name, new_val])
			players_handler.broadcast_unit_state(target_char)
			players_handler.rpc(
				"play_unit_feedback_rpc",
				target_char.to_dictionary(),
				"%s: %d" % [c_name, new_val],
				Color(0.7, 0.9, 1.0), Color(1.6, 1.9, 2.2, 1.0)
			)
			return true
		"Anti-Purge Defense":
			if not buff_info.get("Removable", false):
				buff_info["Type"] = "Status"
			node.buffs.append(buff_info)
		_:
			node.buffs.append(buff_info)
	
	if caster_char != null and caster_char.is_valid() and not caster_char.equals(target_char):
		var caster_node = caster_char.get_node()
		var b_types: Array = get_buff_types(buff_info)
		if caster_char.pu_id != target_char.pu_id and (target_char.pu_id in players_handler.teams_handler.get_allies_pu_ids(caster_char.pu_id)):
			if buff_name in ["NP Charge", "Charge NP"]:
				caster_node.add_game_stat("ally_np_given", int(buff_info.get("Power", 1)))
			elif buff_name != "Heal" and (("Buff Positive Effect" in b_types) or buff_name in ["Reduce Skills Cooldown", "Debuff Removal"]):
				caster_node.add_game_stat("ally_buffs_given", 1)
		elif target_char.pu_id in players_handler.teams_handler.get_enemies_pu_ids(caster_char.pu_id):
			if ("Buff Negative Effect" in b_types) or buff_name == "NP Discharge":
				caster_node.add_game_stat("enemy_debuffs_given", 1)
	
	
	
	
	gui.rpc("add_battle_log_rpc", "%s received buff: %s" % [target_char.servant_name, buff_info.get("Display Name", buff_name)])
	players_handler.broadcast_unit_state(target_char)
	if not (buff_name in ["Heal", "HP Drain", "NP Charge", "Charge NP", "NP Discharge", "Multiply NP"]):
		players_handler.rpc(
			"play_unit_feedback_rpc", 
			target_char.to_dictionary(), 
			str(buff_info.get("Display Name", buff_name)), 
			Color.WHITE, Color(2.0, 2.0, 2.0, 1.0)
		)
	return true

func _apply_madness_enhancement(char_info: CharInfo, buff_info: Dictionary) -> void:
	var node = char_info.get_node()
	var clear_buffs: bool = bool(buff_info.get("Clear Buffs On Cast", true)) or bool(buff_info.get("Force Clear Buffs", false))
	if clear_buffs:
		for i in range(node.buffs.size() - 1, -1, -1):
			if node.buffs[i].get("Type", "") == "":
				_on_buff_removed(char_info, node.buffs[i])
				node.buffs.remove_at(i)
				
	var dur = buff_info.get("Duration", 1)
	var power = buff_info.get("Power", 2)
	var mode: String = str(buff_info.get("Mode", "Multiply")).to_lower()
	var atk_buff_name: String = "ATK Up" if mode == "add" else "ATK Up X"
	
	var atk_entry: Dictionary = {
		"Name": atk_buff_name,
		"Display Name": str(buff_info.get("Display Name", "Madness Enhancement")),
		"Type": "Status",
		"Power": power
	}
	if typeof(dur) in [TYPE_INT, TYPE_FLOAT] and float(dur) > 0.0:
		atk_entry["Duration"] = dur
	node.buffs.append(atk_entry)
	
	# Ограничение навыков: -1 = без блока, 0 = полный Skill Seal, N > 0 = не более N навыков за всё время действия
	var allowed_skills: int = 0
	if buff_info.has("Allowed Skills"):
		allowed_skills = int(buff_info["Allowed Skills"])
	elif buff_info.get("Can Use 1 Skill", false):
		allowed_skills = 1
		
	if allowed_skills == 0:
		var seal: Dictionary = {"Name": "Skill Seal", "Type": "Status"}
		if atk_entry.has("Duration"):
			seal["Duration"] = dur
		node.buffs.append(seal)
	elif allowed_skills > 0:
		var lim: Dictionary = {"Name": "Maximum Skills Total", "Type": "Status", "Power": allowed_skills}
		if atk_entry.has("Duration"):
			lim["Duration"] = dur
		node.buffs.append(lim)
		
	# Дополнительные баффы вариаций (Астериос, Калигула, Жиль, Уши Гозен и т.п.)
	for extra in buff_info.get("Extra Buffs", []):
		if typeof(extra) == TYPE_DICTIONARY:
			var extra_copy: Dictionary = extra.duplicate(true)
			if not extra_copy.has("Duration") and atk_entry.has("Duration"):
				extra_copy["Duration"] = dur
			if not extra_copy.has("Type"):
				extra_copy["Type"] = "Status"
			node.buffs.append(extra_copy)

func remove_buff_by_name(char_info: CharInfo, buff_name: String, remove_passive: bool = false, remove_only_passive: bool = false) -> bool:
	var node = char_info.get_node()
	if not is_instance_valid(node):
		return false
	var low: String = buff_name.to_lower()
	for i in range(node.buffs.size()):
		var buff: Dictionary = node.buffs[i]
		if str(buff.get("Name", "")).to_lower() != low:
			continue
		var b_type: String = str(buff.get("Type", ""))
		if b_type == "Status":
			continue
		if b_type == "Passive":
			if remove_passive:
				_on_buff_removed(char_info, buff)
				node.buffs.remove_at(i)
				players_handler.broadcast_unit_state(char_info)
				return true
		else:
			if not remove_only_passive:
				_on_buff_removed(char_info, buff)
				node.buffs.remove_at(i)
				players_handler.broadcast_unit_state(char_info)
				return true
	return false

func remove_buffs_by_group_uniq_id(char_info: CharInfo, group_uniq_id: String) -> void:
	var node = char_info.get_node()
	if not is_instance_valid(node):
		return
	for i in range(node.buffs.size() - 1, -1, -1):
		if node.buffs[i].get("group_uniq_id", "") == group_uniq_id:
			node.buffs.remove_at(i)
	players_handler.broadcast_unit_state(char_info)

func remove_buffs_by_filter(char_info: CharInfo, filter_info: Dictionary) -> void:
	var types_to_remove: Array = filter_info.get("Types To Remove", []).duplicate(true)
	if types_to_remove.is_empty():
		if filter_info.get("Name", "") == "Debuff Removal":
			types_to_remove = ["Buff Negative Effect"]
		else:
			types_to_remove = ["Buff Positive Effect"]
			
	var has_resist: bool = (
		not char_info_has_active_buff(char_info, "Buff Removal Resist").is_empty()
		or not char_info_has_active_buff(char_info, "Removal Resist Up").is_empty()
	)
	if has_resist:
		types_to_remove.erase("Buff Positive Effect")
	if types_to_remove.is_empty():
		return
		
	var node = char_info.get_node()
	var indices: Array[int] = []
	for i in range(node.buffs.size()):
		var buff: Dictionary = node.buffs[i]
		if buff.get("Type", "") != "":
			continue
		var b_types: Array = get_buff_types(buff)
		if b_types.is_empty():
			push_warning("BuffsHandler: buff has no Types, skipping removal: ", buff.get("Name", ""))
			continue
		if ConditionEvaluator.intersect(b_types, types_to_remove):
			indices.append(i)
			
	if indices.is_empty():
		return
		
	var amount: int = int(filter_info.get("Amount", -1))
	var order: String = str(filter_info.get("Order", "Newest"))
	if amount > 0 and indices.size() > amount:
		if order == "Oldest":
			indices = indices.slice(0, amount)
		else:
			indices = indices.slice(indices.size() - amount, indices.size())
			
	indices.sort()
	for i in range(indices.size() - 1, -1, -1):
		_on_buff_removed(char_info, node.buffs[indices[i]])
		node.buffs.remove_at(indices[i])
	players_handler.broadcast_unit_state(char_info)

func _on_buff_removed(char_info: CharInfo, removed_buff: Dictionary) -> void:
	if removed_buff.get("Name", "") == "Appearance Change" and removed_buff.has("Original Image Path"):
		players_handler.rpc("change_char_info_sprite_from_local_path_rpc", char_info.to_dictionary(), str(removed_buff["Original Image Path"]))

func reduce_buff_param_by_name(char_info: CharInfo, buff_name: String, param: String, first_only: bool = true) -> void:
	var node = char_info.get_node()
	if not is_instance_valid(node):
		return
	var low: String = buff_name.to_lower()
	var ids: Array[int] = []
	for i in range(node.buffs.size()):
		var buff: Dictionary = node.buffs[i]
		if str(buff.get("Name", "")).to_lower() == low and buff.has(param):
			ids.append(i)
			if first_only:
				break
	reduce_buff_params_at_indices(char_info, ids, param)

func reduce_buff_params_at_indices(char_info: CharInfo, indices: Array[int], param: String) -> void:
	var node = char_info.get_node()
	if not is_instance_valid(node) or indices.is_empty():
		return
	indices.sort()
	for i in range(indices.size() - 1, -1, -1):
		var idx: int = indices[i]
		if idx < 0 or idx >= node.buffs.size():
			continue
		if not node.buffs[idx].has(param):
			continue
		node.buffs[idx][param] -= 1
		if node.buffs[idx][param] <= 0:
			_on_buff_removed(char_info, node.buffs[idx])
			node.buffs.remove_at(idx)
	players_handler.broadcast_unit_state(char_info)

# ==========================================
# HP / NP ХЕЛПЕРЫ
# ==========================================

func clamp_hp_to_max(char_info: CharInfo) -> void:
	var node = char_info.get_node()
	if not is_instance_valid(node):
		return
	var max_hp: int = stats_handler.get_char_info_max_hp(char_info)
	if node.hp > max_hp:
		node.hp = max_hp
		players_handler.broadcast_unit_state(char_info)

func heal_char_info(char_info: CharInfo, amount: int, type: String = "normal", caster_char: CharInfo = null) -> void:
	var node = char_info.get_node()
	if not is_instance_valid(node) or node.total_dead:
		return
	var max_hp: int = stats_handler.get_char_info_max_hp(char_info)
	var heal_amount: int = amount
	if type == "command_spell":
		heal_amount = int(ceil(max_hp * 0.7))
	elif type == "normal":
		var active_buffs: Array = get_char_info_buffs(char_info)
		for buff in active_buffs:
			if typeof(buff) == TYPE_DICTIONARY and buff.get("Name", "") == "HP Recovery Up":
				if not buff.has("Condition") or ConditionEvaluator.check_condition(buff["Condition"], char_info, players_handler):
					heal_amount += int(buff.get("Power", 0))
		for buff in active_buffs:
			if typeof(buff) == TYPE_DICTIONARY and buff.get("Name", "") == "HP Recovery Up X":
				if not buff.has("Condition") or ConditionEvaluator.check_condition(buff["Condition"], char_info, players_handler):
					heal_amount *= int(buff.get("Power", 1))
					
	var new_hp: int = clamp(int(node.hp) + heal_amount, 1, max_hp)
	
	var actual_healed: int = new_hp - int(node.hp)
	if actual_healed > 0 and caster_char != null and caster_char.is_valid() and caster_char.pu_id != char_info.pu_id:
		if char_info.pu_id in players_handler.teams_handler.get_allies_pu_ids(caster_char.pu_id):
			caster_char.get_node().add_game_stat("ally_heal_given", actual_healed)
	
	node.hp = new_hp
	gui.rpc("add_battle_log_rpc", "%s HP changed by %d -> %d/%d" % [node.name, heal_amount, new_hp, max_hp])
	
	Globals.record_event("heal", {"uid": char_info.get_uniq_id(), "amount": heal_amount, "hp": new_hp})
	
	players_handler.broadcast_unit_state(char_info)
	if heal_amount >= 0:
		players_handler.rpc("play_unit_feedback_rpc", char_info.to_dictionary(), "+%d HP" % heal_amount, Color(0.3, 1.0, 0.4), Color(0.5, 2.0, 0.6, 1.0))
	else:
		players_handler.rpc("play_unit_feedback_rpc", char_info.to_dictionary(), "%d HP" % heal_amount, Color(0.95, 0.3, 0.5), Color(2.0, 0.4, 0.6, 1.0))

func charge_np_for_char_info(char_info: CharInfo, amount: int, source: String = "damage") -> void:
	var target: CharInfo = char_info
	var node = target.get_node()
	if not is_instance_valid(node):
		return
		
	if node.phantasm_points_farm and not node.summoner_char_infodic.is_empty():
		var summoner: CharInfo = CharInfo.from_dictionary(node.summoner_char_infodic)
		if summoner != null and summoner.is_valid():
			target = summoner
			node = target.get_node()
			source = "farm"
			
	var delta: int = amount
	if source == "damage":
		for buff in get_char_info_buffs(target):
			if typeof(buff) != TYPE_DICTIONARY:
				continue
			if buff.has("Condition") and not ConditionEvaluator.check_condition(buff["Condition"], char_info, players_handler):
				continue
			match buff.get("Name", ""):
				"NP Gain Up":
					delta += int(buff.get("Power", 0))
				"NP Gain Up X":
					delta *= int(buff.get("Power", 1))
					
	node.phantasm_charge = clamp(int(node.phantasm_charge) + delta, 0, 12)
	gui.rpc("add_battle_log_rpc", "%s NP %+d -> %d/12" % [node.name, delta, node.phantasm_charge])
	Globals.record_event("np_change", {"uid": target.get_uniq_id(), "delta": delta, "np": node.phantasm_charge, "source": source})
	players_handler.broadcast_unit_state(target)
	if delta > 0:
		players_handler.rpc(
			"play_unit_feedback_rpc", 
			target.to_dictionary(), 
			"+%d NP" % delta, 
			Color(1.0, 0.92, 0.2), Color(2.6, 2.3, 0.25, 1.0)
		)
	elif delta < 0:
		players_handler.rpc(
			"play_unit_feedback_rpc", 
			target.to_dictionary(), 
			"%d NP" % delta, 
			Color(1.0, 0.75, 0.3), Color(1.8, 1.4, 0.4, 1.0)
		)

# ==========================================
# ТРИГГЕРЫ И ЖИЗНЕННЫЙ ЦИКЛ ХОДА
# ==========================================

# Заменить on_unit_turn_start полностью (ОД и start_turn_locally_for_player выдаются только если ход НЕ пропущен):
func on_unit_turn_start(char_info: CharInfo) -> void:
	# 1. Сначала уменьшаем длительности баффов (учитывая is_new), КД, поле и max HP (rules.tex)
	reduce_buffs_durations(char_info, "Turn Started")
	reduce_skill_cooldowns_for_char_info(char_info, 1)
	field.reduce_field_buffs_for_char_info(char_info)
	field.remove_expired_captured_cells(char_info, turns_handler.round_number)
	clamp_hp_to_max(char_info)
	
	# 2. Проверка Presence Concealment (по rules.tex: min 2 хода, max 5 ходов)
	var pc_buff: Dictionary = char_info_has_active_buff(char_info, "Presence Concealment")
	
	if not pc_buff.is_empty():
		var turns_passed: int = turns_handler.round_number - int(pc_buff.get("Turn Casted", turns_handler.round_number))
		var min_turns: int = int(pc_buff.get("Minimum Turns", 2))
		var max_turns: int = int(pc_buff.get("Maximum Turns", 5))
		if turns_passed >= max_turns:
			trigger_buffs_on(char_info, "Turn Started")
			fsm.push_action(GameAction.new(char_info, "Presence Concealment Emerge", null, {"apply_paralysis": false}))
		elif turns_passed >= min_turns:
			trigger_buffs_on(char_info, "Turn Started")
			fsm.request_input(
				char_info,
				InputRequest.Type.CONFIRM,
				{
					"question": Loc.t("PROMPT_PC_EXIT"),
					"agree_text": "BTN_PC_EXIT",
					"disagree_text": "BTN_PC_STAY"
				},
				"Presence Concealment Choice",
				{}
			)
		else:
			var left: int = min_turns - turns_passed
			NetworkManager.safe_rpc_to_char(gui, char_info, "show_info_label_with_text_rpc", [Loc.t("MSG_PC_WAIT", {"turns": left})])
			var pc_skip_actions: Array[GameAction] = [
				GameAction.new(char_info, "Unit Turn End"),
				GameAction.new(char_info, "Finish Unit Turn", null, {"silent": true})
			]
			fsm.push_actions_in_order(pc_skip_actions)
			trigger_buffs_on(char_info, "Turn Started")
		players_handler.broadcast_unit_state(char_info)
		return
	
	# 3. Проверка контроля хода (после тика длительностей — по rules.tex)
	turns_handler.activate_unit_turn_for_player(char_info)
	
	var immobilize_reason: String = get_immobilizing_buff_reason(char_info)
	if immobilize_reason != "" and not char_info.get_node().total_dead:
		gui.rpc("add_battle_log_rpc", 
			"%s is immobilized (%s) — only Command Spells & End Turn available!" % 
			[char_info.servant_name, immobilize_reason]
		)
		NetworkManager.safe_rpc_to_char(gui,
			char_info, "show_info_label_with_text_rpc", 
			[Loc.t("MSG_IMMOBILIZED", {"reason": immobilize_reason})]
		)
		
	# 4. Юнит не обездвижен — выдаём ОД и передаём управление игроку
	trigger_buffs_on(char_info, "Turn Started")
	players_handler.broadcast_unit_state(char_info)

func on_non_playable_unit_turn_tick(char_info: CharInfo) -> void:
	if char_info == null or not char_info.is_valid() or char_info.get_node().total_dead:
		return
	var node = char_info.get_node()
	
	# Немедленно проверяем истечение срока жизни саммона (Death After Turns), чтобы мёртвый маунт не дал шаги
	for i in range(node.buffs.size() - 1, -1, -1):
		var b = node.buffs[i]
		if typeof(b) == TYPE_DICTIONARY and str(b.get("Name", "")) == "Death After Turns" and b.has("Effect After Turns"):
			b["Effect After Turns"] = int(b["Effect After Turns"]) - 1
			if int(b["Effect After Turns"]) <= 0:
				node.buffs.remove_at(i)
				node.hp = 0
				damage_calculation.handle_unit_death(char_info, null, true)
				return
				
	reduce_buffs_durations(char_info, "Turn Started")
	clamp_hp_to_max(char_info)
	trigger_buffs_on(char_info, "Turn Started")
	if not node.total_dead:
		trigger_buffs_on(char_info, "End Turn")
		reduce_buffs_durations(char_info, "End Turn")
	players_handler.broadcast_unit_state(char_info)

func on_unit_turn_end(char_info: CharInfo) -> void:
	# 1. Сначала триггеры End Turn (пока дробные баффы ещё активны!)
	trigger_buffs_on(char_info, "End Turn")
	
	# 2. Захваченные клетки (Np Up Every N Turn)
	var cell_id: int = field.get_current_cell_id_for_char_info(char_info)
	if cell_id != -1 and field.cell_preference.has(cell_id):
		var cfg: Dictionary = field.cell_preference[cell_id]
		if cfg.get("Owner", "") == char_info.get_uniq_id() and cfg.has("Np Up Every N Turn"):
			var every_n: int = max(1, int(cfg["Np Up Every N Turn"]))
			var turn_casted: int = int(cfg.get("Turn Casted", 1))
			if (turns_handler.round_number - turn_casted) % every_n == 0:
				var np_amount: int = int(cfg.get("Np Up Amount", 1))
				charge_np_for_char_info(char_info, np_amount, "field")
				
	# 3. Уменьшаем дробные длительности (0.5 -> 0, 1.5 -> 0.5)
	reduce_buffs_durations(char_info, "End Turn")
	players_handler.broadcast_unit_state(char_info)

func reduce_buffs_durations(char_info: CharInfo, phase: String = "Turn Started") -> void:
	var node = char_info.get_node()
	if not is_instance_valid(node):
		return
	for i in range(node.buffs.size() - 1, -1, -1):
		var buff: Dictionary = node.buffs[i]
		if not buff.has("Duration"):
			continue
		var dur = buff["Duration"]
		if not (typeof(dur) == TYPE_INT or typeof(dur) == TYPE_FLOAT):
			continue
		var dur_f: float = float(dur)
		if dur_f <= 0.0:
			continue
		var is_fractional: bool = (abs(dur_f - round(dur_f)) > 0.001)
		match phase:
			"End Turn":
				# Дробные длительности (0.5, 1.5) тикают ТОЛЬКО в конце хода
				if is_fractional:
					dur_f -= 1.0
					if dur_f <= 0.0:
						_on_buff_removed(char_info, buff)
						node.buffs.remove_at(i)
					else:
						buff["Duration"] = dur_f
			"Turn Started":
				# Целые длительности тикают ТОЛЬКО в начале хода (дробные пропускаем!)
				if not is_fractional:
					# Новый бафф от другого игрока на первом тике не уменьшает длительность (rules.tex)
					if buff.get("is_new", false):
						buff.erase("is_new")
						buff.erase("skip_next_turn_only")
						continue
					dur_f -= 1.0
					if dur_f <= 0.0:
						_on_buff_removed(char_info, buff)
						node.buffs.remove_at(i)
					else:
						buff["Duration"] = int(round(dur_f))

# Добавить вспомогательную функцию проверки активного обездвиживания:
func get_immobilizing_buff_reason(char_info: CharInfo) -> String:
	if char_info == null or not char_info.is_valid():
		return ""
	for buff_name in ["Charm", "Stun", "Paralysis"]:
		for b in get_all_buffs_with_name(char_info, buff_name, true):
			if not bool(b.get("skip_next_turn_only", false)):
				return "Charm" if buff_name == "Charm" else "Stun/Paralysis"
	return ""

func reduce_skill_cooldowns_for_char_info(char_info: CharInfo, amount: int = 1) -> void:
	var node = char_info.get_node()
	if not is_instance_valid(node):
		return
	for i in range(node.skill_cooldowns.size()):
		if is_nan(node.skill_cooldowns[i]):
			continue
		node.skill_cooldowns[i] = max(0, node.skill_cooldowns[i] - amount)

func trigger_buffs_on(char_info: CharInfo, trigger_name: String, triggered_by_char: CharInfo = null) -> void:
	var node = char_info.get_node()
	if not is_instance_valid(node):
		return
		
	var actions_to_push: Array[GameAction] = []
	var params_to_decrement: Array[Dictionary] = [] # [{"buff": Dictionary, "param": String}]
	
	for buff in node.buffs.duplicate():
		if typeof(buff) != TYPE_DICTIONARY:
			continue
		var buff_trigger: String = str(buff.get("Trigger", ""))
		if buff_trigger == "":
			continue
		if buff.has("Condition") and not ConditionEvaluator.check_condition(buff["Condition"], char_info, players_handler):
			continue
		var matched: bool = false
		if buff_trigger == trigger_name:
			matched = true
		elif buff_trigger == "Turns Dividable By Power" and trigger_name == "Turn Started":
			var p: int = int(buff.get("Power", 0))
			if p > 0 and (turns_handler.round_number % p == 0):
				matched = true
		elif buff_trigger == "Delayed Effect" and trigger_name == "Turn Started":
			params_to_decrement.append({"buff": buff, "param": "Effect After Turns"})
			if int(buff.get("Effect After Turns", 0)) - 1 <= 0:
				matched = true
				
		if not matched:
			continue
			
		if not buff.has("Effect On Trigger"):
			if buff.has("Total Trigger Uses"):
				params_to_decrement.append({"buff": buff, "param": "Total Trigger Uses"})
			continue
			
		var effect_on_trigger = buff["Effect On Trigger"]
		if typeof(effect_on_trigger) == TYPE_STRING:
			match effect_on_trigger:
				"Take Damage By Power":
					var dmg: int = int(buff.get("Power", 1))
					gui.rpc("add_battle_log_rpc", "%s took %d trigger damage (%s)" % [node.name, dmg, buff.get("Name", "")])
					damage_calculation.apply_damage_to_char_info(char_info, dmg, true, triggered_by_char)
				"pull enemies on attack":
					if triggered_by_char != null:
						actions_to_push.append(GameAction.new(char_info, "Pull Enemy Requested", triggered_by_char, {}))
				_:
					push_warning("Unknown string Effect On Trigger: ", effect_on_trigger)
		else:
			var effects_arr: Array = effect_on_trigger.duplicate(true) if typeof(effect_on_trigger) == TYPE_ARRAY else [effect_on_trigger.duplicate(true)]
			var custom_cast_dics: Array = []
			if triggered_by_char != null and triggered_by_char.is_valid():
				custom_cast_dics.append(triggered_by_char.to_dictionary())
			for single_eff in effects_arr:
				actions_to_push.append(GameAction.new(
					char_info,
					"Execute Skill Effect",
					triggered_by_char,
					{
						"single_skill_effect": single_eff,
						"custom_cast_dics": custom_cast_dics,
						"allow_dead_targets": (trigger_name == "Total Kill")
					}
				))
				
		if buff.has("Total Trigger Uses"):
			params_to_decrement.append({"buff": buff, "param": "Total Trigger Uses"})
			
	# Единый безопасный проход по ссылкам — никаких сдвигов индексов!
	var changed: bool = false
	for entry in params_to_decrement:
		var b: Dictionary = entry["buff"]
		var param: String = entry["param"]
		if not node.buffs.has(b) or not b.has(param):
			continue
		b[param] -= 1
		changed = true
		if b[param] <= 0:
			_on_buff_removed(char_info, b)
			node.buffs.erase(b)
	if changed:
		players_handler.broadcast_unit_state(char_info)
		
	if not actions_to_push.is_empty():
		fsm.push_actions_in_order(actions_to_push)

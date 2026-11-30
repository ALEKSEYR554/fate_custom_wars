extends Node

@onready var players_handler: Node3D = %players_handler
@onready var fsm: Node = %FSM
@onready var skills_handler: Node = %skills_handler
@onready var buffs_handler: Node = %buffs_handler
@onready var field: Node3D = %GameField

func _get_active_buffs(char_info: CharInfo, allowed_names: Array[String] = []) -> Array:
	var result: Array = []
	for buff in buffs_handler.get_char_info_buffs(char_info):
		if typeof(buff) != TYPE_DICTIONARY:
			continue
		if not allowed_names.is_empty() and not (str(buff.get("Name", "")) in allowed_names):
			continue
		if buff.has("Condition"):
			if not ConditionEvaluator.check_condition(buff["Condition"], char_info, players_handler):
				continue
		result.append(buff)
	return result

func _get_captured_cell_rank_bonus(char_info: CharInfo) -> int:
	var cell_id: int = field.get_current_cell_id_for_char_info(char_info)
	if cell_id == -1 or not field.cell_preference.has(cell_id):
		return 0
	var cfg: Dictionary = field.cell_preference[cell_id]
	if cfg.get("Owner", "") == char_info.get_uniq_id():
		return int(cfg.get("Stats Up By", 0))
	return 0

# ==========================================
# РАБОТА С РАНГАМИ (EX .. E-)
# ==========================================

const LETTER_ORDER: Array[String] = ["E", "D", "C", "B", "A", "EX"]

func get_luck_instant_kill_bonus(luck_rank: String) -> int:
	match luck_rank.strip_edges().to_upper().replace("+", "").replace("-", ""):
		"EX": return 3
		"A": return 2
		"B": return 1
		_: return 0

func shift_rank(base_rank: String, steps_up: int) -> String:
	if steps_up == 0:
		return base_rank
	var clean: String = base_rank.strip_edges().to_upper()
	var letter: String = "EX" if clean == "EX" else (clean[0] if clean.length() > 0 else "E")
	var suffix: String = "" if clean == "EX" else clean.substr(1)
	var idx: int = LETTER_ORDER.find(letter)
	if idx == -1:
		return base_rank
	var new_idx: int = clamp(idx + steps_up, 0, LETTER_ORDER.size() - 1)
	var new_letter: String = LETTER_ORDER[new_idx]
	return "EX" if new_letter == "EX" else (new_letter + suffix)

func stat_one_bigger_than_second(stat1: String, stat2: String) -> bool:
	var first_pos: int = Globals.RANKS.find(stat1)
	var second_pos: int = Globals.RANKS.find(stat2)
	if first_pos == -1 or second_pos == -1:
		return false
	return first_pos < second_pos

func get_agility_in_numbers(rank_str: String) -> int:
	match rank_str.replace("+", "").replace("-", ""):
		"EX": return 6
		"A": return 5
		"B": return 4
		"C": return 3
		"D": return 2
		_: return 1

func calculate_agility_bonus(self_agility_rank: String, attacker_agility_rank: String) -> int:
	var parse_rank = func(rank_str: String) -> Dictionary:
		if rank_str == "EX":
			return {"letter": "EX", "value": 5, "pluses": 0}
		var letter: String = rank_str[0] if rank_str.length() > 0 else "E"
		var value: int = 0
		match letter:
			"A": value = 4
			"B": value = 3
			"C": value = 2
			"D": value = 1
			_: value = 0
		return {"letter": letter, "value": value, "pluses": rank_str.count("+")}
		
	var self_data: Dictionary = parse_rank.call(self_agility_rank)
	var attacker_data: Dictionary = parse_rank.call(attacker_agility_rank)
	
	var bonus: int = 0
	if self_data.value > attacker_data.value:
		match self_data.letter:
			"EX":
				match attacker_data.letter:
					"A": bonus = 1
					"B": bonus = 2
					_: bonus = 3
			"A":
				match attacker_data.letter:
					"B": bonus = 1
					_: bonus = 2
			"B":
				bonus = 1
	elif self_data.value == attacker_data.value:
		bonus = max(0, self_data.pluses - attacker_data.pluses)
	return bonus

# ==========================================
# ГЕТТЕРЫ СТАТОВ С УЧЁТОМ БАФФОВ
# ==========================================

func get_char_info_attack_power(char_info: CharInfo) -> int:
	var node = char_info.get_node()
	var base_atk: int = int(node.attack_power)
	var cur_str: String = get_char_info_strength(char_info)
	if cur_str != str(node.strength):
		var delta: int = ServantStatsResolver.strength_rank_to_attack_power(cur_str) - ServantStatsResolver.strength_rank_to_attack_power(str(node.strength))
		base_atk += delta
	return max(0, base_atk)

func get_char_info_attack_range(char_info: CharInfo) -> int:
	var new_range: int = int(char_info.get_node().attack_range)
	for buff in _get_active_buffs(char_info, ["Attack Range Add", "Attack Range Set"]):
		match buff.get("Name", ""):
			"Attack Range Add":
				new_range += int(buff.get("Power", 0))
			"Attack Range Set":
				new_range = int(buff.get("Power", 1))
	return max(1, new_range)

func get_char_info_magical_attack(char_info: CharInfo) -> int:
	var magic_dict = char_info.get_node().magic
	var new_stat: int = int(magic_dict.get("Power", 0)) if typeof(magic_dict) == TYPE_DICTIONARY else 0
	
	var shift: int = _get_captured_cell_rank_bonus(char_info)
	if shift > 0 and typeof(magic_dict) == TYPE_DICTIONARY and magic_dict.has("Rank"):
		var base_r: String = str(magic_dict["Rank"])
		var shifted_r: String = shift_rank(base_r, shift)
		# Для magical_attack (если can_magic_attack):
		if char_info.get_node().can_magic_attack:
			new_stat += ServantStatsResolver.magic_rank_to_power(shifted_r) - ServantStatsResolver.magic_rank_to_power(base_r)
	
	
	for buff in _get_active_buffs(char_info, ["Magical Attack Add", "Magical Attack Set"]):
		match buff.get("Name", ""):
			"Magical Attack Add":
				new_stat += int(buff.get("Power", 0))
			"Magical Attack Set":
				new_stat = int(buff.get("Power", 1))
	return max(0, new_stat)

func get_char_info_magical_defence(char_info: CharInfo) -> int:
	var magic_dict = char_info.get_node().magic
	var new_stat: int = int(magic_dict.get("Resistance", 0)) if typeof(magic_dict) == TYPE_DICTIONARY else 0
	
	var shift: int = _get_captured_cell_rank_bonus(char_info)
	if shift > 0 and typeof(magic_dict) == TYPE_DICTIONARY and magic_dict.has("Rank"):
		var base_r: String = str(magic_dict["Rank"])
		var shifted_r: String = shift_rank(base_r, shift)
		# Для magical_defence:
		new_stat += ServantStatsResolver.magic_rank_to_resistance(shifted_r) - ServantStatsResolver.magic_rank_to_resistance(base_r)
	
	for buff in _get_active_buffs(char_info, ["Magical Defence Add", "Magical Defence Set"]):
		match buff.get("Name", ""):
			"Magical Defence Add":
				new_stat += int(buff.get("Power", 0))
			"Magical Defence Set":
				new_stat = int(buff.get("Power", 1))
	return max(0, new_stat)

func get_char_info_max_hp(char_info: CharInfo) -> int:
	var node = char_info.get_node()
	var base_hp: int = int(node.default_stats.get("hp", node.hp)) if node.default_stats != null else int(node.hp)
	var cur_end: String = get_char_info_endurance(char_info)
	if cur_end != str(node.endurance):
		base_hp += ServantStatsResolver.endurance_rank_to_hp(cur_end) - ServantStatsResolver.endurance_rank_to_hp(str(node.endurance))
	var additional_hp: int = 0
	for buff in _get_active_buffs(char_info, ["Max HP Plus", "Maximum HP Add", "Maximum HP Set"]):
		match buff.get("Name", ""):
			"Max HP Plus", "Maximum HP Add":
				additional_hp += int(buff.get("Power", 1))
			"Maximum HP Set":
				base_hp = max(1, int(buff.get("Power", 5)))
	return max(1, base_hp + additional_hp)

func get_char_info_agility_rank(char_info: CharInfo) -> String:
	var rank: String = str(char_info.get_node().agility)
	var shift: int = _get_captured_cell_rank_bonus(char_info)
	for buff in _get_active_buffs(char_info, ["Agility Set", "Agility Add"]):
		match buff.get("Name", ""):
			"Agility Set":
				rank = str(buff.get("Power", rank))
			"Agility Add":
				shift += int(buff.get("Power", 0))
	return shift_rank(rank, shift)

func get_char_info_endurance(char_info: CharInfo) -> String:
	var rank: String = str(char_info.get_node().endurance)
	var shift: int = _get_captured_cell_rank_bonus(char_info)
	for buff in _get_active_buffs(char_info, ["Endurance Set", "Endurance Add"]):
		match buff.get("Name", ""):
			"Endurance Set":
				rank = str(buff.get("Power", rank))
			"Endurance Add":
				shift += int(buff.get("Power", 0))
	return shift_rank(rank, shift)

func get_char_info_luck(char_info: CharInfo) -> String:
	var rank: String = str(char_info.get_node().luck)
	var shift: int = _get_captured_cell_rank_bonus(char_info)
	for buff in _get_active_buffs(char_info, ["Luck Set", "Luck Add"]):
		match buff.get("Name", ""):
			"Luck Set":
				rank = str(buff.get("Power", rank))
			"Luck Add":
				shift += int(buff.get("Power", 0))
	return shift_rank(rank, shift)

func get_char_info_strength(char_info: CharInfo) -> String:
	var rank: String = str(char_info.get_node().strength)
	var shift: int = _get_captured_cell_rank_bonus(char_info)
	for buff in _get_active_buffs(char_info, ["Strength Set", "Strength Add"]):
		match buff.get("Name", ""):
			"Strength Set":
				rank = str(buff.get("Power", rank))
			"Strength Add":
				shift += int(buff.get("Power", 0))
	return shift_rank(rank, shift)

func get_char_info_class(char_info: CharInfo) -> String:
	var default_class: String = str(char_info.get_node().servant_class)
	var class_buff: Dictionary = buffs_handler.char_info_has_active_buff(char_info, "Class Change")
	if not class_buff.is_empty():
		var new_class: String = str(class_buff.get("Class", ""))
		if new_class in Globals.CLASS_NAMES:
			return new_class
	return default_class

func get_char_info_gender(char_info: CharInfo) -> String:
	var gender: String = str(char_info.get_node().gender)
	for buff in _get_active_buffs(char_info, ["Gender Set"]):
		if buff.get("Name", "") == "Gender Set":
			var g: String = str(buff.get("Gender", ""))
			if g != "":
				gender = g
	return gender

func get_char_info_traits(char_info: CharInfo) -> Array:
	var base_traits = char_info.get_node().traits
	var output: Array = base_traits.duplicate(true) if typeof(base_traits) == TYPE_ARRAY else []
	for buff in _get_active_buffs(char_info, ["Trait Set"]):
		if buff.get("Name", "") == "Trait Set":
			var t: String = str(buff.get("Trait", ""))
			if t != "" and not output.has(t):
				output.append(t)
	return output

func can_char_info_use_magic_attack(char_info: CharInfo) -> bool:
	if char_info == null or not char_info.is_valid():
		return false
	var node = char_info.get_node()
	var has_magic_buff: bool = (
		not buffs_handler.char_info_has_active_buff(char_info, "Magical Attack Set").is_empty()
		or not buffs_handler.char_info_has_active_buff(char_info, "Magical Attack Add").is_empty()
	)
	if not node.can_magic_attack and not has_magic_buff:
		return false
	return get_char_info_magical_attack(char_info) > 0

class_name ConditionEvaluator
extends RefCounted

static var _active_eval_keys: Dictionary = {}

static func intersect(array1: Array, array2: Array) -> bool:
	for item in array1:
		if array2.has(item):
			return true
		if typeof(item) == TYPE_STRING:
			var low: String = item.to_lower()
			for other in array2:
				if typeof(other) == TYPE_STRING and other.to_lower() == low:
					return true
	return false

static func contains_all(required: Array, actual: Array) -> bool:
	for item in required:
		if not intersect([item], actual):
			return false
	return true



## Проверяет условие buff["Condition"] для конкретного персонажа
static func check_condition(
	condition: Dictionary,
	char_info: CharInfo,
	players_handler: Node,
	target_char: CharInfo = null
) -> bool:
	if condition.is_empty():
		return true
	var what_to_check: String = str(condition.get("What To Check", ""))
	var guard_key: String = ""
	if what_to_check != "":
		guard_key = "%s|%s|%s" % [
			char_info.get_uniq_id() if char_info != null else "",
			str(condition.get("Who To Check", "")),
			what_to_check
		]
		if _active_eval_keys.has(guard_key):
			return false
		_active_eval_keys[guard_key] = true
	var res: bool = _check_condition_inner(condition, char_info, players_handler, target_char)
	if guard_key != "":
		_active_eval_keys.erase(guard_key)
	return res


static func _check_condition_inner(
	condition: Dictionary,
	char_info: CharInfo,
	players_handler: Node,
	target_char: CharInfo = null
) -> bool:
	if condition.is_empty():
		return true
		
	# Поддержка составных условий на будущее: {"All": [...]} или {"Any": [...]}
	if condition.has("All"):
		for sub in condition["All"]:
			if not check_condition(sub, char_info, players_handler, target_char):
				return false
		return true
	if condition.has("Any"):
		for sub in condition["Any"]:
			if check_condition(sub, char_info, players_handler, target_char):
				return true
		return false
		
	var who_to_check: String = condition.get("Who To Check", "")
	var what_to_check: String = condition.get("What To Check", "")
	var bigger = condition.get("Bigger Than", null)
	var smaller = condition.get("Smaller Than", null)
	var exact = condition.get("Exact", null)
	
	if who_to_check == "" or what_to_check == "":
		push_warning("ConditionEvaluator: missing Who/What To Check in ", condition)
		return false
		
	var char_infos_to_check: Array = []
	match who_to_check.to_lower():
		"self":
			char_infos_to_check = [char_info]
		"target":
			if target_char != null and target_char.is_valid():
				char_infos_to_check = [target_char]
		"enemie", "enemy":
			if target_char != null and target_char.is_valid():
				char_infos_to_check = [target_char]
			else:
				char_infos_to_check = players_handler.get_enemies_char_infos(char_info)
		"allies":
			char_infos_to_check = players_handler.get_allies_char_infos(char_info)
		_:
			push_warning("ConditionEvaluator: unknown Who To Check = ", who_to_check)
			return false
			
	var stats = players_handler.stats_handler
	var buffs = players_handler.buffs_handler
	var field = players_handler.game_field
	var turns = players_handler.turns_handler
	
	for ci: CharInfo in char_infos_to_check:
		if not ci.is_valid():
			continue
		var node = ci.get_node()
		var stat_to_check = null
		
		match what_to_check:
			"Magic Power":
				stat_to_check = stats.get_char_info_magical_attack(ci)
			"Magic Resistance":
				stat_to_check = stats.get_char_info_magical_defence(ci)
			"Magic Rank":
				stat_to_check = node.magic.get("Rank", "E") if typeof(node.magic) == TYPE_DICTIONARY else "E"
			"Attack Power":
				stat_to_check = stats.get_char_info_attack_power(ci)
			"Attack Range":
				stat_to_check = stats.get_char_info_attack_range(ci)
			"HP":
				stat_to_check = node.hp
			"Max HP":
				stat_to_check = stats.get_char_info_max_hp(ci)
			"NP":
				stat_to_check = node.phantasm_charge
			"Ascension Stage":
				stat_to_check = node.ascension_stage
			"Attribute":
				stat_to_check = node.attribute
			"Class":
				stat_to_check = stats.get_char_info_class(ci)
			"Gender":
				stat_to_check = stats.get_char_info_gender(ci)
			"Strength":
				stat_to_check = stats.get_char_info_strength(ci)
			"Agility":
				stat_to_check = stats.get_char_info_agility_rank(ci)
			"Endurance":
				stat_to_check = stats.get_char_info_endurance(ci)
			"Luck":
				stat_to_check = stats.get_char_info_luck(ci)
			"Trait":
				var traits: Array = stats.get_char_info_traits(ci)
				var req_arr: Array = exact if typeof(exact) == TYPE_ARRAY else [exact]
				if intersect(traits, req_arr):
					return true
				continue
			"Ideology":
				var ideology: Array = node.ideology if typeof(node.ideology) == TYPE_ARRAY else [node.ideology]
				var req_arr: Array = exact if typeof(exact) == TYPE_ARRAY else [exact]
				if intersect(ideology, req_arr):
					return true
				continue
			"Buff Name":
				if not buffs.char_info_has_active_buff(ci, str(exact)).is_empty():
					return true
				continue
			"Field":
				var current_fields: Array = field.get_current_fields()
				var req_arr: Array = exact if typeof(exact) == TYPE_ARRAY else [exact]
				if intersect(current_fields, req_arr):
					return true
				continue
			"Time":
				var current_time: Array = [turns.get_current_time()]
				var req_arr: Array = exact if typeof(exact) == TYPE_ARRAY else [exact]
				if intersect(current_time, req_arr):
					return true
				continue
			"Counter":
				var c_name: String = str(condition.get("Counter Name", ""))
				stat_to_check = node.get_counter(c_name, 0)
			_:
				push_warning("ConditionEvaluator: unknown What To Check = ", what_to_check)
				continue
				
		if stat_to_check == null:
			continue
		var ok: bool = true
		var checked_any: bool = false
		if bigger != null:
			checked_any = true
			if typeof(bigger) in [TYPE_INT, TYPE_FLOAT]:
				ok = ok and (float(stat_to_check) > float(bigger))
			elif typeof(bigger) == TYPE_STRING:
				ok = ok and stats.stat_one_bigger_than_second(str(stat_to_check), bigger)
		if smaller != null:
			checked_any = true
			if typeof(smaller) in [TYPE_INT, TYPE_FLOAT]:
				ok = ok and (float(stat_to_check) < float(smaller))
			elif typeof(smaller) == TYPE_STRING:
				ok = ok and stats.stat_one_bigger_than_second(smaller, str(stat_to_check))
		if exact != null:
			checked_any = true
			if typeof(exact) == TYPE_ARRAY:
				ok = ok and intersect([stat_to_check], exact)
			else:
				ok = ok and (str(stat_to_check).to_lower() == str(exact).to_lower())
		if checked_any and ok:
			return true
				
	return false

## Фильтрует массив CharInfo по Cast Condition ({"Condition": "All"/"Any", "Gender": ["Male"], "Trait": ["Fae"], ...})
static func filter_char_infos_by_cast_condition(
	cast: Array,
	cast_condition: Dictionary,
	players_handler: Node
) -> Array:
	if cast_condition.is_empty():
		return cast
		
	var stats = players_handler.stats_handler
	var buffs = players_handler.buffs_handler
	var field = players_handler.game_field
	var turns = players_handler.turns_handler
	
	var check_configs: Dictionary = {
		"Trait": func(ci: CharInfo) -> Array: return stats.get_char_info_traits(ci),
		"Class": func(ci: CharInfo) -> Array: return [stats.get_char_info_class(ci)],
		"Gender": func(ci: CharInfo) -> Array: return [stats.get_char_info_gender(ci)],
		"Attribute": func(ci: CharInfo) -> Array: return [ci.get_node().attribute],
		"Ideology": func(ci: CharInfo) -> Array: return ci.get_node().ideology if typeof(ci.get_node().ideology) == TYPE_ARRAY else [ci.get_node().ideology],
		"Buff": func(ci: CharInfo) -> Array:
			var names: Array = []
			for b in buffs.get_char_info_buffs(ci):
				if typeof(b) == TYPE_DICTIONARY and b.has("Name"):
					names.append(b["Name"])
			return names,
		"Field": func(_ci: CharInfo) -> Array: return field.get_current_fields(),
		"Time": func(_ci: CharInfo) -> Array: return [turns.get_current_time()]
	}
	
	var is_strict_mode: bool = (cast_condition.get("Condition", "Any") == "All")
	var conditions_to_check: Array = cast_condition.keys().filter(func(key): return check_configs.has(key))
	var has_counter_check: bool = cast_condition.has("Counter") and typeof(cast_condition["Counter"]) == TYPE_DICTIONARY
	if conditions_to_check.is_empty() and not has_counter_check:
		return cast
		
	var output: Array = []
	for ci: CharInfo in cast:
		if not ci.is_valid():
			continue
		var matches: Array[bool] = []
		for key in conditions_to_check:
			var required: Array = cast_condition[key] if typeof(cast_condition[key]) == TYPE_ARRAY else [cast_condition[key]]
			var actual: Array = check_configs[key].call(ci)
			matches.append(contains_all(required, actual) if is_strict_mode else intersect(required, actual))
		if has_counter_check:
			var c_cfg: Dictionary = cast_condition["Counter"]
			var val: int = ci.get_node().get_counter(str(c_cfg.get("Name", "")), 0)
			var c_ok: bool = true
			if c_cfg.has("Min"):
				c_ok = c_ok and (val >= int(c_cfg["Min"]))
			if c_cfg.has("Max"):
				c_ok = c_ok and (val <= int(c_cfg["Max"]))
			if c_cfg.has("Exact"):
				c_ok = c_ok and (val == int(c_cfg["Exact"]))
			matches.append(c_ok)
		var is_match: bool = (not (false in matches)) if is_strict_mode else (true in matches)
		if is_match:
			output.append(ci)
	return output

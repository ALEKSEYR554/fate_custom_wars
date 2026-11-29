class_name ServantStatsResolver
extends RefCounted

static func _parse_rank(rank_str: String) -> Dictionary:
	var clean: String = rank_str.strip_edges().to_upper()
	if clean == "EX":
		return {"letter": "EX", "pluses": 0, "mod": 0}
	var letter: String = clean[0] if clean.length() > 0 else "E"
	var pluses: int = clean.count("+")
	#var minuses: int = clean.count("-")
	#return {"letter": letter, "pluses": pluses, "mod": pluses - minuses}
	return {"letter": letter, "pluses": pluses, "mod": pluses}

static func strength_rank_to_attack_power(rank_str: String) -> int:
	var parsed: Dictionary = _parse_rank(rank_str)
	match parsed["letter"]:
		"EX": return 10
		"A": return 5 + int(parsed["pluses"]) # плюсы к атаке учитываются только на ранге A
		"B": return 4
		"C": return 3
		"D": return 2
		_: return 1

static func class_to_hp_modifier(servant_class: String) -> int:
	match servant_class.strip_edges().to_lower():
		"caster":
			return -7
		"berserker":
			return 10
		_:
			return 0

static func endurance_rank_to_hp(rank_str: String) -> int:
	var parsed: Dictionary = _parse_rank(rank_str)
	var base_hp: int = 22
	match parsed["letter"]:
		"EX": return 38
		"A": base_hp = 30
		"B": base_hp = 28
		"C": base_hp = 26
		"D": base_hp = 24
		_: base_hp = 22
	return max(1, base_hp + int(parsed["pluses"]))

static func magic_rank_to_resistance(rank_str: String) -> int:
	var parsed: Dictionary = _parse_rank(rank_str)
	var base_res: int = 1
	match parsed["letter"]:
		"EX": return 10
		"A": base_res = 5
		"B": base_res = 4
		"C": base_res = 3
		"D": base_res = 2
		_: base_res = 1
	return max(1, base_res + int(parsed["pluses"]))

static func magic_rank_to_power(rank_str: String) -> int:
	var parsed: Dictionary = _parse_rank(rank_str)
	match parsed["letter"]:
		"EX": return 15
		"A": return 10
		"B": return 8
		"C": return 6
		"D": return 4
		_: return 2

static func class_to_default_attack_range(servant_class: String) -> int:
	match servant_class.strip_edges().to_lower():
		"archer", "moon cancer", "foreigner":
			return 3
		"lancer":
			return 2
		_:
			return 1

## Заполняет недостающие числовые статы из рангов профиля FGO.
## Любые значения, явно прописанные в default_stats, имеют приоритет.
static func resolve_stats(raw_stats: Dictionary) -> Dictionary:
	var stats: Dictionary = raw_stats.duplicate(true)
	
	var s_class: String = str(stats.get("servant_class", "Saber"))
	var str_rank: String = str(stats.get("strength", "E"))
	var end_rank: String = str(stats.get("endurance", "E"))
	var agi_rank: String = str(stats.get("agility", "E"))
	var luck_rank: String = str(stats.get("luck", "E"))
	
	stats["servant_class"] = s_class
	stats["strength"] = str_rank
	stats["endurance"] = end_rank
	stats["agility"] = agi_rank
	stats["luck"] = luck_rank
	
	if not stats.has("hp"):
		stats["hp"] = max(1, endurance_rank_to_hp(end_rank) + class_to_hp_modifier(s_class))
	if not stats.has("attack_power"):
		stats["attack_power"] = strength_rank_to_attack_power(str_rank)
	if not stats.has("attack_range"):
		stats["attack_range"] = class_to_default_attack_range(s_class)
		
	# Поддержка обоих форматов magic: "A+" (просто строка ранга) или {"Rank": "A+", ...}
	var magic_raw = stats.get("magic", "E")
	var magic_dict: Dictionary = {}
	if typeof(magic_raw) == TYPE_STRING:
		magic_dict = {"Rank": magic_raw}
	elif typeof(magic_raw) == TYPE_DICTIONARY:
		magic_dict = magic_raw.duplicate(true)
	else:
		magic_dict = {"Rank": "E"}
		
	var magic_rank: String = str(magic_dict.get("Rank", "E"))
	magic_dict["Rank"] = magic_rank
	
	# Определяем can_magic_attack (обратная совместимость со старыми профилями, где задан Power > 0)
	var can_magic: bool = false
	if stats.has("can_magic_attack"):
		can_magic = bool(stats["can_magic_attack"])
	else:
		can_magic = int(magic_dict.get("Power", 0)) > 0
	stats["can_magic_attack"] = can_magic
	
	if not magic_dict.has("Resistance"):
		magic_dict["Resistance"] = magic_rank_to_resistance(magic_rank)
	if not magic_dict.has("Power"):
		magic_dict["Power"] = magic_rank_to_power(magic_rank) if can_magic else 0
		
	stats["magic"] = magic_dict
	
	if not stats.has("ideology"):
		stats["ideology"] = ["Neutral", "Neutral"]
	if not stats.has("traits"):
		stats["traits"] = []
	if not stats.has("attribute"):
		stats["attribute"] = "Human"
	if not stats.has("gender"):
		stats["gender"] = "Unknown"
		
	return stats

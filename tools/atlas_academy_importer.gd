class_name AtlasAcademyImporter
extends RefCounted

const CLASS_MAP: Dictionary = {
	"saber": "Saber",
	"archer": "Archer",
	"lancer": "Lancer",
	"rider": "Rider",
	"caster": "Caster",
	"assassin": "Assassin",
	"berserker": "Berserker",
	"ruler": "Ruler",
	"avenger": "Avenger",
	"moonCancer": "Moon Cancer",
	"alterEgo": "Alter Ego",
	"foreigner": "Foreigner",
	"pretender": "Pretender",
	"shielder": "Shielder",
	"beast": "Beast",
	"beastEresh": "Beast"
}

const ATTRIBUTE_MAP: Dictionary = {
	"human": "Human",
	"earth": "Earth",
	"sky": "Sky",
	"star": "Star",
	"beast": "Beast"
}

const FIELD_NAME_MAP: Dictionary = {
	"fieldBurning": "Burning",
	"fieldFlame": "Burning",
	"fieldWaterside": "Water",
	"fieldWater": "Water",
	"fieldForest": "Forest",
	"fieldSunlight": "Sunlight",
	"fieldCity": "City",
	"fieldDarkness": "Darkness",
	"fieldNight": "Night",
	"fieldVoid": "Void",
	"fieldSpace": "Space"
}

const TRIGGER_BUFF_MAP: Dictionary = {
	"commandattackAfterFunction": "Success Attack",
	"commandattackBeforeFunction": "Success Attack",
	"attackAfterFunction": "Success Attack",
	"attackBeforeFunction": "Success Attack",
	"npattackAfterFunction": "Success Attack",
	"npattackBeforeFunction": "Success Attack",
	"npattackPrevBuff": "Success Attack",
	"damageFunction": "Damage Taken",
	"reflectionFunction": "Damage Taken",
	"counterFunction": "Damage Taken",
	"gutsFunction": "Guts Used",
	"deadFunction": "Total Kill",
	"delayedFunction": "Delayed Effect",
	"turnEndFunction": "End Turn",
	"entryFunction": "Turn Started",
	"waveStartFunction": "Turn Started"
}

const TRAIT_RENAMES: Dictionary = {
	"divine": "Divinity",
	"humanoid": "Humanoid",
	"servant": "Servant",
	"king": "King",
	"dragon": "Dragon",
	"riding": "Riding",
	"demonic": "Demonic",
	"undead": "Undead",
	"elizabeth": "Elizabeth",
	"weakToEnumaElish": "Weak to Enuma Elish",
	"hominidaeServant": "Hominidae Servant",
	"sevenKnightsServant": "Seven Knights Servant",
	"artoriaFace": "Artoria Face",
	"roundTableKnight": "Round Table Knight",
	"childServant": "Child Servant",
	"livingHuman": "Living Human",
	"pseudoServant": "Pseudo-Servant",
	"lovedOne": "Loved One",
	"threatToHumanity": "Threat to Humanity",
	"existenceOutsideTheDomain": "Existence Outside the Domain",
	"wildBeast": "Wild Beast",
	"giant": "Giant",
	"superLarge": "Super Large",
	"mechanical": "Mechanical",
	"fae": "Fae",
	"divineSpirit": "Divine Spirit",
	"goddessServant": "Goddess Servant",
	"summerModeServant": "Summer Mode Servant",
	"costumeOwning": "Costume-Owning"
}

static func normalize_class_name(raw: String) -> String:
	if CLASS_MAP.has(raw):
		return CLASS_MAP[raw]
	var low: String = raw.to_lower()
	for k in CLASS_MAP.keys():
		if k.to_lower() == low:
			return CLASS_MAP[k]
	return raw.capitalize()

static func normalize_attribute(raw: String) -> String:
	return ATTRIBUTE_MAP.get(raw.strip_edges().to_lower(), "Human")

static func normalize_gender(raw: String) -> String:
	match raw.strip_edges().to_lower():
		"male": return "Male"
		"female": return "Female"
		_: return "Unknown"

static func normalize_rank(raw: String) -> String:
	var s: String = raw.strip_edges().to_upper().replace(" ", "")
	if s == "" or s == "?" or s == "-" or s == "NONE":
		return "E"
	if s.begins_with("EX"):
		return "EX"
	if s[0] in ["A", "B", "C", "D", "E"]:
		return s
	return "E"

static func sanitize_folder_name(raw_name: String, class_name_str: String) -> String:
	var clean: String = raw_name.to_lower()
	var regex := RegEx.new()
	regex.compile("[^a-z0-9]+")
	clean = regex.sub(clean, "_", true).strip_edges().trim_prefix("_").trim_suffix("_")
	if clean == "":
		clean = "custom_servant"
	var cls_clean: String = regex.sub(class_name_str.to_lower(), "_", true).trim_prefix("_").trim_suffix("_")
	if cls_clean != "" and not clean.ends_with("_" + cls_clean):
		return "%s_%s" % [clean, cls_clean]
	return clean

static func normalize_trait_name(raw: String) -> String:
	if raw == "" or raw == "unknown":
		return ""
	if TRAIT_RENAMES.has(raw):
		return TRAIT_RENAMES[raw]
	if raw.begins_with("alignment") or raw.begins_with("gender") or raw.begins_with("attribute") or raw.begins_with("class") or raw == "canBeInBattle" or raw == "playerCard":
		return ""
	var out: String = ""
	for i in range(raw.length()):
		var ch: String = raw[i]
		if i > 0 and ch == ch.to_upper() and ch != ch.to_lower() and raw[i - 1] != " ":
			out += " "
		out += ch
	return out.capitalize()

static func _map_target_type(target_type: String, is_np: bool = false, is_trigger_sub: bool = false) -> Dictionary:
	match target_type:
		"self":
			return {"Cast": "Self"}
		"ptOne", "ptOneOther":
			return {"Cast": "Single Allie"}
		"ptAll", "ptFull":
			return {"Cast": "All Allies"}
		"ptOther", "ptOtherFull":
			return {"Cast": "All Allies Except Self"}
		"enemy", "enemyOther":
			if is_trigger_sub:
				return {"Cast": "Trigger Initiator"}
			if is_np:
				return {"Cast": "Phantasm Attacked"}
			return {"Cast": "Single Enemie In Range", "Cast Range": 3}
		"enemyAll", "enemyFull":
			if is_trigger_sub:
				return {"Cast": "Trigger Initiator"}
			if is_np:
				return {"Cast": "Phantasm Attacked"}
			return {"Cast": "All Enemies"}
		"all", "enemyAndPlayer":
			return {"Cast": "Everyone"}
		_:
			return {"Cast": "Trigger Initiator" if is_trigger_sub else "Self"}

static func _scale_hp(fgo_val: int) -> int:
	return clamp(int(round(abs(fgo_val) / 250.0)), 1, 15)

static func _scale_np(fgo_val: int) -> int:
	var pct: float = abs(fgo_val) / 100.0
	if pct >= 80.0: return 6
	if pct >= 45.0: return 3
	if pct >= 25.0: return 2
	return 1

static func _scale_pct_to_flat(fgo_val: int) -> int:
	var pct: float = abs(fgo_val) / 10.0
	if pct >= 45.0: return 4
	if pct >= 25.0: return 3
	if pct >= 15.0: return 2
	return 1

static func _extract_field_name_from_traits(trait_list: Array) -> String:
	for t in trait_list:
		if typeof(t) != TYPE_DICTIONARY:
			continue
		var tn: String = str(t.get("name", ""))
		if FIELD_NAME_MAP.has(tn):
			return FIELD_NAME_MAP[tn]
		if tn.begins_with("field") and tn.length() > 5:
			return tn.substr(5).capitalize()
	return ""

static func _extract_first_trait_name(trait_list: Array) -> String:
	for t in trait_list:
		if typeof(t) != TYPE_DICTIONARY:
			continue
		var tn: String = normalize_trait_name(str(t.get("name", "")))
		if tn != "":
			return tn
	return ""

## Фолбэк-эвристика по тексту баффа на случай, если под-навык ещё не докачан
static func _infer_fallback_trigger_effects(b: Dictionary) -> Array:
	var txt: String = (str(b.get("name", "")) + " " + str(b.get("detail", ""))).to_lower()
	if "やけど" in txt or "burn" in txt:
		return [{"Buffs": [{"Name": "Burn", "Duration": 3, "Power": 2, "Trigger": "End Turn", "Effect On Trigger": "Take Damage By Power"}], "Cast": "Trigger Initiator"}]
	if "毒" in txt or "poison" in txt:
		return [{"Buffs": [{"Name": "Poison", "Duration": 3, "Power": 2, "Trigger": "End Turn", "Effect On Trigger": "Take Damage By Power"}], "Cast": "Trigger Initiator"}]
	if "呪い" in txt or "curse" in txt:
		return [{"Buffs": [{"Name": "Curse", "Duration": 3, "Power": 2, "Trigger": "End Turn", "Effect On Trigger": "Take Damage By Power"}], "Cast": "Trigger Initiator"}]
	if "オーバーチャージ" in txt or "overcharge" in txt:
		return [{"Buffs": [{"Name": "Overcharge Up", "Uses": 1, "Duration": 3}], "Cast": "All Allies"}]
	if "防御" in txt or "def" in txt:
		return [{"Buffs": [{"Name": "Def Down", "Duration": 3, "Power": 2}], "Cast": "Trigger Initiator"}]
	return [{"Buffs": [{"Name": "ATK Up", "Duration": 3, "Power": 2}], "Cast": "Self"}]

static func _parse_single_function_to_buff(
	fn: Dictionary,
	is_np: bool,
	unmapped_notes: Array[String],
	owner_label: String,
	pending_sub_skills: Array[int]
) -> Dictionary:
	var func_type: String = str(fn.get("funcType", ""))
	var svals: Array = fn.get("svals", [])
	var sv: Dictionary = svals[-1] if (not svals.is_empty() and typeof(svals[-1]) == TYPE_DICTIONARY) else {}
	var turn: int = int(sv.get("Turn", 3))
	var count: int = int(sv.get("Count", -1))
	var val: int = int(sv.get("Value", 0))
	var dur: Variant = (1.5 if turn == 1 else max(1, turn)) if turn > 0 else 0
	
	var func_field_cond: String = _extract_field_name_from_traits(fn.get("functvals", []))
	var out_buff: Dictionary = {}
	
	match func_type:
		"gainHp":
			out_buff = {"Name": "Heal", "Power": _scale_hp(val)}
		"lossHp", "lossHpSafe":
			out_buff = {"Name": "HP Drain", "Power": _scale_hp(val)}
		"gainNp", "gainNpIndividualSum":
			out_buff = {"Name": "NP Charge", "Power": _scale_np(val)}
		"gainNpFromTargets":
			out_buff = {"Name": "NP Charge", "Power": 2}
		"lossNp":
			out_buff = {"Name": "NP Discharge", "Power": max(1, _scale_np(val))}
		"shortenSkill":
			out_buff = {"Name": "Reduce Skills Cooldown", "Power": max(1, abs(val))}
		"instantDeath":
			out_buff = {"Name": "Instant-Kill"}
		"subState":
			var t_type: String = str(fn.get("funcTargetType", "self"))
			out_buff = {"Name": "Buff Removal"} if t_type.begins_with("enemy") else {"Name": "Debuff Removal"}
		"addState", "addStateShort":
			var buffs_arr: Array = fn.get("buffs", [])
			if buffs_arr.is_empty() or typeof(buffs_arr[0]) != TYPE_DICTIONARY:
				return {}
			var b: Dictionary = buffs_arr[0]
			var b_type: String = str(b.get("type", ""))
			var b_name_low: String = str(b.get("name", "")).to_lower()
			var self_field: String = _extract_field_name_from_traits(b.get("ckSelfIndv", []))
			var op_trait: String = _extract_first_trait_name(b.get("ckOpIndv", []))
			if func_field_cond == "" and self_field != "":
				func_field_cond = self_field
				
			# Проверяем все триггерные баффы FGO (commandattackAfterFunction и др.)
			if TRIGGER_BUFF_MAP.has(b_type):
				var fcw_trig: String = TRIGGER_BUFF_MAP[b_type]
				var sub_skill_id: int = int(sv.get("Value", sv.get("Value2", 0)))
				if sub_skill_id <= 0 and sv.has("DependFuncVals") and typeof(sv["DependFuncVals"]) == TYPE_DICTIONARY:
					sub_skill_id = int(sv["DependFuncVals"].get("Value", 0))
				out_buff = {
					"Name": str(b.get("name", "Trigger Buff")),
					"Types": ["Buff Positive Effect"],
					"Trigger": fcw_trig,
					"Effect On Trigger": _infer_fallback_trigger_effects(b)
				}
				if fcw_trig == "Delayed Effect":
					out_buff["Effect After Turns"] = max(1, turn if turn > 0 else count)
				else:
					if turn > 0:
						out_buff["Duration"] = max(1, turn)
					if count > 0:
						out_buff["Total Trigger Uses"] = count
				if fcw_trig == "Delayed Effect":
					out_buff["Effect After Turns"] = max(1, turn if turn > 0 else count)
				if sub_skill_id > 0:
					out_buff["_atlas_sub_skill_id"] = sub_skill_id
					if not (sub_skill_id in pending_sub_skills):
						pending_sub_skills.append(sub_skill_id)
			else:
				match b_type:
					"avoidance":
						out_buff = {"Name": "Evade"}
						if count > 0:
							out_buff["Power"] = count
						if turn > 0:
							out_buff["Duration"] = dur
					"invincible":
						out_buff = {"Name": "Invincible"}
						if count > 0:
							out_buff["Hit Times"] = count
						if turn > 0:
							out_buff["Duration"] = dur
					"specialInvincible":
						out_buff = {"Name": "Anti-Purge Defense", "Duration": max(1, turn)}
						if count > 0:
							out_buff["Hit Times"] = count
					"guts":
						out_buff = {"Name": "Guts", "Duration": max(1, turn), "HP To Recover": _scale_hp(val)}
					"upAtk", "upCommandall", "upDamage", "upDamageIndividualityActiveonly":
						if op_trait != "":
							out_buff = {"Name": "ATK Up Against Trait", "Trait": op_trait, "Duration": max(1, turn), "Power": _scale_pct_to_flat(val)}
						else:
							out_buff = {"Name": "ATK Up", "Duration": max(1, turn), "Power": _scale_pct_to_flat(val)}
					"downAtk", "downCommandall":
						out_buff = {"Name": "ATK Down", "Duration": max(1, turn), "Power": _scale_pct_to_flat(val)}
					"upDefence":
						if abs(val) >= 400:
							out_buff = {"Name": "Def Up X", "Duration": max(1, turn), "Power": 2}
						else:
							out_buff = {"Name": "Def Up", "Duration": max(1, turn), "Power": _scale_pct_to_flat(val)}
					"downDefence", "downDefenceCommanddamage":
						out_buff = {"Name": "Def Down", "Duration": max(1, turn), "Power": _scale_pct_to_flat(val)}
					"subSelfdamage":
						out_buff = {"Name": "Damage Cut", "Duration": max(1, turn), "Power": _scale_hp(val)}
					"addDamage":
						out_buff = {"Name": "Damage Plus", "Duration": max(1, turn), "Power": _scale_hp(val)}
					"upNpdamage":
						if abs(val) >= 300:
							out_buff = {"Name": "NP Strength Up X", "Duration": max(1, turn), "Power": 2}
						else:
							out_buff = {"Name": "NP Strength Up", "Duration": max(1, turn), "Power": _scale_pct_to_flat(val)}
					"upCriticaldamage":
						if abs(val) >= 500:
							out_buff = {"Name": "Critical Strength Up X", "Duration": max(1, turn), "Power": 2}
						else:
							out_buff = {"Name": "Critical Strength Up", "Duration": max(1, turn), "Power": _scale_pct_to_flat(val)}
					"upCriticalrate", "regainStar", "upStarweight":
						out_buff = {"Name": "Critical Hit Rate Up", "Duration": max(1, turn), "Crit Chances": [1, 6]}
					"upDropnp":
						out_buff = {"Name": "NP Gain Up", "Duration": max(1, turn), "Power": 1}
					"upMaxhp":
						out_buff = {"Name": "Max HP Plus", "Duration": max(1, turn), "Power": _scale_hp(val)}
					"upGivegainHp", "upGainHp":
						out_buff = {"Name": "HP Recovery Up X", "Duration": max(1, turn), "Power": 2}
					"breakAvoidance":
						out_buff = {"Name": "Sure Hit", "Duration": max(1, turn)}
					"pierceInvincible":
						out_buff = {"Name": "Ignore Invincible", "Duration": max(1, turn)}
					"pierceDefence":
						out_buff = {"Name": "Ignore Defence", "Duration": max(1, turn)}
					"upHate":
						out_buff = {"Name": "Target Focus", "Duration": max(1, turn), "Range": 4}
					"avoidState":
						out_buff = {"Name": "Debuff Immune", "Duration": max(1, turn)}
						if count > 0:
							out_buff["Uses"] = count
					"avoidInstantdeath":
						out_buff = {"Name": "Instant-Kill Immunity", "Duration": max(1, turn)}
					"upToleranceSubstate":
						out_buff = {"Name": "Buff Removal Resist", "Duration": max(1, turn)}
					"downTolerance":
						var mental_check: String = _extract_first_trait_name(b.get("ckOpIndv", []))
						out_buff = {
							"Name": "Disable Resistance For Buff",
							"Duration": max(1, turn),
							"Types": ["Buff Mental Effect" if mental_check != "" or "精神" in str(b.get("name", "")) else "Buff Negative Effect"]
						}
					"donotAct":
						var cc_name: String = "Charm" if "charm" in b_name_low or "魅了" in b_name_low else ("Paralysis" if "paral" in b_name_low else "Stun")
						out_buff = {"Name": cc_name, "Duration": max(1, turn)}
					"donotSkill":
						out_buff = {"Name": "Skill Seal", "Duration": max(1, turn)}
					"donotNoble":
						out_buff = {"Name": "NP Seal", "Duration": max(1, turn)}
					"upChargetd", "upFuncgainNp", "overcharge":
						out_buff = {"Name": "Overcharge Up", "Uses": max(1, count), "Duration": max(1, turn)}
					"regainHp":
						out_buff = {
							"Name": "Restore HP Each Turn",
							"Duration": max(1, turn),
							"Trigger": "End Turn",
							"Effect On Trigger": {"Buffs": [{"Name": "Heal", "Power": _scale_hp(val)}], "Cast": "Self"}
						}
					"regainNp":
						out_buff = {
							"Name": "Restore NP Each Turn",
							"Duration": max(1, turn),
							"Trigger": "End Turn",
							"Effect On Trigger": {"Buffs": [{"Name": "NP Charge", "Power": 1}], "Cast": "Self"}
						}
					"poison", "burn", "curse":
						out_buff = {
							"Name": b_type.capitalize(),
							"Duration": max(1, turn),
							"Power": max(1, _scale_hp(val)),
							"Trigger": "End Turn",
							"Effect On Trigger": "Take Damage By Power"
						}
					"fieldIndividuality":
						var f_name: String = _extract_field_name_from_traits(b.get("vals", []))
						if f_name == "":
							f_name = str(b.get("name", "Custom"))
						out_buff = {"Name": "Field Change", "Field Name": f_name, "Duration": max(1, turn)}
					"addIndividuality":
						var granted_trait: String = _extract_first_trait_name(b.get("vals", []))
						if granted_trait == "":
							granted_trait = str(b.get("name", "CustomTrait"))
						out_buff = {"Name": "Trait Set", "Trait": granted_trait, "Duration": max(1, turn)}
					_:
						unmapped_notes.append("%s: buff '%s' (type=%s)" % [owner_label, str(b.get("name", "")), b_type])
		_:
			if not func_type.begins_with("damageNp") and func_type != "gainStar" and func_type != "hastenNpturn":
				unmapped_notes.append("%s: func '%s'" % [owner_label, func_type])
				
	if not out_buff.is_empty() and func_field_cond != "" and out_buff.get("Name", "") != "Field Change":
		out_buff["Condition"] = {
			"Who To Check": "Self",
			"What To Check": "Field",
			"Exact": [func_field_cond]
		}
		
	return out_buff

static func _parse_functions_to_effects(
	functions: Array,
	is_np: bool,
	unmapped_notes: Array[String],
	owner_label: String,
	pending_sub_skills: Array[int],
	is_trigger_sub: bool = false
) -> Array:
	var grouped: Dictionary = {}
	var order: Array[String] = []
	
	for fn in functions:
		if typeof(fn) != TYPE_DICTIONARY:
			continue
		if str(fn.get("funcTargetTeam", "playerAndEnemy")) == "enemy":
			continue
		var buff: Dictionary = _parse_single_function_to_buff(fn, is_np, unmapped_notes, owner_label, pending_sub_skills)
		if buff.is_empty():
			continue
		var target_cfg: Dictionary = _map_target_type(str(fn.get("funcTargetType", "self")), is_np, is_trigger_sub)
		if buff.get("Name", "") == "Field Change":
			target_cfg = {"Cast": "Self"}
		var target_trait_cond: String = _extract_first_trait_name(fn.get("tvals", []))
		var g_key: String = "%s|%d|%s" % [target_cfg["Cast"], int(target_cfg.get("Cast Range", 0)), target_trait_cond]
		if not grouped.has(g_key):
			var entry: Dictionary = {"Buffs": [], "Cast": target_cfg["Cast"]}
			if target_cfg.has("Cast Range"):
				entry["Cast Range"] = target_cfg["Cast Range"]
			if target_trait_cond != "":
				entry["Cast Condition"] = {"Condition": "Any", "Trait": [target_trait_cond]}
			grouped[g_key] = entry
			order.append(g_key)
		grouped[g_key]["Buffs"].append(buff)
		
	var effects: Array = []
	for k in order:
		effects.append(grouped[k])
	return effects

## Подставляет докачанный по API дочерний под-навык (nice/{region}/skill/{id}) в триггерный бафф
static func inject_resolved_sub_skill(model: Dictionary, sub_skill_id: int, sub_skill_json: Dictionary) -> void:
	var dummy_notes: Array[String] = []
	var dummy_pending: Array[int] = []
	var sub_funcs: Array = sub_skill_json.get("functions", [])
	var parsed_sub_effects: Array = _parse_functions_to_effects(sub_funcs, false, dummy_notes, "SubSkill", dummy_pending, true)
	
	var containers: Array = [model.get("skills", {}), model.get("phantasms", {})]
	for cont in containers:
		_replace_sub_skill_recursive(cont, sub_skill_id, parsed_sub_effects)

static func _replace_sub_skill_recursive(data, sub_skill_id: int, parsed_sub_effects: Array) -> void:
	match typeof(data):
		TYPE_DICTIONARY:
			if int(data.get("_atlas_sub_skill_id", -1)) == sub_skill_id:
				data.erase("_atlas_sub_skill_id")
				if not parsed_sub_effects.is_empty():
					data["Effect On Trigger"] = parsed_sub_effects.duplicate(true)
					# Даём говорящее имя по первому вызываемому баффу
					var first_b: Dictionary = parsed_sub_effects[0].get("Buffs", [{}])[0]
					if first_b.has("Name"):
						data["Name"] = "%s on %s" % [str(first_b["Name"]), str(data.get("Trigger", "Trigger"))]
			for val in data.values():
				_replace_sub_skill_recursive(val, sub_skill_id, parsed_sub_effects)
		TYPE_ARRAY:
			for item in data:
				_replace_sub_skill_recursive(item, sub_skill_id, parsed_sub_effects)

static func strip_internal_keys_recursive(data) -> void:
	match typeof(data):
		TYPE_DICTIONARY:
			data.erase("_atlas_sub_skill_id")
			for val in data.values():
				strip_internal_keys_recursive(val)
		TYPE_ARRAY:
			for item in data:
				strip_internal_keys_recursive(item)

static func parse_nice_servant_json(data: Dictionary) -> Dictionary:
	var raw_name: String = str(data.get("name", "Servant"))
	var s_class: String = normalize_class_name(str(data.get("className", "saber")))
	var attr: String = normalize_attribute(str(data.get("attribute", "human")))
	var gender: String = normalize_gender(str(data.get("gender", "unknown")))
	
	var limits: Array = data.get("limits", [])
	var lim0: Dictionary = limits[0] if (not limits.is_empty() and typeof(limits[0]) == TYPE_DICTIONARY) else {}
	var profile: Dictionary = data.get("profile", {}) if typeof(data.get("profile", {})) == TYPE_DICTIONARY else {}
	var p_stats: Dictionary = profile.get("stats", {}) if typeof(profile.get("stats", {})) == TYPE_DICTIONARY else {}
	
	var str_rank: String = normalize_rank(str(lim0.get("strength", p_stats.get("strength", "C"))))
	var end_rank: String = normalize_rank(str(lim0.get("endurance", p_stats.get("endurance", "C"))))
	var agi_rank: String = normalize_rank(str(lim0.get("agility", p_stats.get("agility", "C"))))
	var mag_rank: String = normalize_rank(str(lim0.get("magic", p_stats.get("magic", "C"))))
	var lck_rank: String = normalize_rank(str(lim0.get("luck", p_stats.get("luck", "C"))))
	
	var policy: String = str(lim0.get("policy", p_stats.get("policy", "Neutral"))).capitalize()
	var personality: String = str(lim0.get("personality", p_stats.get("personality", "Neutral"))).capitalize()
	if policy == "": policy = "Neutral"
	if personality == "": personality = "Neutral"
	
	var traits_arr: Array[String] = []
	for t in data.get("traits", []):
		if typeof(t) == TYPE_DICTIONARY:
			var tn: String = normalize_trait_name(str(t.get("name", "")))
			if tn != "" and not (tn in traits_arr):
				traits_arr.append(tn)
				
	var default_stats: Dictionary = {
		"servant_class": s_class,
		"ideology": [policy, personality],
		"gender": gender,
		"attribute": attr,
		"strength": str_rank,
		"agility": agi_rank,
		"endurance": end_rank,
		"luck": lck_rank,
		"can_magic_attack": (s_class == "Caster"),
		"magic": {"Rank": mag_rank},
		"traits": traits_arr
	}
	
	var unmapped_notes: Array[String] = []
	var pending_sub_skills: Array[int] = []
	
	var skills_by_num: Dictionary = {}
	for sk in data.get("skills", []):
		if typeof(sk) != TYPE_DICTIONARY:
			continue
		var num: int = int(sk.get("num", 0))
		if num < 1 or num > 3:
			continue
		var prio: int = int(sk.get("priority", 0))
		if not skills_by_num.has(num) or prio >= int(skills_by_num[num].get("priority", 0)):
			skills_by_num[num] = sk
			
	var skills_dict: Dictionary = {}
	var en_tr: Dictionary = {}
	var ru_tr: Dictionary = {}
	var slot_names: Dictionary = {1: "First Skill", 2: "Second Skill", 3: "Third Skill"}
	
	for num in [1, 2, 3]:
		var slot_key: String = slot_names[num]
		if skills_by_num.has(num):
			var sk: Dictionary = skills_by_num[num]
			var cds: Array = sk.get("coolDown", [7])
			var cd_val: int = int(cds[-1]) if not cds.is_empty() else 7
			var sk_title: String = str(sk.get("name", slot_key))
			var detail: String = str(sk.get("detail", ""))
			var parsed_effects: Array = _parse_functions_to_effects(sk.get("functions", []), false, unmapped_notes, slot_key, pending_sub_skills)
			skills_dict[slot_key] = {
				"Type": "Buff Granting",
				"Rank": str(sk.get("rank", "C")),
				"Cooldown": cd_val,
				"Description ID": slot_key,
				"Effect": parsed_effects
			}
			en_tr[slot_key] = "%s - %s (Cooldown - %d)" % [sk_title, detail, cd_val]
			ru_tr[slot_key] = "%s - [TODO перевод] %s (Куллдаун - %d)" % [sk_title, detail, cd_val]
			
	var passives: Array = []
	var cls_idx: int = 1
	for cp in data.get("classPassive", []):
		if typeof(cp) != TYPE_DICTIONARY:
			continue
		var cp_name: String = str(cp.get("name", ""))
		var cp_rank: String = str(cp.get("rank", "C"))
		var cp_low: String = cp_name.to_lower()
		if "magic resistance" in cp_low and s_class == "Saber":
			passives.append({"Name": "Magic Resistance", "Type": "Status", "Types": ["Buff Positive Effect"], "Power": 0})
		elif "riding" in cp_low:
			passives.append({"Name": "Riding", "Rank": cp_rank, "Type": "Status"})
		elif "existence outside the domain" in cp_low:
			passives.append({
				"Display Name": "Existence Outside the Domain",
				"Name": "Nullify Buff",
				"Type": "Status",
				"Types": ["Class Skill"],
				"Types To Block": ["Buff Decrease Damage"]
			})
		elif "divinity" in cp_low or "core of the goddess" in cp_low:
			var cls_key: String = "Class Skill %d" % cls_idx
			cls_idx += 1
			skills_dict[cls_key] = {
				"Type": "Buff Granting",
				"Rank": cp_rank,
				"Cooldown": 9,
				"Description ID": cls_key,
				"Effect": [{"Buffs": [{"Name": "ATK Up", "Duration": 3, "Power": 3}], "Cast": "Self"}]
			}
			en_tr[cls_key] = "%s (%s) - Increases own ATK by 3 for 3 turns. (Cooldown - 9)" % [cp_name, cp_rank]
			ru_tr[cls_key] = "%s (%s) - Увеличивает свою силу на 3 на 3 хода. (Куллдаун - 9)" % [cp_name, cp_rank]
		elif "territory creation" in cp_low:
			var cls_key: String = "Class Skill %d" % cls_idx
			cls_idx += 1
			skills_dict[cls_key] = {
				"Type": "Buff Granting",
				"Rank": cp_rank,
				"Cooldown": NAN,
				"Description ID": cls_key,
				"Effect": [{
					"Buffs": [{
						"Name": "Field Creation",
						"Amount": 5,
						"Config": {"Np Up Every N Turn": 1, "Ignore Magical Defence": true, "Additional": null}
					}],
					"Cast": "Self"
				}]
			}
			en_tr[cls_key] = "Territory Creation (%s): Captures 1+5 cells (+1 NP/turn, ignores Magic Resistance). Once per game." % cp_rank
			ru_tr[cls_key] = "Создание Территории (%s): Захватывает 1+5 клеток (+1 НФ/ход, игнор маг. защиты). Один раз за игру." % cp_rank
		elif "madness enhancement" in cp_low:
			var cls_key: String = "Class Skill %d" % cls_idx
			cls_idx += 1
			skills_dict[cls_key] = {
				"Type": "Buff Granting",
				"Rank": cp_rank,
				"Cooldown": 10,
				"Description ID": cls_key,
				"Effect": [{"Buffs": [{"Name": "Madness Enhancement", "Duration": 3, "Power": 2}], "Cast": "Self"}]
			}
			en_tr[cls_key] = "Madness Enhancement (%s): Doubles ATK for 3 turns, seals skills. (Cooldown - 10)" % cp_rank
			ru_tr[cls_key] = "Безумное Усиление (%s): Удваивает силу на 3 хода, блокирует навыки. (Куллдаун - 10)" % cp_rank
		elif "presence concealment" in cp_low:
			var cls_key: String = "Class Skill %d" % cls_idx
			cls_idx += 1
			skills_dict[cls_key] = {
				"Type": "Buff Granting",
				"Rank": cp_rank,
				"Cooldown": 7,
				"Description ID": cls_key,
				"Effect": [{"Buffs": [{"Name": "Presence Concealment", "Minimum Turns": 2, "Maximum Turns": 5}], "Cast": "Self"}]
			}
			en_tr[cls_key] = "Presence Concealment (%s): Vanish for up to 5 turns (early exit after 2 turns skips next turn). (Cooldown - 7)" % cp_rank
			ru_tr[cls_key] = "Сокрытие Присутствия (%s): Исчезает до 5 ходов (выход после 2 ходов пропускает следующий ход). (Куллдаун - 7)" % cp_rank
			
	# Импортируем все уникальные Небесные Фантазмы слуги (берём последний апгрейд для каждого имени)
	var phantasms_dict: Dictionary = {}
	var nps_by_name: Dictionary = {}
	for np_entry in data.get("noblePhantasms", []):
		if typeof(np_entry) != TYPE_DICTIONARY:
			continue
		var n_name: String = str(np_entry.get("name", "Noble Phantasm"))
		nps_by_name[n_name] = np_entry
		
	for np_name in nps_by_name.keys():
		var np: Dictionary = nps_by_name[np_name]
		var np_rank: String = str(np.get("rank", "A"))
		var np_detail: String = str(np.get("detail", ""))
		var np_funcs: Array = np.get("functions", [])
		
		var dmg_idx: int = -1
		var attack_type: String = "Buff Granting"
		var base_dmg: int = 0
		var oc_dmg: int = 0
		var ignore_list: Array[String] = []
		var np_buffs: Array = []
		
		for i in range(np_funcs.size()):
			var fn: Dictionary = np_funcs[i]
			var ft: String = str(fn.get("funcType", ""))
			if ft.begins_with("damageNp"):
				dmg_idx = i
				var tt: String = str(fn.get("funcTargetType", "enemy"))
				if tt in ["enemyAll", "enemyFull"]:
					attack_type = "All Enemies In Range"
					base_dmg = 6
					oc_dmg = 12
				else:
					attack_type = "Single In Range"
					base_dmg = 7
					oc_dmg = 14
				if ft == "damageNpPierce":
					ignore_list = ["Defence", "Buff Increase Defence"]
				if ft == "damageNpIndividual":
					var trait_str: String = _extract_first_trait_name(fn.get("functvals", []))
					if trait_str == "" and ("dragon" in np_detail.to_lower() or "竜" in np_detail):
						trait_str = "Dragon"
					elif trait_str == "" and ("divine" in np_detail.to_lower() or "神性" in np_detail):
						trait_str = "Divinity"
					if trait_str != "":
						np_buffs.append({"Name": "ATK Up Against Trait", "Trait": trait_str, "Power": 3})
				break
				
		var before_funcs: Array = np_funcs.slice(0, dmg_idx) if dmg_idx > 0 else []
		var after_funcs: Array = np_funcs.slice(dmg_idx + 1) if dmg_idx >= 0 else np_funcs
		var before_effs: Array = _parse_functions_to_effects(before_funcs, true, unmapped_notes, np_name, pending_sub_skills)
		var after_effs: Array = _parse_functions_to_effects(after_funcs, true, unmapped_notes, np_name, pending_sub_skills)
		
		var def_cfg: Dictionary = {"Cost": 6, "Attack Type": attack_type, "Range": 3, "Damage": base_dmg}
		var oc_cfg: Dictionary = {"Cost": 12, "Attack Type": attack_type, "Range": 3, "Damage": oc_dmg}
		if attack_type == "Buff Granting":
			def_cfg["Range"] = 0
			oc_cfg["Range"] = 0
			def_cfg["Effect"] = after_effs.duplicate(true)
			oc_cfg["Effect"] = after_effs.duplicate(true)
		else:
			if not ignore_list.is_empty():
				def_cfg["Ignore"] = ignore_list.duplicate()
				oc_cfg["Ignore"] = ignore_list.duplicate()
			if not np_buffs.is_empty():
				def_cfg["Phantasm Buffs"] = np_buffs.duplicate(true)
				oc_cfg["Phantasm Buffs"] = np_buffs.duplicate(true)
			if not before_effs.is_empty():
				def_cfg["Effect Before Attack"] = before_effs.duplicate(true)
				oc_cfg["Effect Before Attack"] = before_effs.duplicate(true)
			if not after_effs.is_empty():
				def_cfg["effect_after_attack"] = after_effs.duplicate(true)
				oc_cfg["effect_after_attack"] = after_effs.duplicate(true)
				
		phantasms_dict[np_name] = {
			"Rank": np_rank,
			"Description ID": np_name,
			"Overcharges": {"Default": def_cfg, "Overcharge": oc_cfg}
		}
		en_tr[np_name] = "%s (%s): %s" % [np_name, np_rank, np_detail]
		ru_tr[np_name] = "%s (%s): [TODO перевод] %s" % [np_name, np_rank, np_detail]
		
	return {
		"display_name": raw_name,
		"folder_name": sanitize_folder_name(raw_name, s_class),
		"default_stats": default_stats,
		"passive_skills": passives,
		"skills": skills_dict,
		"phantasms": phantasms_dict,
		"translation": {"ru": ru_tr, "en": en_tr},
		"unmapped_notes": unmapped_notes,
		"pending_sub_skill_ids": pending_sub_skills
	}

static func _format_gd_value(val, indent: int = 0) -> String:
	var pad: String = "\t".repeat(indent)
	var pad_in: String = "\t".repeat(indent + 1)
	match typeof(val):
		TYPE_NIL:
			return "null"
		TYPE_BOOL:
			return "true" if val else "false"
		TYPE_INT:
			return str(val)
		TYPE_FLOAT:
			if is_nan(val):
				return "NAN"
			return str(val)
		TYPE_STRING:
			return JSON.stringify(val)
		TYPE_ARRAY:
			if val.is_empty():
				return "[]"
			var all_simple: bool = true
			for item in val:
				if typeof(item) in [TYPE_DICTIONARY, TYPE_ARRAY]:
					all_simple = false
					break
			if all_simple and val.size() <= 5:
				var parts: Array[String] = []
				for item in val:
					parts.append(_format_gd_value(item, 0))
				return "[" + ", ".join(parts) + "]"
			var lines: Array[String] = []
			for item in val:
				lines.append(pad_in + _format_gd_value(item, indent + 1))
			return "[\n" + ",\n".join(lines) + "\n" + pad + "]"
		TYPE_DICTIONARY:
			if val.is_empty():
				return "{}"
			var lines: Array[String] = []
			for k in val.keys():
				if str(k) == "_atlas_sub_skill_id":
					continue
				lines.append("%s%s: %s" % [pad_in, JSON.stringify(str(k)), _format_gd_value(val[k], indent + 1)])
			return "{\n" + ",\n".join(lines) + "\n" + pad + "}"
		_:
			return str(val)

static func serialize_servant_to_gdscript(model: Dictionary) -> String:
	var out: String = "extends Node\n\n"
	out += "var default_stats = " + _format_gd_value(model.get("default_stats", {}), 0) + "\n\n"
	var passives: Array = model.get("passive_skills", [])
	if not passives.is_empty():
		out += "var passive_skills = " + _format_gd_value(passives, 0) + "\n\n"
	out += "var skills = " + _format_gd_value(model.get("skills", {}), 0) + "\n\n"
	out += "var phantasms = " + _format_gd_value(model.get("phantasms", {}), 0) + "\n\n"
	out += "var translation = " + _format_gd_value(model.get("translation", {"ru": {}, "en": {}}), 0) + "\n"
	return out

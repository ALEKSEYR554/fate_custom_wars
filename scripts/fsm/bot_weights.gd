class_name BotWeights
extends RefCounted

# Значения по умолчанию 1-в-1 совпадают с текущим bot_controller.gd
const DEFAULT_WEIGHTS: Dictionary = {
	# Командные заклинания
	"cs_heal_hp_ratio": 0.35,
	"cs_np_normal_chance": 0.35,
	"cs_moves_min_dist": 3,
	"cs_moves_max_dist": 5,

	# Навыки и бафф-Фантазмы
	"heal_hp_threshold": 0.72,
	"skill_heal_score_mult": 10.0,
	"np_heal_score_mult": 11.0,
	"np_cd_reduce_score": 5.0,
	"np_buff_close_dist": 4,
	"np_buff_atk_def_score": 8.0,
	"np_debuff_score": 9.0,
	"np_team_charge_score": 4.0,
	"np_other_buff_score": 3.0,
	"skill_np_reach_6_score": 9.0,
	"skill_np_charge_score": 4.5,
	"skill_atk_buff_score": 6.5,
	"skill_madness_score": 7.5,
	"skill_def_buff_base": 5.0,
	"skill_def_low_hp_bonus": 3.0,
	"skill_def_low_hp_ratio": 0.60,
	"skill_cc_debuff_score": 6.5,
	"skill_field_creation_score": 8.0,
	"skill_extra_move_score": 5.5,
	"skill_faceless_moon_min_dice": 5,
	"skill_faceless_moon_score": 7.0,
	"skill_other_score": 1.5,

	# Атакующие Небесные Фантазмы
	"np_hold_min_charge": 10,
	"np_hold_hp_ratio": 0.55,
	"np_offense_base": 12.0,
	"np_line_base": 11.0,
	"np_target_count_bonus": 2.5,
	"np_overcharge_bonus": 4.0,

	# Выбор цели атаки
	"atk_est_dmg_mult": 4.5,
	"atk_territory_mag_bonus": 8.0,
	"atk_evade_mult": 0.20,
	"atk_invul_mult": 0.30,
	"atk_lethal_bonus": 50.0,
	"atk_enemy_np_mult": 1.20,
	"atk_low_hp_mult": 0.25,

	# Перемещение
	"move_dist_weight": 5.0,
	"move_own_territory_bonus": 3.0,
	"kite_at_max_range": 1, # 0 = идти вплотную, 1 = держать оптимальную дистанцию

	# Защита и переброс
	"def_evade_max_atk": 3,
	"def_evade_fallback_max_atk": 4,
	"def_parry_min_atk": 2,
	"def_parry_max_atk": 5,
	"def_parry_hard_min_atk": 4,
	"reroll_max_dice": 3,
}

# Границы [min, max, is_int] — защита от NaN, сломанных порогов и абсурдных мутаций
const WEIGHT_BOUNDS: Dictionary = {
	"cs_heal_hp_ratio": [0.05, 0.90, false],
	"cs_np_normal_chance": [0.0, 1.0, false],
	"cs_moves_min_dist": [1, 8, true],
	"cs_moves_max_dist": [2, 12, true],

	"heal_hp_threshold": [0.15, 0.98, false],
	"skill_heal_score_mult": [0.0, 40.0, false],
	"np_heal_score_mult": [0.0, 40.0, false],
	"np_cd_reduce_score": [0.0, 30.0, false],
	"np_buff_close_dist": [1, 10, true],
	"np_buff_atk_def_score": [0.0, 30.0, false],
	"np_debuff_score": [0.0, 30.0, false],
	"np_team_charge_score": [0.0, 25.0, false],
	"np_other_buff_score": [0.0, 20.0, false],
	"skill_np_reach_6_score": [0.0, 35.0, false],
	"skill_np_charge_score": [0.0, 25.0, false],
	"skill_atk_buff_score": [0.0, 30.0, false],
	"skill_madness_score": [0.0, 30.0, false],
	"skill_def_buff_base": [0.0, 30.0, false],
	"skill_def_low_hp_bonus": [0.0, 25.0, false],
	"skill_def_low_hp_ratio": [0.10, 0.95, false],
	"skill_cc_debuff_score": [0.0, 30.0, false],
	"skill_field_creation_score": [0.0, 35.0, false],
	"skill_extra_move_score": [0.0, 30.0, false],
	"skill_faceless_moon_min_dice": [1, 6, true],
	"skill_faceless_moon_score": [0.0, 30.0, false],
	"skill_other_score": [0.0, 15.0, false],

	"np_hold_min_charge": [6, 12, true],
	"np_hold_hp_ratio": [0.10, 1.0, false],
	"np_offense_base": [0.0, 40.0, false],
	"np_line_base": [0.0, 40.0, false],
	"np_target_count_bonus": [0.0, 15.0, false],
	"np_overcharge_bonus": [0.0, 20.0, false],

	"atk_est_dmg_mult": [0.1, 20.0, false],
	"atk_territory_mag_bonus": [0.0, 30.0, false],
	"atk_evade_mult": [0.0, 1.5, false],
	"atk_invul_mult": [0.0, 1.5, false],
	"atk_lethal_bonus": [0.0, 150.0, false],
	"atk_enemy_np_mult": [0.0, 10.0, false],
	"atk_low_hp_mult": [0.0, 5.0, false],

	"move_dist_weight": [0.1, 20.0, false],
	"move_own_territory_bonus": [0.0, 20.0, false],
	"kite_at_max_range": [0, 1, true],

	"def_evade_max_atk": [1, 6, true],
	"def_evade_fallback_max_atk": [1, 6, true],
	"def_parry_min_atk": [1, 6, true],
	"def_parry_max_atk": [1, 6, true],
	"def_parry_hard_min_atk": [1, 6, true],
	"reroll_max_dice": [1, 5, true],
}

static func get_default_weights() -> Dictionary:
	return DEFAULT_WEIGHTS.duplicate(true)

static func sanitize(raw: Dictionary) -> Dictionary:
	var out: Dictionary = DEFAULT_WEIGHTS.duplicate(true)
	for key in WEIGHT_BOUNDS.keys():
		if not raw.has(key):
			continue
		var v = raw[key]
		if not (typeof(v) in [TYPE_INT, TYPE_FLOAT]):
			continue
		var fv: float = float(v)
		if not is_finite(fv):
			continue
		var b: Array = WEIGHT_BOUNDS[key]
		fv = clampf(fv, float(b[0]), float(b[1]))
		out[key] = int(round(fv)) if bool(b[2]) else snappedf(fv, 0.001)

	# Логическая согласованность диапазонов
	if int(out["cs_moves_max_dist"]) < int(out["cs_moves_min_dist"]):
		out["cs_moves_max_dist"] = int(out["cs_moves_min_dist"])
	if int(out["def_parry_max_atk"]) < int(out["def_parry_min_atk"]):
		out["def_parry_max_atk"] = int(out["def_parry_min_atk"])
	if int(out["def_evade_fallback_max_atk"]) < int(out["def_evade_max_atk"]):
		out["def_evade_fallback_max_atk"] = int(out["def_evade_max_atk"])
	return out

static func mutate(parent: Dictionary, rng: RandomNumberGenerator, rate: float = 0.25, strength: float = 0.25) -> Dictionary:
	var child: Dictionary = sanitize(parent)
	for key in WEIGHT_BOUNDS.keys():
		if rng.randf() > rate:
			continue
		var b: Array = WEIGHT_BOUNDS[key]
		var span: float = float(b[1]) - float(b[0])
		if bool(b[2]):
			var step_int: int = -1 if rng.randf() < 0.5 else 1
			child[key] = int(child[key]) + step_int
		else:
			var delta: float = rng.randfn(0.0, maxf(0.01, span * strength * 0.35))
			child[key] = float(child[key]) + delta
	return sanitize(child)

static func crossover(a: Dictionary, b: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var sa: Dictionary = sanitize(a)
	var sb: Dictionary = sanitize(b)
	var out: Dictionary = {}
	for key in WEIGHT_BOUNDS.keys():
		var is_int: bool = bool(WEIGHT_BOUNDS[key][2])
		if is_int:
			out[key] = sa[key] if rng.randf() < 0.5 else sb[key]
		else:
			var t: float = rng.randf()
			out[key] = lerpf(float(sa[key]), float(sb[key]), t)
	return sanitize(out)

## Короткий хеш генома — удобно писать в JSONL-реплеи для веб-просмотра
static func compute_hash(weights: Dictionary) -> String:
	var clean: Dictionary = sanitize(weights)
	var keys: Array = clean.keys()
	keys.sort()
	var parts: Array[String] = []
	for k in keys:
		parts.append("%s=%s" % [str(k), str(clean[k])])
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	ctx.update("|".join(parts).to_utf8_buffer())
	return ctx.finish().hex_encode().substr(0, 10)

static func save_profile_to_file(file_path: String, weights: Dictionary, meta: Dictionary = {}) -> Error:
	var dir_path: String = file_path.get_base_dir()
	var disk_dir: String = ProjectSettings.globalize_path(dir_path) if dir_path.begins_with("res://") else dir_path
	DirAccess.make_dir_recursive_absolute(disk_dir)

	var clean_weights: Dictionary = sanitize(weights)
	var out_meta: Dictionary = meta.duplicate(true)
	if not out_meta.has("version"):
		out_meta["version"] = 1
	out_meta["hash"] = compute_hash(clean_weights)

	var payload: Dictionary = {
		"meta": out_meta,
		"weights": clean_weights
	}
	var disk_file: String = ProjectSettings.globalize_path(file_path) if file_path.begins_with("res://") else file_path
	var f := FileAccess.open(disk_file, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	return OK

static func load_profile_from_file(file_path: String) -> Dictionary:
	var disk_file: String = ProjectSettings.globalize_path(file_path) if file_path.begins_with("res://") else file_path
	if not FileAccess.file_exists(disk_file):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(disk_file))
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}

	var raw_weights: Dictionary = {}
	var meta: Dictionary = {}
	if parsed.has("weights") and typeof(parsed["weights"]) == TYPE_DICTIONARY:
		raw_weights = parsed["weights"]
		if parsed.has("meta") and typeof(parsed["meta"]) == TYPE_DICTIONARY:
			meta = parsed["meta"]
	else:
		# Поддерживаем плоский словарь весов, но отсекаем отчёты (training_stats.json / servant_elo_report.json)
		var has_known_weight: bool = false
		for k in parsed.keys():
			if WEIGHT_BOUNDS.has(str(k)):
				has_known_weight = true
				break
		if not has_known_weight:
			return {}
		raw_weights = parsed

	var clean_weights: Dictionary = sanitize(raw_weights)
	if not meta.has("name") or str(meta["name"]).strip_edges() == "":
		meta["name"] = file_path.get_file().get_basename()
	if not meta.has("hash"):
		meta["hash"] = compute_hash(clean_weights)
	return {"meta": meta, "weights": clean_weights, "path": file_path}

static func ensure_example_profile(folder_path: String) -> void:
	var disk_dir: String = ProjectSettings.globalize_path(folder_path) if folder_path.begins_with("res://") else folder_path
	if not DirAccess.dir_exists_absolute(disk_dir):
		DirAccess.make_dir_recursive_absolute(disk_dir)
	var example_path: String = folder_path.path_join("default_hard.json")
	var disk_example: String = ProjectSettings.globalize_path(example_path) if example_path.begins_with("res://") else example_path
	if not FileAccess.file_exists(disk_example):
		save_profile_to_file(example_path, get_default_weights(), {
			"name": "Default Hard",
			"author": "System",
			"notes": "Template profile. Copy and edit weights to create custom bots."
		})

static func list_available_profiles(folder_path: String) -> Array[Dictionary]:
	var profiles: Array[Dictionary] = []
	var disk_dir: String = ProjectSettings.globalize_path(folder_path) if folder_path.begins_with("res://") else folder_path
	var dir := DirAccess.open(disk_dir)
	if dir == null:
		return profiles
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while fname != "":
		if not dir.current_is_dir() and fname.get_extension().to_lower() == "json":
			var prof: Dictionary = load_profile_from_file(folder_path.path_join(fname))
			if not prof.is_empty():
				profiles.append(prof)
		fname = dir.get_next()
	dir.list_dir_end()
	profiles.sort_custom(func(a, b): return str(a["meta"].get("name", "")) < str(b["meta"].get("name", "")))
	return profiles

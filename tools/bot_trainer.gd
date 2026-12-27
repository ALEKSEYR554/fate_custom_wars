extends Node

const MAIN_SCENE: PackedScene = preload("res://main.tscn")

# Параметры по умолчанию (переопределяются CLI-флагами после `--`)
var pop_size: int = 12
var generations: int = 10
var pairs_per_gen: int = 12
var max_rounds: int = 35
var base_seed: int = 42
var record_replays: bool = false
var max_frames_per_match: int = 2500

var _rng := RandomNumberGenerator.new()
var _playable_servants: Array[String] = []
var _population: Array[Dictionary] = [] # [{"id", "name", "weights", "elo", "wins", "draws", "losses", "gen_score"}]
var _servant_stats: Dictionary = {}     # servant_name -> {"wins", "losses", "draws", "matches"}
var _history: Array[Dictionary] = []
var _next_genome_id: int = 1

var _active_match_inst: Node = null
var _match_done: bool = false
var _match_result: Dictionary = {}
var _match_frames: int = 0

var _status_label: Label = null

var round_robin: bool = false
var eval_servants: bool = false
var _head_to_head: Dictionary = {} # serv_a -> serv_b -> {"w": 0, "d": 0, "l": 0}
var out_tag: String = ""

var mode_2v2: bool = false
var _duo_stats: Dictionary = {}       # "servA + servB" -> {"elo", "wins", "draws", "losses", "matches"}
var _partner_stats: Dictionary = {}   # serv -> partner -> {"score_sum", "matches"}
var _support_totals: Dictionary = {}  # serv -> {"heal", "np", "buffs", "debuffs", "matches"}

var full_2v2: bool = false
var no_mirror: bool = false
var shard_idx: int = 0
var shard_total: int = 1

func _ready() -> void:
	_parse_args()
	_rng.seed = base_seed

	Globals.fast_sim = true
	Globals.max_training_rounds = max_rounds
	Globals.choosen_store_type = Globals.Servants_store_type.Disk
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

	_playable_servants = _collect_playable_servants()
	if _playable_servants.size() < 2:
		push_error("BotTrainer: need at least 2 playable servants with .gd scripts!")
		get_tree().quit(1)
		return
	
	if DisplayServer.get_name() != "headless":
		var layer := CanvasLayer.new()
		add_child(layer)
		_status_label = Label.new()
		_status_label.set_anchors_preset(Control.PRESET_CENTER)
		_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_status_label.text = "BotTrainer: starting..."
		layer.add_child(_status_label)

	print("=== BotTrainer started ===")
	var eff_pairs: int = (_playable_servants.size() * (_playable_servants.size() - 1) / 2) if round_robin else pairs_per_gen
	print("Servants: %d | Pop: %d | Gens: %d | Pairs/gen: %d (%s) | MaxRounds: %d | Seed: %d | Replays: %s" % [
		_playable_servants.size(), pop_size, generations, eff_pairs,
		"round-robin" if round_robin else "random",
		max_rounds, base_seed, str(record_replays)
	])
	print("Servant pool: ", _playable_servants)

	_init_population()
	call_deferred("_run_training_loop")

func _parse_args() -> void:
	for raw in OS.get_cmdline_user_args():
		var arg: String = str(raw).strip_edges()
		if arg.begins_with("--pop="):
			pop_size = maxi(2, int(arg.trim_prefix("--pop=")))
		elif arg.begins_with("--gens="):
			generations = maxi(1, int(arg.trim_prefix("--gens=")))
		elif arg.begins_with("--pairs="):
			pairs_per_gen = maxi(2, int(arg.trim_prefix("--pairs=")))
		elif arg.begins_with("--max-rounds="):
			max_rounds = maxi(5, int(arg.trim_prefix("--max-rounds=")))
		elif arg.begins_with("--seed="):
			base_seed = int(arg.trim_prefix("--seed="))
		elif arg == "--record-replays":
			record_replays = true
		elif arg == "--round-robin":
			round_robin = true
		elif arg == "--eval-servants":
			eval_servants = true
			round_robin = true
		elif arg.begins_with("--tag="):
			out_tag = arg.trim_prefix("--tag=").strip_edges()
		elif arg == "--2v2" or arg == "--mode=2v2":
			mode_2v2 = true
		elif arg == "--2v2-full":
			mode_2v2 = true
			full_2v2 = true
		elif arg == "--no-mirror":
			no_mirror = true
		elif arg.begins_with("--shard="):
			var parts: PackedStringArray = arg.trim_prefix("--shard=").split("/")
			if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
				shard_total = maxi(1, int(parts[1]))
				shard_idx = clampi(int(parts[0]) - 1, 0, shard_total - 1)

func _build_round_robin_servant_pairs() -> Array[Array]:
	var pairs: Array[Array] = []
	for i in range(_playable_servants.size()):
		for j in range(i + 1, _playable_servants.size()):
			pairs.append([_playable_servants[i], _playable_servants[j]])
	for i in range(pairs.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var tmp = pairs[i]
		pairs[i] = pairs[j]
		pairs[j] = tmp
	return pairs

func _collect_playable_servants() -> Array[String]:

	var out: Array[String] = []
	var folders: Array = Globals.get_all_servants_subfolders_name()
	for folder in folders:
		var fname: String = str(folder)
		if fname.contains("/"):
			continue
		var script_path: String = Globals.servants_folder + fname + "/" + fname + ".gd"
		if Globals._servant_file_exists(script_path):
			out.append(fname)
			_servant_stats[fname] = {"wins": 0, "losses": 0, "draws": 0, "matches": 0, "elo": 1000.0}
			_support_totals[fname] = {"heal": 0, "np": 0, "buffs": 0, "debuffs": 0, "matches": 0}
			_partner_stats[fname] = {}
	out.sort()
	
	
	return out

func _make_genome(weights: Dictionary, label: String) -> Dictionary:
	var gid: int = _next_genome_id
	_next_genome_id += 1
	return {
		"id": gid,
		"name": label,
		"weights": BotWeights.sanitize(weights),
		"elo": 1000.0,
		"wins": 0,
		"draws": 0,
		"losses": 0,
		"gen_score": 0.0
	}

func _init_population() -> void:
	_population.clear()
	var champ_1v1_path: String = Globals.bot_weights_folder + "champion.json"
	var champ_2v2_path: String = Globals.bot_weights_folder + "champion_2v2.json"
	var existing_champ: Dictionary = {}
	if mode_2v2:
		existing_champ = BotWeights.load_profile_from_file(champ_2v2_path)
	if existing_champ.is_empty():
		existing_champ = BotWeights.load_profile_from_file(champ_1v1_path)

	if eval_servants:
		var eval_w: Dictionary = existing_champ["weights"] if not existing_champ.is_empty() else BotWeights.get_default_weights()
		var label: String = ("champion_2v2" if (mode_2v2 and FileAccess.file_exists(champ_2v2_path)) else "champion") if not existing_champ.is_empty() else "baseline"
		print("Eval mode: both sides use fixed '%s' weights (hash=%s)" % [label, BotWeights.compute_hash(eval_w)])
		_population.append(_make_genome(eval_w, label + "_A"))
		_population.append(_make_genome(eval_w, label + "_B"))
		return

	_population.append(_make_genome(BotWeights.get_default_weights(), "baseline"))
	if not existing_champ.is_empty():
		print("Loaded existing champion for warm-start: ", existing_champ["meta"].get("hash", ""))
		_population.append(_make_genome(existing_champ["weights"], "prev_champ"))

	var seed_base: Dictionary = _population[-1]["weights"]
	while _population.size() < pop_size:
		var mut_w: Dictionary = BotWeights.mutate(seed_base, _rng, 0.45, 0.35)
		_population.append(_make_genome(mut_w, "g0_%d" % _population.size()))

func _run_training_loop() -> void:
	var total_start_ms: int = Time.get_ticks_msec()
	var mult_per_pair: int = 1 if no_mirror else 2

	for gen in range(1, generations + 1):
		var servant_pairs: Array[Array] = []
		var matchups_2v2: Array[Dictionary] = []
		var gen_pairs_count: int = pairs_per_gen

		if full_2v2:
			matchups_2v2 = _build_all_unique_2v2_matchups(shard_idx, shard_total)
			gen_pairs_count = matchups_2v2.size()
			print("2v2 FULL mode: shard %d/%d -> %d unique matchups (x%d = %d matches)" % [
				shard_idx + 1, shard_total, gen_pairs_count, mult_per_pair, gen_pairs_count * mult_per_pair
			])
		elif mode_2v2:
			if (eval_servants or round_robin) and pairs_per_gen == 12:
				gen_pairs_count = 52
			matchups_2v2 = _build_2v2_matchups(gen_pairs_count)
			gen_pairs_count = matchups_2v2.size()
		elif round_robin:
			servant_pairs = _build_round_robin_servant_pairs()
			gen_pairs_count = servant_pairs.size()

		var genome_pairs: Array[Array] = []
		if not eval_servants:
			genome_pairs = _build_balanced_genome_pairs(gen_pairs_count)

		var gen_start_ms: int = Time.get_ticks_msec()
		for g in _population:
			g["gen_score"] = 0.0

		var total_rounds: int = 0
		var matches_played: int = 0
		var draws_count: int = 0
		var timeouts_count: int = 0
		var total_matches: int = gen_pairs_count * mult_per_pair

		for pair_idx in range(gen_pairs_count):
			var idx_a: int = 0
			var idx_b: int = 1
			if not eval_servants:
				idx_a = int(genome_pairs[pair_idx][0])
				idx_b = int(genome_pairs[pair_idx][1])

			var map_seed: int = _rng.randi_range(1, 999999)
			var m_base: int = pair_idx * mult_per_pair

			if mode_2v2:
				var d1: Array = matchups_2v2[pair_idx]["t1"]
				var d2: Array = matchups_2v2[pair_idx]["t2"]

				var r1: Dictionary = await _play_single_2v2_match(_population[idx_a], _population[idx_b], d1, d2, map_seed, gen, m_base + 1, total_matches)
				_apply_2v2_match_stats(_population[idx_a], _population[idx_b], d1, d2, r1)
				total_rounds += int(r1.get("rounds", 0))
				matches_played += 1
				if bool(r1.get("is_draw", false)): draws_count += 1
				if str(r1.get("reason", "")) == "watchdog_timeout": timeouts_count += 1

				if not no_mirror:
					var r2: Dictionary = await _play_single_2v2_match(_population[idx_a], _population[idx_b], d2, d1, map_seed, gen, m_base + 2, total_matches)
					_apply_2v2_match_stats(_population[idx_a], _population[idx_b], d2, d1, r2)
					total_rounds += int(r2.get("rounds", 0))
					matches_played += 1
					if bool(r2.get("is_draw", false)): draws_count += 1
					if str(r2.get("reason", "")) == "watchdog_timeout": timeouts_count += 1
			else:
				var serv_a: String = str(servant_pairs[pair_idx][0]) if round_robin else _playable_servants[_rng.randi_range(0, _playable_servants.size() - 1)]
				var serv_b: String = str(servant_pairs[pair_idx][1]) if round_robin else _playable_servants[_rng.randi_range(0, _playable_servants.size() - 1)]

				var r1: Dictionary = await _play_single_match(_population[idx_a], _population[idx_b], serv_a, serv_b, map_seed, gen, m_base + 1, total_matches)
				_apply_match_stats(_population[idx_a], _population[idx_b], serv_a, serv_b, r1)
				total_rounds += int(r1.get("rounds", 0))
				matches_played += 1
				if bool(r1.get("is_draw", false)): draws_count += 1
				if str(r1.get("reason", "")) == "watchdog_timeout": timeouts_count += 1

				if not no_mirror:
					var r2: Dictionary = await _play_single_match(_population[idx_a], _population[idx_b], serv_b, serv_a, map_seed, gen, m_base + 2, total_matches)
					_apply_match_stats(_population[idx_a], _population[idx_b], serv_b, serv_a, r2)
					total_rounds += int(r2.get("rounds", 0))
					matches_played += 1
					if bool(r2.get("is_draw", false)): draws_count += 1
					if str(r2.get("reason", "")) == "watchdog_timeout": timeouts_count += 1

			# В длинном full-прогоне сохраняем отчёт каждые 50 пар (не потеряешь прогресс при Ctrl+C)
			if full_2v2 and ((pair_idx + 1) % 50 == 0):
				_print_and_save_2v2_tables(false)
			print("  gen %d: pair %d/%d done" % [gen, pair_idx + 1, gen_pairs_count])

		_population.sort_custom(func(a, b):
			if absf(float(a["elo"]) - float(b["elo"])) > 0.1:
				return float(a["elo"]) > float(b["elo"])
			return float(a["gen_score"]) > float(b["gen_score"])
		)

		var best: Dictionary = _population[0]
		var avg_rounds: float = float(total_rounds) / maxf(1.0, float(matches_played))
		var gen_sec: float = float(Time.get_ticks_msec() - gen_start_ms) / 1000.0
		print("[Gen %d/%d] %.1fs | Matches: %d | AvgRounds: %.1f | Draws: %d | Timeouts: %d | Best: %s (Elo %.1f, W:%d D:%d L:%d, hash=%s)" % [
			gen, generations, gen_sec, matches_played, avg_rounds, draws_count, timeouts_count,
			str(best["name"]), float(best["elo"]), int(best["wins"]), int(best["draws"]), int(best["losses"]),
			BotWeights.compute_hash(best["weights"])
		])

		_history.append({
			"gen": gen,
			"best_name": str(best["name"]),
			"best_elo": snappedf(float(best["elo"]), 0.1),
			"best_hash": BotWeights.compute_hash(best["weights"]),
			"avg_rounds": snappedf(avg_rounds, 0.1),
			"draws": draws_count,
			"timeouts": timeouts_count
		})

		_save_progress(gen)
		if mode_2v2:
			_print_and_save_2v2_tables(false)
			if not eval_servants and gen < generations:
				_evolve_next_generation(gen)
		elif eval_servants:
			_save_servant_elo_report(gen)
		elif gen < generations:
			_evolve_next_generation(gen)

	var total_sec: float = float(Time.get_ticks_msec() - total_start_ms) / 1000.0
	print("=== Training finished in %.1fs ===" % total_sec)

	if mode_2v2:
		_print_and_save_2v2_tables(true)
		var suffix: String = ("_" + out_tag) if out_tag != "" else ""
		print("2v2 report saved to: ", Globals.bot_weights_folder + "2v2_report%s.json" % suffix)
		if not eval_servants:
			print("2v2 champion saved to: ", Globals.bot_weights_folder + "champion_2v2.json")
	else:
		print("Champion saved to: ", Globals.bot_weights_folder + "champion.json")
		print("Stats saved to:    ", Globals.bot_weights_folder + "training_stats.json")
		_print_servant_winrates()
		if eval_servants:
			_save_servant_elo_report(generations)
			print("Servant Elo report saved to: ", Globals.bot_weights_folder + "servant_elo_report.json")
			print("Servant Elo CSV saved to:    ", Globals.bot_weights_folder + "servant_elo.csv")

	if is_instance_valid(_status_label):
		_status_label.text = "Done!"
	get_tree().quit(0)

func _play_single_match(
	genome_a: Dictionary,
	genome_b: Dictionary,
	serv_a: String,
	serv_b: String,
	map_seed: int,
	gen: int,
	match_num: int,
	total_matches: int = -1
) -> Dictionary:
	Globals.reset_match_state()
	Globals.fast_sim = true
	Globals.max_training_rounds = max_rounds

	_match_done = false
	_match_result = {}
	_match_frames = 0

	var main_inst: Node = MAIN_SCENE.instantiate()
	_active_match_inst = main_inst
	add_child(main_inst)

	var main_menu = main_inst.get_node_or_null("main_menu")
	if is_instance_valid(main_menu) and is_instance_valid(main_menu.main_menu_gui):
		main_menu.main_menu_gui.visible = false

	var holder: Node = main_inst.get_node("main_game_holder_node3d")
	var gui: CanvasLayer = holder.get_node("GUI")
	var field: Node3D = holder.get_node("GameField")
	var players_handler: Node3D = holder.get_node("players_handler")
	var turns_handler: Node = players_handler.get_node("turns_handler")
	gui.visible = false
	
	holder.visible = false
	if is_instance_valid(main_menu):
		main_menu.visible = false
	var cam = main_inst.get_node_or_null("MainCamera")
	if is_instance_valid(cam):
		cam.current = false
	var shown_total: int = total_matches if total_matches > 0 else pairs_per_gen * 2
	var match_info: String = "Gen %d/%d | Match %d/%d: %s (%s) vs %s (%s)" % [
		gen, generations, match_num, shown_total,
		serv_a, str(genome_a["name"]), serv_b, str(genome_b["name"])
	]
	print("  " + match_info)
	if is_instance_valid(_status_label):
		_status_label.text = match_info.replace(": ", "\n")

	# Регистрируем двух ботов с их весами
	var puid_a: String = "bot_a"
	var puid_b: String = "bot_b"

	var info_a := PeerInfo.new(-1, true)
	info_a.bot_difficulty = "Hard"
	info_a.nickname = str(genome_a["name"])
	info_a.bot_weights = genome_a["weights"]
	info_a.bot_profile_name = str(genome_a["name"])
	info_a.starting_servant_info = {"name": serv_a, "ascension": 1, "costume": 0}

	var info_b := PeerInfo.new(-1, true)
	info_b.bot_difficulty = "Hard"
	info_b.nickname = str(genome_b["name"])
	info_b.bot_weights = genome_b["weights"]
	info_b.bot_profile_name = str(genome_b["name"])
	info_b.starting_servant_info = {"name": serv_b, "ascension": 1, "costume": 0}

	Globals.pu_id_player_info[puid_a] = info_a
	Globals.pu_id_player_info[puid_b] = info_b

	# Генерируем карту, команды и спавним слуг
	field.rpc_generate_map_with_seed(map_seed)
	var teams: Dictionary = {"team_1": [puid_a], "team_2": [puid_b]}
	var placement: Dictionary = field.distribute_players(teams)
	players_handler.set_initial_teams(teams)
	players_handler.generate_servants_nodes_for_all_players(placement)

	# Запись JSONL-реплея (если включён --record-replays)
	if record_replays:
		var cells_arr: Array = []
		for i in range(field.points.size()):
			cells_arr.append({"id": i, "x": snappedf(field.points[i].x, 0.01), "y": snappedf(field.points[i].y, 0.01)})
		var edges_arr: Array = []
		for e in field.connected_edges.keys():
			edges_arr.append([int(e.x), int(e.y)])
		var players_arr: Array = []
		for pid in [puid_a, puid_b]:
			var pi: PeerInfo = Globals.pu_id_player_info[pid]
			var u = pi.units.get(0, null)
			players_arr.append({
				"pu_id": pid,
				"uid": u.unit_unique_id if is_instance_valid(u) else "",
				"servant": pi.starting_servant_info["name"],
				"bot_profile": pi.bot_profile_name,
				"bot_hash": BotWeights.compute_hash(pi.bot_weights)
			})
		var replay_path: String = Globals.user_folder + "/replays/gen_%02d_match_%03d.jsonl" % [gen, match_num]
		Globals.match_recorder.start_recording(replay_path, {
			"map_seed": map_seed,
			"cells": cells_arr,
			"edges": edges_arr,
			"players": players_arr
		})

	turns_handler.match_finished.connect(_on_match_finished, CONNECT_ONE_SHOT)
	Globals.is_game_started = true
	turns_handler.start_turns()

	while not _match_done:
		_match_frames += 1
		if _match_frames > max_frames_per_match:
			_match_result = {
				"reason": "watchdog_timeout",
				"rounds": turns_handler.round_number,
				"winner_pu_ids": [],
				"is_draw": true
			}
			Globals.match_recorder.finish(_match_result)
			_match_done = true
			break
		await get_tree().process_frame
	
	var out_result: Dictionary = _match_result.duplicate(true)
	main_inst.queue_free()
	_active_match_inst = null
	await get_tree().process_frame
	
	var winner_tag: String = "DRAW"
	var winners: Array = out_result.get("winner_pu_ids", [])
	if not bool(out_result.get("is_draw", false)) and winners.size() == 1:
		winner_tag = str(genome_a["name"]) if str(winners[0]) == "bot_a" else str(genome_b["name"])
	print("    -> %s (%d rounds, %s)" % [winner_tag, int(out_result.get("rounds", 0)), str(out_result.get("reason", ""))])
	
	return out_result

func _on_match_finished(result: Dictionary) -> void:
	_match_result = result.duplicate(true)
	_match_done = true

func _apply_match_stats(genome_a: Dictionary, genome_b: Dictionary, serv_a: String, serv_b: String, result: Dictionary) -> void:
	var winners: Array = result.get("winner_pu_ids", [])
	var score_a: float = 0.5
	if not bool(result.get("is_draw", false)) and winners.size() == 1:
		score_a = 1.0 if str(winners[0]) == "bot_a" else 0.0

	var score_b: float = 1.0 - score_a
	var ra: float = float(genome_a["elo"])
	var rb: float = float(genome_b["elo"])
	var ea: float = 1.0 / (1.0 + pow(10.0, (rb - ra) / 400.0))
	var eb: float = 1.0 - ea
	var k_factor: float = 32.0
	
	var s_ra: float = float(_servant_stats[serv_a]["elo"])
	var s_rb: float = float(_servant_stats[serv_b]["elo"])
	var s_ea: float = 1.0 / (1.0 + pow(10.0, (s_rb - s_ra) / 400.0))
	var s_k: float = 16.0
	_servant_stats[serv_a]["elo"] = s_ra + s_k * (score_a - s_ea)
	_servant_stats[serv_b]["elo"] = s_rb + s_k * (score_b - (1.0 - s_ea))
	
	# Матрица личных встреч
	if not _head_to_head.has(serv_a): _head_to_head[serv_a] = {}
	if not _head_to_head.has(serv_b): _head_to_head[serv_b] = {}
	if not _head_to_head[serv_a].has(serv_b): _head_to_head[serv_a][serv_b] = {"w": 0, "d": 0, "l": 0}
	if not _head_to_head[serv_b].has(serv_a): _head_to_head[serv_b][serv_a] = {"w": 0, "d": 0, "l": 0}
	if score_a > 0.75:
		_head_to_head[serv_a][serv_b]["w"] += 1
		_head_to_head[serv_b][serv_a]["l"] += 1
	elif score_a < 0.25:
		_head_to_head[serv_a][serv_b]["l"] += 1
		_head_to_head[serv_b][serv_a]["w"] += 1
	else:
		_head_to_head[serv_a][serv_b]["d"] += 1
		_head_to_head[serv_b][serv_a]["d"] += 1

	genome_a["elo"] = ra + k_factor * (score_a - ea)
	genome_b["elo"] = rb + k_factor * (score_b - eb)
	genome_a["gen_score"] = float(genome_a["gen_score"]) + score_a
	genome_b["gen_score"] = float(genome_b["gen_score"]) + score_b

	if score_a > 0.75:
		genome_a["wins"] = int(genome_a["wins"]) + 1
		genome_b["losses"] = int(genome_b["losses"]) + 1
		_servant_stats[serv_a]["wins"] += 1
		_servant_stats[serv_b]["losses"] += 1
	elif score_a < 0.25:
		genome_a["losses"] = int(genome_a["losses"]) + 1
		genome_b["wins"] = int(genome_b["wins"]) + 1
		_servant_stats[serv_a]["losses"] += 1
		_servant_stats[serv_b]["wins"] += 1
	else:
		genome_a["draws"] = int(genome_a["draws"]) + 1
		genome_b["draws"] = int(genome_b["draws"]) + 1
		_servant_stats[serv_a]["draws"] += 1
		_servant_stats[serv_b]["draws"] += 1
	_servant_stats[serv_a]["matches"] += 1
	_servant_stats[serv_b]["matches"] += 1

func _evolve_next_generation(gen: int) -> void:
	var elite_count: int = maxi(2, int(_population.size() / 4))
	var next_pop: Array[Dictionary] = []
	for i in range(elite_count):
		next_pop.append(_population[i])

	# Плавно уменьшаем силу мутаций от 0.32 к 0.12
	var progress: float = float(gen) / maxf(1.0, float(generations))
	var mut_strength: float = lerpf(0.32, 0.12, progress)

	while next_pop.size() < pop_size:
		var p1: Dictionary = _population[_rng.randi_range(0, elite_count - 1)]
		var p2: Dictionary = _population[_rng.randi_range(0, elite_count - 1)]
		var child_w: Dictionary = BotWeights.crossover(p1["weights"], p2["weights"], _rng)
		child_w = BotWeights.mutate(child_w, _rng, 0.30, mut_strength)
		var g: Dictionary = _make_genome(child_w, "g%d_%d" % [gen, next_pop.size()])
		g["elo"] = 1000.0
		next_pop.append(g)

	_population = next_pop

func _save_progress(gen: int) -> void:
	if eval_servants:
		return
	var best: Dictionary = _population[0]
	var target_file: String = "champion_2v2.json" if mode_2v2 else "champion.json"
	BotWeights.save_profile_to_file(
		Globals.bot_weights_folder + target_file,
		best["weights"],
		{
			"name": ("Champion 2v2 Gen %d" if mode_2v2 else "Champion Gen %d") % gen,
			"author": "BotTrainer",
			"generation": gen,
			"elo": snappedf(float(best["elo"]), 0.1),
			"wins": int(best["wins"]),
			"draws": int(best["draws"]),
			"losses": int(best["losses"])
		}
	)
	
	var stats_path: String = Globals.bot_weights_folder + "training_stats.json"
	var disk_stats: String = ProjectSettings.globalize_path(stats_path) if stats_path.begins_with("res://") else stats_path
	var f := FileAccess.open(disk_stats, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({
			"history": _history,
			"servant_stats": _servant_stats
		}, "\t"))
		f.close()

func _print_servant_winrates() -> void:
	var rows: Array[Dictionary] = []
	for s_name in _servant_stats.keys():
		var st: Dictionary = _servant_stats[s_name]
		var total: int = int(st["matches"])
		if total == 0:
			continue
		var wr: float = (float(st["wins"]) + 0.5 * float(st["draws"])) / float(total) * 100.0
		rows.append({"name": s_name, "elo": float(st["elo"]), "wr": wr, "m": total, "w": int(st["wins"]), "d": int(st["draws"]), "l": int(st["losses"])})
	rows.sort_custom(func(a, b): return float(a["elo"]) > float(b["elo"]))
	print("--- Servant Elo & winrates ---")
	for r in rows:
		print("  %-22s Elo %6.1f | %5.1f%% (%d/%d/%d, n=%d)" % [r["name"], r["elo"], r["wr"], r["w"], r["d"], r["l"], r["m"]])
	print("--- Servant winrates ---")

func _save_servant_elo_report(gen: int) -> void:
	var rows: Array[Dictionary] = []
	for s_name in _servant_stats.keys():
		var st: Dictionary = _servant_stats[s_name]
		var total: int = int(st["matches"])
		var wr: float = ((float(st["wins"]) + 0.5 * float(st["draws"])) / float(total) * 100.0) if total > 0 else 0.0
		
		rows.append({
			"servant": s_name,
			"elo": snappedf(float(st["elo"]), 0.1),
			"winrate": snappedf(wr, 0.1),
			"wins": int(st["wins"]),
			"draws": int(st["draws"]),
			"losses": int(st["losses"]),
			"matches": total
		})
	rows.sort_custom(func(a, b): return float(a["elo"]) > float(b["elo"]))

	var suffix: String = ("_" + out_tag) if out_tag != "" else ""
	var json_path: String = Globals.bot_weights_folder + "servant_elo_report%s.json" % suffix
	var disk_json: String = ProjectSettings.globalize_path(json_path) if json_path.begins_with("res://") else json_path
	var fj := FileAccess.open(disk_json, FileAccess.WRITE)
	if fj != null:
		fj.store_string(JSON.stringify({
			"rounds_completed": gen,
			"matches_per_pair": gen * 2,
			"ranking": rows,
			"head_to_head": _head_to_head
		}, "\t"))
		fj.close()

	var csv_path: String = Globals.bot_weights_folder + "servant_elo%s.csv" % suffix
	var disk_csv: String = ProjectSettings.globalize_path(csv_path) if csv_path.begins_with("res://") else csv_path
	var fc := FileAccess.open(disk_csv, FileAccess.WRITE)
	if fc != null:
		fc.store_line("servant,elo,winrate,wins,draws,losses,matches")
		for r in rows:
			fc.store_line("%s,%.1f,%.1f,%d,%d,%d,%d" % [
				r["servant"], r["elo"], r["winrate"], r["wins"], r["draws"], r["losses"], r["matches"]
			])
		fc.close()

func _build_2v2_matchups(target_pairs: int) -> Array[Dictionary]:
	var all_duos: Array[Array] = []
	for i in range(_playable_servants.size()):
		for j in range(i + 1, _playable_servants.size()):
			all_duos.append([_playable_servants[i], _playable_servants[j]])

	var bag: Array[Array] = []
	var out: Array[Dictionary] = []
	while out.size() < target_pairs:
		if bag.size() < 4:
			var fresh: Array[Array] = all_duos.duplicate()
			for k in range(fresh.size() - 1, 0, -1):
				var r: int = _rng.randi_range(0, k)
				var tmp = fresh[k]
				fresh[k] = fresh[r]
				fresh[r] = tmp
			bag.append_array(fresh)

		var d1: Array = bag.pop_back()
		var picked_idx: int = -1
		for idx in range(bag.size() - 1, -1, -1):
			var d2_cand: Array = bag[idx]
			if not (d2_cand[0] in d1) and not (d2_cand[1] in d1):
				picked_idx = idx
				break
		if picked_idx == -1:
			continue
		var d2: Array = bag[picked_idx]
		bag.remove_at(picked_idx)
		out.append({"t1": d1, "t2": d2})
	return out
	

func _play_single_2v2_match(
	genome_a: Dictionary,
	genome_b: Dictionary,
	team1_servs: Array,
	team2_servs: Array,
	map_seed: int,
	gen: int,
	match_num: int,
	total_matches: int
) -> Dictionary:
	Globals.reset_match_state()
	Globals.fast_sim = true
	Globals.max_training_rounds = max_rounds

	_match_done = false
	_match_result = {}
	_match_frames = 0

	var main_inst: Node = MAIN_SCENE.instantiate()
	_active_match_inst = main_inst
	add_child(main_inst)

	var main_menu = main_inst.get_node_or_null("main_menu")
	if is_instance_valid(main_menu):
		main_menu.visible = false
		if is_instance_valid(main_menu.main_menu_gui):
			main_menu.main_menu_gui.visible = false

	var holder: Node = main_inst.get_node("main_game_holder_node3d")
	holder.visible = false
	var cam = main_inst.get_node_or_null("MainCamera")
	if is_instance_valid(cam):
		cam.current = false
	var gui: CanvasLayer = holder.get_node("GUI")
	var field: Node3D = holder.get_node("GameField")
	var players_handler: Node3D = holder.get_node("players_handler")
	var turns_handler: Node = players_handler.get_node("turns_handler")
	gui.visible = false

	var match_info: String = "Gen %d/%d | 2v2 %d/%d: [%s+%s] (%s) vs [%s+%s] (%s)" % [
		gen, generations, match_num, total_matches,
		team1_servs[0], team1_servs[1], str(genome_a["name"]),
		team2_servs[0], team2_servs[1], str(genome_b["name"])
	]
	print("  " + match_info)
	if is_instance_valid(_status_label):
		_status_label.text = match_info.replace(": ", "\n")

	var slots: Array[Dictionary] = [
		{"puid": "bot_a1", "serv": str(team1_servs[0]), "g": genome_a},
		{"puid": "bot_a2", "serv": str(team1_servs[1]), "g": genome_a},
		{"puid": "bot_b1", "serv": str(team2_servs[0]), "g": genome_b},
		{"puid": "bot_b2", "serv": str(team2_servs[1]), "g": genome_b}
	]
	for sl in slots:
		var pi := PeerInfo.new(-1, true)
		pi.bot_difficulty = "Hard"
		pi.nickname = str(sl["g"]["name"])
		pi.bot_weights = sl["g"]["weights"]
		pi.bot_profile_name = str(sl["g"]["name"])
		pi.starting_servant_info = {"name": sl["serv"], "ascension": 1, "costume": 0}
		Globals.pu_id_player_info[sl["puid"]] = pi

	field.rpc_generate_map_with_seed(map_seed)
	var teams: Dictionary = {"team_1": ["bot_a1", "bot_a2"], "team_2": ["bot_b1", "bot_b2"]}
	var placement: Dictionary = field.distribute_players(teams)
	players_handler.set_initial_teams(teams)
	players_handler.generate_servants_nodes_for_all_players(placement)

	turns_handler.match_finished.connect(_on_match_finished, CONNECT_ONE_SHOT)
	Globals.is_game_started = true
	turns_handler.start_turns()

	while not _match_done:
		_match_frames += 1
		if _match_frames > max_frames_per_match:
			_match_result = {
				"reason": "watchdog_timeout",
				"rounds": turns_handler.round_number,
				"winner_pu_ids": [],
				"is_draw": true
			}
			Globals.match_recorder.finish(_match_result)
			_match_done = true
			break
		await get_tree().process_frame

	# Снимаем статистику саппорта со всех 4 основных юнитов
	var sup_snap: Dictionary = {}
	for sl in slots:
		var u = Globals.pu_id_player_info[sl["puid"]].units.get(0, null)
		var gs: Dictionary = u.game_stats if is_instance_valid(u) else {}
		sup_snap[sl["puid"]] = {
			"serv": sl["serv"],
			"heal": int(gs.get("ally_heal_given", 0)),
			"np": int(gs.get("ally_np_given", 0)),
			"buffs": int(gs.get("ally_buffs_given", 0)),
			"debuffs": int(gs.get("enemy_debuffs_given", 0))
		}

	var out_result: Dictionary = _match_result.duplicate(true)
	out_result["unit_support"] = sup_snap
	main_inst.queue_free()
	_active_match_inst = null
	await get_tree().process_frame
	return out_result


func _duo_key(serv1: String, serv2: String) -> String:
	var arr: Array[String] = [serv1, serv2]
	arr.sort()
	return "%s + %s" % [arr[0], arr[1]]

func _apply_2v2_match_stats(
	genome_a: Dictionary,
	genome_b: Dictionary,
	t1: Array,
	t2: Array,
	result: Dictionary
) -> void:
	var winners: Array = result.get("winner_pu_ids", [])
	var score_1: float = 0.5
	if not bool(result.get("is_draw", false)) and not winners.is_empty():
		score_1 = 1.0 if (("bot_a1" in winners) or ("bot_a2" in winners)) else 0.0
	var score_2: float = 1.0 - score_1

	# 1. Геномы
	var ra: float = float(genome_a["elo"])
	var rb: float = float(genome_b["elo"])
	var ea: float = 1.0 / (1.0 + pow(10.0, (rb - ra) / 400.0))
	genome_a["elo"] = ra + 32.0 * (score_1 - ea)
	genome_b["elo"] = rb + 32.0 * (score_2 - (1.0 - ea))
	genome_a["gen_score"] = float(genome_a["gen_score"]) + score_1
	genome_b["gen_score"] = float(genome_b["gen_score"]) + score_2
	if score_1 > 0.75:
		genome_a["wins"] += 1; genome_b["losses"] += 1
	elif score_1 < 0.25:
		genome_a["losses"] += 1; genome_b["wins"] += 1
	else:
		genome_a["draws"] += 1; genome_b["draws"] += 1

	# 2. Индивидуальные статы слуг + партнёрские пары (для Uplift)
	var s1a: String = str(t1[0]); var s1b: String = str(t1[1])
	var s2a: String = str(t2[0]); var s2b: String = str(t2[1])
	for s in [s1a, s1b]:
		_servant_stats[s]["matches"] += 1
		if score_1 > 0.75: _servant_stats[s]["wins"] += 1
		elif score_1 < 0.25: _servant_stats[s]["losses"] += 1
		else: _servant_stats[s]["draws"] += 1
	for s in [s2a, s2b]:
		_servant_stats[s]["matches"] += 1
		if score_2 > 0.75: _servant_stats[s]["wins"] += 1
		elif score_2 < 0.25: _servant_stats[s]["losses"] += 1
		else: _servant_stats[s]["draws"] += 1

	for pair_data in [[s1a, s1b, score_1], [s1b, s1a, score_1], [s2a, s2b, score_2], [s2b, s2a, score_2]]:
		var me: String = pair_data[0]; var mate: String = pair_data[1]; var sc: float = pair_data[2]
		if not _partner_stats[me].has(mate):
			_partner_stats[me][mate] = {"score_sum": 0.0, "matches": 0}
		_partner_stats[me][mate]["score_sum"] += sc
		_partner_stats[me][mate]["matches"] += 1

	# 3. Дуэты (Лучшая команда)
	var dk1: String = _duo_key(s1a, s1b)
	var dk2: String = _duo_key(s2a, s2b)
	for dk in [dk1, dk2]:
		if not _duo_stats.has(dk):
			_duo_stats[dk] = {"elo": 1000.0, "wins": 0, "draws": 0, "losses": 0, "matches": 0, "s1": dk.split(" + ")[0], "s2": dk.split(" + ")[1]}
	var d_ra: float = float(_duo_stats[dk1]["elo"])
	var d_rb: float = float(_duo_stats[dk2]["elo"])
	var d_ea: float = 1.0 / (1.0 + pow(10.0, (d_rb - d_ra) / 400.0))
	_duo_stats[dk1]["elo"] = d_ra + 20.0 * (score_1 - d_ea)
	_duo_stats[dk2]["elo"] = d_rb + 20.0 * (score_2 - (1.0 - d_ea))
	_duo_stats[dk1]["matches"] += 1
	_duo_stats[dk2]["matches"] += 1
	if score_1 > 0.75:
		_duo_stats[dk1]["wins"] += 1; _duo_stats[dk2]["losses"] += 1
	elif score_1 < 0.25:
		_duo_stats[dk1]["losses"] += 1; _duo_stats[dk2]["wins"] += 1
	else:
		_duo_stats[dk1]["draws"] += 1; _duo_stats[dk2]["draws"] += 1

	# 4. Действия саппорта
	var sup_snap: Dictionary = result.get("unit_support", {})
	for entry in sup_snap.values():
		var sname: String = str(entry.get("serv", ""))
		if _support_totals.has(sname):
			_support_totals[sname]["heal"] += int(entry.get("heal", 0))
			_support_totals[sname]["np"] += int(entry.get("np", 0))
			_support_totals[sname]["buffs"] += int(entry.get("buffs", 0))
			_support_totals[sname]["debuffs"] += int(entry.get("debuffs", 0))
			_support_totals[sname]["matches"] += 1


func _print_and_save_2v2_tables(should_print: bool = true) -> void:
	# Вспомогательные суммарные очки каждого слуги (для честного расчёта Synergy и Partner Uplift)
	var indiv_score: Dictionary = {}
	var indiv_matches: Dictionary = {}
	for s_name in _servant_stats.keys():
		var st: Dictionary = _servant_stats[s_name]
		indiv_score[s_name] = float(st["wins"]) + 0.5 * float(st["draws"])
		indiv_matches[s_name] = int(st["matches"])

	# Таблица 1: Лучшие команды (дуэты)
	var team_rows: Array[Dictionary] = []
	for dk in _duo_stats.keys():
		var ds: Dictionary = _duo_stats[dk]
		var m: int = int(ds["matches"])
		if m == 0:
			continue
		var wr: float = (float(ds["wins"]) + 0.5 * float(ds["draws"])) / float(m) * 100.0
		var s1: String = str(ds["s1"]); var s2: String = str(ds["s2"])
		var wr1: float = (indiv_score[s1] / maxf(1.0, float(indiv_matches[s1]))) * 100.0
		var wr2: float = (indiv_score[s2] / maxf(1.0, float(indiv_matches[s2]))) * 100.0
		var synergy: float = wr - (wr1 + wr2) * 0.5
		team_rows.append({
			"team": dk, "elo": snappedf(float(ds["elo"]), 0.1), "winrate": snappedf(wr, 0.1),
			"synergy": snappedf(synergy, 0.1), "wins": int(ds["wins"]), "draws": int(ds["draws"]),
			"losses": int(ds["losses"]), "matches": m
		})
	team_rows.sort_custom(func(a, b):
		if absf(float(a["elo"]) - float(b["elo"])) > 0.1:
			return float(a["elo"]) > float(b["elo"])
		return float(a["winrate"]) > float(b["winrate"])
	)
	
	if should_print:
		print("\n=== TABLE 1: BEST 2v2 TEAMS (Top 25) ===")
		for i in range(mini(25, team_rows.size())):
			var r: Dictionary = team_rows[i]
			print("  #%-2d %-36s Elo %6.1f | %5.1f%% (%d/%d/%d, n=%d) | Syn %+5.1f%%" % [
				i + 1, r["team"], r["elo"], r["winrate"], r["wins"], r["draws"], r["losses"], r["matches"], r["synergy"]
			])

	# Таблица 2: Лучший саппорт (Partner Uplift + помощь союзникам за бой)
	var sup_rows: Array[Dictionary] = []
	for s_name in _servant_stats.keys():
		var m_total: int = int(indiv_matches[s_name])
		if m_total == 0:
			continue
		var wr_self: float = (indiv_score[s_name] / float(m_total)) * 100.0

		var uplift_sum: float = 0.0
		var uplift_weight: int = 0
		for mate in _partner_stats[s_name].keys():
			var pm: Dictionary = _partner_stats[s_name][mate]
			var m_pair: int = int(pm["matches"])
			var mate_other_m: int = int(indiv_matches[mate]) - m_pair
			if m_pair <= 0 or mate_other_m <= 0:
				continue
			var mate_with_s: float = float(pm["score_sum"]) / float(m_pair)
			var mate_without_s: float = (float(indiv_score[mate]) - float(pm["score_sum"])) / float(mate_other_m)
			uplift_sum += (mate_with_s - mate_without_s) * float(m_pair)
			uplift_weight += m_pair
		var uplift_pct: float = (uplift_sum / float(uplift_weight) * 100.0) if uplift_weight > 0 else 0.0

		var st_sup: Dictionary = _support_totals[s_name]
		var div_m: float = maxf(1.0, float(st_sup["matches"]))
		sup_rows.append({
			"servant": s_name,
			"partner_uplift": snappedf(uplift_pct, 0.1),
			"winrate_2v2": snappedf(wr_self, 0.1),
			"ally_heal_pg": snappedf(float(st_sup["heal"]) / div_m, 0.01),
			"ally_np_pg": snappedf(float(st_sup["np"]) / div_m, 0.01),
			"ally_buffs_pg": snappedf(float(st_sup["buffs"]) / div_m, 0.01),
			"enemy_debuffs_pg": snappedf(float(st_sup["debuffs"]) / div_m, 0.01),
			"matches": m_total
		})
	sup_rows.sort_custom(func(a, b): return float(a["partner_uplift"]) > float(b["partner_uplift"]))
	
	if should_print:
		print("\n=== TABLE 2: BEST SUPPORT (2v2) ===")
		for i in range(sup_rows.size()):
			var r: Dictionary = sup_rows[i]
			print("  #%-2d %-20s Uplift %+5.1f%% | 2v2 WR %5.1f%% | Heal %4.1f | NP %4.2f | Buffs %4.2f | Debuffs %4.2f (n=%d)" % [
				i + 1, r["servant"], r["partner_uplift"], r["winrate_2v2"],
				r["ally_heal_pg"], r["ally_np_pg"], r["ally_buffs_pg"], r["enemy_debuffs_pg"], r["matches"]
			])

	var rep_path: String = Globals.bot_weights_folder + ("2v2_report_%s.json" % out_tag if out_tag != "" else "2v2_report.json")
	var disk_rep: String = ProjectSettings.globalize_path(rep_path) if rep_path.begins_with("res://") else rep_path
	var fj := FileAccess.open(disk_rep, FileAccess.WRITE)
	if fj != null:
		fj.store_string(JSON.stringify({
			"teams": team_rows,
			"supports": sup_rows,
			"raw_servant_stats": _servant_stats,
			"raw_duo_stats": _duo_stats,
			"raw_partner_stats": _partner_stats,
			"raw_support_totals": _support_totals
		}, "\t"))
		fj.close()

## Все 4095 уникальных 2v2 матчапов без повторов + точная нарезка на параллельные шарды
func _build_all_unique_2v2_matchups(s_idx: int = 0, s_total: int = 1) -> Array[Dictionary]:
	var all_m: Array[Dictionary] = []
	var n: int = _playable_servants.size()
	for a in range(n):
		for b in range(a + 1, n):
			for c in range(b + 1, n):
				for d in range(c + 1, n):
					var sa: String = _playable_servants[a]
					var sb: String = _playable_servants[b]
					var sc: String = _playable_servants[c]
					var sd: String = _playable_servants[d]
					all_m.append({"t1": [sa, sb], "t2": [sc, sd]})
					all_m.append({"t1": [sa, sc], "t2": [sb, sd]})
					all_m.append({"t1": [sa, sd], "t2": [sb, sc]})
	# Детерминированный shuffle по base_seed, чтобы шарды не пересекались
	var shuf_rng := RandomNumberGenerator.new()
	shuf_rng.seed = base_seed
	for i in range(all_m.size() - 1, 0, -1):
		var j: int = shuf_rng.randi_range(0, i)
		var tmp = all_m[i]
		all_m[i] = all_m[j]
		all_m[j] = tmp
	if s_total <= 1:
		return all_m
	var total: int = all_m.size()
	var start_i: int = int(floor(float(total * s_idx) / float(s_total)))
	var end_i: int = int(floor(float(total * (s_idx + 1)) / float(s_total)))
	return all_m.slice(start_i, end_i)

## Честное расписание ботов: каждый геном играет с каждым одинаковое число раз
func _build_balanced_genome_pairs(num_pairs: int) -> Array[Array]:
	var pairs: Array[Array] = []
	var n: int = _population.size()
	if n < 2:
		return pairs
	var all_gp: Array[Array] = []
	for i in range(n):
		for j in range(i + 1, n):
			all_gp.append([i, j])
	var bag: Array[Array] = []
	while pairs.size() < num_pairs:
		if bag.is_empty():
			bag = all_gp.duplicate()
			for k in range(bag.size() - 1, 0, -1):
				var r: int = _rng.randi_range(0, k)
				var tmp = bag[k]
				bag[k] = bag[r]
				bag[r] = tmp
		pairs.append(bag.pop_back())
	return pairs

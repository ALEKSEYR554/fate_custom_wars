extends Node3D
@onready var gui: CanvasLayer = %GUI

@onready var game_field: Node3D = %GameField
@onready var damage_calculation: Node = %damage_calculation
@onready var buffs_handler: Node = %buffs_handler
@onready var stats_handler: Node = %stats_handler
@onready var turns_handler: Node = %turns_handler
@onready var skills_handler: Node = %skills_handler

@onready var fsm: Node = $"../FSM"

@onready var are_you_sure_agree_button: Button = %are_you_sure_agree_Button
const BaseServant = preload("uid://d1i4syd3nyykf")

const BASE_SERVANT_NODE = preload("uid://ut7ocm464vdd")
var player_info_button_current_pu_id: String = ""
var teams_placement
var teams_by_name: Dictionary = {}

var phantasms_handler: PhantasmsHandler
var teams_handler: TeamsHandler

signal remote_script_received(rel_path: String, source_code: String)
signal remote_image_received(rel_path: String, png_bytes: PackedByteArray)

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	phantasms_handler = PhantasmsHandler.new()
	phantasms_handler.name = "phantasms_handler"
	add_child(phantasms_handler)
	phantasms_handler.setup(self)
	
	teams_handler = TeamsHandler.new()
	teams_handler.name = "teams_handler"
	add_child(teams_handler)
	teams_handler.setup(self)

@rpc("authority","call_local","reliable")
func hide_servant_choose_rpc():
	$"../GUI/char_choosing_VBoxContainer".visible = false

func generate_servants_nodes_for_all_players(_teams_placement):
	rpc("hide_servant_choose_rpc")
	
	teams_placement = _teams_placement
	if not Globals.fast_sim:
		print("teams_placement = ", teams_placement)
	for pu_id in Globals.pu_id_player_info.keys():
		if not Globals.fast_sim:
			print("generate_servants_nodes_for_all_players, pu_id=", pu_id)
		var servant_ascension_info = Globals.pu_id_player_info[pu_id].starting_servant_info
		load_servant_for_pu_id(pu_id, servant_ascension_info)
		
	game_field.broadcast_cell_id_to_char_infos()

##Loads servant's image and script then adds it to pu_id units[br]servant_full_name ex.: Iskander; Iskander/soldier
func load_servant_for_pu_id(pu_id:String,servant_ascension_with_full_name:Dictionary,summon=false):
	if not Globals.fast_sim:
		print("\n\n---loading servant for pu_id=",pu_id," servant_ascension_with_full_name=",servant_ascension_with_full_name," summon=",summon)
	var servant_full_name:String = servant_ascension_with_full_name["name"]
	var ascension_id:int = servant_ascension_with_full_name["ascension"]
	var costume_id:int = servant_ascension_with_full_name["costume"]
	
	var sprite_local_path = str(servant_full_name,"/sprite_stage_",ascension_id)
	var servant_name_just_name: String = servant_full_name.get_file()
	
	if costume_id>0:
		sprite_local_path = sprite_local_path + "_costume_" + str(costume_id) + ".png"
	else:
		sprite_local_path += ".png"
	
	var servant_node = BASE_SERVANT_NODE.instantiate()
	
	servant_node.add_to_group("servants_nodes")
	servant_node.name = servant_name_just_name
	
	var script_local_path = servant_full_name + "/" + servant_name_just_name + ".gd"
	
	servant_node.pu_id = pu_id
	servant_node.owner_pu_id = pu_id
	servant_node.servant_name = servant_full_name
	servant_node.servant_name_just_name = servant_name_just_name
	servant_node.ascension_stage = ascension_id
	servant_node.costume_stage = costume_id
	servant_node.total_dead = false
	servant_node.script_path = script_local_path
	servant_node.image_path = sprite_local_path
	servant_node.unit_unique_id = Globals.UUID.v4() 
	
	
	var cell_id = teams_placement[pu_id]
	var pos_2d = game_field.points[cell_id]
	
	
	var servant_position = Vector3(pos_2d.x, pos_2d.y, 6.0)
	if not Globals.fast_sim:
		print("servant_position = ",servant_position," pos_2d=",pos_2d)
	servant_node.position = servant_position
	
	
	
	if not summon:
		if Globals.pu_id_player_info[pu_id].units.get(0, null) != null:
			push_error("Attempt to load main servant while main servant already loaded for pu_id = ", pu_id)
			servant_node.queue_free()
			return
		Globals.pu_id_player_info[pu_id].units[0] = servant_node
		servant_node.unit_id = 0
	else:
		var assigned: bool = false
		for i in range(1, Globals.Maximum_units_per_player):
			if not Globals.pu_id_player_info[pu_id].units.has(i):
				Globals.pu_id_player_info[pu_id].units[i] = servant_node
				servant_node.unit_id = i
				assigned = true
				break
		if not assigned:
			push_warning("MAXIMUM UNITS PER PLAYER REACHED FOR PU_ID = ", pu_id)
			servant_node.queue_free()
			return
	
	var char_info:CharInfo = CharInfo.new(pu_id,servant_node.unit_id)
	servant_node.CharInfoDic = char_info.to_dictionary()
	servant_node.char_info = char_info
	
	game_field.cell_id_to_char_infos[cell_id]=[char_info]
	
	var servant_data = servant_node.collect_all_data_for_sync()
	
	servant_data["servant_node.position"] = servant_position
	servant_data["unit_unique_id"] = servant_node.unit_unique_id
	
	if servant_data["pu_id"] == Globals.self_pu_id:
		if not Globals.fast_sim:
			print(servant_data["pu_id"]," == ",Globals.self_pu_id )
		Globals.current_self_char_info = servant_node.char_info
	else:
		if not Globals.fast_sim:
			print("Not Globals.self_pu_id")
	
	add_child(servant_node, true)
	buffs_handler.apply_initial_passives_and_weapon_buffs(servant_node)
	rpc("load_servant_rpc",servant_data)
	broadcast_unit_state(char_info)
	if not Globals.fast_sim:
		print("--------done loading servant for pu_id = ",pu_id,"--------\n\n")

@rpc("authority", "call_remote", "reliable")
func load_servant_rpc(servant_data: Dictionary) -> void:
	var servant = BASE_SERVANT_NODE.instantiate()
	servant.add_to_group("servants_nodes")
	servant.name = servant_data["servant_name_just_name"]
	
	for data_to_sync_name in servant_data.keys():
		if data_to_sync_name in ["script_path", "image_path", "servant_node.position"]:
			continue
		if data_to_sync_name in servant:
			servant.set(data_to_sync_name, servant_data[data_to_sync_name])
			
	if not Globals.pu_id_player_info.has(servant_data["pu_id"]):
		Globals.pu_id_player_info[servant_data["pu_id"]] = PeerInfo.new(-1)
		Globals.pu_id_player_info[servant_data["pu_id"]].units = {servant_data["unit_id"]: servant}
	else:
		Globals.pu_id_player_info[servant_data["pu_id"]].units[servant_data["unit_id"]] = servant
		
	servant.char_info = CharInfo.from_dictionary(servant_data["CharInfoDic"])
	if servant_data["pu_id"] == Globals.self_pu_id and int(servant_data["unit_id"]) == 0:
		Globals.current_self_char_info = servant.char_info
		
	servant.position = servant_data["servant_node.position"]
	add_child(servant, true)
	
	# Выставляем ОДИН раз уже после add_child (внутри SceneTree!)
	servant.script_path = servant_data["script_path"]
	servant.image_path = servant_data["image_path"]
	gui.refresh_hud()

func check_if_all_players_choosed_servants() -> void:
	var count: int = 0
	for pu_id in Globals.pu_id_player_info.keys():
		if not Globals.pu_id_player_info[pu_id].starting_servant_info.is_empty():
			count += 1
	var all_ready: bool = (not Globals.pu_id_player_info.is_empty()) and (count == Globals.pu_id_player_info.size())
	$"../GUI/left_up_VBoxContainer/begin_turns_button".disabled = not all_ready


func add_servants_translations_for_servant_name(servant_node, servant_path: String, _servant_name_just_name: String) -> void:
	var servant_folder: String = Globals.user_folder + "/servants/" + str(servant_path)
	var dir = DirAccess.open(servant_folder)
	if dir == null:
		return
	if servant_node.translation == null:
		servant_node.translation = {}
	dir.list_dir_begin()
	var file_name = dir.get_next()
	while file_name != "":
		if not dir.current_is_dir():
			if file_name.get_extension() == "json" and file_name.get_basename().get_file().length() == 2:
				var lang: String = file_name.get_basename().to_lower()
				var json_as_text = FileAccess.get_file_as_string(servant_folder + "/" + file_name)
				var json_as_dict = JSON.parse_string(json_as_text)
				if typeof(json_as_dict) == TYPE_DICTIONARY:
					if not servant_node.translation.has(lang):
						servant_node.translation[lang] = {}
					servant_node.translation[lang].merge(json_as_dict, true)
		file_name = dir.get_next()
	dir.list_dir_end()


func apply_all_translation_codes(servant_node:Node)->void:
	if not Globals.fast_sim:
		print("apply_all_translation_codes for servant = ",servant_node.name)
	_recursive_merge_descriptions(servant_node.skills, servant_node.translation)
	_recursive_merge_descriptions(servant_node.phantasms, servant_node.translation)
	if servant_node.passive_skills:
		_recursive_merge_descriptions(servant_node.passive_skills, servant_node.translation)
	
	#print_debug("_recursive_merge_descriptions skills=",servant_node.skills)


func _recursive_merge_descriptions(data, translations_map):
	match typeof(data):
		TYPE_DICTIONARY:
			if data.has("Description ID"):
				var desc_id = data["Description ID"]
				var descriptions = {}
				
				for lang_code in translations_map:
					if translations_map[lang_code].has(desc_id):
						descriptions[lang_code] = translations_map[lang_code][desc_id]
				
				if not descriptions.is_empty():
					data["Description"] = descriptions
			
			for value in data.values():
				_recursive_merge_descriptions(value, translations_map)
		
		TYPE_ARRAY:
			for item in data:
				_recursive_merge_descriptions(item, translations_map)

func get_all_char_infos():
	var out_arr:Array=[]
	for pu_id in Globals.pu_id_player_info:
		for unit_id in Globals.pu_id_player_info[pu_id].units.keys():
			out_arr.append(CharInfo.new(pu_id,unit_id))
	return out_arr

func highlight_enemies(enemies_char_infos: Array) -> void:
	clear_enemies_highlight()
	for char_info in enemies_char_infos:
		if char_info != null and char_info.is_valid():
			char_info.get_node().show_crosshair()

@rpc("authority", "call_local", "reliable")
func highlight_enemies_rpc(char_info_dics: Array) -> void:
	var infos: Array = []
	for dic in char_info_dics:
		var ci = CharInfo.from_dictionary(dic)
		if ci != null:
			infos.append(ci)
	highlight_enemies(infos)

@rpc("authority", "call_local", "reliable")
func clear_enemies_highlight_rpc() -> void:
	clear_enemies_highlight()

func clear_enemies_highlight() -> void:
	for char_info in get_all_char_infos():
		if char_info != null and char_info.is_valid():
			char_info.get_node().show_crosshair(false)

func broadcast_unit_state(char_info: CharInfo) -> void:
	if not multiplayer.is_server():
		return
	if Globals.fast_sim:
		return
	var node = char_info.get_node()
	if not is_instance_valid(node):
		return
	rpc("sync_unit_state_rpc", char_info.to_dictionary(), node.collect_runtime_state_for_sync())
	gui.refresh_hud()


@rpc("authority", "call_remote", "reliable")
func sync_unit_state_rpc(char_info_dic: Dictionary, state_data: Dictionary) -> void:
	var char_info = CharInfo.from_dictionary(char_info_dic)
	if char_info == null:
		return
	var node = char_info.get_node()
	if is_instance_valid(node):
		node.apply_runtime_state_from_sync(state_data)
	gui.update_turn_ui_state()
	gui.refresh_hud()


func set_initial_teams(teams: Dictionary) -> void:
	teams_by_name = teams.duplicate(true)
	teams_handler.init_from_teams(teams)

func get_allies_char_infos(char_info: CharInfo) -> Array[CharInfo]:
	var allies_pu_ids: Array = teams_handler.get_allies_pu_ids(char_info.pu_id)
	var result: Array[CharInfo] = []
	for ci: CharInfo in get_all_char_infos():
		if ci.is_valid() and not ci.get_node().total_dead and (ci.pu_id in allies_pu_ids):
			result.append(ci)
	return result

func get_enemies_char_infos(char_info: CharInfo) -> Array[CharInfo]:
	var enemies_pu_ids: Array = teams_handler.get_enemies_pu_ids(char_info.pu_id)
	var result: Array[CharInfo] = []
	for ci: CharInfo in get_all_char_infos():
		if ci.is_valid() and not ci.get_node().total_dead and (ci.pu_id in enemies_pu_ids):
			result.append(ci)
	return result

func get_uniq_string_from_object(object_tmp) -> String:
	var obj = object_tmp.duplicate(true) if typeof(object_tmp) in [TYPE_DICTIONARY, TYPE_ARRAY] else object_tmp
	if typeof(obj) == TYPE_DICTIONARY and obj.has("Description"):
		obj["Description"] = {}
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	ctx.update(str(obj).to_utf8_buffer())
	return ctx.finish().hex_encode()

func get_char_info_from_uniq_id(uniq_id: String) -> CharInfo:
	for ci: CharInfo in get_all_char_infos():
		if ci.is_valid() and ci.get_uniq_id() == uniq_id:
			return ci
	return null

func can_char_info_attack_char_info(attacker: CharInfo, defender: CharInfo) -> bool:
	if attacker == null or defender == null or not attacker.is_valid() or not defender.is_valid():
		return false
	if not attacker.get_node().can_attack or defender.get_node().total_dead:
		return false
	var target_uid: String = defender.get_uniq_id()
	for buff in buffs_handler.get_all_buffs_with_name(attacker, "Attack Restrict Against Player"):
		if buff.get("player_id", "") == target_uid:
			return false
	return true

func check_if_all_pu_id_units_dead(pu_id: String) -> bool:
	if not Globals.pu_id_player_info.has(pu_id):
		return true
	for unit_id in Globals.pu_id_player_info[pu_id].units.keys():
		var unit_node = Globals.pu_id_player_info[pu_id].units[unit_id]
		if is_instance_valid(unit_node) and not unit_node.total_dead and unit_node.can_be_played:
			return false
	return true

@rpc("authority", "call_local", "reliable")
func sync_command_spells_rpc(pu_id: String, new_amount: int) -> void:
	if Globals.pu_id_player_info.has(pu_id):
		Globals.pu_id_player_info[pu_id].command_spells = new_amount
	gui.refresh_hud()

@rpc("authority", "call_local", "reliable")
func play_unit_death_visual_rpc(char_info_dic: Dictionary) -> void:
	if Globals.fast_sim:
		return
	var ci: CharInfo = CharInfo.from_dictionary(char_info_dic)
	if ci == null or not ci.is_valid():
		return
	var node = ci.get_node()
	var tween = create_tween()
	tween.tween_property(node, "rotation_degrees:z", 90.0, 0.5)
	if Globals.hide_dead_units_nodes:
		tween.tween_callback(func(): node.visible = false)
	gui.refresh_hud()

func get_char_infos_in_range(center_char: CharInfo, max_range: int, include_self: bool = true) -> Array[CharInfo]:
	var start_cell: int = game_field.get_current_cell_id_for_char_info(center_char)
	var cells: Array[int] = game_field.get_cells_in_range(start_cell, max_range, include_self)
	var out: Array[CharInfo] = []
	for cell_id in cells:
		if not game_field.cell_id_to_char_infos.has(cell_id):
			continue
		for ci: CharInfo in game_field.cell_id_to_char_infos[cell_id]:
			if ci.is_valid() and not ci.get_node().total_dead:
				if not include_self and ci.equals(center_char):
					continue
				out.append(ci)
	return out

func get_allies_in_range(center_char: CharInfo, max_range: int, include_self: bool = true) -> Array[CharInfo]:
	var allies: Array[CharInfo] = get_allies_char_infos(center_char)
	var in_range: Array[CharInfo] = get_char_infos_in_range(center_char, max_range, include_self)
	var out: Array[CharInfo] = []
	for ci in in_range:
		for ally in allies:
			if ci.equals(ally):
				out.append(ci)
				break
	return out

func get_enemies_in_range(center_char: CharInfo, max_range: int) -> Array[CharInfo]:
	var enemies: Array[CharInfo] = get_enemies_char_infos(center_char)
	var in_range: Array[CharInfo] = get_char_infos_in_range(center_char, max_range, false)
	var out: Array[CharInfo] = []
	for ci in in_range:
		for enemy in enemies:
			if ci.equals(enemy):
				out.append(ci)
				break
	return out

@rpc("authority", "call_local", "reliable")
func change_char_info_sprite_from_local_path_rpc(char_info_dic: Dictionary, sprite_local_path: String) -> void:
	var ci: CharInfo = CharInfo.from_dictionary(char_info_dic)
	if ci == null or not ci.is_valid():
		return
	ci.get_node().image_path = sprite_local_path
	gui.refresh_hud()

func _is_safe_servant_rel_path(rel_path: String, expected_ext: String) -> bool:
	if rel_path.is_empty() or rel_path.contains("..") or rel_path.contains("\\") or rel_path.is_absolute_path():
		return false
	return rel_path.get_extension().to_lower() == expected_ext

@rpc("authority", "call_local", "reliable")
func sync_char_info_phantasms_rpc(char_info_dic: Dictionary, new_phantasms: Dictionary) -> void:
	var ci: CharInfo = CharInfo.from_dictionary(char_info_dic)
	if ci == null or not ci.is_valid():
		return
	ci.get_node().merge_phantasms(new_phantasms)
	gui.refresh_hud()

func spawn_summon_for_char_info(summoner: CharInfo, summon_buff_info: Dictionary, cell_id: int) -> CharInfo:
	if not multiplayer.is_server():
		return null
	var pu_id: String = summoner.pu_id
	var summon_name: String = str(summon_buff_info.get("Summon Name", ""))
	if summon_name == "":
		push_error("spawn_summon_for_char_info: missing Summon Name")
		return null
		
	var data_location: String = str(summon_buff_info.get("Servant Data Location", "Main"))
	var full_folder_name: String = summon_name
	if data_location == "Sub":
		full_folder_name = summoner.get_node().servant_name + "/" + summon_name
		
	var just_name: String = full_folder_name.get_file()
	var sprite_local_path: String = full_folder_name + "/sprite_stage_1.png"
	var script_local_path: String = full_folder_name + "/" + just_name + ".gd"
	
	# Ищем свободный unit_id > 0
	var new_unit_id: int = -1
	for i in range(1, Globals.Maximum_units_per_player):
		if not Globals.pu_id_player_info[pu_id].units.has(i):
			new_unit_id = i
			break
	if new_unit_id == -1:
		push_warning("Maximum units reached for pu_id = ", pu_id)
		return null
		
	var servant_node = BASE_SERVANT_NODE.instantiate()
	servant_node.add_to_group("servants_nodes")
	servant_node.name = just_name
	servant_node.pu_id = pu_id
	servant_node.owner_pu_id = pu_id
	servant_node.unit_id = new_unit_id
	servant_node.servant_name = full_folder_name
	servant_node.servant_name_just_name = just_name
	servant_node.ascension_stage = 1
	servant_node.costume_stage = 0
	servant_node.total_dead = false
	servant_node.unit_unique_id = Globals.UUID.v4() 
	
	# Флаги саммона из словаря
	servant_node.summon_check = true
	servant_node.servant = bool(summon_buff_info.get("Servant", false))
	servant_node.skills_enabled = bool(summon_buff_info.get("Skills Enabled", false))
	servant_node.one_time_skills = bool(summon_buff_info.get("One Time Skills", false))
	servant_node.can_use_phantasm = bool(summon_buff_info.get("Can Use Phantasm", false))
	servant_node.disappear_after_summoner_death = bool(summon_buff_info.get("Disappear After Summoner Death", true))
	servant_node.mount = bool(summon_buff_info.get("Mount", false))
	servant_node.require_riding_skill = bool(summon_buff_info.get("Require Riding Skill", false))
	servant_node.can_attack = bool(summon_buff_info.get("Can Attack", true))
	servant_node.can_evade = bool(summon_buff_info.get("Can Evade", true))
	servant_node.can_parry = bool(summon_buff_info.get("Can Parry", true))
	servant_node.can_defence = bool(summon_buff_info.get("Can Defence", true))
	servant_node.move_points = int(summon_buff_info.get("Move Points", 1))
	servant_node.attack_points = int(summon_buff_info.get("Attack Points", 1))
	servant_node.phantasm_points_farm = bool(summon_buff_info.get("Phantasm Points Farm", false))
	servant_node.can_be_played = bool(summon_buff_info.get("Can Be Played", true))
	servant_node.summoner_char_infodic = summoner.to_dictionary()
	servant_node.skill_uniq_summon_id = str(summon_buff_info.get("Limit Group", full_folder_name))
	
	servant_node.script_path = script_local_path
	servant_node.image_path = sprite_local_path
	
	var pos_2d: Vector2 = game_field.points[cell_id]
	var servant_position := Vector3(pos_2d.x, pos_2d.y, 6.0)
	servant_node.position = servant_position
	
	Globals.pu_id_player_info[pu_id].units[new_unit_id] = servant_node
	var summon_ci := CharInfo.new(pu_id, new_unit_id)
	servant_node.CharInfoDic = summon_ci.to_dictionary()
	servant_node.char_info = summon_ci
	
	if not game_field.cell_id_to_char_infos.has(cell_id):
		game_field.cell_id_to_char_infos[cell_id] = []
	game_field.cell_id_to_char_infos[cell_id].append(summon_ci)
	
	add_child(servant_node, true)
	buffs_handler.apply_initial_passives_and_weapon_buffs(servant_node)
	
	if not ("Summonable" in servant_node.traits):
		servant_node.traits.append("Summonable")
		
	# Стартовые баффы (например, Maximum HP Set от кубика Хокусай)
	for sb in summon_buff_info.get("Starting Buffs", []):
		if typeof(sb) == TYPE_DICTIONARY:
			servant_node.buffs.append(sb.duplicate(true))
			
	# Длительность жизни саммона
	var dur: int = int(summon_buff_info.get("Duration", -1))
	if dur > 0:
		servant_node.buffs.append({
			"Name": "Death After Turns",
			"Types": ["Status"],
			"Type": "Status",
			"Trigger": "Delayed Effect",
			"Effect After Turns": dur,
			"Effect On Trigger": [{"Buffs": [{"Name": "Guaranteed Death", "Power": 1}], "Cast": "Self"}]
		})
		
	# Выставляем HP равным итоговому max_hp (с учётом Maximum HP Set!)
	servant_node.hp = stats_handler.get_char_info_max_hp(summon_ci)
	
	Globals.record_event("summon", {
	 	"summoner_uid": summoner.get_uniq_id(),
	 	"uid": summon_ci.get_uniq_id(),
	 	"name": just_name,
	 	"cell": cell_id,
	 	"hp": int(servant_node.hp),
	 	"can_play": servant_node.can_be_played
	 })
	
	var sync_data: Dictionary = servant_node.collect_all_data_for_sync()
	sync_data["servant_node.position"] = servant_position
	rpc("load_servant_rpc", sync_data)
	game_field.broadcast_cell_id_to_char_infos()
	broadcast_unit_state(summon_ci)
	gui.rpc("add_battle_log_rpc", "%s summoned %s on cell %d (HP: %d)" % [summoner.servant_name, just_name, cell_id, int(servant_node.hp)])
	return summon_ci

@rpc("authority", "call_local", "reliable")
func set_unit_visibility_rpc(char_info_dic: Dictionary, is_visible: bool) -> void:
	var ci: CharInfo = CharInfo.from_dictionary(char_info_dic)
	if ci != null and ci.is_valid():
		ci.get_node().visible = is_visible
		gui.refresh_hud()

@rpc("authority", "call_local", "reliable")
func play_unit_feedback_rpc(char_info_dic: Dictionary, text: Variant, text_color: Color, flash_color: Color) -> void:
	if Globals.fast_sim:
		return
	var ci: CharInfo = CharInfo.from_dictionary(char_info_dic)
	if ci != null and ci.is_valid():
		ci.get_node().play_floating_feedback(Loc.resolve(text), text_color, flash_color)

@rpc("any_peer", "call_local", "reliable")
func request_flip_sprite_rpc(char_info_dic: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var ci: CharInfo = CharInfo.from_dictionary(char_info_dic)
	if ci == null or not ci.is_valid():
		return
	if multiplayer.get_remote_sender_id() != ci.peer_id:
		return
	rpc("flip_char_info_sprite_rpc", char_info_dic)

@rpc("authority", "call_local", "reliable")
func flip_char_info_sprite_rpc(char_info_dic: Dictionary) -> void:
	var ci: CharInfo = CharInfo.from_dictionary(char_info_dic)
	if ci != null and ci.is_valid():
		var spr = ci.get_node().servant_sprite_3d
		if is_instance_valid(spr):
			spr.flip_h = not spr.flip_h

func collect_players_state_for_reconnect() -> Dictionary:
	var players_data: Dictionary = {}
	for pu_id in Globals.pu_id_player_info.keys():
		var p_info: PeerInfo = Globals.pu_id_player_info[pu_id]
		var units_list: Array = []
		for unit_id in p_info.units.keys():
			var node = p_info.units[unit_id]
			if not is_instance_valid(node):
				continue
			var sync_data: Dictionary = node.collect_all_data_for_sync()
			sync_data["servant_node.position"] = node.position
			units_list.append({
				"sync_data": sync_data,
				"runtime_state": node.collect_runtime_state_for_sync(),
				"phantasms": node.phantasms.duplicate(true) if node.phantasms != null else {},
				"flip_h": node.servant_sprite_3d.flip_h if is_instance_valid(node.servant_sprite_3d) else false,
				"visible": node.visible,
				"rotation_z": node.rotation_degrees.z
			})
		players_data[pu_id] = {
			"command_spells": p_info.command_spells,
			"action_points": p_info.action_points,
			"active_unit_id": p_info.active_unit_id,
			"territory_color": p_info.territory_color,
			"is_bot": p_info.is_bot,
			"units": units_list,
			"max_command_spells": p_info.max_command_spells,
			"bot_difficulty": p_info.bot_difficulty,
			"nickname": p_info.nickname,
		}
		
	var serialized_cells: Dictionary = {}
	for cell_id in game_field.cell_id_to_char_infos.keys():
		serialized_cells[cell_id] = []
		for ci: CharInfo in game_field.cell_id_to_char_infos[cell_id]:
			serialized_cells[cell_id].append(ci.to_dictionary())
			
	return {
		"players": players_data,
		"cell_id_to_char_infos": serialized_cells,
		"relations": teams_handler.relations.duplicate(true)
	}

func apply_players_state_from_reconnect(state: Dictionary) -> void:
	for old_node in get_tree().get_nodes_in_group("servants_nodes"):
		if old_node.get_parent() != null:
			old_node.get_parent().remove_child(old_node)
		old_node.queue_free()
	Globals.pu_id_player_info.clear()
	
	var players_data: Dictionary = state.get("players", {})
	for pu_id in players_data.keys():
		var p_data: Dictionary = players_data[pu_id]
		var p_info := PeerInfo.new(-1, bool(p_data.get("is_bot", false)))
		p_info.command_spells = int(p_data.get("command_spells", 3))
		p_info.action_points = int(p_data.get("action_points", 0))
		p_info.active_unit_id = int(p_data.get("active_unit_id", 0))
		p_info.territory_color = p_data.get("territory_color", Color.CORNFLOWER_BLUE)
		p_info.max_command_spells = int(p_data.get("max_command_spells", 3))
		p_info.bot_difficulty = str(p_data.get("bot_difficulty", "Normal"))
		p_info.nickname = str(p_data.get("nickname", "Player"))
		p_info.units = {}
		Globals.pu_id_player_info[pu_id] = p_info
		
		for u_entry in p_data.get("units", []):
			load_servant_rpc(u_entry["sync_data"])
			var ci := CharInfo.from_dictionary(u_entry["sync_data"]["CharInfoDic"])
			if ci != null and ci.is_valid():
				var node = ci.get_node()
				var rt_state: Dictionary = u_entry["runtime_state"].duplicate(true)
				if u_entry.has("phantasms"):
					rt_state["phantasms"] = u_entry["phantasms"].duplicate(true)
				node.apply_runtime_state_from_sync(rt_state)
				node.visible = bool(u_entry.get("visible", true))
				node.rotation_degrees.z = float(u_entry.get("rotation_z", 0.0))
				if is_instance_valid(node.servant_sprite_3d):
					node.servant_sprite_3d.flip_h = bool(u_entry.get("flip_h", false))
					
	game_field.rpc_sync_cell_id_to_char_infos(state.get("cell_id_to_char_infos", {}))
	teams_handler.sync_relations_rpc(state.get("relations", {}))

func get_active_taunting_enemies(char_info: CharInfo) -> Array[CharInfo]:
	var taunters: Array[CharInfo] = []
	if char_info == null or not char_info.is_valid() or char_info.get_node().total_dead:
		return taunters
	var my_cell: int = game_field.get_current_cell_id_for_char_info(char_info)
	if my_cell == -1:
		return taunters
		
	for enemy: CharInfo in get_enemies_char_infos(char_info):
		if not enemy.is_valid() or enemy.get_node().total_dead:
			continue
		var tf_buff: Dictionary = buffs_handler.char_info_has_active_buff(enemy, "Target Focus", char_info)
		if tf_buff.is_empty():
			tf_buff = buffs_handler.char_info_has_active_buff(enemy, "Taunt", char_info)
		if tf_buff.is_empty():
			continue
		var enemy_cell: int = game_field.get_current_cell_id_for_char_info(enemy)
		if enemy_cell == -1:
			continue
		var tf_range: int = int(tf_buff.get("Range", 999))
		var dist: int = game_field.get_shortest_distance(my_cell, enemy_cell)
		if dist >= 0 and dist <= tf_range:
			taunters.append(enemy)
	return taunters

func get_active_taunt_targets_for_attacker(attacker: CharInfo, candidate_targets: Array) -> Array[CharInfo]:
	var all_valid: Array[CharInfo] = []
	for item in candidate_targets:
		var ci: CharInfo = item
		if ci != null and ci.is_valid() and not ci.get_node().total_dead:
			all_valid.append(ci)
			
	var taunters: Array[CharInfo] = get_active_taunting_enemies(attacker)
	if taunters.is_empty():
		return all_valid
		
	# 1. Если хотя бы один провокатор уже в радиусе атаки — бить можно ТОЛЬКО провокаторов
	var taunters_in_range: Array[CharInfo] = []
	for ci in all_valid:
		for t in taunters:
			if ci.equals(t):
				taunters_in_range.append(ci)
				break
	if not taunters_in_range.is_empty():
		return taunters_in_range
		
	# 2. Провокатор вне радиуса атаки — разрешаем бить ТОЛЬКО врагов, перекрывающих кратчайший путь к нему
	var atk_cell: int = game_field.get_current_cell_id_for_char_info(attacker)
	var enemies_pu_ids: Array = teams_handler.get_enemies_pu_ids(attacker.pu_id)
	var path_blockers: Array[CharInfo] = []
	
	for ci in all_valid:
		if not (ci.pu_id in enemies_pu_ids):
			continue
		var blocker_cell: int = game_field.get_current_cell_id_for_char_info(ci)
		if blocker_cell == -1:
			continue
		var d_to_blocker: int = game_field.get_shortest_distance(atk_cell, blocker_cell)
		if d_to_blocker <= 0:
			continue
		for t in taunters:
			var t_cell: int = game_field.get_current_cell_id_for_char_info(t)
			var d_total: int = game_field.get_shortest_distance(atk_cell, t_cell)
			var d_blocker_to_t: int = game_field.get_shortest_distance(blocker_cell, t_cell)
			if d_total > 0 and d_blocker_to_t >= 0 and (d_to_blocker + d_blocker_to_t == d_total):
				path_blockers.append(ci)
				break
				
	return path_blockers

func get_taunt_allowed_move_cells(char_info: CharInfo, available_cells: Array[int]) -> Array[int]:
	var taunters: Array[CharInfo] = get_active_taunting_enemies(char_info)
	if taunters.is_empty() or available_cells.is_empty():
		return available_cells
		
	var cur_cell: int = game_field.get_current_cell_id_for_char_info(char_info)
	if cur_cell == -1:
		return available_cells
		
	# Проход 1: клетки, строго сокращающие кратчайший путь по графу к провокатору
	var closer_topo: Array[int] = []
	for cell_id in available_cells:
		for t in taunters:
			var t_cell: int = game_field.get_current_cell_id_for_char_info(t)
			var cur_d: int = game_field.get_shortest_distance(cur_cell, t_cell)
			var next_d: int = game_field.get_shortest_distance(cell_id, t_cell)
			if cur_d > 1 and next_d >= 0 and next_d < cur_d:
				closer_topo.append(cell_id)
				break
	if not closer_topo.is_empty():
		return closer_topo
		
	# Проход 2: если кратчайший путь занят фигурами, разрешаем обход по свободному кратчайшему пути
	var closer_detour: Array[int] = []
	for cell_id in available_cells:
		for t in taunters:
			var t_cell: int = game_field.get_current_cell_id_for_char_info(t)
			var cur_d: int = game_field.get_shortest_distance_avoiding_units(cur_cell, t_cell)
			var next_d: int = game_field.get_shortest_distance_avoiding_units(cell_id, t_cell)
			if cur_d > 1 and next_d >= 0 and next_d < cur_d:
				closer_detour.append(cell_id)
				break
	return closer_detour

func can_char_info_end_turn_under_taunt(char_info: CharInfo) -> Dictionary:
	var taunters: Array[CharInfo] = get_active_taunting_enemies(char_info)
	if taunters.is_empty():
		return {"allowed": true, "reason": ""}
	if turns_handler.get_action_points(char_info.pu_id) <= 0:
		return {"allowed": true, "reason": ""}
		
	# Проверяем, может ли игрок сделать шаг ближе к провокатору
	if turns_handler.can_char_info_move(char_info):
		var raw_moves: Array[int] = game_field.get_cells_ids_available_to_move_to_for_char_info(char_info)
		if not get_taunt_allowed_move_cells(char_info, raw_moves).is_empty():
			return {
				"allowed": false,
				"reason": Loc.t("MSG_TAUNT_MUST_ACT", {"target": taunters[0].servant_name})
			}
			
	# Проверяем, может ли игрок атаковать провокатора или блокирующего врага (физ. или маг. атакой)
	if turns_handler.can_char_info_attack(char_info):
		var max_hits_buff: Dictionary = buffs_handler.char_info_has_active_buff(char_info, "Maximum Hits Per Turn")
		var hits_ok: bool = max_hits_buff.is_empty() or (char_info.get_node().game_stats.get("attacked_this_turn", 0) < int(max_hits_buff.get("Power", 1)))
		if hits_ok:
			var ranges_to_check: Array[int] = [stats_handler.get_char_info_attack_range(char_info)]
			if stats_handler.can_char_info_use_magic_attack(char_info):
				ranges_to_check.append(3)
			for r in ranges_to_check:
				var cells: Array = game_field.get_cells_ids_with_enemies_available_to_attack_for_char_info_in_range(char_info, r)
				var cands: Array = []
				for cid in cells:
					for ci: CharInfo in game_field.cell_id_to_char_infos[cid]:
						if can_char_info_attack_char_info(char_info, ci):
							cands.append(ci)
				if not get_active_taunt_targets_for_attacker(char_info, cands).is_empty():
					return {
						"allowed": false,
						"reason": Loc.t("MSG_TAUNT_MUST_ATTACK", {"target": taunters[0].servant_name})
					}
					
	# Если ни подойти, ни ударить невозможно — разрешаем завершить ход (защита от софтлока)
	return {"allowed": true, "reason": ""}

func change_command_spells(pu_id: String, delta: int, allow_overcap: bool = false) -> void:
	if not multiplayer.is_server() or not Globals.pu_id_player_info.has(pu_id):
		return
	var peer_info: PeerInfo = Globals.pu_id_player_info[pu_id]
	var new_val: int = peer_info.command_spells + delta
	if not allow_overcap and delta > 0:
		new_val = min(peer_info.max_command_spells, new_val)
	peer_info.command_spells = max(0, new_val)
	rpc("sync_command_spells_rpc", pu_id, peer_info.command_spells)

@rpc("any_peer", "call_remote", "reliable")
func request_servant_script_rpc(rel_script_path: String) -> void:
	if not multiplayer.is_server() or not _is_safe_servant_rel_path(rel_script_path, "gd"):
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var full_path: String = Globals.user_folder + "/servants/" + rel_script_path
	var source: String = ""
	if FileAccess.file_exists(full_path):
		source = FileAccess.get_file_as_string(full_path)
	elif ResourceLoader.exists(full_path):
		var s = load(full_path)
		if s is GDScript:
			source = s.source_code
	rpc_id(sender_id, "receive_servant_script_rpc", rel_script_path, source)

@rpc("authority", "call_remote", "reliable")
func receive_servant_script_rpc(rel_script_path: String, source: String) -> void:
	remote_script_received.emit(rel_script_path, source)

@rpc("any_peer", "call_remote", "reliable")
func request_servant_image_rpc(rel_image_path: String) -> void:
	if not multiplayer.is_server() or not _is_safe_servant_rel_path(rel_image_path, "png"):
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var full_path: String = Globals.user_folder + "/servants/" + rel_image_path
	var png_bytes := PackedByteArray()
	if FileAccess.file_exists(full_path):
		png_bytes = FileAccess.get_file_as_bytes(full_path)
	elif ResourceLoader.exists(full_path):
		var res = load(full_path)
		var img: Image = res.get_image() if res is Texture2D else (res as Image)
		if img != null:
			png_bytes = img.save_png_to_buffer()
	rpc_id(sender_id, "receive_servant_image_rpc", rel_image_path, png_bytes)

@rpc("authority", "call_remote", "reliable")
func receive_servant_image_rpc(rel_image_path: String, png_bytes: PackedByteArray) -> void:
	remote_image_received.emit(rel_image_path, png_bytes)

func set_active_turn_visual(active_char: CharInfo) -> void:
	if Globals.fast_sim:
		return
	for ci: CharInfo in get_all_char_infos():
		if not ci.is_valid():
			continue
		var node = ci.get_node()
		var is_active: bool = (active_char != null and ci.equals(active_char))
		var is_mine: bool = (ci.pu_id == Globals.self_pu_id)
		node.set_active_turn_highlight(is_active, is_mine)


@rpc("any_peer", "call_local", "reliable")
func request_surrender_rpc() -> void:
	if not multiplayer.is_server() or not Globals.is_game_started or turns_handler.is_game_over:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if not Globals.peer_id_to_pu_id.has(sender_id):
		return
	var puid: String = str(Globals.peer_id_to_pu_id[sender_id])
	if not Globals.pu_id_player_info.has(puid) or check_if_all_pu_id_units_dead(puid):
		return
	var nick: String = Globals.pu_id_player_info[puid].nickname
	gui.rpc("add_battle_log_rpc", "%s surrendered!" % nick)
	for unit_id in Globals.pu_id_player_info[puid].units.keys().duplicate():
		var ci := CharInfo.new(puid, int(unit_id))
		if ci.is_valid() and not ci.get_node().total_dead:
			damage_calculation.handle_unit_death(ci, null, true)
	if not turns_handler.is_game_over:
		if fsm.active_input_request != null and fsm.active_input_request.target_char.pu_id == puid:
			fsm.host_force_skip()
		elif fsm.active_pu_id_turn == puid and fsm.active_char_info_turn != null:
			turns_handler.finish_unit_turn(fsm.active_char_info_turn)

extends Control

const SUN_ICON = preload("res://images/sun.png")
const MOON_ICON = preload("res://images/moon.png")

@onready var char_info_gui: Control = %char_info_gui
@onready var day_night_texture_rect: TextureRect = %day_night_TextureRect
@onready var round_label: Label = %round_Label
@onready var ap_label: Label = %ap_Label
@onready var active_turn_label: Label = %active_turn_Label
@onready var state_label: Label = %state_Label
@onready var players_buttons_v_box_container: VBoxContainer = %players_buttons_VBoxContainer

@onready var servant_info_panel_container: PanelContainer = %servant_info_PanelContainer
@onready var inspector_portrait: TextureRect = %inspector_portrait_TextureRect
@onready var inspector_stats_text_edit: TextEdit = %inspector_stats_TextEdit
@onready var inspector_details_text_edit: TextEdit = %inspector_details_TextEdit

@onready var battle_log_panel_container: PanelContainer = %battle_log_PanelContainer
@onready var battle_log_text_edit: TextEdit = %battle_log_TextEdit

@onready var show_buffs_advanced_check_button: CheckButton = %show_buffs_advanced_CheckButton

@onready var prev_roll_base_label: Label = %prev_roll_base_Label
@onready var prev_roll_crit_label: Label = %prev_roll_crit_Label
@onready var prev_roll_def_label: Label = %prev_roll_def_Label

@onready var command_spells_texture_button: TextureButton = %command_spells_TextureButton
@onready var command_spells_fallback_label: Label = %command_spells_fallback_Label

var self_command_spell_type: String = ""
var _command_spell_textures: Dictionary = {} # 1..3 -> Texture2D

var gui: CanvasLayer
var players_handler: Node3D
var inspected_char_info: CharInfo = null

var active_turn_char_name: String = "-"
var active_turn_pu_id: String = ""
var active_turn_ap: int = 0

func setup(_gui: CanvasLayer, _players_handler: Node3D) -> void:
	gui = _gui
	players_handler = _players_handler
	visible = false
	_init_random_command_spell_set()

func set_active_turn_info(char_info: CharInfo, ap: int) -> void:
	if char_info != null and char_info.is_valid():
		active_turn_char_name = char_info.servant_name
		active_turn_pu_id = char_info.pu_id
	else:
		active_turn_char_name = "-"
		active_turn_pu_id = ""
	active_turn_ap = ap
	refresh_all()

func set_active_turn_ap(pu_id: String, ap: int) -> void:
	if pu_id == active_turn_pu_id:
		active_turn_ap = ap
	refresh_all()

func update_state_text(state_text: String) -> void:
	state_label.text = state_text

func add_log_message(message: Variant) -> void:
	battle_log_text_edit.text += Loc.resolve(message) + "\n"
	battle_log_text_edit.scroll_vertical = battle_log_text_edit.get_line_count()

func toggle_log() -> void:
	battle_log_panel_container.visible = not battle_log_panel_container.visible

func refresh_all() -> void:
	if not Globals.is_game_started:
		return
	visible = true
	
	round_label.text = Loc.resolve(Loc.t("HUD_TURN_TIME", {"round": Globals.current_round, "time": Globals.current_time_of_day}))
	day_night_texture_rect.texture = SUN_ICON if Globals.current_time_of_day == "Day" else MOON_ICON
	ap_label.text = Loc.resolve(Loc.t("HUD_AP", {"ap": Globals.self_action_points}))
	active_turn_label.text = Loc.resolve(Loc.t("HUD_ACTIVE_TURN", {"name": active_turn_char_name, "ap": active_turn_ap}))
	
	char_info_gui.update_for_char_info(Globals.current_self_char_info, players_handler.stats_handler)
	_refresh_players_buttons()
	_update_command_spells_button()
	
	if servant_info_panel_container.visible and inspected_char_info != null and inspected_char_info.is_valid():
		_fill_inspector(inspected_char_info)

func _refresh_players_buttons() -> void:
	for child in players_buttons_v_box_container.get_children():
		players_buttons_v_box_container.remove_child(child)
		child.queue_free()
		
	for char_info: CharInfo in players_handler.get_all_char_infos():
		if not char_info.is_valid():
			continue
		var node = char_info.get_node()
		var max_hp: int = players_handler.stats_handler.get_char_info_max_hp(char_info)
		var dead_tag: String = (" " + Loc.resolve("HUD_DEAD_TAG")) if node.total_dead else ""
		var btn := Button.new()
		btn.text = "%s%s (%d/%d HP, %d NP)" % [_format_char_display_name(char_info), dead_tag, int(node.hp), max_hp, int(node.phantasm_charge)]
		btn.pressed.connect(_on_player_button_pressed.bind(char_info.to_dictionary()))
		players_buttons_v_box_container.add_child(btn)

func _on_player_button_pressed(char_info_dic: Dictionary) -> void:
	if not gui.can_open_free_gui_window():
		return
	var ci: CharInfo = CharInfo.from_dictionary(char_info_dic)
	if ci == null or not ci.is_valid():
		return
	var same_char: bool = servant_info_panel_container.visible and inspected_char_info != null and inspected_char_info.equals(ci)
	if same_char:
		gui.hide_all_gui_windows("all")
		inspected_char_info = null
		return
	inspected_char_info = ci
	_fill_inspector(ci)
	if not servant_info_panel_container.visible:
		gui.hide_all_gui_windows("servant_info")

func _on_show_buffs_advanced_check_button_toggled(_toggled_on: bool) -> void:
	if inspected_char_info != null and inspected_char_info.is_valid():
		_fill_inspector(inspected_char_info)

func _fill_inspector(char_info: CharInfo) -> void:
	var node = char_info.get_node()
	var tex: Texture2D = char_info.get_texture()
	if tex != null:
		inspector_portrait.texture = tex
		
	var stats = players_handler.stats_handler
	var max_hp: int = stats.get_char_info_max_hp(char_info)
	var m_rank: String = str(node.magic.get("Rank", "-")) if typeof(node.magic) == TYPE_DICTIONARY else "-"
	var dead_str: String = (" " + Loc.resolve("HUD_DEAD_TAG")) if node.total_dead else ""
	inspector_stats_text_edit.text = Loc.resolve(Loc.t("INSPECTOR_STATS", {
		"name": node.name, "dead": dead_str,
		"hp": int(node.hp), "max_hp": max_hp, "np": int(node.phantasm_charge),
		"class": stats.get_char_info_class(char_info), "gender": stats.get_char_info_gender(char_info), "ideology": str(node.ideology),
		"str": stats.get_char_info_strength(char_info), "atk": stats.get_char_info_attack_power(char_info), "range": stats.get_char_info_attack_range(char_info),
		"agi": stats.get_char_info_agility_rank(char_info), "end": stats.get_char_info_endurance(char_info), "luck": stats.get_char_info_luck(char_info),
		"mag_rank": m_rank, "mag_pow": stats.get_char_info_magical_attack(char_info), "mag_res": stats.get_char_info_magical_defence(char_info)
	}))
	
	var advanced: bool = show_buffs_advanced_check_button.button_pressed
	var buffs_str := ""
	for buff in node.buffs:
		if advanced or typeof(buff) != TYPE_DICTIONARY:
			buffs_str += "\t" + str(buff) + "\n"
		else:
			var b_name: String = Loc.resolve(str(buff.get("Display Name", buff.get("Name", "Buff"))))
			buffs_str += "\t" + b_name
			if buff.has("Power"):
				buffs_str += " " + Loc.resolve(Loc.t("INSPECTOR_BUFF_LVL", {"power": str(buff["Power"])}))
			if buff.has("Duration"):
				buffs_str += " " + Loc.resolve(Loc.t("INSPECTOR_BUFF_TURNS", {"turns": str(buff["Duration"])}))
			buffs_str += "\n"
			
	var skills_str := ""
	if node.skills != null:
		for key in node.skills.keys():
			skills_str += "\t%s: %s\n" % [Loc.resolve(str(key)), gui.get_item_description(node.skills[key])]
			
	var counters_str := ""
	if not node.counters.is_empty():
		counters_str = Loc.resolve("INSPECTOR_COUNTERS_HEADER") + "\n"
		for c_key in node.counters.keys():
			counters_str += "\t%s: %d\n" % [Loc.resolve(str(c_key)), int(node.counters[c_key])]
		counters_str += "\n"
		
	inspector_details_text_edit.text = "%s%s\n%s\n%s\n%s" % [
		counters_str,
		Loc.resolve("INSPECTOR_BUFFS_HEADER"), buffs_str,
		Loc.resolve("INSPECTOR_SKILLS_HEADER"), skills_str
	]

func update_previous_roll(dice_result: Dictionary) -> void:
	prev_roll_base_label.text = Loc.resolve(Loc.t("HUD_PREV_BASE", {"value": str(dice_result.get("main_dice", "-"))}))
	prev_roll_crit_label.text = Loc.resolve(Loc.t("HUD_PREV_CRIT", {"value": str(dice_result.get("crit_dice", "-"))}))
	prev_roll_def_label.text = Loc.resolve(Loc.t("HUD_PREV_DEF", {"value": str(dice_result.get("defence_dice", "-"))}))

func _on_inspector_close_button_pressed() -> void:
	servant_info_panel_container.visible = false
	inspected_char_info = null

func _init_random_command_spell_set() -> void:
	var cs_dir_path: String = Globals.user_folder + "/command_spells/"
	var dir := DirAccess.open(cs_dir_path)
	if dir == null:
		dir = DirAccess.open("res://command_spells/")
		cs_dir_path = "res://command_spells/"
	if dir == null:
		return
		
	var types: Array[String] = []
	for file_name in dir.get_files():
		var clean_name: String = file_name.trim_suffix(".import")
		if clean_name.ends_with(" 3.png"):
			var cs_type: String = clean_name.substr(0, clean_name.find(" 3.png"))
			if not (cs_type in types):
				types.append(cs_type)
				
	if types.is_empty():
		return
		
	var cs_rng := RandomNumberGenerator.new()
	cs_rng.randomize()
	self_command_spell_type = types[cs_rng.randi_range(0, types.size() - 1)]
	for count in [1, 2, 3]:
		var full_path: String = "%s%s %d.png" % [cs_dir_path, self_command_spell_type, count]
		if full_path.begins_with("res://") and ResourceLoader.exists(full_path):
			_command_spell_textures[count] = load(full_path)
		elif FileAccess.file_exists(full_path):
			var img: Image = Image.load_from_file(full_path)
			if img != null:
				_command_spell_textures[count] = ImageTexture.create_from_image(img)

func _update_command_spells_button() -> void:
	var cs_count: int = 3
	if Globals.pu_id_player_info.has(Globals.self_pu_id):
		cs_count = max(0, Globals.pu_id_player_info[Globals.self_pu_id].command_spells)
		
	if not _command_spell_textures.is_empty():
		var tex_idx: int = clamp(cs_count, 0, 3)
		if tex_idx > 0 and _command_spell_textures.has(tex_idx):
			command_spells_texture_button.texture_normal = _command_spell_textures[tex_idx]
			command_spells_texture_button.modulate = Color.WHITE
		else:
			command_spells_texture_button.texture_normal = _command_spell_textures.get(1, null)
			command_spells_texture_button.modulate = Color(1.0, 1.0, 1.0, 0.2)
		# Если КЗ больше 3 (оверкап от краж) — показываем реальное число поверх иконки
		command_spells_fallback_label.visible = (cs_count > 3)
		if cs_count > 3:
			command_spells_fallback_label.text = "CS: %d" % cs_count
	else:
		# Заглушка, пока папка command_spells/ не скопирована в проект
		command_spells_fallback_label.visible = true
		command_spells_fallback_label.text = "CS: %d" % cs_count
		command_spells_texture_button.modulate = Color.WHITE if cs_count > 0 else Color(0.5, 0.5, 0.5, 0.6)

func _on_teams_button_pressed() -> void:
	if not Globals.is_my_turn:
		if not gui.can_open_free_gui_window():
			return
		gui.hide_all_gui_windows("all")
		inspector_portrait.texture = null
		inspector_stats_text_edit.text = Loc.resolve("DIPLO_READONLY_HEADER")
		inspector_details_text_edit.text = players_handler.teams_handler._format_relations_summary(Globals.self_pu_id)
		inspected_char_info = null
		servant_info_panel_container.visible = true
		return
	if gui.is_choice_menu_open("teams"):
		gui.cancel_active_cancellable_request()
		return
	if not gui.can_open_free_gui_window():
		return
	NetworkManager.send_action("Teams Menu Requested")

func _on_command_spells_button_pressed() -> void:
	if gui.is_choice_menu_open("command_spells"):
		gui.cancel_active_cancellable_request()
		return
	if not gui.can_open_free_gui_window(): return
	NetworkManager.send_action("Command Spell Menu Requested")

func _on_flip_sprite_button_pressed() -> void:
	if Globals.current_self_char_info != null and Globals.current_self_char_info.is_valid():
		players_handler.rpc_id(1, "request_flip_sprite_rpc", Globals.current_self_char_info.to_dictionary())


func _format_char_display_name(char_info: CharInfo) -> String:
	var node = char_info.get_node()
	var base_name: String = node.name if is_instance_valid(node) else char_info.servant_name
	var owner_nick: String = char_info.pu_id.substr(0, 6)
	if Globals.pu_id_player_info.has(char_info.pu_id) and Globals.pu_id_player_info[char_info.pu_id].nickname != "":
		owner_nick = Globals.pu_id_player_info[char_info.pu_id].nickname
		
	var rel_key: String = "HUD_TAG_ENEMY"
	if char_info.pu_id == Globals.self_pu_id:
		rel_key = "HUD_TAG_YOU"
	elif is_instance_valid(players_handler) and is_instance_valid(players_handler.teams_handler):
		var my_rel: Dictionary = players_handler.teams_handler.get_full_relations().get(Globals.self_pu_id, {})
		if char_info.pu_id in my_rel.get("allies", []):
			rel_key = "HUD_TAG_ALLY"
		elif char_info.pu_id in my_rel.get("neutral", []):
			rel_key = "HUD_TAG_NEUTRAL"
	return "%s (%s) %s" % [base_name, owner_nick, Loc.resolve(rel_key)]

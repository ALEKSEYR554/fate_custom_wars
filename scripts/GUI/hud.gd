extends Control

const SUN_ICON = preload("res://images/sun.png")
const MOON_ICON = preload("res://images/moon.png")
const DICE_CONTROL_SCENE = preload("res://scenes/dice_control.tscn")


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

@onready var left_bottom_tools_vbox: VBoxContainer = $left_bottom_tools_VBoxContainer
@onready var inspector_buttons_hbox: HBoxContainer = $servant_info_PanelContainer/VBoxContainer/inspector_buttons_HBoxContainer

var self_command_spell_type: String = ""
var _command_spell_textures: Dictionary = {} # 1..3 -> Texture2D

var gui: CanvasLayer
var players_handler: Node3D
var inspected_char_info: CharInfo = null

var active_turn_char_name: String = "-"
var active_turn_pu_id: String = ""
var active_turn_ap: int = 0

var _your_turn_panel: PanelContainer
var _your_turn_label: Label
var _was_my_turn: bool = false

var _combat_alert_panel: PanelContainer
var _combat_alert_label: Label
var _combat_alert_tween: Tween = null

var _dice_tray_vbox: VBoxContainer
var _cam_unlock_btn: Button
var _cam_self_btn: Button
var _inspector_cam_btn: Button


# Заменить объявления полей _your_turn_* / _cam_* на:
var _turn_badge_panel: PanelContainer
var _turn_badge_label: Label

var _mode_25d_btn: Button




func setup(_gui: CanvasLayer, _players_handler: Node3D) -> void:
	gui = _gui
	players_handler = _players_handler
	visible = false
	_init_random_command_spell_set()
	_init_extra_hud_widgets()
	call_deferred("_connect_camera_signals")

func _connect_camera_signals() -> void:
	if is_instance_valid(gui) and is_instance_valid(gui.camera_3d):
		if not gui.camera_3d.target_lock_changed.is_connected(_on_camera_lock_changed):
			gui.camera_3d.target_lock_changed.connect(_on_camera_lock_changed)

func _init_extra_hud_widgets() -> void:
	# 1. Строгий бейдж хода рядом с кнопкой "ДЕЙСТВИЕ" внутри middle_up_HBoxContainer
	var middle_hbox: HBoxContainer = gui.get_node_or_null("middle_up_HBoxContainer")
	_turn_badge_panel = PanelContainer.new()
	_turn_badge_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var badge_style := StyleBoxFlat.new()
	badge_style.bg_color = Color(0.11, 0.12, 0.15, 0.92)
	badge_style.border_color = Color(0.32, 0.36, 0.42, 1.0)
	badge_style.set_border_width_all(1)
	badge_style.set_corner_radius_all(4)
	badge_style.content_margin_left = 10
	badge_style.content_margin_right = 10
	badge_style.content_margin_top = 4
	badge_style.content_margin_bottom = 4
	_turn_badge_panel.add_theme_stylebox_override("panel", badge_style)
	_turn_badge_label = Label.new()
	_turn_badge_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_turn_badge_label.add_theme_font_size_override("font_size", 14)
	_turn_badge_panel.add_child(_turn_badge_label)
	if is_instance_valid(middle_hbox):
		middle_hbox.add_theme_constant_override("separation", 8)
		middle_hbox.add_child(_turn_badge_panel)
	else:
		add_child(_turn_badge_panel)

	# 2. Строгое боевое оповещение (под info_PanelContainer)
	_combat_alert_panel = PanelContainer.new()
	_combat_alert_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combat_alert_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_combat_alert_panel.position = Vector2(-220, 108)
	_combat_alert_panel.custom_minimum_size = Vector2(440, 0)
	var ca_style := StyleBoxFlat.new()
	ca_style.bg_color = Color(0.09, 0.11, 0.15, 0.94)
	ca_style.border_color = Color(0.35, 0.72, 0.85, 0.95)
	ca_style.set_border_width_all(1)
	ca_style.set_corner_radius_all(4)
	ca_style.set_content_margin_all(6)
	_combat_alert_panel.add_theme_stylebox_override("panel", ca_style)
	_combat_alert_label = Label.new()
	_combat_alert_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_combat_alert_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_combat_alert_label.add_theme_font_size_override("font_size", 15)
	_combat_alert_panel.add_child(_combat_alert_label)
	_combat_alert_panel.visible = false
	add_child(_combat_alert_panel)

	# 3. Общий неблокирующий трей кубиков (Owlbear Rodeo style)
	_dice_tray_vbox = VBoxContainer.new()
	_dice_tray_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dice_tray_vbox.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_dice_tray_vbox.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_dice_tray_vbox.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_dice_tray_vbox.offset_left = -190
	_dice_tray_vbox.offset_right = 190
	_dice_tray_vbox.offset_top = -170
	_dice_tray_vbox.offset_bottom = -14
	_dice_tray_vbox.add_theme_constant_override("separation", 6)
	add_child(_dice_tray_vbox)

	# 4. Переключатель 2.5D и кнопка открепления камеры (видна только при фиксации)
	_mode_25d_btn = Button.new()
	_mode_25d_btn.toggle_mode = true
	_mode_25d_btn.button_pressed = Globals.is_25d_mode
	_mode_25d_btn.text = "2.5D: ON" if Globals.is_25d_mode else "2.5D: OFF"
	_mode_25d_btn.toggled.connect(func(on: bool):
		Globals.set_25d_mode(on)
		_mode_25d_btn.text = "2.5D: ON" if on else "2.5D: OFF"
	)
	left_bottom_tools_vbox.add_child(_mode_25d_btn)
	left_bottom_tools_vbox.move_child(_mode_25d_btn, 1)

	_cam_unlock_btn = Button.new()
	_cam_unlock_btn.text = "HUD_CAM_UNLOCK"
	_cam_unlock_btn.visible = false
	_cam_unlock_btn.pressed.connect(func():
		if is_instance_valid(gui) and is_instance_valid(gui.camera_3d):
			gui.camera_3d.unlock_target()
	)
	left_bottom_tools_vbox.add_child(_cam_unlock_btn)
	left_bottom_tools_vbox.move_child(_cam_unlock_btn, 2)

	_inspector_cam_btn = Button.new()
	_inspector_cam_btn.text = "INSPECTOR_CAM_FOCUS"
	_inspector_cam_btn.pressed.connect(func():
		if inspected_char_info != null and inspected_char_info.is_valid():
			_toggle_camera_lock(inspected_char_info.get_node())
	)
	inspector_buttons_hbox.add_child(_inspector_cam_btn)
	
	if is_instance_valid(gui) and is_instance_valid(gui.right_botton_vbox):
		if not gui.right_botton_vbox.resized.is_connected(_update_battle_log_bounds):
			gui.right_botton_vbox.resized.connect(_update_battle_log_bounds)
	call_deferred("_update_battle_log_bounds")

func _update_battle_log_bounds() -> void:
	if not is_instance_valid(battle_log_panel_container) or not is_instance_valid(gui) or not is_instance_valid(gui.right_botton_vbox):
		return
	var right_w: float = max(100.0, gui.right_botton_vbox.size.x)
	var log_w: float = 270.0
	battle_log_panel_container.offset_right = -(right_w + 10.0)
	battle_log_panel_container.offset_left = -(right_w + 10.0 + log_w)

# Лог с гарантированным автоскроллом в конец, баннер ВАШ ХОД, камера и КЗ в списке/инспекторе:
func add_log_message(message: Variant) -> void:
	battle_log_text_edit.text += Loc.resolve(message) + "\n"
	call_deferred("_scroll_log_to_bottom")

func toggle_log() -> void:
	battle_log_panel_container.visible = not battle_log_panel_container.visible
	if battle_log_panel_container.visible:
		_update_battle_log_bounds()
		call_deferred("_scroll_log_to_bottom")

func _scroll_log_to_bottom() -> void:
	if not is_instance_valid(battle_log_text_edit):
		return
	var last_line: int = max(0, battle_log_text_edit.get_line_count() - 1)
	battle_log_text_edit.set_caret_line(last_line)
	var vbar: VScrollBar = battle_log_text_edit.get_v_scroll_bar()
	if is_instance_valid(vbar):
		battle_log_text_edit.scroll_vertical = vbar.max_value
	else:
		battle_log_text_edit.scroll_vertical = float(last_line + 1000)

func _toggle_camera_lock(target_node: Node3D) -> void:
	if not is_instance_valid(gui) or not is_instance_valid(gui.camera_3d) or not is_instance_valid(target_node):
		return
	if gui.camera_3d.locked_target == target_node:
		gui.camera_3d.unlock_target()
	else:
		gui.camera_3d.lock_on_node(target_node)

func _on_camera_lock_changed(target_node: Node3D) -> void:
	if is_instance_valid(_cam_unlock_btn):
		_cam_unlock_btn.visible = is_instance_valid(target_node)
	if is_instance_valid(_inspector_cam_btn) and inspected_char_info != null and inspected_char_info.is_valid():
		_inspector_cam_btn.text = "INSPECTOR_CAM_UNLOCK" if (target_node == inspected_char_info.get_node()) else "INSPECTOR_CAM_FOCUS"

func show_combat_alert(msg_payload: Variant) -> void:
	if not is_instance_valid(_combat_alert_panel):
		return
	_combat_alert_label.text = Loc.resolve(msg_payload)
	_combat_alert_panel.visible = true
	_combat_alert_panel.modulate = Color(1, 1, 1, 1)
	if _combat_alert_tween != null:
		_combat_alert_tween.kill()
	_combat_alert_tween = create_tween()
	_combat_alert_tween.tween_interval(3.0)
	_combat_alert_tween.tween_property(_combat_alert_panel, "modulate:a", 0.0, 0.5)
	_combat_alert_tween.tween_callback(func(): _combat_alert_panel.visible = false)

func show_shared_dice_roll(roller_dic: Dictionary, action_label: String, dice_result: Dictionary) -> void:
	if not is_instance_valid(_dice_tray_vbox):
		return
	while _dice_tray_vbox.get_child_count() >= 2:
		var oldest: Node = _dice_tray_vbox.get_child(0)
		_dice_tray_vbox.remove_child(oldest)
		oldest.queue_free()

	var ci: CharInfo = CharInfo.from_dictionary(roller_dic)
	var roller_name: String = ci.servant_name if (ci != null and ci.is_valid()) else "Unit"
	var main_val: int = int(dice_result.get("main_dice", 1))
	var crit_val: int = int(dice_result.get("crit_dice", 1))
	var def_val: int = int(dice_result.get("defence_dice", 1))

	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.08, 0.09, 0.13, 0.88)
	st.border_color = Color(0.45, 0.72, 1.0, 0.9)
	st.set_border_width_all(2)
	st.set_corner_radius_all(10)
	st.set_content_margin_all(8)
	card.add_theme_stylebox_override("panel", st)
	_dice_tray_vbox.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 4)
	card.add_child(vbox)

	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	header.add_theme_constant_override("separation", 6)
	vbox.add_child(header)

	if ci != null and ci.is_valid():
		var tex: Texture2D = ci.get_texture()
		if tex != null:
			var icon := TextureRect.new()
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon.custom_minimum_size = Vector2(26, 26)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.texture = tex
			header.add_child(icon)

	var title := Label.new()
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_theme_font_size_override("font_size", 14)
	title.text = "%s — %s" % [roller_name, Loc.resolve(action_label)]
	header.add_child(title)

	if action_label == "Attack" and main_val == crit_val:
		var crit_badge := Label.new()
		crit_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		crit_badge.modulate = Color(1.0, 0.3, 0.3)
		crit_badge.add_theme_font_size_override("font_size", 14)
		crit_badge.text = Loc.resolve("DICE_TRAY_CRIT")
		header.add_child(crit_badge)

	var dice_row := HBoxContainer.new()
	dice_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dice_row.alignment = BoxContainer.ALIGNMENT_CENTER
	dice_row.add_theme_constant_override("separation", 18)
	vbox.add_child(dice_row)

	var specs: Array = [
		{"name": "main_dice", "val": main_val, "active": action_label != "Defence"},
		{"name": "crit_dice", "val": crit_val, "active": action_label in ["Attack", "Evade"]},
		{"name": "defence_dice", "val": def_val, "active": action_label == "Defence"}
	]
	for sp in specs:
		var d = DICE_CONTROL_SCENE.instantiate()
		d.name = sp["name"]
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		d.custom_minimum_size = Vector2(42, 42)
		dice_row.add_child(d)
		if not sp["active"]:
			d.modulate.a = 0.32
		d.roll(sp["val"])

	var summary := Label.new()
	summary.mouse_filter = Control.MOUSE_FILTER_IGNORE
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	summary.add_theme_font_size_override("font_size", 12)
	summary.modulate = Color(0.85, 0.9, 1.0)
	summary.text = Loc.resolve(Loc.t("DICE_TRAY_SUMMARY", {"main": main_val, "crit": crit_val, "def": def_val}))
	vbox.add_child(summary)

	var tw: Tween = card.create_tween()
	tw.tween_interval(3.4)
	tw.tween_property(card, "modulate:a", 0.0, 0.55)
	tw.tween_callback(func():
		if is_instance_valid(card):
			card.queue_free()
	)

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

# Обновить refresh_all (добавить обновление баннера ВАШ ХОД):
func refresh_all() -> void:
	if not Globals.is_game_started:
		return
	visible = true
	
	round_label.text = Loc.resolve(Loc.t("HUD_TURN_TIME", {"round": Globals.current_round, "time": Globals.current_time_of_day}))
	day_night_texture_rect.texture = SUN_ICON if Globals.current_time_of_day == "Day" else MOON_ICON
	ap_label.text = Loc.resolve(Loc.t("HUD_AP", {"ap": Globals.self_action_points}))
	active_turn_label.text = Loc.resolve(Loc.t("HUD_ACTIVE_TURN", {"name": active_turn_char_name, "ap": active_turn_ap}))
	
	if is_instance_valid(_turn_badge_panel):
		var st: StyleBoxFlat = _turn_badge_panel.get_theme_stylebox("panel")
		if Globals.is_my_turn and not Globals.is_game_over:
			_turn_badge_label.text = Loc.resolve("HUD_YOUR_TURN")
			_turn_badge_label.modulate = Color(0.55, 0.95, 0.65)
			st.border_color = Color(0.35, 0.78, 0.45, 1.0)
		else:
			_turn_badge_label.text = Loc.resolve(Loc.t("HUD_WAIT_TURN", {"name": active_turn_char_name}))
			_turn_badge_label.modulate = Color(0.78, 0.8, 0.85)
			st.border_color = Color(0.32, 0.36, 0.42, 1.0)
	if is_instance_valid(_mode_25d_btn):
		_mode_25d_btn.set_pressed_no_signal(Globals.is_25d_mode)
		_mode_25d_btn.text = "2.5D: ON" if Globals.is_25d_mode else "2.5D: OFF"
	
	char_info_gui.update_for_char_info(Globals.current_self_char_info, players_handler.stats_handler)
	_refresh_players_buttons()
	_update_command_spells_button()
	
	if servant_info_panel_container.visible and inspected_char_info != null and inspected_char_info.is_valid():
		_fill_inspector(inspected_char_info)

func _refresh_players_buttons() -> void:
	for child in players_buttons_v_box_container.get_children():
		players_buttons_v_box_container.remove_child(child)
		child.queue_free()
		
	var cs_short: String = Loc.resolve("HUD_CS_SHORT")
	for char_info: CharInfo in players_handler.get_all_char_infos():
		if not char_info.is_valid():
			continue
		var node = char_info.get_node()
		var max_hp: int = players_handler.stats_handler.get_char_info_max_hp(char_info)
		var dead_tag: String = (" " + Loc.resolve("HUD_DEAD_TAG")) if node.total_dead else ""
		var is_active_turn: bool = (char_info.pu_id == active_turn_pu_id and Globals.pu_id_player_info.has(char_info.pu_id) and char_info.unit_id == Globals.pu_id_player_info[char_info.pu_id].active_unit_id)
		var turn_prefix: String = "▶ " if is_active_turn else ""
		var cs_part: String = ""
		if not node.summon_check and Globals.pu_id_player_info.has(char_info.pu_id):
			cs_part = ", %s: %d" % [cs_short, Globals.pu_id_player_info[char_info.pu_id].command_spells]
			
		var btn := Button.new()
		btn.add_theme_font_size_override("font_size", 13)
		btn.text = "%s%s%s (%d/%d HP, %d NP%s)" % [turn_prefix, _format_char_display_name(char_info), dead_tag, int(node.hp), max_hp, int(node.phantasm_charge), cs_part]
		if is_active_turn:
			btn.modulate = Color(0.65, 1.0, 0.72) if char_info.pu_id == Globals.self_pu_id else Color(1.0, 0.9, 0.55)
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
	
	var cs_count: int = Globals.pu_id_player_info[char_info.pu_id].command_spells if Globals.pu_id_player_info.has(char_info.pu_id) else 0
	if is_instance_valid(_inspector_cam_btn) and is_instance_valid(gui) and is_instance_valid(gui.camera_3d):
		_inspector_cam_btn.text = "INSPECTOR_CAM_UNLOCK" if (gui.camera_3d.locked_target == node) else "INSPECTOR_CAM_FOCUS"
	
	inspector_stats_text_edit.text = Loc.resolve(Loc.t("INSPECTOR_STATS", {
		"name": node.name,
		"dead": dead_str,
		"hp": int(node.hp),
		"max_hp": max_hp,
		"np": int(node.phantasm_charge),
		"class": stats.get_char_info_class(char_info),
		"gender": stats.get_char_info_gender(char_info),
		"ideology": str(node.ideology),
		"str": stats.get_char_info_strength(char_info),
		"atk": stats.get_char_info_attack_power(char_info),
		"range": stats.get_char_info_attack_range(char_info),
		"agi": stats.get_char_info_agility_rank(char_info),
		"end": stats.get_char_info_endurance(char_info),
		"luck": stats.get_char_info_luck(char_info),
		"mag_rank": m_rank,
		"mag_pow": stats.get_char_info_magical_attack(char_info),
		"mag_res": stats.get_char_info_magical_defence(char_info),
		"cs": cs_count,
	}))
	
	var advanced: bool = show_buffs_advanced_check_button.button_pressed
	var buffs_str := ""
	for buff in node.buffs:
		if advanced or typeof(buff) != TYPE_DICTIONARY:
			buffs_str += "\t" + str(buff) + "\n"
		else:
			var b_name: String = Loc.resolve(str(buff.get("Display Name", buff.get("Name", "Buff"))))
			buffs_str += "\t" + b_name
			if buff.has("Action") and str(buff["Action"]) != "":
				buffs_str += " (%s)" % Loc.resolve(str(buff["Action"]))
			if buff.has("Power"):
				buffs_str += " " + Loc.resolve(Loc.t("INSPECTOR_BUFF_LVL", {"power": str(buff["Power"])}))
			if buff.has("Duration"):
				buffs_str += " " + Loc.resolve(Loc.t("INSPECTOR_BUFF_TURNS", {"turns": str(buff["Duration"])}))
			buffs_str += "\n"
			
	var skills_str := ""
	if node.skills != null:
		for key in node.skills.keys():
			skills_str += "\t%s: %s\n" % [Loc.resolve(str(key)), gui.get_item_description(node.skills[key])]
			
	var phantasms_str := ""
	if node.phantasms != null and not node.phantasms.is_empty():
		for p_name in node.phantasms.keys():
			var p_data = node.phantasms[p_name]
			var p_rank: String = str(p_data.get("Rank", "")) if typeof(p_data) == TYPE_DICTIONARY else ""
			var rank_tag: String = (" [%s]" % p_rank) if p_rank != "" else ""
			phantasms_str += "\t%s%s: %s\n" % [str(p_name), rank_tag, gui.get_item_description(p_data)]
			
	var counters_str := ""
	if not node.counters.is_empty():
		counters_str = Loc.resolve("INSPECTOR_COUNTERS_HEADER") + "\n"
		for c_key in node.counters.keys():
			counters_str += "\t%s: %d\n" % [Loc.resolve(str(c_key)), int(node.counters[c_key])]
		counters_str += "\n"
		
	inspector_details_text_edit.text = "%s%s\n%s\n%s\n%s\n%s\n%s" % [
		counters_str,
		Loc.resolve("INSPECTOR_BUFFS_HEADER"), buffs_str,
		Loc.resolve("INSPECTOR_SKILLS_HEADER"), skills_str,
		Loc.resolve("INSPECTOR_PHANTASMS_HEADER"), phantasms_str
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
	if not Globals.is_my_turn:
		gui.show_info_label_with_text(Loc.t("MSG_NOT_YOUR_TURN"))
		return
	if gui.is_choice_menu_open("command_spells"):
		gui.cancel_active_cancellable_request()
		return
	if not gui.can_open_free_gui_window():
		return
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

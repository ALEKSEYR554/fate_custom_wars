extends Control

@onready var header_title_label: Label = %HeaderTitleLabel
@onready var close_button: Button = %CloseButton
@onready var profile_name_label: Label = %ProfileNameLabel
@onready var profile_texture_rect: TextureRect = %ProfileTextureRect
@onready var profile_class_label: Label = %ProfileClassLabel

@onready var profile_hp_bar: TextureProgressBar = %ProfileHPBar
@onready var profile_hp_label: Label = %ProfileHPLabel
@onready var profile_hp_tag_label: Label = %ProfileHPTagLabel
@onready var profile_np_tag_label: Label = %ProfileNPTagLabel
@onready var profile_cs_tag_label: Label = %ProfileCSTagLabel
@onready var combat_stats_label: Label = %CombatStatsLabel

@onready var np_cells: Array[Panel] = [
	%ProfileNPCell1, %ProfileNPCell2, %ProfileNPCell3,
	%ProfileNPCell4, %ProfileNPCell5, %ProfileNPCell6
]
@onready var cs_bars: Array[Panel] = [%ProfileCSBar1, %ProfileCSBar2, %ProfileCSBar3]

@onready var str_bars: Array[Panel] = [%STRBar1, %STRBar2, %STRBar3, %STRBar4, %STRBar5]
@onready var mag_bars: Array[Panel] = [%MAGBar1, %MAGBar2, %MAGBar3, %MAGBar4, %MAGBar5]
@onready var end_bars: Array[Panel] = [%ENDBar1, %ENDBar2, %ENDBar3, %ENDBar4, %ENDBar5]
@onready var lck_bars: Array[Panel] = [%LCKBar1, %LCKBar2, %LCKBar3, %LCKBar4, %LCKBar5]
@onready var agi_bars: Array[Panel] = [%AGIBar1, %AGIBar2, %AGIBar3, %AGIBar4, %AGIBar5]
@onready var np_bars: Array[Panel] = [%NPBar1, %NPBar2, %NPBar3, %NPBar4, %NPBar5]

@onready var str_rank_label: Label = %STRRankLabel
@onready var mag_rank_label: Label = %MAGRankLabel
@onready var end_rank_label: Label = %ENDRankLabel
@onready var lck_rank_label: Label = %LCKRankLabel
@onready var agi_rank_label: Label = %AGIRankLabel
@onready var np_rank_label: Label = %NPRankLabel

@onready var profile_tab_container: TabContainer = %ProfileTabContainer
@onready var skills_list_vbox: VBoxContainer = %SkillsListVBox
@onready var skill_card_template: PanelContainer = %SkillCardTemplate
@onready var advanced_buffs_check: CheckButton = %AdvancedBuffsCheckButton
@onready var buffs_list_vbox: VBoxContainer = %ProfileBuffsListVBox
@onready var phantasms_list_vbox: VBoxContainer = %PhantasmsListVBox

@onready var skill_confirm_overlay: Control = %SkillConfirmOverlay
@onready var confirm_skill_title_label: Label = %ConfirmSkillTitleLabel
@onready var confirm_skill_desc_label: Label = %ConfirmSkillDescLabel
@onready var confirm_yes_button: Button = %ConfirmYesButton
@onready var confirm_no_button: Button = %ConfirmNoButton

var _hud: Control = null
var _gui: CanvasLayer = null
var _players_handler: Node3D = null
var inspected_char_info: CharInfo = null

var _pending_skill_id: int = -1
var _pending_class_skill_id: int = 0
var _local_tex_cache: Dictionary = {}
var _pending_remote_paths: Dictionary = {}

var _style_np_empty: StyleBoxFlat
var _style_np_yellow: StyleBoxFlat
var _style_np_orange: StyleBoxFlat
var _style_np_blue: StyleBoxFlat
var _style_cs_active: StyleBoxFlat
var _style_cs_empty: StyleBoxFlat
var _style_param_fill: StyleBoxFlat
var _style_param_ex: StyleBoxFlat
var _style_param_empty: StyleBoxFlat
var _style_buff_row: StyleBoxFlat

func _ready() -> void:
	visible = false
	skill_card_template.visible = false
	skill_confirm_overlay.visible = false
	_init_styles()

	close_button.pressed.connect(func():
		visible = false
		inspected_char_info = null
	)
	advanced_buffs_check.toggled.connect(func(_on: bool):
		if inspected_char_info != null and inspected_char_info.is_valid():
			_fill_buffs_tab(inspected_char_info.get_node())
	)
	confirm_no_button.pressed.connect(func():
		skill_confirm_overlay.visible = false
	)
	confirm_yes_button.pressed.connect(_on_confirm_skill_yes)

func setup(hud_node: Control, gui_node: CanvasLayer, ph_node: Node3D) -> void:
	_hud = hud_node
	_gui = gui_node
	_players_handler = ph_node
	if is_instance_valid(_players_handler) and not _players_handler.remote_image_received.is_connected(_on_remote_image_received):
		_players_handler.remote_image_received.connect(_on_remote_image_received)

func _make_box(bg: Color, border: Color, border_w: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	return sb

func _init_styles() -> void:
	_style_np_empty = _make_box(Color(0.08, 0.09, 0.12, 1.0), Color(0.35, 0.38, 0.45, 1.0))
	_style_np_yellow = _make_box(Color(0.95, 0.85, 0.16, 1.0), Color(0.45, 0.38, 0.06, 1.0))
	_style_np_orange = _make_box(Color(0.98, 0.48, 0.08, 1.0), Color(0.5, 0.22, 0.03, 1.0))
	_style_np_blue = _make_box(Color(0.2, 0.62, 1.0, 1.0), Color(0.08, 0.3, 0.55, 1.0))
	_style_cs_active = _make_box(Color(0.84, 0.14, 0.14, 1.0), Color(0.32, 0.06, 0.06, 1.0))
	_style_cs_empty = _make_box(Color(0.16, 0.09, 0.09, 1.0), Color(0.28, 0.14, 0.14, 1.0))
	_style_param_fill = _make_box(Color(0.86, 0.42, 0.12, 1.0), Color(0.28, 0.14, 0.05, 1.0))
	_style_param_ex = _make_box(Color(0.98, 0.72, 0.18, 1.0), Color(0.45, 0.32, 0.06, 1.0))
	_style_param_empty = _make_box(Color(0.18, 0.13, 0.1, 1.0), Color(0.1, 0.08, 0.07, 1.0))
	_style_buff_row = _make_box(Color(0.1, 0.11, 0.14, 1.0), Color(0.28, 0.3, 0.36, 1.0))

func open_for_char_info(char_info: CharInfo, initial_tab: int = -1) -> void:
	if char_info == null or not char_info.is_valid():
		return
	inspected_char_info = char_info
	skill_confirm_overlay.visible = false
	advanced_buffs_check.set_pressed_no_signal(Globals.advanced_buffs_default)
	if initial_tab >= 0 and initial_tab < profile_tab_container.get_tab_count():
		profile_tab_container.current_tab = initial_tab
	refresh_profile()

func refresh_profile() -> void:
	if inspected_char_info == null or not inspected_char_info.is_valid() or not is_instance_valid(_players_handler):
		return
	var ci: CharInfo = inspected_char_info
	var node = ci.get_node()
	var stats = _players_handler.stats_handler

	# Название вкладок на текущем языке
	profile_tab_container.set_tab_title(0, Loc.resolve("PROFILE_TAB_SKILLS"))
	profile_tab_container.set_tab_title(1, Loc.resolve("PROFILE_TAB_BUFFS"))
	profile_tab_container.set_tab_title(2, Loc.resolve("PROFILE_TAB_NP"))

	# Имя, класс и главное изображение (profile.png -> portrait.png -> игровой спрайт)
	var dead_tag: String = (" " + Loc.resolve("HUD_DEAD_TAG")) if node.total_dead else ""
	profile_name_label.text = "%s%s" % [node.name, dead_tag]
	profile_class_label.text = "%s %s" % [Loc.resolve("PROFILE_CLASS_LABEL"), stats.get_char_info_class(ci)]

	var img_tex: Texture2D = _load_servant_rel_texture(node.servant_name + "/profile.png")
	if img_tex == null:
		img_tex = _load_servant_rel_texture(node.servant_name + "/portrait.png")
	profile_texture_rect.texture = img_tex if img_tex != null else ci.get_texture()

	# ОЗ, ОФ (6 ячеек: 1..6 жёлтый, 7..12 оранжевый, 13..18 синий), КЗ (3 красные полоски)
	var max_hp: int = stats.get_char_info_max_hp(ci)
	var cur_hp: int = int(node.hp)
	profile_hp_bar.max_value = max(1, max_hp)
	profile_hp_bar.value = clamp(cur_hp, 0, max_hp)
	profile_hp_label.text = "%d/%d" % [cur_hp, max_hp]
	profile_hp_tag_label.text = Loc.resolve("PROFILE_HP_SHORT")
	profile_np_tag_label.text = Loc.resolve("PROFILE_NP_SHORT")

	var np: int = clamp(int(node.phantasm_charge), 0, 18)
	for i in range(np_cells.size()):
		var st: StyleBoxFlat = _style_np_empty
		if np >= 13 + i:
			st = _style_np_blue
		elif np >= 7 + i:
			st = _style_np_orange
		elif np >= 1 + i:
			st = _style_np_yellow
		np_cells[i].add_theme_stylebox_override("panel", st)

	var cs_count: int = Globals.pu_id_player_info[ci.pu_id].command_spells if Globals.pu_id_player_info.has(ci.pu_id) else 0
	profile_cs_tag_label.text = "%s %d" % [Loc.resolve("PROFILE_CS_SHORT"), cs_count]
	for i in range(cs_bars.size()):
		cs_bars[i].add_theme_stylebox_override("panel", _style_cs_active if i < cs_count else _style_cs_empty)

	# Параметры в стиле FGO (5 сегментов)
	var mag_rank: String = str(node.magic.get("Rank", "E")) if typeof(node.magic) == TYPE_DICTIONARY else "E"
	var np_rank: String = _get_highest_np_rank(node)
	_apply_fgo_parameter_row(str_bars, str_rank_label, stats.get_char_info_strength(ci))
	_apply_fgo_parameter_row(mag_bars, mag_rank_label, mag_rank)
	_apply_fgo_parameter_row(end_bars, end_rank_label, stats.get_char_info_endurance(ci))
	_apply_fgo_parameter_row(lck_bars, lck_rank_label, stats.get_char_info_luck(ci))
	_apply_fgo_parameter_row(agi_bars, agi_rank_label, stats.get_char_info_agility_rank(ci))
	_apply_fgo_parameter_row(np_bars, np_rank_label, np_rank)

	combat_stats_label.text = Loc.resolve(Loc.t("PROFILE_COMBAT_LINE", {
		"atk": stats.get_char_info_attack_power(ci),
		"range": stats.get_char_info_attack_range(ci),
		"mag_pow": stats.get_char_info_magical_attack(ci),
		"mag_res": stats.get_char_info_magical_defence(ci),
		"gender": stats.get_char_info_gender(ci),
		"ideology": ", ".join(node.ideology) if typeof(node.ideology) == TYPE_ARRAY else str(node.ideology)
	}))

	_fill_skills_tab(ci, node)
	_fill_buffs_tab(node)
	_fill_phantasms_tab(node)

func _rank_to_bar_count(rank_str: String) -> Dictionary:
	var clean: String = rank_str.strip_edges().to_upper()
	if clean == "EX":
		return {"bars": 5, "is_ex": true}
	if clean == "" or clean == "-" or clean == "?":
		return {"bars": 0, "is_ex": false}
	match clean[0]:
		"A": return {"bars": 5, "is_ex": false}
		"B": return {"bars": 4, "is_ex": false}
		"C": return {"bars": 3, "is_ex": false}
		"D": return {"bars": 2, "is_ex": false}
		"E": return {"bars": 1, "is_ex": false}
		_: return {"bars": 0, "is_ex": false}

func _apply_fgo_parameter_row(bars: Array[Panel], rank_lbl: Label, rank_str: String) -> void:
	rank_lbl.text = rank_str if rank_str != "" else "-"
	var info: Dictionary = _rank_to_bar_count(rank_str)
	var count: int = int(info["bars"])
	var fill_style: StyleBoxFlat = _style_param_ex if bool(info["is_ex"]) else _style_param_fill
	rank_lbl.modulate = Color(1.0, 0.88, 0.45) if bool(info["is_ex"]) else Color.WHITE
	for i in range(bars.size()):
		bars[i].add_theme_stylebox_override("panel", fill_style if i < count else _style_param_empty)

func _get_highest_np_rank(node: Node) -> String:
	if node.default_stats != null and node.default_stats.has("np_rank"):
		return str(node.default_stats["np_rank"])
	if node.phantasms == null or node.phantasms.is_empty():
		return "-"
	var best_rank: String = "-"
	for p_data in node.phantasms.values():
		if typeof(p_data) == TYPE_DICTIONARY and p_data.has("Rank"):
			var r: String = str(p_data["Rank"])
			if best_rank == "-" or _players_handler.stats_handler.stat_one_bigger_than_second(r, best_rank):
				best_rank = r
	return best_rank

func _fill_skills_tab(ci: CharInfo, node: Node) -> void:
	for child in skills_list_vbox.get_children():
		if child == skill_card_template:
			continue
		skills_list_vbox.remove_child(child)
		child.queue_free()

	var skills_dict: Dictionary = node.skills if node.skills != null else {}
	var slots: Array[Dictionary] = [
		{"key": "First Skill", "skill_id": 0, "class_skill_id": 0, "cd_idx": 0, "num_label": 1},
		{"key": "Second Skill", "skill_id": 1, "class_skill_id": 0, "cd_idx": 1, "num_label": 2},
		{"key": "Third Skill", "skill_id": 2, "class_skill_id": 0, "cd_idx": 2, "num_label": 3}
	]
	for cls_i in range(1, 100):
		var c_key: String = "Class Skill %d" % cls_i
		if not skills_dict.has(c_key):
			break
		slots.append({"key": c_key, "skill_id": 3, "class_skill_id": cls_i, "cd_idx": 2 + cls_i, "num_label": 3 + cls_i})

	var is_own_active: bool = (Globals.current_self_char_info != null and ci.equals(Globals.current_self_char_info))
	var is_immob: bool = _players_handler.buffs_handler.get_immobilizing_buff_reason(ci) != ""

	for sl in slots:
		var s_key: String = sl["key"]
		if not skills_dict.has(s_key):
			continue
		var sk: Dictionary = skills_dict[s_key]
		var desc_text: String = _gui.get_item_description(sk) if is_instance_valid(_gui) else ""
		var title_name: String = Loc.resolve(str(sk.get("Display Name", s_key)))
		var rank_s: String = str(sk.get("Rank", ""))
		var title_line: String = "%s %d: %s" % [Loc.resolve("PROFILE_SKILL_WORD"), int(sl["num_label"]), title_name]
		if rank_s != "":
			title_line += " [%s]" % rank_s

		var card: PanelContainer = skill_card_template.duplicate()
		card.visible = true
		var title_lbl: Label = card.get_node("VBox/SkillTitleLabel")
		var desc_lbl: Label = card.get_node("VBox/SkillDescLabel")
		var cd_lbl: Label = card.get_node("VBox/FooterHBox/CooldownLabel")
		var use_btn: Button = card.get_node("VBox/FooterHBox/UseButton")

		title_lbl.text = title_line
		desc_lbl.text = desc_text

		var cd_idx: int = int(sl["cd_idx"])
		var cd = node.skill_cooldowns[cd_idx] if cd_idx < node.skill_cooldowns.size() else 0
		var cd_str: String = Loc.resolve("UI_COOLDOWN_USED") if is_nan(cd) else str(int(cd))
		cd_lbl.text = Loc.resolve(Loc.t("UI_COOLDOWN", {"cooldown": cd_str}))

		use_btn.visible = is_own_active
		use_btn.text = Loc.resolve("USE")
		if is_own_active:
			var free_unequip: bool = (sk.get("Type", "") == "Weapon Change" and sk.get("free_unequip", false))
			var needs_ap: bool = sk.get("Consume Action", true)
			var ap_ok: bool = (not needs_ap) or (Globals.self_action_points >= 1)
			var cd_ok: bool = free_unequip or (not is_nan(cd) and cd <= 0)
			use_btn.disabled = (not Globals.is_my_turn) or Globals.is_game_over or is_immob or (not node.skills_enabled) or (not ap_ok) or (not cd_ok)
			use_btn.pressed.connect(_on_skill_use_requested.bind(int(sl["skill_id"]), int(sl["class_skill_id"]), title_line, desc_text))

		skills_list_vbox.add_child(card)

func _on_skill_use_requested(skill_id: int, class_skill_id: int, title_line: String, desc_text: String) -> void:
	_pending_skill_id = skill_id
	_pending_class_skill_id = class_skill_id
	confirm_skill_title_label.text = title_line
	confirm_skill_desc_label.text = desc_text
	skill_confirm_overlay.visible = true

func _on_confirm_skill_yes() -> void:
	skill_confirm_overlay.visible = false
	if _pending_skill_id < 0:
		return
	NetworkManager.send_action("Skill Usage Request", null, {
		"skill_id": _pending_skill_id,
		"class_skill_id": _pending_class_skill_id
	})

func _fill_buffs_tab(node: Node) -> void:
	for child in buffs_list_vbox.get_children():
		buffs_list_vbox.remove_child(child)
		child.queue_free()

	var advanced: bool = advanced_buffs_check.button_pressed
	for buff in node.buffs:
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", _style_buff_row)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		row.add_child(hb)

		if not advanced and typeof(buff) == TYPE_DICTIONARY and is_instance_valid(_hud) and is_instance_valid(_hud.char_info_gui):
			var icon_tex: Texture2D = _hud.char_info_gui._get_buff_icon_texture(str(buff.get("Name", "")))
			if icon_tex != null:
				var tr := TextureRect.new()
				tr.custom_minimum_size = Vector2(22, 22)
				tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				tr.texture = icon_tex
				hb.add_child(tr)

		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 12)
		if advanced or typeof(buff) != TYPE_DICTIONARY:
			lbl.text = str(buff)
		else:
			var b_name: String = Loc.resolve(str(buff.get("Display Name", buff.get("Name", "Buff"))))
			var txt: String = b_name
			if buff.has("Action") and str(buff["Action"]) != "":
				txt += " (%s)" % Loc.resolve(str(buff["Action"]))
			if buff.has("Power"):
				txt += " " + Loc.resolve(Loc.t("INSPECTOR_BUFF_LVL", {"power": str(buff["Power"])}))
			if buff.has("Duration"):
				txt += " " + Loc.resolve(Loc.t("INSPECTOR_BUFF_TURNS", {"turns": str(buff["Duration"])}))
			lbl.text = txt
		hb.add_child(lbl)
		buffs_list_vbox.add_child(row)

func _fill_phantasms_tab(node: Node) -> void:
	for child in phantasms_list_vbox.get_children():
		phantasms_list_vbox.remove_child(child)
		child.queue_free()

	if node.phantasms == null or node.phantasms.is_empty():
		return
	for p_name in node.phantasms.keys():
		var p_data = node.phantasms[p_name]
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _style_buff_row)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		card.add_child(vb)

		var p_rank: String = str(p_data.get("Rank", "")) if typeof(p_data) == TYPE_DICTIONARY else ""
		var title_lbl := Label.new()
		title_lbl.add_theme_color_override("font_color", Color(0.95, 0.85, 0.45))
		title_lbl.add_theme_font_size_override("font_size", 14)
		title_lbl.text = "%s [%s]" % [str(p_name), p_rank] if p_rank != "" else str(p_name)
		vb.add_child(title_lbl)

		var desc_lbl := Label.new()
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.add_theme_font_size_override("font_size", 12)
		desc_lbl.text = _gui.get_item_description(p_data) if is_instance_valid(_gui) else ""
		vb.add_child(desc_lbl)

		phantasms_list_vbox.add_child(card)

func _load_servant_rel_texture(rel_path: String) -> Texture2D:
	if _local_tex_cache.has(rel_path):
		return _local_tex_cache[rel_path]
	var full_path: String = Globals.servants_folder + rel_path
	if Globals._servant_file_exists(full_path):
		var tex: Texture2D = Globals.get_servant_texture(rel_path)
		if tex != null:
			_local_tex_cache[rel_path] = tex
			return tex
	elif multiplayer.has_multiplayer_peer() and not multiplayer.is_server() and is_instance_valid(_players_handler):
		if not _pending_remote_paths.has(rel_path):
			_pending_remote_paths[rel_path] = true
			_players_handler.rpc_id(1, "request_servant_image_rpc", rel_path)
	return null

func _on_remote_image_received(rel_path: String, png_bytes: PackedByteArray) -> void:
	if not _pending_remote_paths.has(rel_path):
		return
	_pending_remote_paths.erase(rel_path)
	if png_bytes.is_empty():
		return
	var img := Image.new()
	if img.load_png_from_buffer(png_bytes) == OK:
		_local_tex_cache[rel_path] = ImageTexture.create_from_image(img)
		if visible and inspected_char_info != null and inspected_char_info.is_valid():
			refresh_profile()

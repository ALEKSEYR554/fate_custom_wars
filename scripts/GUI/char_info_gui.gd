extends Control

@onready var servant_icon: TextureRect = %servant_icon_texturRect
@onready var buffs_hbox: HBoxContainer = %BuffsHBox
@onready var name_label: Label = %NameLabel
@onready var cs_texture_button: TextureButton = %command_spells_TextureButton
@onready var cs_fallback_label: Label = %command_spells_fallback_Label
@onready var hp_bar: TextureProgressBar = %HP_TextureProgressBar
@onready var hp_label: Label = %HPLabel
@onready var more_skills_button: Button = %MoreSkillsButton

@onready var ap_dots: Array[Panel] = [%APDot1, %APDot2, %APDot3]
@onready var np_cells: Array[Panel] = [%NPCell1, %NPCell2, %NPCell3, %NPCell4, %NPCell5, %NPCell6]
@onready var cs_bars: Array[Panel] = [%CSBar1, %CSBar2, %CSBar3]

@onready var skill_buttons: Array[TextureButton] = [%Skill1Button, %Skill2Button, %Skill3Button]
@onready var skill_fallbacks: Array[Label] = [%Skill1FallbackLabel, %Skill2FallbackLabel, %Skill3FallbackLabel]
@onready var skill_cd_panels: Array[PanelContainer] = [%Skill1CooldownPanel, %Skill2CooldownPanel, %Skill3CooldownPanel]
@onready var skill_cd_labels: Array[Label] = [%Skill1CooldownLabel, %Skill2CooldownLabel, %Skill3CooldownLabel]

var _hud: Control = null
var _gui: CanvasLayer = null
var _players_handler: Node3D = null
var _current_char_info: CharInfo = null

const STYLE_AP_ACTIVE: StyleBoxFlat = preload("res://styles/meters/ap_dot_active.tres")
const STYLE_AP_EMPTY: StyleBoxFlat = preload("res://styles/meters/ap_dot_empty.tres")
const STYLE_NP_EMPTY: StyleBoxFlat = preload("res://styles/meters/np_cell_empty.tres")
const STYLE_NP_YELLOW: StyleBoxFlat = preload("res://styles/meters/np_cell_tier1.tres")
const STYLE_NP_ORANGE: StyleBoxFlat = preload("res://styles/meters/np_cell_tier2.tres")
const STYLE_NP_BLUE: StyleBoxFlat = preload("res://styles/meters/np_cell_tier3.tres")
const STYLE_CS_ACTIVE: StyleBoxFlat = preload("res://styles/meters/cs_bar_active.tres")
const STYLE_CS_EMPTY: StyleBoxFlat = preload("res://styles/meters/cs_bar_empty.tres")
const STYLE_BUFF_SLOT: StyleBoxFlat = preload("res://styles/meters/buff_slot.tres")
const STYLE_BUFF_BADGE: StyleBoxFlat = preload("res://styles/panels/panel_badge_cd.tres")

var _style_ap_active: StyleBoxFlat = STYLE_AP_ACTIVE
var _style_ap_empty: StyleBoxFlat = STYLE_AP_EMPTY
var _style_np_empty: StyleBoxFlat = STYLE_NP_EMPTY
var _style_np_yellow: StyleBoxFlat = STYLE_NP_YELLOW
var _style_np_orange: StyleBoxFlat = STYLE_NP_ORANGE
var _style_np_blue: StyleBoxFlat = STYLE_NP_BLUE
var _style_cs_active: StyleBoxFlat = STYLE_CS_ACTIVE
var _style_cs_empty: StyleBoxFlat = STYLE_CS_EMPTY
var _style_buff_slot: StyleBoxFlat = STYLE_BUFF_SLOT
var _style_buff_badge: StyleBoxFlat = STYLE_BUFF_BADGE

var _buff_name_to_icon_file: Dictionary = {}
var _buff_icon_cache: Dictionary = {}
var _local_tex_cache: Dictionary = {}
var _pending_remote_paths: Dictionary = {}

const BUFF_ALIAS_TO_MAP_KEY: Dictionary = {
	"atk up x": "ATK Up",
	"atk up against trait": "ATK Up",
	"atk up x against trait": "ATK Up",
	"atk up against gender": "ATK Up",
	"atk up x against gender": "ATK Up",
	"atk up against class": "ATK Up",
	"atk up x against class": "ATK Up",
	"atk up against alignment": "ATK Up",
	"atk up x against alignment": "ATK Up",
	"atk up against attribute": "ATK Up",
	"atk up x against attribute": "ATK Up",
	"magic atk up": "ATK Up",
	"magic atk up x": "ATK Up",
	"madness enhancement": "ATK Up",
	"atk down x": "ATK Down",
	"atk down against trait": "ATK Down",
	"atk down x against trait": "ATK Down",
	"def up x": "DEF Up",
	"def up against trait": "DEF Up",
	"def up x against trait": "DEF Up",
	"np damage def up": "DEF Up",
	"np damage def up x": "DEF Up",
	"damage cut": "DEF Up",
	"damage cut against trait": "DEF Up",
	"def down x": "DEF Down",
	"def down against trait": "DEF Down",
	"def down x against trait": "DEF Down",
	"invincibility": "Invincible",
	"anti-purge defense": "Anti-Enforcement DEF",
	"ignore anti-purge defense": "Ignore Anti-Enforcement DEF (Does Not Ignore Evade)",
	"ignore defence": "Ignore DEF",
	"ignore defense": "Ignore DEF",
	"ignore def buffs": "Ignore DEF",
	"ignore evade": "Sure Hit",
	"critical strength up": "Critical Up",
	"critical strength up x": "Critical Up",
	"np strength up x": "NP Strength Up",
	"np strength down x": "NP Strength Down",
	"np gain up x": "NP Gain Up",
	"restore hp each turn": "HP Recovery Per Turn",
	"restore np each turn": "Charge Plus Each Turn",
	"np gain each turn": "Charge Plus Each Turn",
	"hp recovery up": "HP Recover Up",
	"hp recovery up x": "HP Recover Up",
	"maximum hp add": "Max HP Plus",
	"maximum hp set": "Max HP Plus",
	"nullify debuff": "Debuff Immune",
	"buff removal resist": "Buff Removal Resist Up",
	"removal resist up": "Buff Removal Resist Up",
	"overcharge up": "Overcharge Lv. Up",
	"target focus": "Target Focused",
	"taunt": "Target Focused",
	"instant-kill immunity": "Immune to Death",
	"magic resistance": "Special Resist Up",
	"riding": "Quick Up",
	"poison on attack": "Poison",
	"paralysis": "Stun",
	"maximum skills total": "Skill Seal",
	"buff block": "Nullify Buff",
	"critical remove": "Critical Hit Rate Down",
	"faceless moon": "Lock Command Cards",
	"blessing of kur": "Blessing of Kur (Debuff)",
	"dice +": "Bonus Effect with Attack",
	"dice reroll": "Bonus Effect with Attack",
	"damage plus": "Strength Up",
	"presence concealment": "Evade"
}

func _ready() -> void:
	#_init_styles()
	_load_bufficon_map()
	
	cs_texture_button.pressed.connect(func():
		if is_instance_valid(_hud):
			_hud._on_command_spells_button_pressed()
	)
	more_skills_button.pressed.connect(func():
		if is_instance_valid(_hud) and _current_char_info != null and _current_char_info.is_valid():
			_hud.open_inspector_for_char_info(_current_char_info)
	)
	for i in range(skill_buttons.size()):
		skill_buttons[i].pressed.connect(_on_quick_skill_pressed.bind(i))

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
	_style_ap_active = _make_box(Color(0.38, 0.72, 1.0, 1.0), Color(0.75, 0.92, 1.0, 1.0))
	_style_ap_empty = _make_box(Color(0.11, 0.13, 0.17, 1.0), Color(0.24, 0.27, 0.34, 1.0))
	_style_np_empty = _make_box(Color(0.08, 0.09, 0.12, 1.0), Color(0.35, 0.38, 0.45, 1.0))
	_style_np_yellow = _make_box(Color(0.95, 0.85, 0.16, 1.0), Color(0.45, 0.38, 0.06, 1.0))
	_style_np_orange = _make_box(Color(0.98, 0.48, 0.08, 1.0), Color(0.5, 0.22, 0.03, 1.0))
	_style_np_blue = _make_box(Color(0.2, 0.62, 1.0, 1.0), Color(0.08, 0.3, 0.55, 1.0))
	_style_cs_active = _make_box(Color(0.84, 0.14, 0.14, 1.0), Color(0.32, 0.06, 0.06, 1.0))
	_style_cs_empty = _make_box(Color(0.16, 0.09, 0.09, 1.0), Color(0.28, 0.14, 0.14, 1.0))
	_style_buff_slot = _make_box(Color(0.08, 0.09, 0.11, 1.0), Color(0.32, 0.34, 0.4, 1.0))
	_style_buff_badge = _make_box(Color(0.95, 0.95, 0.97, 0.96), Color(0.1, 0.1, 0.12, 1.0))

func _on_quick_skill_pressed(skill_idx: int) -> void:
	if not Globals.is_my_turn or Globals.is_game_over:
		return
	NetworkManager.send_action("Skill Usage Request", null, {"skill_id": skill_idx, "class_skill_id": 0})

func update_for_char_info(char_info: CharInfo, stats_handler: Node = null) -> void:
	_current_char_info = char_info
	if char_info == null or not char_info.is_valid():
		visible = false
		return
	var node = char_info.get_node()
	visible = true

	# 1. Портрет: portrait.png из папки слуги, иначе игровой спрайт
	var portrait_tex: Texture2D = _load_servant_rel_texture(node.servant_name + "/portrait.png")
	servant_icon.texture = portrait_tex if portrait_tex != null else char_info.get_texture()

	# 2. Имя и HP
	var max_hp: int = stats_handler.get_char_info_max_hp(char_info) if is_instance_valid(stats_handler) else int(node.hp)
	var cur_hp: int = int(node.hp)
	name_label.text = node.name
	hp_label.text = "%d/%d" % [cur_hp, max_hp]
	hp_bar.max_value = max(1, max_hp)
	hp_bar.value = clamp(cur_hp, 0, max_hp)

	# 3. Синие точки ОД
	var ap: int = Globals.self_action_points if Globals.is_my_turn else 0
	for i in range(ap_dots.size()):
		ap_dots[i].add_theme_stylebox_override("panel", _style_ap_active if i < ap else _style_ap_empty)

	# 4. 6 клеточек НФ (0=пусто, 1..6=жёлтый, 7..12=оранжевый с 1-й, 13..18=синий с 1-й)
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

	# 5. Командные заклинания: прогрессивная кнопка + 3 красные полоски под здоровьем
	var cs_count: int = Globals.pu_id_player_info[char_info.pu_id].command_spells if Globals.pu_id_player_info.has(char_info.pu_id) else 3
	_update_cs_widgets(cs_count)

	# 6. Первые 3 навыка справа
	_update_quick_skills(char_info, node)

	# 7. Иконки баффов
	_update_buff_icons(node)

func _update_cs_widgets(cs_count: int) -> void:
	for i in range(cs_bars.size()):
		cs_bars[i].add_theme_stylebox_override("panel", _style_cs_active if i < cs_count else _style_cs_empty)

	var cs_textures: Dictionary = _hud._command_spell_textures if is_instance_valid(_hud) else {}
	if not cs_textures.is_empty():
		var tex_idx: int = clamp(cs_count, 0, 3)
		if tex_idx > 0 and cs_textures.has(tex_idx):
			cs_texture_button.texture_normal = cs_textures[tex_idx]
			cs_texture_button.modulate = Color.WHITE
		else:
			cs_texture_button.texture_normal = cs_textures.get(1, null)
			cs_texture_button.modulate = Color(1.0, 1.0, 1.0, 0.25)
		cs_fallback_label.visible = (cs_count > 3)
		if cs_count > 3:
			cs_fallback_label.text = str(cs_count)
	else:
		cs_texture_button.texture_normal = null
		cs_fallback_label.visible = true
		cs_fallback_label.text = "CS: %d" % cs_count

	cs_texture_button.disabled = (not Globals.is_my_turn) or Globals.is_game_over or (cs_count <= 0)

func _update_quick_skills(char_info: CharInfo, node: Node) -> void:
	var slot_keys: Array[String] = ["First Skill", "Second Skill", "Third Skill"]
	var is_immob: bool = is_instance_valid(_players_handler) and (_players_handler.buffs_handler.get_immobilizing_buff_reason(char_info) != "")
	var skills_dict: Dictionary = node.skills if node.skills != null else {}

	for i in range(3):
		var key: String = slot_keys[i]
		var has_skill: bool = skills_dict.has(key)
		var btn: TextureButton = skill_buttons[i]
		var fb_lbl: Label = skill_fallbacks[i]
		var cd_panel: PanelContainer = skill_cd_panels[i]
		var cd_lbl: Label = skill_cd_labels[i]

		if not has_skill:
			btn.texture_normal = null
			btn.disabled = true
			btn.tooltip_text = ""
			fb_lbl.visible = true
			cd_panel.visible = false
			continue

		var sk: Dictionary = skills_dict[key]
		var icon_tex: Texture2D = _load_servant_rel_texture("%s/skill_icon_%d.png" % [node.servant_name, i + 1])
		btn.texture_normal = icon_tex
		fb_lbl.visible = (icon_tex == null)

		var cd = node.skill_cooldowns[i] if i < node.skill_cooldowns.size() else 0
		var on_cd: bool = is_nan(cd) or cd > 0
		cd_panel.visible = on_cd
		if on_cd:
			cd_lbl.text = "-" if is_nan(cd) else str(int(cd))
			btn.modulate = Color(0.55, 0.55, 0.62, 1.0)
		else:
			btn.modulate = Color.WHITE

		var needs_ap: bool = sk.get("Consume Action", true)
		var ap_ok: bool = (not needs_ap) or (Globals.self_action_points >= 1)
		var summon_skill_ok: bool = (not node.summon_check) or (int(node.game_stats.get("skill_used_this_turn", 0)) < 1)
		btn.disabled = (not Globals.is_my_turn) or Globals.is_game_over or is_immob or (not node.skills_enabled) or on_cd or (not ap_ok) or (not summon_skill_ok)
		btn.tooltip_text = _wrap_tooltip(_gui.get_item_description(sk), 48) if is_instance_valid(_gui) else ""

func _update_buff_icons(node: Node) -> void:
	for child in buffs_hbox.get_children():
		buffs_hbox.remove_child(child)
		child.queue_free()

	for b in node.buffs:
		if typeof(b) != TYPE_DICTIONARY:
			continue
		if b.get("Type", "") == "Status" and not b.has("Duration") and not (str(b.get("Name", "")) in ["Presence Concealment", "Skill Seal", "NP Seal"]):
			continue
		var b_name: String = str(b.get("Name", "Buff"))
		var slot := Panel.new()
		slot.custom_minimum_size = Vector2(28, 28)
		slot.add_theme_stylebox_override("panel", _style_buff_slot)

		var tip: String = Loc.resolve(str(b.get("Display Name", b_name)))
		if b.has("Action") and str(b["Action"]) != "":
			tip += " (%s)" % Loc.resolve(str(b["Action"]))
		if b.has("Power"):
			tip += " %s" % Loc.resolve(Loc.t("INSPECTOR_BUFF_LVL", {"power": str(b["Power"])}))
		if b.has("Duration"):
			tip += " %s" % Loc.resolve(Loc.t("INSPECTOR_BUFF_TURNS", {"turns": str(b["Duration"])}))
		slot.tooltip_text = _wrap_tooltip(tip, 40)

		var icon_tex: Texture2D = _get_buff_icon_texture(b_name)
		if icon_tex != null:
			var tr := TextureRect.new()
			tr.layout_mode = 1
			tr.set_anchors_preset(Control.PRESET_FULL_RECT)
			tr.offset_left = 1
			tr.offset_top = 1
			tr.offset_right = -1
			tr.offset_bottom = -1
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.texture = icon_tex
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slot.add_child(tr)
		else:
			var fb := Label.new()
			fb.layout_mode = 1
			fb.set_anchors_preset(Control.PRESET_FULL_RECT)
			fb.offset_left = 2
			fb.offset_top = 1
			fb.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			fb.vertical_alignment = VERTICAL_ALIGNMENT_TOP
			fb.add_theme_font_size_override("font_size", 10)
			fb.text = b_name.left(2).to_upper()
			slot.add_child(fb)

		var badge_val: String = ""
		if b.has("Duration"):
			badge_val = str(int(ceil(float(b["Duration"]))))
		elif b.has("Hit Times"):
			badge_val = str(int(b["Hit Times"]))
		elif b.has("Uses"):
			badge_val = str(int(b["Uses"]))
		elif b.has("Total Trigger Uses"):
			badge_val = str(int(b["Total Trigger Uses"]))

		if badge_val != "":
			var badge := Panel.new()
			badge.layout_mode = 1
			badge.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
			badge.offset_left = -12
			badge.offset_top = -12
			badge.offset_right = 0
			badge.offset_bottom = 0
			badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			badge.add_theme_stylebox_override("panel", _style_buff_badge)
			var bl := Label.new()
			bl.layout_mode = 1
			bl.set_anchors_preset(Control.PRESET_FULL_RECT)
			bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			bl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			bl.add_theme_font_size_override("font_size", 9)
			bl.add_theme_color_override("font_color", Color(0.95, 0.95, 0.95, 1.0))
			bl.text = badge_val
			badge.add_child(bl)
			slot.add_child(badge)

		buffs_hbox.add_child(slot)

func _load_bufficon_map() -> void:
	var candidates: Array[String] = [
		Globals.user_folder + "/bufficon_map.json",
		Globals.user_folder + "/images/bufficons/bufficon_map.json",
		"res://bufficon_map.json",
		"res://images/bufficons/bufficon_map.json"
	]
	for p in candidates:
		if not FileAccess.file_exists(p):
			continue
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(p))
		if typeof(parsed) == TYPE_DICTIONARY:
			for fname in parsed.keys():
				var label_low: String = str(parsed[fname]).strip_edges().to_lower()
				if label_low != "" and label_low != "unknown" and not _buff_name_to_icon_file.has(label_low):
					_buff_name_to_icon_file[label_low] = str(fname)
			break

func _get_buff_icon_texture(buff_name: String) -> Texture2D:
	var low: String = buff_name.strip_edges().to_lower()
	var mapped_key: String = BUFF_ALIAS_TO_MAP_KEY.get(low, buff_name).to_lower()
	var file_name: String = _buff_name_to_icon_file.get(low, _buff_name_to_icon_file.get(mapped_key, ""))
	if file_name == "":
		return null
	if _buff_icon_cache.has(file_name):
		return _buff_icon_cache[file_name]

	var dirs: Array[String] = [
		Globals.user_folder + "/bufficons/",
		Globals.user_folder + "/images/bufficons/",
		"res://bufficons/",
		"res://images/bufficons/",
		"res://images/"
	]
	var tex: Texture2D = null
	for d in dirs:
		var full_p: String = d + file_name
		if full_p.begins_with("res://") and ResourceLoader.exists(full_p):
			tex = load(full_p)
			break
		elif FileAccess.file_exists(full_p):
			var img := Image.load_from_file(full_p)
			if img != null:
				tex = ImageTexture.create_from_image(img)
				break
	_buff_icon_cache[file_name] = tex
	return tex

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
		if _current_char_info != null and _current_char_info.is_valid():
			update_for_char_info(_current_char_info, _players_handler.stats_handler)

func _wrap_tooltip(text: String, max_line_len: int = 48) -> String:
	var clean: String = text.strip_edges()
	if clean == "":
		return ""
	var out_lines: Array[String] = []
	for paragraph in clean.split("\n"):
		var words: PackedStringArray = paragraph.split(" ", false)
		var cur_line: String = ""
		for w in words:
			if cur_line == "":
				cur_line = w
			elif cur_line.length() + 1 + w.length() <= max_line_len:
				cur_line += " " + w
			else:
				out_lines.append(cur_line)
				cur_line = w
		if cur_line != "":
			out_lines.append(cur_line)
	return "\n".join(out_lines)

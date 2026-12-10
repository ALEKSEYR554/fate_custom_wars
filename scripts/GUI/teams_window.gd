extends Control

const HOLD_OPEN_PROFILE_SEC: float = 0.40
const DRAG_CANCEL_PX: float = 8.0

@onready var title_label: Label = %TitleLabel
@onready var close_button: Button = %CloseButton
@onready var teams_list_vbox: VBoxContainer = %TeamsListVBox
@onready var team_card_template: PanelContainer = %TeamCardTemplate
@onready var member_slot_template: PanelContainer = %MemberSlotTemplate

@onready var action_buttons: Array[Button] = [%ActionBtn1, %ActionBtn2, %ActionBtn3, %ActionBtn4]
@onready var action_desc_header_label: Label = %ActionDescHeaderLabel
@onready var action_desc_label: Label = %ActionDescLabel
@onready var execute_action_button: Button = %ExecuteActionButton

const ACTION_MODES: Array[Dictionary] = [
	{"id": "propose_ally", "title_key": "DIPLO_PROPOSE_TITLE", "desc_key": "DIPLO_PROPOSE_DESC"},
	{"id": "betray", "title_key": "DIPLO_BETRAY_TITLE", "desc_key": "DIPLO_BETRAY_DESC"},
	{"id": "neutral", "title_key": "DIPLO_NEUTRAL_TITLE", "desc_key": "DIPLO_NEUTRAL_DESC"},
	{"id": "declare_enemy", "title_key": "DIPLO_ENEMY_TITLE", "desc_key": "DIPLO_ENEMY_DESC"}
]

var _hud: Control = null
var _gui: CanvasLayer = null
var _players_handler: Node3D = null

var selected_target_pu_id: String = ""
var selected_action_id: String = "propose_ally"

var _slot_by_puid: Dictionary = {}
var _hold_puid: String = ""
var _hold_ci: CharInfo = null
var _hold_bar: ColorRect = null
var _hold_elapsed: float = 0.0
var _hold_triggered: bool = false
var _press_pos: Vector2 = Vector2.ZERO

var _style_slot_normal: StyleBoxFlat
var _style_slot_selected: StyleBoxFlat
var _style_slot_self: StyleBoxFlat
var _style_btn_normal: StyleBoxFlat
var _style_btn_selected: StyleBoxFlat

func _ready() -> void:
	visible = false
	team_card_template.visible = false
	member_slot_template.visible = false
	_init_styles()

	close_button.pressed.connect(func():
		visible = false
	)
	execute_action_button.pressed.connect(_on_execute_pressed)

	for i in range(action_buttons.size()):
		var mode_id: String = ACTION_MODES[i]["id"]
		action_buttons[i].pressed.connect(_on_action_btn_pressed.bind(mode_id))
		action_buttons[i].mouse_entered.connect(_on_action_btn_hovered.bind(mode_id))

func setup(hud_node: Control, gui_node: CanvasLayer, ph_node: Node3D) -> void:
	_hud = hud_node
	_gui = gui_node
	_players_handler = ph_node

func _make_box(bg: Color, border: Color, border_w: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	return sb

func _init_styles() -> void:
	_style_slot_normal = _make_box(Color(0.08, 0.09, 0.12, 1.0), Color(0.28, 0.31, 0.38, 1.0))
	_style_slot_selected = _make_box(Color(0.14, 0.2, 0.28, 1.0), Color(0.45, 0.85, 1.0, 1.0), 2)
	_style_slot_self = _make_box(Color(0.09, 0.15, 0.12, 1.0), Color(0.32, 0.65, 0.42, 1.0))
	_style_btn_normal = _make_box(Color(0.15, 0.17, 0.21, 1.0), Color(0.38, 0.42, 0.5, 1.0))
	_style_btn_normal.content_margin_left = 8
	_style_btn_normal.content_margin_right = 8
	_style_btn_normal.content_margin_top = 5
	_style_btn_normal.content_margin_bottom = 5
	_style_btn_selected = _make_box(Color(0.18, 0.3, 0.42, 1.0), Color(0.55, 0.85, 1.0, 1.0))
	_style_btn_selected.content_margin_left = 8
	_style_btn_selected.content_margin_right = 8
	_style_btn_selected.content_margin_top = 5
	_style_btn_selected.content_margin_bottom = 5

func _process(delta: float) -> void:
	if _hold_puid == "" or _hold_triggered:
		return
	_hold_elapsed += delta
	if is_instance_valid(_hold_bar):
		_hold_bar.scale.x = clamp(_hold_elapsed / HOLD_OPEN_PROFILE_SEC, 0.0, 1.0)
	if _hold_elapsed >= HOLD_OPEN_PROFILE_SEC:
		_hold_triggered = true
		var target_ci: CharInfo = _hold_ci
		_reset_hold()
		if target_ci != null and target_ci.is_valid() and is_instance_valid(_hud) and is_instance_valid(_hud.servant_profile):
			_hud.servant_profile.open_for_char_info(target_ci)
			_hud.servant_profile.visible = true

func _reset_hold() -> void:
	if is_instance_valid(_hold_bar):
		_hold_bar.scale.x = 0.0
	_hold_puid = ""
	_hold_ci = null
	_hold_bar = null
	_hold_elapsed = 0.0

func refresh_window() -> void:
	if not is_instance_valid(_players_handler) or not is_instance_valid(_players_handler.teams_handler):
		return
	title_label.text = Loc.resolve("Teams")
	action_desc_header_label.text = Loc.resolve("TEAMS_ACTION_DESC_HEADER")
	execute_action_button.text = Loc.resolve("USE")
	_reset_hold()

	for child in teams_list_vbox.get_children():
		if child == team_card_template:
			continue
		teams_list_vbox.remove_child(child)
		child.queue_free()
	_slot_by_puid.clear()

	var th = _players_handler.teams_handler
	var mutual_teams: Array = th.get_mutual_teams()
	var full_rel: Dictionary = th.get_full_relations()
	var my_rel: Dictionary = full_rel.get(Globals.self_pu_id, {})
	var one_sided: Array = th.get_one_sided_allies(Globals.self_pu_id)

	var team_idx: int = 1
	for team_puids in mutual_teams:
		var team_card: PanelContainer = team_card_template.duplicate()
		team_card.visible = true
		var hdr: Label = team_card.get_node("TeamVBox/TeamHeaderLabel")
		var flow: HFlowContainer = team_card.get_node("TeamVBox/MembersFlow")
		var template_inside: Node = flow.get_node_or_null("MemberSlotTemplate")
		if template_inside != null:
			flow.remove_child(template_inside)
			template_inside.queue_free()

		var is_my_team: bool = (Globals.self_pu_id in team_puids)
		hdr.text = Loc.resolve(Loc.t("TEAMS_TEAM_HEADER", {"index": team_idx})) + ((" " + Loc.resolve("HUD_TAG_YOU")) if is_my_team else "")

		for pu_id in team_puids:
			var slot: PanelContainer = _create_member_slot(pu_id, my_rel, one_sided)
			flow.add_child(slot)
			_slot_by_puid[pu_id] = slot

		teams_list_vbox.add_child(team_card)
		team_idx += 1

	if selected_target_pu_id != "" and not Globals.pu_id_player_info.has(selected_target_pu_id):
		selected_target_pu_id = ""
	_refresh_selection_visuals()
	_refresh_actions_ui()

func _create_member_slot(pu_id: String, my_rel: Dictionary, one_sided: Array) -> PanelContainer:
	var slot: PanelContainer = member_slot_template.duplicate()
	slot.visible = true
	var icon_rect: TextureRect = slot.get_node("SlotVBox/IconFrame/IconRect")
	var hold_bar: ColorRect = slot.get_node("SlotVBox/IconFrame/HoldBar")
	var name_lbl: Label = slot.get_node("SlotVBox/MemberNameLabel")
	var rel_lbl: Label = slot.get_node("SlotVBox/MemberRelationLabel")
	hold_bar.scale.x = 0.0

	var p_info: PeerInfo = Globals.pu_id_player_info.get(pu_id, null)
	var ci := CharInfo.new(pu_id, 0)
	var is_dead: bool = _players_handler.check_if_all_pu_id_units_dead(pu_id)

	var nick: String = p_info.nickname if (p_info != null and p_info.nickname != "") else pu_id.substr(0, 6)
	var s_name: String = ci.servant_name if ci.is_valid() else ""
	name_lbl.text = nick

	if ci.is_valid() and is_instance_valid(_hud) and is_instance_valid(_hud.char_info_gui):
		var p_tex: Texture2D = _hud.char_info_gui._load_servant_rel_texture(ci.get_node().servant_name + "/portrait.png")
		icon_rect.texture = p_tex if p_tex != null else ci.get_texture()

	var rel_tag: String = ""
	if pu_id == Globals.self_pu_id:
		rel_tag = Loc.resolve("HUD_TAG_YOU")
	elif is_dead:
		rel_tag = Loc.resolve("HUD_DEAD_TAG")
	elif pu_id in one_sided:
		rel_tag = Loc.resolve("TEAMS_TAG_ONE_SIDED")
	elif pu_id in my_rel.get("allies", []):
		rel_tag = Loc.resolve("HUD_TAG_ALLY")
	elif pu_id in my_rel.get("neutral", []):
		rel_tag = Loc.resolve("HUD_TAG_NEUTRAL")
	else:
		rel_tag = Loc.resolve("HUD_TAG_ENEMY")
	rel_lbl.text = "%s %s" % [s_name, rel_tag] if s_name != "" else rel_tag
	slot.tooltip_text = "%s (%s) — %s\n%s" % [nick, s_name, rel_tag, Loc.resolve("TEAMS_HOLD_PROFILE_HINT")]

	if is_dead:
		slot.modulate = Color(0.55, 0.55, 0.6, 0.85)

	slot.gui_input.connect(_on_member_slot_gui_input.bind(pu_id, ci, hold_bar))
	slot.mouse_exited.connect(func():
		if _hold_puid == pu_id:
			_reset_hold()
	)
	return slot

func _on_member_slot_gui_input(event: InputEvent, pu_id: String, ci: CharInfo, hold_bar: ColorRect) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press_pos = event.position
			_hold_puid = pu_id
			_hold_ci = ci
			_hold_bar = hold_bar
			_hold_elapsed = 0.0
			_hold_triggered = false
		else:
			var was_hold: bool = _hold_triggered
			var moved_far: bool = event.position.distance_to(_press_pos) >= DRAG_CANCEL_PX
			_reset_hold()
			if not was_hold and not moved_far:
				selected_target_pu_id = pu_id
				_refresh_selection_visuals()
				_refresh_actions_ui()
	elif event is InputEventMouseMotion and _hold_puid == pu_id:
		if event.position.distance_to(_press_pos) >= DRAG_CANCEL_PX:
			_reset_hold()

func _refresh_selection_visuals() -> void:
	for pu_id in _slot_by_puid.keys():
		var slot: PanelContainer = _slot_by_puid[pu_id]
		if pu_id == selected_target_pu_id:
			slot.add_theme_stylebox_override("panel", _style_slot_selected)
		elif pu_id == Globals.self_pu_id:
			slot.add_theme_stylebox_override("panel", _style_slot_self)
		else:
			slot.add_theme_stylebox_override("panel", _style_slot_normal)

func _is_action_valid_for_target(mode_id: String, target_pu_id: String) -> bool:
	if target_pu_id == "" or target_pu_id == Globals.self_pu_id:
		return false
	if _players_handler.check_if_all_pu_id_units_dead(target_pu_id):
		return false
	var my_rel: Dictionary = _players_handler.teams_handler.get_full_relations().get(Globals.self_pu_id, {})
	match mode_id:
		"propose_ally":
			return not (target_pu_id in my_rel.get("allies", []))
		"betray":
			return target_pu_id in my_rel.get("allies", [])
		"neutral":
			return true
		"declare_enemy":
			return target_pu_id in my_rel.get("neutral", [])
	return false

func _on_action_btn_pressed(mode_id: String) -> void:
	selected_action_id = mode_id
	_refresh_actions_ui()

func _on_action_btn_hovered(mode_id: String) -> void:
	_update_description_text(mode_id)

func _refresh_actions_ui() -> void:
	var has_target: bool = (selected_target_pu_id != "" and selected_target_pu_id != Globals.self_pu_id)
	# Если текущее выбранное действие недоступно для нового игрока, переключимся на первое доступное
	if has_target and not _is_action_valid_for_target(selected_action_id, selected_target_pu_id):
		for m in ACTION_MODES:
			if _is_action_valid_for_target(m["id"], selected_target_pu_id):
				selected_action_id = m["id"]
				break

	for i in range(action_buttons.size()):
		var cfg: Dictionary = ACTION_MODES[i]
		var btn: Button = action_buttons[i]
		btn.text = "%d. %s" % [i + 1, Loc.resolve(cfg["title_key"])]
		var valid: bool = (not has_target) or _is_action_valid_for_target(cfg["id"], selected_target_pu_id)
		btn.disabled = has_target and not valid
		btn.add_theme_stylebox_override("normal", _style_btn_selected if cfg["id"] == selected_action_id else _style_btn_normal)

	var can_execute: bool = Globals.is_my_turn and not Globals.is_game_over and has_target and _is_action_valid_for_target(selected_action_id, selected_target_pu_id)
	execute_action_button.disabled = not can_execute
	_update_description_text(selected_action_id)

func _update_description_text(mode_id: String) -> void:
	var desc_key: String = "DIPLO_PROPOSE_DESC"
	var title_key: String = "DIPLO_PROPOSE_TITLE"
	for m in ACTION_MODES:
		if m["id"] == mode_id:
			desc_key = m["desc_key"]
			title_key = m["title_key"]
			break

	var action_text: String = "%s\n%s" % [Loc.resolve(title_key), Loc.resolve(desc_key)]
	var target_note: String = ""
	if selected_target_pu_id == "":
		target_note = Loc.resolve("TEAMS_PICK_PLAYER_HINT")
	elif selected_target_pu_id == Globals.self_pu_id:
		target_note = Loc.resolve("TEAMS_SELF_SELECTED")
	else:
		var p_info: PeerInfo = Globals.pu_id_player_info.get(selected_target_pu_id, null)
		var nick: String = p_info.nickname if (p_info != null and p_info.nickname != "") else selected_target_pu_id.substr(0, 6)
		target_note = Loc.resolve(Loc.t("TEAMS_TARGET_SELECTED", {"target": nick}))
		if not Globals.is_my_turn:
			target_note += "\n" + Loc.resolve("MSG_NOT_YOUR_TURN")

	action_desc_label.text = "%s\n\n%s\n\n%s" % [action_text, target_note, Loc.resolve("TEAMS_HOLD_PROFILE_HINT")]

func _on_execute_pressed() -> void:
	if not Globals.is_my_turn or Globals.is_game_over:
		return
	if not _is_action_valid_for_target(selected_action_id, selected_target_pu_id):
		return
	NetworkManager.send_action("Diplomacy Direct Request", null, {
		"diplomacy_mode": selected_action_id,
		"target_pu_id": selected_target_pu_id
	})

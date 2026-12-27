extends CanvasLayer

@onready var camera_3d: Camera3D = %MainCamera
@onready var field: Node3D = %GameField
@onready var fsm: Node = %FSM
@onready var main_menu: Node3D = %main_menu
@onready var players_handler: Node3D = %players_handler

var cells_hightlighted: bool = false
var current_input_request: InputRequest = null

var game_hud: Control
const HUD_SCENE = preload("res://scenes/gui/hud.tscn")
@onready var info_panel_container: PanelContainer = $info_PanelContainer
@onready var info_label: Label = $info_PanelContainer/InfoLabel

@onready var actions_choose_v_box_container: VBoxContainer = $actions_choose_VBoxContainer
@onready var move_action_button: Button = %move_action_Button
@onready var attack_action_button: Button = %attack_action_Button
@onready var skill_action_button: Button = %skill_action_Button
@onready var cancel_action_button: Button = %cancel_action_Button

@onready var type_of_damage_choose_panel_container: PanelContainer = $type_of_damage_choosePanelContainer

@onready var right_botton_vbox: VBoxContainer = $right_botton_vbox
@onready var show_skills_button: Button = $right_botton_vbox/show_skills_Button
@onready var end_turn_button: Button = %end_turn_Button
@onready var choose_sprite_main_v_box_container: VBoxContainer = $choose_sprite_main_VBoxContainer

@onready var are_you_sure_panel_container: PanelContainer = %are_you_sure_PanelContainer
@onready var are_you_sure_agree_button: Button = %are_you_sure_agree_Button
@onready var are_you_sure_disagree_button: Button = %are_you_sure_disagree_button
@onready var are_you_sure_label: Label = %are_you_sure_Label

@onready var dices_main_panel_container: PanelContainer = $dices_main_PanelContainer
@onready var you_were_attacked_question_panel: PanelContainer = %you_were_attacked_question_panel

@onready var magical_damage_button: Button = $type_of_damage_choosePanelContainer/type_of_damage_choose_VBoxContainer/HBoxContainer/magical_damage_Button
@onready var cancel_damage_type_button: Button = $type_of_damage_choosePanelContainer/type_of_damage_choose_VBoxContainer/cancel_damage_type_Button

const PAUSE_MENU_SCENE = preload("res://scenes/gui/pause_menu.tscn")
var pause_menu: Control
var items_action_button: Button

@onready var make_action_button: Button = $middle_up_HBoxContainer/make_action_Button
var actions_dropdown_panel: PanelContainer
var _actions_is_closing: bool = false
var _actions_tween: Tween = null
const STYLE_ACTIONS_PANEL: StyleBoxFlat = preload("res://styles/panels/panel_micro_card.tres")

var gui_windows_dictionary: Dictionary = {}

var phantasm_action_button: Button
var unmount_action_button: Button

const SKILLS_WINDOW_SCENE = preload("res://scenes/gui/skills_window.tscn")
var skills_window: PanelContainer

const BATTLE_LOG_WINDOW_SCENE = preload("res://scenes/gui/battle_log_window.tscn")
var battle_log_window: Control

const CHOICE_WINDOW_SCENE = preload("res://scenes/gui/choice_window.tscn")
var choice_window: PanelContainer

func _ready() -> void:
	
	skills_window = SKILLS_WINDOW_SCENE.instantiate()
	add_child(skills_window)
	skills_window.setup(self, players_handler)
	skills_window.use_skill_requested.connect(_on_skills_window_use_requested)
	skills_window.close_requested.connect(func(): hide_all_gui_windows("all"))
	
	choice_window = CHOICE_WINDOW_SCENE.instantiate()
	add_child(choice_window)
	choice_window.setup(players_handler)
	choice_window.choice_confirmed.connect(_on_choice_window_confirmed)
	choice_window.cancel_requested.connect(cancel_active_cancellable_request)
	
	
	gui_windows_dictionary = {
		"skill_info_tab_container": [skills_window],
		"actions_buttons": [actions_choose_v_box_container],
		"choose_sprite": [choose_sprite_main_v_box_container],
		"damage_type": [type_of_damage_choose_panel_container],
		"are_you_sure": [are_you_sure_panel_container],
		"dices": [dices_main_panel_container],
		"you_were_attacked": [you_were_attacked_question_panel],
		"choose_effect": [choice_window],
	}
	
	# Подключаем сигналы один раз — без утечек и дубликатов
	field.new_cell_position_selected.connect(_on_new_cell_position_selected)
	field.cell_selected.connect(_on_field_cell_selected)
	choose_sprite_main_v_box_container.char_info_selected_confirmed.connect(_on_char_info_selected_confirmed)
	you_were_attacked_question_panel.defense_action_chosen.connect(_on_defense_action_chosen)
	
	var skip_turn_btn := Button.new()
	skip_turn_btn.text = "Skip Turn"
	skip_turn_btn.add_to_group("host_ui")
	skip_turn_btn.visible = false
	skip_turn_btn.pressed.connect(func(): fsm.host_force_skip())
	$left_up_VBoxContainer.add_child(skip_turn_btn)
	
	game_hud = HUD_SCENE.instantiate()
	add_child(game_hud)
	move_child(game_hud, 0) # чтобы модальные окна (actions, dices, confirm) всегда рисовались поверх HUD
	game_hud.setup(self, players_handler)
	
	# В _ready() после создания game_hud:
	gui_windows_dictionary["servant_info"] = [game_hud.servant_profile]
	gui_windows_dictionary["diplomacy_readonly"] = [game_hud.servant_info_panel_container]
	gui_windows_dictionary["teams_window"] = [game_hud.teams_window]
	
	
	skill_action_button.pressed.connect(_on_show_skills_button_pressed)
	
	phantasm_action_button = Button.new()
	phantasm_action_button.text = "Phantasm"
	phantasm_action_button.theme_type_variation = &"ButtonAction"
	phantasm_action_button.pressed.connect(_on_phantasm_action_button_pressed)
	actions_choose_v_box_container.add_child(phantasm_action_button)
	actions_choose_v_box_container.move_child(phantasm_action_button, 3)
	
	unmount_action_button = Button.new()
	unmount_action_button.text = "Unmount"
	unmount_action_button.theme_type_variation = &"ButtonAction"
	unmount_action_button.visible = false
	unmount_action_button.pressed.connect(_on_unmount_action_button_pressed)
	actions_choose_v_box_container.add_child(unmount_action_button)
	actions_choose_v_box_container.move_child(unmount_action_button, 4)
	
	items_action_button = Button.new()
	items_action_button.text = "Items"
	items_action_button.theme_type_variation = &"ButtonAction"
	items_action_button.visible = false
	items_action_button.pressed.connect(func():
		hide_all_gui_windows("all")
		NetworkManager.send_action("Use Item Requested")
	)
	actions_choose_v_box_container.add_child(items_action_button)
	actions_choose_v_box_container.move_child(items_action_button, 5)
	
	# Оборачиваем список действий в выпадающую панель под кнопкой MAKE ACTION
	actions_dropdown_panel = PanelContainer.new()
	actions_dropdown_panel.name = "ActionsDropdownPanel"
	actions_dropdown_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	actions_dropdown_panel.add_theme_stylebox_override("panel", STYLE_ACTIONS_PANEL)
	actions_dropdown_panel.visible = false
	add_child(actions_dropdown_panel)
	if is_instance_valid(pause_menu):
		move_child(actions_dropdown_panel, pause_menu.get_index())

	actions_choose_v_box_container.add_theme_constant_override("separation", 3)
	actions_choose_v_box_container.visible = true
	actions_choose_v_box_container.reparent(actions_dropdown_panel)
	# Приводим пункты меню к пропорциональному размеру под кнопкой
	for child in actions_choose_v_box_container.get_children():
		if child is Button:
			child.add_theme_font_size_override("font_size", 14)

	get_viewport().size_changed.connect(_on_actions_anchor_changed)
	make_action_button.item_rect_changed.connect(_on_actions_anchor_changed)
	call_deferred("_sync_make_action_width")
	
	gui_windows_dictionary["actions_buttons"] = [actions_dropdown_panel]
	
	var log_btn := Button.new()
	log_btn.text = "UI_LOG_BUTTON"
	log_btn.pressed.connect(func():
		if is_instance_valid(game_hud):
			game_hud.toggle_log()
	)
	right_botton_vbox.add_child(log_btn)
	
	var lang_btn := Button.new()
	lang_btn.text = "Lang: " + TranslationServer.get_locale().left(2).to_upper()
	lang_btn.pressed.connect(func():
		var next_loc: String = Globals.cycle_language()
		lang_btn.text = "Lang: " + next_loc.to_upper()
		if is_instance_valid(choice_window) and choice_window.visible:
			choice_window.refresh_language()
		if skills_window.visible:
			skills_window.refresh_for_char_info(Globals.current_self_char_info)
			show_skill_info_tab()
		refresh_hud()
	)
	right_botton_vbox.add_child(lang_btn)
	
	if OS.has_feature("editor"):
		var free_np_btn := Button.new()
		free_np_btn.text = "+6 NP (Debug)"
		free_np_btn.pressed.connect(func(): NetworkManager.send_action("Debug Add NP"))
		$left_up_VBoxContainer.add_child(free_np_btn)
	
	if not OS.has_feature("editor"):
		var hl_btn: Node = $left_up_VBoxContainer.get_node_or_null("highlight_all_Button")
		if hl_btn != null:
			hl_btn.remove_from_group("host_ui")
			hl_btn.visible = false
			
	var return_menu_btn := Button.new()
	return_menu_btn.text = "UI_RETURN_MENU"
	return_menu_btn.theme_type_variation = &"ButtonDanger"
	return_menu_btn.pressed.connect(_on_return_to_menu_button_pressed)
	$left_up_VBoxContainer.add_child(return_menu_btn)
	
	battle_log_window = BATTLE_LOG_WINDOW_SCENE.instantiate()
	add_child(battle_log_window)
	game_hud.log_updated.connect(battle_log_window.append_live)
	
	#always on botton for it to be above
	pause_menu = PAUSE_MENU_SCENE.instantiate()
	add_child(pause_menu)
	pause_menu.setup(players_handler)
	pause_menu.teams_requested.connect(func():
		if is_instance_valid(game_hud):
			game_hud._on_teams_button_pressed()
	)
	pause_menu.log_requested.connect(func():
		battle_log_window.open_with_text(game_hud.get_full_log_text())
	)
	pause_menu.skip_turn_requested.connect(func(): fsm.host_force_skip())
	pause_menu.surrender_requested.connect(func():
		players_handler.rpc_id(1, "request_surrender_rpc")
	)
	pause_menu.return_to_menu_requested.connect(func(): main_menu.return_to_main_menu())
	pause_menu.language_changed.connect(func():
		if is_instance_valid(skills_window) and skills_window.visible:
			skills_window.refresh_for_char_info(Globals.current_self_char_info)
		refresh_hud()
	)
	pause_menu.settings_overlay.settings_changed.connect(func():
		if is_instance_valid(choice_window) and choice_window.visible:
			choice_window.refresh_language()
		if is_instance_valid(skills_window) and skills_window.visible:
			skills_window.refresh_for_char_info(Globals.current_self_char_info)
		refresh_hud()
	)
	
	hide_all_gui_windows("all")
	info_panel_container.visible = false

func _on_return_to_menu_button_pressed() -> void:
	if Globals.is_game_over:
		main_menu.return_to_main_menu()
		return
	var dlg := ConfirmationDialog.new()
	dlg.title = Loc.resolve("UI_RETURN_MENU")
	dlg.dialog_text = Loc.resolve("UI_RETURN_MENU_CONFIRM")
	dlg.confirmed.connect(func():
		dlg.queue_free()
		main_menu.return_to_main_menu()
	)
	dlg.canceled.connect(dlg.queue_free)
	add_child(dlg)
	dlg.popup_centered()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if is_instance_valid(actions_dropdown_panel) and actions_dropdown_panel.visible:
			var click_pos: Vector2 = event.position
			if not actions_dropdown_panel.get_global_rect().has_point(click_pos) and not make_action_button.get_global_rect().has_point(click_pos):
				_close_actions_dropdown()
	if not (event is InputEventKey and event.pressed and not event.is_echo()):
		return
	if event.keycode == KEY_ESCAPE:
		if is_instance_valid(battle_log_window) and battle_log_window.visible:
			battle_log_window.close_window()
			return
		if is_instance_valid(pause_menu) and pause_menu.handle_escape():
			return
		if is_instance_valid(main_menu) and main_menu.main_menu_gui.visible:
			return
		if current_input_request != null and current_input_request.allow_cancel:
			cancel_active_cancellable_request()
			return
		if _has_any_free_window_open():
			hide_all_gui_windows("all")
			return
		if is_instance_valid(pause_menu):
			pause_menu.open_menu()
	elif event.keycode == KEY_QUOTELEFT or event.keycode == KEY_F2:
		if is_instance_valid(game_hud):
			game_hud.toggle_log()

func _has_any_free_window_open() -> bool:
	for key in ["skill_info_tab_container", "actions_buttons", "servant_info", "diplomacy_readonly", "teams_window"]:
		if gui_windows_dictionary.has(key):
			for w in gui_windows_dictionary[key]:
				if is_instance_valid(w) and w.visible:
					if w == actions_dropdown_panel and _actions_is_closing:
						continue
					return true
	if current_input_request == null:
		for key in ["damage_type", "dices"]:
			if gui_windows_dictionary.has(key):
				for w in gui_windows_dictionary[key]:
					if is_instance_valid(w) and w.visible:
						return true
	return false

# ==========================================
# ЕДИНЫЙ ДИСПЕТЧЕР ЗАПРОСОВ ОТ СЕРВЕРА
# ==========================================

@rpc("authority", "call_local", "reliable")
func handle_input_request_from_server(request_dic: Dictionary) -> void:
	var req: InputRequest = InputRequest.from_dictionary(request_dic)
	current_input_request = req
	hide_all_gui_windows("all")
	
	print("GUI received InputRequest: ", InputRequest.Type.find_key(req.type), " payload=", req.payload)
	
	match req.type:
		InputRequest.Type.CELL_SELECT:
			var cells: Array = req.payload.get("cells", [])
			var prompt_text: String = Loc.resolve(req.payload.get("prompt_text", ""))
			if prompt_text != "":
				show_info_label_with_text(prompt_text)
			field.highlight_cells(cells)
		
		InputRequest.Type.NEW_CELL_PLACE:
			var prompt_text: String = Loc.resolve(req.payload.get("prompt_text", Loc.t("PROMPT_NEW_CELL")))
			show_info_label_with_text(prompt_text)
			field.start_new_cell_placement(int(req.payload.get("connections", 2)))
		
		InputRequest.Type.CHAR_SELECT:
			var char_dics: Array = req.payload.get("char_info_dics", [])
			var char_infos: Array = []
			for dic in char_dics:
				var ci = CharInfo.from_dictionary(dic)
				if ci != null:
					char_infos.append(ci)
			var prompt_text: String = Loc.resolve(req.payload.get("prompt_text", ""))
			if prompt_text != "":
				show_info_label_with_text(prompt_text)
			choose_sprite_main_v_box_container.add_char_infos(char_infos)
			choose_sprite_main_v_box_container.visible = true
			
		InputRequest.Type.CONFIRM:
			are_you_sure_label.text = Loc.resolve(req.payload.get("question", "Are you sure?"))
			are_you_sure_agree_button.text = Loc.resolve(req.payload.get("agree_text", "Yes"))
			are_you_sure_disagree_button.text = Loc.resolve(req.payload.get("disagree_text", "No"))
			are_you_sure_panel_container.visible = true
			
		InputRequest.Type.DICE_ROLL:
			var label_text: String = Loc.resolve(req.payload.get("label", ""))
			if label_text != "":
				show_info_label_with_text(label_text)
			dices_main_panel_container.prepare_for_roll()
			dices_main_panel_container.visible = true
			
		InputRequest.Type.DEFENSE_REACTION:
			you_were_attacked_question_panel.show_for_request(req.payload)
			
		InputRequest.Type.DAMAGE_TYPE:
			magical_damage_button.disabled = not req.payload.get("can_magic", false)
			cancel_damage_type_button.visible = req.allow_cancel
			type_of_damage_choose_panel_container.visible = true
			
		InputRequest.Type.CHOICE_LIST:
			choice_window.open_with_payload(req.payload, req.allow_cancel)
			
		_:
			push_error("GUI: Unhandled InputRequest type = ", req.type)

func is_choice_menu_open(menu_id: String) -> bool:
	if current_input_request == null or current_input_request.type != InputRequest.Type.CHOICE_LIST:
		return false
	return str(current_input_request.payload.get("menu_id", "")) == menu_id

func cancel_active_cancellable_request() -> void:
	info_panel_container.visible = false
	info_label.text = ""
	if current_input_request != null and current_input_request.allow_cancel:
		field.clear_highlight()
		field.stop_new_cell_placement()
		players_handler.clear_enemies_highlight()
		hide_all_gui_windows("all")
		_complete_current_input_request({"cancelled": true})

func _complete_current_input_request(response_data: Dictionary) -> void:
	if current_input_request == null:
		return
	var req_id: String = current_input_request.request_id
	current_input_request = null
	NetworkManager.send_input_response(req_id, response_data)

# --- Ответы виджетов на InputRequest ---

func _on_field_cell_selected(cell_id: int) -> void:
	if current_input_request != null and current_input_request.type == InputRequest.Type.CELL_SELECT:
		_complete_current_input_request({"cell_id": cell_id})

func _on_char_info_selected_confirmed(char_info: CharInfo) -> void:
	choose_sprite_main_v_box_container.visible = false
	if current_input_request != null and current_input_request.type == InputRequest.Type.CHAR_SELECT:
		_complete_current_input_request({"char_info_dic": char_info.to_dictionary()})

func _on_are_you_sure_agree_button_pressed() -> void:
	are_you_sure_panel_container.visible = false
	if current_input_request != null and current_input_request.type == InputRequest.Type.CONFIRM:
		_complete_current_input_request({"agreed": true})

func _on_are_you_sure_disagree_button_pressed() -> void:
	are_you_sure_panel_container.visible = false
	if current_input_request != null and current_input_request.type == InputRequest.Type.CONFIRM:
		_complete_current_input_request({"agreed": false})

func _on_dices_main_panel_container_roll_dices_button_pressed() -> void:
	if current_input_request != null and current_input_request.type == InputRequest.Type.DICE_ROLL:
		_complete_current_input_request({"roll_requested": true})

func _on_defense_action_chosen(action_name: String) -> void:
	if current_input_request != null and current_input_request.type == InputRequest.Type.DEFENSE_REACTION:
		_complete_current_input_request({"reaction": action_name})

func _on_choice_window_confirmed(choice_id: String) -> void:
	if current_input_request != null and current_input_request.type == InputRequest.Type.CHOICE_LIST:
		_complete_current_input_request({"choice_id": choice_id})

# ==========================================
# RPC ОТ СЕРВЕРА ДЛЯ ОТОБРАЖЕНИЯ UI / КУБИКОВ
# ==========================================

@rpc("authority", "call_local", "reliable")
func play_dice_roll_animation_from_server(data: Dictionary) -> void:
	if Globals.fast_sim: return
	dices_main_panel_container.visible = true
	dices_main_panel_container.roll_dices_with_result_data(data)

@rpc("authority", "call_local", "reliable")
func update_previous_roll_rpc(dice_result: Dictionary) -> void:
	if Globals.fast_sim: return
	if is_instance_valid(game_hud):
		game_hud.update_previous_roll(dice_result)

@rpc("authority", "call_local", "reliable")
func hide_dices_panel_from_server() -> void:
	dices_main_panel_container.visible = false

@rpc("authority", "call_local", "reliable")
func show_info_label_with_text_rpc(info_text: Variant) -> void:
	if Globals.fast_sim: return
	show_info_label_with_text(info_text)

@rpc("authority", "call_local", "reliable")
func show_current_state_on_client(state: int) -> void:
	if Globals.fast_sim: return
	var state_text: String = fsm.State.find_key(state)
	if is_instance_valid(game_hud):
		game_hud.update_state_text(state_text)

@rpc("authority", "call_local", "reliable")
func add_battle_log_rpc(message: Variant) -> void:
	if Globals.fast_sim: return
	if is_instance_valid(game_hud):
		game_hud.add_log_message(message)

func refresh_hud() -> void:
	if Globals.fast_sim: return
	if is_instance_valid(game_hud):
		game_hud.refresh_all()

@rpc("authority", "call_local", "reliable")
func hide_all_windows_from_server() -> void:
	hide_all_gui_windows("all")

# ==========================================
# КНОПКИ ХОСТА И ОСНОВНОГО ИНТЕРФЕЙСА
# ==========================================

func _on_regenerate_field_button_pressed(_source: BaseButton = null) -> void:
	field.rpc("rpc_generate_map_with_seed", randi_range(1, 1000))

func _on_begin_turns_button_pressed(source: BaseButton) -> void:
	var teams = split_into_teams(Globals.pu_id_player_info.keys(), Globals.teams_amount, Globals.players_per_team)
	print("teams = ", teams)
	if not field.field_generated:
		_on_regenerate_field_button_pressed()
	
	source.disabled = true
	%regenerate_field_button.disabled = true
	var teams_placement = field.distribute_players(teams)
	print("teams_placement = ", teams_placement)
	players_handler.set_initial_teams(teams)
	players_handler.generate_servants_nodes_for_all_players(teams_placement)
	players_handler.turns_handler.start_turns()

func split_into_teams(pu_ids: Array, num_teams: int, max_per_team: int) -> Dictionary:
	var teams: Dictionary = {}
	var current_index: int = 0
	var total_ids: int = pu_ids.size()
	pu_ids.shuffle()
	if num_teams * max_per_team < pu_ids.size():
		max_per_team = ceil(pu_ids.size() * 1.0 / num_teams)
	for i in range(1, num_teams + 1):
		var team_name = "team_" + str(i)
		var team_members: Array = []
		for j in range(max_per_team):
			if current_index < total_ids:
				team_members.append(pu_ids[current_index])
				current_index += 1
			else:
				break
		if team_members.size() > 0:
			teams[team_name] = team_members
		if current_index >= total_ids:
			break
	return teams

func _on_highlight_all_button_pressed() -> void:
	if cells_hightlighted:
		field.clear_highlight()
	else:
		var cell_amount = field.cell_nodes.size()
		var cells_id_to_higtlight: Array[int] = []
		for i in range(cell_amount):
			cells_id_to_higtlight.append(i)
		field.highlight_cells(cells_id_to_higtlight)
	cells_hightlighted = not cells_hightlighted

func _on_confirm_choosen_servant_button_pressed(source: BaseButton) -> void:
	var choosen_servant = $char_choosing_VBoxContainer/_HBoxContainer_3.get_current_servant()
	source.disabled = true
	NetworkManager.send_initial_servant(choosen_servant)

func show_info_label_with_text(info_text: Variant) -> void:
	info_panel_container.visible = true
	info_label.text = Loc.resolve(info_text)

func _on_make_action_button_pressed() -> void:
	if not can_open_free_gui_window():
		return
	if actions_dropdown_panel.visible and not _actions_is_closing:
		_close_actions_dropdown()
		return
	update_turn_ui_state()
	hide_all_gui_windows("all")
	_open_actions_dropdown()

func _on_cancel_action_button_pressed() -> void:
	_close_actions_dropdown()

func _on_move_action_button_pressed() -> void:
	_close_actions_dropdown(true)
	NetworkManager.send_action("Move Requested")

func _sync_make_action_width() -> void:
	if not is_instance_valid(actions_dropdown_panel) or not is_instance_valid(make_action_button):
		return
	var menu_min_w: float = actions_dropdown_panel.get_combined_minimum_size().x
	if absf(make_action_button.custom_minimum_size.x - menu_min_w) > 0.5:
		make_action_button.custom_minimum_size.x = menu_min_w

func _on_actions_anchor_changed() -> void:
	if is_instance_valid(actions_dropdown_panel) and actions_dropdown_panel.visible:
		_update_actions_dropdown_geometry()

func _update_actions_dropdown_geometry() -> void:
	if not is_instance_valid(actions_dropdown_panel) or not is_instance_valid(make_action_button):
		return
	var btn_rect: Rect2 = make_action_button.get_global_rect()
	var target_size: Vector2 = actions_dropdown_panel.get_combined_minimum_size()
	var w: float = maxf(btn_rect.size.x, target_size.x)
	actions_dropdown_panel.size = Vector2(w, target_size.y)

	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var pos := Vector2(btn_rect.position.x, btn_rect.end.y)
	if pos.x + w > vp_size.x - 8.0:
		pos.x = vp_size.x - w - 8.0
	if pos.y + target_size.y > vp_size.y - 8.0:
		pos.y = maxf(8.0, btn_rect.position.y - target_size.y)
	actions_dropdown_panel.position = Vector2(maxf(8.0, pos.x), pos.y)

func _open_actions_dropdown() -> void:
	if not is_instance_valid(actions_dropdown_panel) or not is_instance_valid(make_action_button):
		return
	var was_closing: bool = _actions_is_closing
	_actions_is_closing = false
	if _actions_tween != null:
		_actions_tween.kill()
		_actions_tween = null

	_sync_make_action_width()
	actions_dropdown_panel.visible = true
	actions_dropdown_panel.reset_size()
	_update_actions_dropdown_geometry()
	actions_dropdown_panel.pivot_offset = Vector2.ZERO

	if not was_closing:
		actions_dropdown_panel.scale = Vector2(1.0, 0.0)
		actions_dropdown_panel.modulate.a = 0.0

	var dur: float = Globals.get_anim_duration(0.14, 0.02)
	_actions_tween = create_tween().set_parallel(true)
	_actions_tween.tween_property(actions_dropdown_panel, "scale:y", 1.0, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_actions_tween.tween_property(actions_dropdown_panel, "modulate:a", 1.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _close_actions_dropdown(instant: bool = false) -> void:
	if not is_instance_valid(actions_dropdown_panel) or not actions_dropdown_panel.visible:
		return
	if _actions_is_closing and not instant:
		return
	if _actions_tween != null:
		_actions_tween.kill()
		_actions_tween = null

	if instant:
		_actions_is_closing = false
		actions_dropdown_panel.scale = Vector2.ONE
		actions_dropdown_panel.modulate = Color.WHITE
		actions_dropdown_panel.visible = false
		return

	_actions_is_closing = true
	actions_dropdown_panel.pivot_offset = Vector2.ZERO
	var dur: float = Globals.get_anim_duration(0.11, 0.02)
	_actions_tween = create_tween().set_parallel(true)
	_actions_tween.tween_property(actions_dropdown_panel, "scale:y", 0.0, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_actions_tween.tween_property(actions_dropdown_panel, "modulate:a", 0.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_actions_tween.chain().tween_callback(func():
		_actions_is_closing = false
		actions_dropdown_panel.scale = Vector2.ONE
		actions_dropdown_panel.modulate = Color.WHITE
		actions_dropdown_panel.visible = false
	)

func _on_attack_action_button_pressed() -> void:
	if not can_open_free_gui_window():
		return
	if Globals.current_self_char_info != null and Globals.current_self_char_info.is_valid():
		var immob_reason: String = players_handler.buffs_handler.get_immobilizing_buff_reason(Globals.current_self_char_info)
		if immob_reason != "":
			show_info_label_with_text(Loc.t("MSG_IMMOBILIZED", {"reason": immob_reason}))
			return
	var can_magic: bool = false
	if Globals.current_self_char_info != null and Globals.current_self_char_info.is_valid():
		can_magic = players_handler.stats_handler.can_char_info_use_magic_attack(Globals.current_self_char_info)
	magical_damage_button.disabled = not can_magic
	cancel_damage_type_button.visible = true
	hide_all_gui_windows("damage_type")

func _on_physical_damage_button_pressed() -> void:
	type_of_damage_choose_panel_container.visible = false
	if current_input_request != null and current_input_request.type == InputRequest.Type.DAMAGE_TYPE:
		_complete_current_input_request({"damage_type": Globals.DAMAGE_TYPE.PHYSICAL})
	else:
		NetworkManager.send_action("Attack Requested", null, {
			"damage_type": Globals.DAMAGE_TYPE.PHYSICAL,
			"skip_confirm": not Globals.confirm_attack
		})

func _on_magical_damage_button_pressed() -> void:
	type_of_damage_choose_panel_container.visible = false
	if current_input_request != null and current_input_request.type == InputRequest.Type.DAMAGE_TYPE:
		_complete_current_input_request({"damage_type": Globals.DAMAGE_TYPE.MAGICAL})
	else:
		NetworkManager.send_action("Attack Requested", null, {
			"damage_type": Globals.DAMAGE_TYPE.MAGICAL,
			"skip_confirm": not Globals.confirm_attack
		})

func _on_cancel_damage_type_button_pressed() -> void:
	type_of_damage_choose_panel_container.visible = false
	if current_input_request != null and current_input_request.type == InputRequest.Type.DAMAGE_TYPE and current_input_request.allow_cancel:
		_complete_current_input_request({"cancelled": true})

func _on_end_turn_button_pressed() -> void:
	NetworkManager.send_action("End Turn")

func _on_dice_show_button_pressed() -> void:
	if not can_open_free_gui_window():
		return
	dices_main_panel_container.roll_dices_button.disabled = true
	hide_all_gui_windows("dices")

# ==========================================
# ВКЛАДКА НАВЫКОВ
# ==========================================

func get_item_description(item) -> String:
	if item == null:
		return ""
	if typeof(item) == TYPE_STRING:
		return Loc.resolve(item)
	if typeof(item) == TYPE_DICTIONARY:
		if item.has("Description"):
			return Loc.resolve(item["Description"])
		return Loc.resolve(item)
	return str(item)


func show_skill_info_tab() -> void:
	if is_instance_valid(skills_window):
		skills_window.refresh_for_char_info(Globals.current_self_char_info)

func _on_show_skills_button_pressed() -> void:
	if not can_open_free_gui_window():
		return
	if not skills_window.visible:
		skills_window.refresh_for_char_info(Globals.current_self_char_info)
	hide_all_gui_windows("skill_info_tab_container")

func _on_skills_window_use_requested(skill_id: int, class_skill_id: int) -> void:
	NetworkManager.send_action("Skill Usage Request", null, {"skill_id": skill_id, "class_skill_id": class_skill_id})

# ==========================================
# ВСПОМОГАТЕЛЬНЫЕ ФУНКЦИИ GUI
# ==========================================

func get_all_children(in_node, arr := []):
	arr.push_back(in_node)
	for child in in_node.get_children():
		arr = get_all_children(child, arr)
	return arr

func hide_all_gui_windows(except_name: String = "all") -> void:
	if except_name != "servant_info" and is_instance_valid(game_hud):
		game_hud.inspected_char_info = null
	var did_changed: bool = false
	for key in gui_windows_dictionary:
		if key == except_name:
			did_changed = true
			for item in gui_windows_dictionary[key]:
				item.visible = not item.visible
		else:
			for item in gui_windows_dictionary[key]:
				item.visible = false
	if not did_changed and except_name != "all":
		push_error("wrong hide_all_gui_windows=", except_name)

@rpc("authority", "call_local", "reliable")
func cancel_current_input_request_from_server() -> void:
	current_input_request = null
	field.clear_highlight()
	players_handler.clear_enemies_highlight()
	hide_all_gui_windows("all")
	field.stop_new_cell_placement()

func _on_new_cell_position_selected(pos_2d: Vector2) -> void:
	if current_input_request != null and current_input_request.type == InputRequest.Type.NEW_CELL_PLACE:
		_complete_current_input_request({"pos_x": pos_2d.x, "pos_y": pos_2d.y})


func update_turn_ui_state() -> void:
	var is_immob: bool = false
	if Globals.current_self_char_info != null and Globals.current_self_char_info.is_valid():
		is_immob = (players_handler.buffs_handler.get_immobilizing_buff_reason(Globals.current_self_char_info) != "")
	var can_act_turn: bool = Globals.is_my_turn and not Globals.is_game_over and not is_immob
	end_turn_button.disabled = not (Globals.is_my_turn and not Globals.is_game_over)
	
	var has_ap: bool = Globals.self_action_points > 0
	var extra_moves: bool = false
	var extra_attacks: bool = false
	var can_phantasm: bool = false
	var is_mounted: bool = false
	var has_items: bool = false
	
	var summon_move_ok: bool = true
	var summon_attack_ok: bool = true
	var summon_skill_ok: bool = true
	if Globals.current_self_char_info != null and Globals.current_self_char_info.is_valid():
		var node = Globals.current_self_char_info.get_node()
		extra_moves = node.additional_moves > 0
		extra_attacks = node.additional_attack > 0
		can_phantasm = node.can_use_phantasm and (node.phantasms != null and not node.phantasms.is_empty())
		is_mounted = not node.mounts_uniq_id_array.is_empty()
		has_items = not node.items_owned.is_empty()
		if node.summon_check:
			summon_move_ok = extra_moves or (int(node.game_stats.get("kletki_moved_this_turn", 0)) < max(0, int(node.move_points)))
			summon_attack_ok = extra_attacks or (int(node.game_stats.get("attacked_this_turn", 0)) < max(0, int(node.attack_points)))
			summon_skill_ok = node.skills_enabled and (int(node.game_stats.get("skill_used_this_turn", 0)) < 1)

	move_action_button.disabled = not (can_act_turn and (has_ap or extra_moves) and summon_move_ok)
	attack_action_button.disabled = not (can_act_turn and (has_ap or extra_attacks) and summon_attack_ok)
	skill_action_button.disabled = not (can_act_turn and summon_skill_ok)
	
	if is_instance_valid(phantasm_action_button):
		phantasm_action_button.disabled = not (can_act_turn and can_phantasm)
	if is_instance_valid(unmount_action_button):
		unmount_action_button.visible = is_mounted
		unmount_action_button.disabled = not (can_act_turn and has_ap)
	if is_instance_valid(items_action_button):
		items_action_button.visible = has_items
		items_action_button.disabled = not can_act_turn
	
	_sync_make_action_width()

func _on_phantasm_action_button_pressed() -> void:
	hide_all_gui_windows("all")
	NetworkManager.send_action("Phantasm Menu Requested")

func _on_unmount_action_button_pressed() -> void:
	hide_all_gui_windows("all")
	NetworkManager.send_action("Unmount Requested")

func can_open_free_gui_window() -> bool:
	if current_input_request == null:
		return true
	if current_input_request.allow_cancel:
		cancel_active_cancellable_request()
		return true
	# Обязательное окно (защита, бросок кубика, подтверждение) — не даём его перекрыть!
	return false

# Добавить два RPC-метода рядом с play_dice_roll_animation_from_server:
@rpc("authority", "call_local", "reliable")
func show_shared_dice_roll_rpc(roller_dic: Dictionary, action_label: String, dice_result: Dictionary) -> void:
	if Globals.fast_sim: return
	if is_instance_valid(game_hud):
		game_hud.show_shared_dice_roll(roller_dic, action_label, dice_result)

@rpc("authority", "call_local", "reliable")
func show_combat_alert_rpc(msg_payload: Variant) -> void:
	if Globals.fast_sim: return
	if is_instance_valid(game_hud):
		game_hud.show_combat_alert(msg_payload)

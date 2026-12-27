extends Node3D

@onready var connect_scene_node_3d: Node3D = %connect_scene_node3d
@onready var host_scene_node_3d: Node3D = %host_scene_node3d

@onready var main_menu_gui: CanvasLayer = %main_menu_gui
@onready var logo_texture_rect: TextureRect = %logo_TextureRect
@onready var start_screen: VBoxContainer = %start_screen
@onready var host_gui: Control = %HOST_GUI
@onready var connect_gui: Control = %CONNECT_GUI
@onready var settings_screen: Control = %Settings_screen
@onready var back_button: Button = %back_Button

@onready var players_h_box_container: HBoxContainer = %players_HBoxContainer
@onready var players_count_spin_box: SpinBox = %players_count_SpinBox
@onready var teams_count_spin_box: SpinBox = %teams_count_SpinBox
@onready var host_port_line_edit: LineEdit = %host_port_LineEdit
@onready var host_nickname_line_edit: LineEdit = %host_nickname_LineEdit
@onready var server_start_button: Button = %server_start_button
@onready var start_game_button: Button = %start_game_button

@onready var game_field: Node3D = %GameField
@onready var gui: CanvasLayer = %GUI

@onready var bot_difficulty_option_button: OptionButton = %bot_difficulty_OptionButton
@onready var add_bot_button: Button = %add_bot_Button
@onready var remove_bot_button: Button = %remove_bot_Button

@onready var servant_creator: Control = %Servant_creator

@onready var version_label: Label = %version_Label
@onready var host_ip_option_button: OptionButton = %host_ip_OptionButton
@onready var upnp_check_box: CheckBox = %upnp_CheckBox
@onready var host_status_label: Label = %host_status_Label

var _tex_datafound: Texture2D = null
var _tex_datalost: Texture2D = null
var _slot_nodes: Array[Control] = []

func _ready() -> void:
	gui.visible = false
	for node in get_tree().get_nodes_in_group("host_ui"):
		node.visible = false
	
	NetworkManager._bind_scene_nodes()
	host_scene_node_3d.field = game_field
	host_scene_node_3d.gui = gui
	connect_scene_node_3d.field = game_field
	_load_optional_textures()
	for child in players_h_box_container.get_children():
		_slot_nodes.append(child)
		
	host_nickname_line_edit.max_length = Globals.MAX_NICKNAME_SIZE
	%connect_nickname_LineEdit.max_length = Globals.MAX_NICKNAME_SIZE
	
	version_label.text = "v" + Globals.GAME_VERSION
	host_nickname_line_edit.text = Globals.self_nickname if Globals.self_nickname != "Player" else "Host"
	%connect_nickname_LineEdit.text = Globals.self_nickname
	%IP_LineEdit.text = Globals.last_connect_ip
	%PORT_LineEdit.text = Globals.last_connect_port
	_populate_host_ips()
	
	bot_difficulty_option_button.clip_text = true
	_refresh_bot_profiles_dropdown()
	
	if Globals.needs_memory_warning_prompt:
		call_deferred("_show_memory_warning_dialog")
	
	_show_screen("start")
	update_lobby_slots()
	
	if Globals.characters == null or Globals.characters.is_empty():
		call_deferred("_show_no_servants_dialog")

func _show_no_servants_dialog() -> void:
	var dlg := AcceptDialog.new()
	dlg.title = Loc.resolve("ERR_NO_SERVANTS_TITLE")
	dlg.dialog_text = Loc.resolve(Loc.t("ERR_NO_SERVANTS_TEXT", {"path": Globals.get_game_root_dir().path_join("servants")}))
	dlg.confirmed.connect(dlg.queue_free)
	dlg.canceled.connect(dlg.queue_free)
	main_menu_gui.add_child(dlg)
	dlg.popup_centered()

func return_to_main_menu() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	Globals.reset_match_state()
	get_tree().reload_current_scene()

func _load_optional_textures() -> void:
	if ResourceLoader.exists("res://images/logo.png"):
		logo_texture_rect.texture = load("res://images/logo.png")
	else:
		logo_texture_rect.visible = false
	if ResourceLoader.exists("res://images/datafound.png"):
		_tex_datafound = load("res://images/datafound.png")
	if ResourceLoader.exists("res://images/datalost.png"):
		_tex_datalost = load("res://images/datalost.png")

func _show_screen(screen_name: String) -> void:
	main_menu_gui.visible = true
	start_screen.visible = (screen_name == "start")
	logo_texture_rect.visible = (screen_name == "start" and logo_texture_rect.texture != null)
	host_gui.visible = (screen_name == "host")
	connect_gui.visible = (screen_name == "connect")
	settings_screen.visible = (screen_name == "settings")
	back_button.visible = (screen_name != "start")
	servant_creator.visible = (screen_name == "creator")
	version_label.visible = (screen_name == "start")

func _populate_host_ips() -> void:
	host_ip_option_button.clear()
	var ips: Array[String] = []
	for addr in IP.get_local_addresses():
		# Берём только IPv4 без localhost и link-local 169.254.*
		if addr.contains(":") or addr == "127.0.0.1" or addr.begins_with("169.254."):
			continue
		if not (addr in ips):
			ips.append(addr)
	# Сортируем: VPN (26.* Radmin / 10.*) и LAN (192.168.*) выше остальных
	ips.sort_custom(func(a: String, b: String):
		var pa: int = 0 if a.begins_with("26.") else (1 if a.begins_with("192.168.") else 2)
		var pb: int = 0 if b.begins_with("26.") else (1 if b.begins_with("192.168.") else 2)
		return pa < pb
	)
	ips.append("127.0.0.1")
	for ip_str in ips:
		host_ip_option_button.add_item(ip_str)

func _on_host_button_pressed() -> void:
	Globals.host_or_user = "host"
	if not server_start_button.disabled:
		host_status_label.text = ""
		if not OS.has_feature("editor"):
			host_port_line_edit.text = str(randi_range(10000, 60000))
		else:
			host_port_line_edit.text = "1234"
	_populate_host_ips()
	_refresh_bot_profiles_dropdown()
	_show_screen("host")
	update_lobby_slots()

func _on_copy_ip_button_pressed() -> void:
	var ip_str: String = host_ip_option_button.get_item_text(max(0, host_ip_option_button.selected))
	var port_str: String = host_port_line_edit.text.strip_edges()
	var full_addr: String = "%s:%s" % [ip_str, port_str]
	DisplayServer.clipboard_set(full_addr)
	host_status_label.text = Loc.resolve(Loc.t("LOBBY_COPIED_ADDRESS", {"address": full_addr}))

func _on_connect_button_pressed() -> void:
	Globals.host_or_user = "user"
	_show_screen("connect")

func _on_settings_button_pressed() -> void:
	_show_screen("settings")

func _on_open_folder_button_pressed() -> void:
	var dir_path: String = Globals.get_game_root_dir()
	var err: Error = OS.shell_open(dir_path)
	if err != OK:
		push_warning("Failed to open folder: ", dir_path, " err=", err)

func _on_back_button_pressed() -> void:
	_show_screen("start")

func _on_players_count_spin_box_value_changed(value: float) -> void:
	if teams_count_spin_box.value > value:
		teams_count_spin_box.value = value
	_sync_team_settings()
	update_lobby_slots()

func _on_teams_count_spin_box_value_changed(value: float) -> void:
	if value > players_count_spin_box.value:
		teams_count_spin_box.value = players_count_spin_box.value
	_sync_team_settings()

func _sync_team_settings() -> void:
	var p_count: int = max(1, int(players_count_spin_box.value))
	var t_count: int = clamp(int(teams_count_spin_box.value), 1, p_count)
	Globals.teams_amount = t_count
	Globals.players_per_team = max(1, int(ceil(float(p_count) / float(t_count))))

func update_lobby_slots() -> void:
	var max_visible: int = int(players_count_spin_box.value)
	var ordered_puids: Array[String] = []
	if Globals.pu_id_player_info.has(Globals.self_pu_id):
		ordered_puids.append(Globals.self_pu_id)
	for puid in Globals.pu_id_player_info.keys():
		if puid != Globals.self_pu_id:
			ordered_puids.append(puid)
			
	for i in range(_slot_nodes.size()):
		var slot: Control = _slot_nodes[i]
		slot.visible = (i < max_visible)
		if not slot.visible:
			continue
		var tex_rect: TextureRect = slot.get_node("TextureRect")
		var lbl: Label = slot.get_node("Label")
		
		if i < ordered_puids.size():
			var puid: String = ordered_puids[i]
			var info: PeerInfo = Globals.pu_id_player_info[puid]
			var is_connected: bool = (info.current_peer_id > 0) or info.is_bot
			var nick: String = info.nickname if info.nickname != "" else puid.substr(0, 6)
			lbl.text = ("%s (Host)" % nick) if puid == Globals.self_pu_id else nick
			tex_rect.texture = _tex_datafound if is_connected else _tex_datalost
		elif i == 0 and ordered_puids.is_empty():
			var preview_nick: String = host_nickname_line_edit.text.strip_edges()
			lbl.text = "%s (Host)" % (preview_nick if preview_nick != "" else "Host")
			tex_rect.texture = _tex_datafound
		else:
			lbl.text = Loc.resolve("LOBBY_SLOT_EMPTY")
			tex_rect.texture = _tex_datalost

func _on_server_start_button_pressed() -> void:
	var port: int = host_scene_node_3d.PORT
	if host_port_line_edit.text.strip_edges().is_valid_int():
		port = clamp(int(host_port_line_edit.text.strip_edges()), 1024, 65535)
	var nick: String = host_nickname_line_edit.text.strip_edges()
	if nick.is_empty():
		nick = "Host"
		host_nickname_line_edit.text = nick
		
	_sync_team_settings()
	var bound_port: int = host_scene_node_3d.start_host(port, nick, upnp_check_box.button_pressed)
	if bound_port <= 0:
		host_status_label.text = Loc.resolve(Loc.t("LOBBY_HOST_FAILED", {"port": port}))
		return
		
	host_port_line_edit.text = str(bound_port)
	Globals.self_nickname = nick
	Globals.save_user_settings()
	
	host_port_line_edit.editable = false
	host_nickname_line_edit.editable = false
	upnp_check_box.disabled = true
	back_button.visible = false
	server_start_button.disabled = true
	server_start_button.text = "PORT: %d" % bound_port
	start_game_button.visible = true
	add_bot_button.disabled = false
	remove_bot_button.disabled = false
	host_status_label.text = Loc.resolve(Loc.t("LOBBY_HOST_STARTED", {"port": bound_port}))
	update_lobby_slots()

func _on_quit_button_pressed() -> void:
	get_tree().quit()

func _on_start_game_button_pressed() -> void:
	_sync_team_settings()
	for node in get_tree().get_nodes_in_group("host_ui"):
		node.visible = true
	Globals.is_in_char_select = true
	game_start_button_pressed_by_host()
	rpc("show_game_field")

func game_start_button_pressed_by_host() -> void:
	rpc("hide_host_and_user_gui_and_show_main_gui")

@rpc("authority", "reliable", "call_local")
func hide_host_and_user_gui_and_show_main_gui() -> void:
	main_menu_gui.visible = false
	connect_gui.visible = false
	host_gui.visible = false
	settings_screen.visible = false
	gui.visible = true
	servant_creator.visible = false

func _on_creator_button_pressed() -> void:
	servant_creator.refresh_tab_titles()
	servant_creator.refresh_existing_servants()
	servant_creator.refresh_sprite_stats()
	_show_screen("creator")

@rpc("authority", "reliable", "call_local")
func show_game_field() -> void:
	game_field.visible = true
	$"../main_game_holder_node3d/GUI/char_choosing_VBoxContainer".visible = true

func _on_add_bot_button_pressed() -> void:
	if Globals.pu_id_player_info.size() >= 6:
		return
	var sel_idx: int = max(0, bot_difficulty_option_button.selected)
	var meta_val = bot_difficulty_option_button.get_item_metadata(sel_idx)
	var added: bool = false
	if typeof(meta_val) == TYPE_DICTIONARY and str(meta_val.get("kind", "")) == "profile":
		added = host_scene_node_3d.add_bot("Hard", meta_val.get("profile", {}))
	else:
		var diff: String = str(meta_val.get("difficulty", "Normal")) if typeof(meta_val) == TYPE_DICTIONARY else "Normal"
		added = host_scene_node_3d.add_bot(diff)
	if added:
		if int(players_count_spin_box.value) < Globals.pu_id_player_info.size():
			players_count_spin_box.value = Globals.pu_id_player_info.size()
		update_lobby_slots()

func _on_remove_bot_button_pressed() -> void:
	if host_scene_node_3d.remove_last_bot():
		update_lobby_slots()

func _show_memory_warning_dialog() -> void:
	var dlg := AcceptDialog.new()
	dlg.title = Loc.resolve("MEM_WARN_TITLE")
	dlg.dialog_text = Loc.resolve(Loc.t("MEM_WARN_TEXT", {
		"count": Globals.total_sprites_count,
		"mb_full": int(round(Globals.estimated_sprites_ram_mb)),
		"mb_small": int(round(Globals.estimated_compressed_ram_mb)),
		"limit": int(Globals.SPRITE_MEMORY_WARNING_MB)
	}))
	dlg.ok_button_text = Loc.resolve("MEM_OPT_DISK")
	dlg.add_button(Loc.resolve(Loc.t("MEM_OPT_RAM_RESIZE", {"mb": int(round(Globals.estimated_compressed_ram_mb))})), false, "memory_compressed")
	dlg.add_button(Loc.resolve("MEM_OPT_SHRINK_FILES"), false, "shrink_files")
	dlg.add_button(Loc.resolve(Loc.t("MEM_OPT_KEEP_FULL", {"mb": int(round(Globals.estimated_sprites_ram_mb))})), false, "memory_full")
	
	dlg.confirmed.connect(func():
		Globals.apply_store_type(Globals.Servants_store_type.Disk, true)
		settings_screen.refresh_ui()
		dlg.queue_free()
	)
	dlg.custom_action.connect(func(action_name: String):
		match action_name:
			"memory_compressed":
				Globals.apply_store_type(Globals.Servants_store_type.Memory_Compressed, true)
			"shrink_files":
				Globals.optimize_servant_png_files_on_disk(Globals.SPRITE_COMPRESSED_MAX_DIM)
				Globals.apply_store_type(Globals.Servants_store_type.Memory, true)
			"memory_full":
				Globals.apply_store_type(Globals.Servants_store_type.Memory, true)
		settings_screen.refresh_ui()
		dlg.hide()
		dlg.queue_free()
	)
	dlg.canceled.connect(func():
		Globals.apply_store_type(Globals.Servants_store_type.Disk, false)
		settings_screen.refresh_ui()
		dlg.queue_free()
	)
	main_menu_gui.add_child(dlg)
	dlg.popup_centered()

func _refresh_bot_profiles_dropdown() -> void:
	if Globals.fast_sim:
		return
	var prev_text: String = ""
	if bot_difficulty_option_button.selected >= 0:
		prev_text = bot_difficulty_option_button.get_item_text(bot_difficulty_option_button.selected)

	bot_difficulty_option_button.clear()
	for diff_item in [["BOT_EASY", "Easy"], ["BOT_NORMAL", "Normal"], ["BOT_HARD", "Hard"]]:
		bot_difficulty_option_button.add_item(diff_item[0])
		bot_difficulty_option_button.set_item_metadata(
			bot_difficulty_option_button.item_count - 1,
			{"kind": "builtin", "difficulty": diff_item[1]}
		)

	BotWeights.ensure_example_profile(Globals.bot_weights_folder)
	for prof in BotWeights.list_available_profiles(Globals.bot_weights_folder):
		var meta: Dictionary = prof.get("meta", {})
		var label: String = "[JSON] %s" % str(meta.get("name", "Custom"))
		bot_difficulty_option_button.add_item(label)
		bot_difficulty_option_button.set_item_metadata(
			bot_difficulty_option_button.item_count - 1,
			{"kind": "profile", "profile": prof}
		)

	var restored: bool = false
	if prev_text != "":
		for i in range(bot_difficulty_option_button.item_count):
			if bot_difficulty_option_button.get_item_text(i) == prev_text:
				bot_difficulty_option_button.select(i)
				restored = true
				break
	if not restored:
		bot_difficulty_option_button.select(1) # Normal по умолчанию

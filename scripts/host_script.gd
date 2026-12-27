extends Node

const PORT = 1234
const MAX_PLAYERS = 10
const DISCONNECT_TIMEOUT = 120.0 # 2 минуты в секундах

@onready var main_menu: Node3D = $".."

@onready var gui: CanvasLayer
# Ссылка на твой генератор карты, чтобы передавать сид новым/переподключенным игрокам
@export var field: Node3D

# Храним таймеры и открытые диалоги, чтобы отменять их при успешном реконнекте
var disconnect_timers: Dictionary = {} 
var active_dialogs: Dictionary = {}

var _upnp: UPNP = null
var _upnp_mapped_port: int = -1

func _ready():
	field = main_menu.game_field
	gui = main_menu.gui
	# Убедимся, что глобальный pu_id загружен (на случай если хост тоже играет)
	Globals._load_or_generate_persistent_id()

func _exit_tree() -> void:
	if _upnp != null and _upnp_mapped_port > 0:
		_upnp.delete_port_mapping(_upnp_mapped_port, "UDP")
		_upnp = null
		_upnp_mapped_port = -1

func _ensure_refs() -> void:
	if not is_instance_valid(field) and is_instance_valid(main_menu):
		field = main_menu.game_field
	if not is_instance_valid(gui) and is_instance_valid(main_menu):
		gui = main_menu.gui

func start_host(port: int = PORT, host_nickname: String = "Host", use_upnp: bool = false) -> int:
	var peer := ENetMultiplayerPeer.new()
	var chosen_port: int = port
	var error: Error = peer.create_server(chosen_port, MAX_PLAYERS)
	
	# Если порт занят (в релизе) — пробуем до 5 свободных случайных портов
	var retries: int = 0
	while error != OK and not OS.has_feature("editor") and retries < 5:
		chosen_port = randi_range(10000, 60000)
		error = peer.create_server(chosen_port, MAX_PLAYERS)
		retries += 1
		
	if error != OK:
		print("Ошибка создания сервера на порту ", chosen_port, ": ", error)
		return -1
		
	multiplayer.multiplayer_peer = peer
	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)
	if not multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	
	print("Сервер запущен на порту ", chosen_port)
	
	Globals.self_nickname = host_nickname
	var host_info := PeerInfo.new(1)
	host_info.nickname = host_nickname
	host_info.action_points = 0
	Globals.pu_id_player_info[Globals.self_pu_id] = host_info
	Globals.peer_id_to_pu_id[1] = Globals.self_pu_id
	
	if use_upnp:
		WorkerThreadPool.add_task(_setup_upnp_worker.bind(chosen_port))
	return chosen_port

func _setup_upnp_worker(port: int) -> void:
	var u := UPNP.new()
	var disc: int = u.discover()
	if disc != UPNP.UPNP_RESULT_SUCCESS or u.get_gateway() == null or not u.get_gateway().is_valid_gateway():
		call_deferred("_on_upnp_result", false, "", port, null)
		return
	var map_res: int = u.add_port_mapping(port, port, "FateCustomWars", "UDP")
	if map_res != UPNP.UPNP_RESULT_SUCCESS:
		call_deferred("_on_upnp_result", false, "", port, null)
		return
	var ext_ip: String = u.query_external_address()
	call_deferred("_on_upnp_result", true, ext_ip, port, u)

func _on_upnp_result(success: bool, ext_ip: String, port: int, upnp_obj: UPNP) -> void:
	if success:
		_upnp = upnp_obj
		_upnp_mapped_port = port
		if ext_ip != "" and main_menu.host_ip_option_button != null:
			main_menu.host_ip_option_button.add_item(ext_ip)
			main_menu.host_ip_option_button.select(main_menu.host_ip_option_button.item_count - 1)
		main_menu.host_status_label.text = Loc.resolve(Loc.t("LOBBY_UPNP_OK", {"address": "%s:%d" % [ext_ip, port]}))
	else:
		main_menu.host_status_label.text = Loc.resolve("LOBBY_UPNP_FAILED")

# Срабатывает при любом физическом подключении (но мы еще не знаем pu_id игрока)
func _on_peer_connected(id: int):
	print("Кто-то подключился, ждем pu_id... peer_id: ", id)

# Срабатывает при физическом отключении
func _on_peer_disconnected(id: int):
	if not is_inside_tree():
		return
	_ensure_refs()
	print("Игрок отключился. peer_id: ", id)
	var disconnected_puid = ""
	Globals.peer_id_to_pu_id.erase(id)
	
	for puid in Globals.pu_id_player_info.keys():
		if Globals.pu_id_player_info[puid].current_peer_id == id:
			disconnected_puid = puid
			break
			
	if disconnected_puid != "":
		Globals.pu_id_player_info[disconnected_puid].current_peer_id = -1
		if not Globals.is_game_started and not Globals.is_in_char_select:
			Globals.pu_id_player_info.erase(disconnected_puid)
			if is_instance_valid(main_menu):
				main_menu.update_lobby_slots()
			return
		print("Потеряна связь с pu_id: ", disconnected_puid, ". Запускаем таймер.")
		_start_disconnect_timer(disconnected_puid)
		if is_instance_valid(gui):
			gui.rpc("add_battle_log_rpc", "Player %s disconnected (2 min timer started)" % Globals.pu_id_player_info[disconnected_puid].nickname)

# Запуск таймера на 2 минуты
func _start_disconnect_timer(puid: String):
	var timer = Timer.new()
	timer.wait_time = DISCONNECT_TIMEOUT
	timer.one_shot = true
	timer.timeout.connect(_on_disconnect_timeout.bind(puid))
	add_child(timer)
	timer.start()
	
	disconnect_timers[puid] = timer

# Время вышло - создаем всплывающее окно
func _on_disconnect_timeout(puid: String):
	if disconnect_timers.has(puid):
		disconnect_timers[puid].queue_free()
		disconnect_timers.erase(puid)
	if not is_inside_tree():
		return
	_ensure_refs()
	if not is_instance_valid(gui):
		return
		
	var dialog = ConfirmationDialog.new()
	dialog.title = "Игрок покинул игру"
	dialog.dialog_text = "Игрок (" + puid.substr(0, 6) + "...) отсутствует более 2 минут.\nУдалить его данные из сессии?"
	dialog.set_meta("pu_id", puid)
	
	dialog.confirmed.connect(_on_kick_confirmed.bind(dialog))
	dialog.canceled.connect(_on_kick_canceled.bind(dialog))
	
	gui.add_child(dialog)
	dialog.popup_centered()
	
	active_dialogs[puid] = dialog

# Хост подтвердил удаление
func _on_kick_confirmed(dialog: ConfirmationDialog):
	var puid: String = dialog.get_meta("pu_id")
	print("Игрок кикнут окончательно: ", puid)
	if not Globals.is_game_started:
		Globals.pu_id_player_info.erase(puid)
		main_menu.game_field.players_handler.check_if_all_players_choosed_servants()
	else:
		var ph = main_menu.game_field.players_handler
		if Globals.pu_id_player_info.has(puid):
			for unit_id in Globals.pu_id_player_info[puid].units.keys():
				var ci := CharInfo.new(puid, int(unit_id))
				if ci.is_valid() and not ci.get_node().total_dead:
					ph.damage_calculation.handle_unit_death(ci, null, true)
		var fsm = ph.fsm
		if not ph.turns_handler.is_game_over:
			if fsm.active_input_request != null and fsm.active_input_request.target_char.pu_id == puid:
				fsm.host_force_skip()
			elif fsm.active_pu_id_turn == puid and fsm.active_char_info_turn != null:
				ph.turns_handler.finish_unit_turn(fsm.active_char_info_turn)
	active_dialogs.erase(puid)
	dialog.queue_free()

# Хост нажал "Отмена" (оставляем игрока в базе)
func _on_kick_canceled(dialog: ConfirmationDialog):
	var puid = dialog.get_meta("pu_id")
	print("Хост решил подождать игрока: ", puid)
	active_dialogs.erase(puid)
	dialog.queue_free()

# ========================================================
# RPC: ПРИЕМ ДАННЫХ ОТ ИГРОКОВ И СИНХРОНИЗАЦИЯ
# ========================================================

# Эту функцию вызывает КЛИЕНТ у ХОСТА сразу после подключения
@rpc("any_peer", "call_remote", "reliable")
func rpc_register_client_puid(client_puid: String, client_nickname: String = "Player", client_version: String = ""):
	var sender_id = multiplayer.get_remote_sender_id()
	_ensure_refs()
	
	if client_version != Globals.GAME_VERSION:
		print("Отклонён клиент ", sender_id, ": несовпадение версий (", client_version, " vs ", Globals.GAME_VERSION, ")")
		main_menu.connect_scene_node_3d.rpc_id(sender_id, "rpc_version_mismatch", Globals.GAME_VERSION)
		get_tree().create_timer(0.25).timeout.connect(func():
			if multiplayer.multiplayer_peer != null:
				multiplayer.multiplayer_peer.disconnect_peer(sender_id)
		)
		return
	
	var puid_taken: bool = (client_puid == Globals.self_pu_id)
	if not puid_taken and Globals.pu_id_player_info.has(client_puid):
		var existing: PeerInfo = Globals.pu_id_player_info[client_puid]
		if existing.is_bot or existing.current_peer_id > 0:
			puid_taken = true
	if puid_taken:
		print("Отклонён клиент ", sender_id, ": pu_id уже занят (", client_puid, ")")
		main_menu.connect_scene_node_3d.rpc_id(sender_id, "rpc_kicked_with_reason", Loc.t("ERR_PUID_IN_USE"))
		get_tree().create_timer(0.25).timeout.connect(func():
			if multiplayer.multiplayer_peer != null:
				multiplayer.multiplayer_peer.disconnect_peer(sender_id)
		)
		return
		
	var clean_nick: String = client_nickname.strip_edges()
	if clean_nick.is_empty():
		clean_nick = "Player"
	
	if not Globals.pu_id_player_info.has(client_puid):
		if Globals.is_game_started:
			print("Отклонён новый игрок ", client_puid, ": матч уже идёт.")
			multiplayer.multiplayer_peer.disconnect_peer(sender_id)
			return
		print("Новый игрок присоединился: ", client_puid, " (", clean_nick, ")")
		var new_info := PeerInfo.new(sender_id)
		new_info.nickname = clean_nick
		new_info.action_points = 0
		Globals.pu_id_player_info[client_puid] = new_info
		Globals.peer_id_to_pu_id[sender_id] = client_puid
		main_menu.update_lobby_slots()
		
		if Globals.is_in_char_select:
			main_menu.rpc_id(sender_id, "hide_host_and_user_gui_and_show_main_gui")
			main_menu.rpc_id(sender_id, "show_game_field")
			if field.field_generated:
				field.rpc_id(sender_id, "rpc_generate_map_with_seed", field.map_seed)
			main_menu.game_field.players_handler.check_if_all_players_choosed_servants()
	else:
		print("Игрок ПЕРЕПОДКЛЮЧИЛСЯ: ", client_puid)
		Globals.pu_id_player_info[client_puid].current_peer_id = sender_id
		Globals.pu_id_player_info[client_puid].nickname = clean_nick
		Globals.peer_id_to_pu_id[sender_id] = client_puid
		if disconnect_timers.has(client_puid):
			disconnect_timers[client_puid].queue_free()
			disconnect_timers.erase(client_puid)
		if active_dialogs.has(client_puid):
			active_dialogs[client_puid].queue_free()
			active_dialogs.erase(client_puid)
		main_menu.update_lobby_slots()
		if Globals.is_game_started or Globals.is_in_char_select:
			NetworkManager.send_reconnect_snapshot_to_peer(sender_id, client_puid)
		gui.rpc("add_battle_log_rpc", "Player %s reconnected!" % clean_nick)

func _on_host_button_pressed() -> void:
	start_host()
	pass # Replace with function body.


func _on_start_game_button_pressed() -> void:
	main_menu.game_start_button_pressed_by_host()

func add_bot(difficulty: String = "Normal", custom_profile: Dictionary = {}) -> bool:
	if not multiplayer.is_server() or Globals.is_game_started:
		return false
	if Globals.pu_id_player_info.size() >= MAX_PLAYERS:
		return false

	var bot_count: int = 0
	for p_info: PeerInfo in Globals.pu_id_player_info.values():
		if p_info.is_bot:
			bot_count += 1

	var bot_puid: String = "bot_" + Globals.UUID.v4()
	var bot_info := PeerInfo.new(-1, true)
	if not custom_profile.is_empty():
		var prof_name: String = str(custom_profile.get("meta", {}).get("name", "Custom")).left(20)
		# Пользовательские веса работают на ветке Hard (полный скоринг без случайного отключения весов)
		bot_info.bot_difficulty = "Hard"
		bot_info.bot_weights = custom_profile.get("weights", {}).duplicate(true)
		bot_info.bot_profile_name = prof_name
		bot_info.nickname = "Bot %d (%s)" % [bot_count + 1, prof_name]
	else:
		bot_info.bot_difficulty = difficulty
		bot_info.nickname = "Bot %d (%s)" % [bot_count + 1, difficulty]
	bot_info.action_points = 0
	bot_info.starting_servant_info = _pick_random_servant_for_bot()
	Globals.pu_id_player_info[bot_puid] = bot_info
	print("Добавлен бот: ", bot_info.nickname, " -> ", bot_info.starting_servant_info)
	return true

func remove_last_bot() -> bool:
	if not multiplayer.is_server() or Globals.is_game_started:
		return false
	var keys: Array = Globals.pu_id_player_info.keys()
	for i in range(keys.size() - 1, -1, -1):
		var puid: String = keys[i]
		if Globals.pu_id_player_info[puid].is_bot:
			Globals.pu_id_player_info.erase(puid)
			return true
	return false

func _pick_random_servant_for_bot() -> Dictionary:
	var playable: Array = []
	if Globals.characters != null:
		for ch in Globals.characters:
			if not str(ch.get("Name", "")).contains("/"):
				playable.append(ch)
	if playable.is_empty():
		return {"name": "gray", "ascension": 1, "costume": 0}
	var picked: Dictionary = playable[randi() % playable.size()]
	var asc_count: int = max(1, picked.get("ascensions", []).size())
	return {
		"name": str(picked["Name"]),
		"ascension": randi_range(1, asc_count),
		"costume": 0
	}

extends Node

const IP_ADDRESS = "127.0.0.1"
const PORT = 1234

@onready var main_menu: Node3D = $".."
@export var field: Node3D

func _ready() -> void:
	field = main_menu.game_field
	Globals._load_or_generate_persistent_id()
	call_deferred("_wire_ip_paste_helper")

func _wire_ip_paste_helper() -> void:
	var ip_edit: LineEdit = main_menu.get_node_or_null("%IP_LineEdit")
	if ip_edit != null and not ip_edit.text_changed.is_connected(_on_ip_text_changed):
		ip_edit.text_changed.connect(_on_ip_text_changed)

func _on_ip_text_changed(new_text: String) -> void:
	# Если игрок вставил "26.15.42.10:41234" — автоматически раскладываем в IP и PORT
	var cleaned: String = new_text.strip_edges()
	if cleaned.contains(":"):
		var parts: PackedStringArray = cleaned.split(":")
		if parts.size() == 2 and parts[1].is_valid_int():
			main_menu.get_node("%IP_LineEdit").text = parts[0]
			main_menu.get_node("%PORT_LineEdit").text = parts[1]

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ENTER:
		if main_menu.connect_gui.visible and not main_menu.get_node("%connect_button").disabled:
			join_game()

func join_game() -> void:
	var ip_edit: LineEdit = main_menu.get_node("%IP_LineEdit")
	var port_edit: LineEdit = main_menu.get_node("%PORT_LineEdit")
	var nick_edit: LineEdit = main_menu.get_node("%connect_nickname_LineEdit")
	var connect_btn: Button = main_menu.get_node("%connect_button")
	var cancel_btn: Button = main_menu.get_node("%cancel_connect_Button")
	var status_lbl: Label = main_menu.get_node("%connect_status_Label")
	
	# Подстраховка, если "IP:PORT" ввели без срабатывания text_changed
	_on_ip_text_changed(ip_edit.text)
	
	var ip_address: String = ip_edit.text.strip_edges()
	if ip_address.is_empty():
		ip_address = IP_ADDRESS
	var port: int = int(port_edit.text.strip_edges()) if port_edit.text.strip_edges().is_valid_int() else PORT
	port = clamp(port, 1, 65535)
	var nick: String = nick_edit.text.strip_edges()
	if nick.is_empty():
		nick = "Player"
		nick_edit.text = nick
		
	Globals.self_nickname = nick
	Globals.last_connect_ip = ip_address
	Globals.last_connect_port = str(port)
	Globals.save_user_settings()
	
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
		
	var peer := ENetMultiplayerPeer.new()
	var error: int = peer.create_client(ip_address, port)
	if error != OK:
		print("Ошибка создания клиента: ", error)
		status_lbl.text = Loc.resolve("CONNECTING_SCREEN_FAILED")
		connect_btn.text = Loc.resolve("CONNECT")
		connect_btn.disabled = false
		return
		
	status_lbl.text = ""
	connect_btn.disabled = true
	connect_btn.text = Loc.resolve("CONNECTING_SCREEN_CONNECTING")
	cancel_btn.visible = true
	ip_edit.editable = false
	port_edit.editable = false
	nick_edit.editable = false
	main_menu.back_button.visible = false
	
	multiplayer.multiplayer_peer = peer
	if not multiplayer.connected_to_server.is_connected(_on_connected_to_server):
		multiplayer.connected_to_server.connect(_on_connected_to_server)
	if not multiplayer.connection_failed.is_connected(_on_connection_failed):
		multiplayer.connection_failed.connect(_on_connection_failed)
	if not multiplayer.server_disconnected.is_connected(_on_server_disconnected):
		multiplayer.server_disconnected.connect(_on_server_disconnected)
		
	print("Подключение к ", ip_address, ":", port, " как ", nick, "...")

func _on_cancel_connect_button_pressed() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	_unlock_connect_ui("CONNECT")
	main_menu.get_node("%connect_status_Label").text = Loc.resolve("CONNECTING_SCREEN_CANCELLED")

func _on_connected_to_server() -> void:
	print("Успешное подключение! Отправляем pu_id, ник и версию хосту...")
	main_menu.get_node("%connect_button").text = Loc.resolve("CONNECTING_SCREEN_CONNECTED_SUCCESS")
	main_menu.get_node("%cancel_connect_Button").visible = false
	rpc_id(1, "rpc_register_client_puid", Globals.self_pu_id, Globals.self_nickname, Globals.GAME_VERSION)

@rpc("any_peer", "call_local", "reliable")
func rpc_register_client_puid(pu_id_connected: String, client_nickname: String = "Player", client_version: String = "") -> void:
	if not multiplayer.is_server():
		return
	main_menu.host_scene_node_3d.rpc_register_client_puid(pu_id_connected, client_nickname, client_version)

@rpc("authority", "call_remote", "reliable")
func rpc_version_mismatch(server_version: String) -> void:
	_unlock_connect_ui("CONNECT")
	main_menu.get_node("%connect_status_Label").text = Loc.resolve(Loc.t("ERR_VERSION_MISMATCH", {
		"server": server_version,
		"client": Globals.GAME_VERSION
	}))

func _on_connection_failed() -> void:
	print("Не удалось подключиться к серверу.")
	_unlock_connect_ui("CONNECT")
	main_menu.get_node("%connect_status_Label").text = Loc.resolve("CONNECTING_SCREEN_FAILED")

@rpc("authority", "call_remote", "reliable")
func rpc_kicked_with_reason(reason_payload: Variant) -> void:
	_unlock_connect_ui("CONNECT")
	main_menu.get_node("%connect_status_Label").text = Loc.resolve(reason_payload)

func _on_server_disconnected() -> void:
	print("Сервер разорвал соединение.")
	if not is_instance_valid(field) and is_instance_valid(main_menu):
		field = main_menu.game_field
	var was_in_match: bool = Globals.is_game_started or Globals.is_in_char_select
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	if was_in_match:
		main_menu.return_to_main_menu()
		return
	if is_instance_valid(field):
		field.visible = false
	if is_instance_valid(main_menu) and is_instance_valid(main_menu.gui):
		main_menu.gui.visible = false
	main_menu._show_screen("connect")
	_unlock_connect_ui("CONNECT")

func _unlock_connect_ui(button_key: String) -> void:
	var connect_btn: Button = main_menu.get_node("%connect_button")
	connect_btn.disabled = false
	connect_btn.text = Loc.resolve(button_key)
	main_menu.get_node("%cancel_connect_Button").visible = false
	main_menu.get_node("%IP_LineEdit").editable = true
	main_menu.get_node("%PORT_LineEdit").editable = true
	main_menu.get_node("%connect_nickname_LineEdit").editable = true
	if main_menu.connect_gui.visible:
		main_menu.back_button.visible = true

func _on_connect_button_pressed() -> void:
	join_game()

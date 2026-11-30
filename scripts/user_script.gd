extends Node

const IP_ADDRESS = "127.0.0.1"
const PORT = 1234

@onready var main_menu: Node3D = $".."
@export var field: Node3D

func _ready() -> void:
	field = main_menu.game_field
	Globals._load_or_generate_persistent_id()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ENTER:
		if main_menu.connect_gui.visible and not main_menu.get_node("%connect_button").disabled:
			join_game()

func join_game() -> void:
	var ip_edit: LineEdit = main_menu.get_node("%IP_LineEdit")
	var port_edit: LineEdit = main_menu.get_node("%PORT_LineEdit")
	var nick_edit: LineEdit = main_menu.get_node("%connect_nickname_LineEdit")
	var connect_btn: Button = main_menu.get_node("%connect_button")
	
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
	
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
		
	var peer := ENetMultiplayerPeer.new()
	var error: int = peer.create_client(ip_address, port)
	if error != OK:
		print("Ошибка создания клиента: ", error)
		connect_btn.text = Loc.resolve("CONNECTING_SCREEN_FAILED")
		connect_btn.disabled = false
		return
		
	connect_btn.disabled = true
	connect_btn.text = Loc.resolve("CONNECTING_SCREEN_CONNECTING")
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

func _on_connected_to_server() -> void:
	print("Успешное подключение! Отправляем pu_id и ник хосту...")
	var connect_btn: Button = main_menu.get_node("%connect_button")
	connect_btn.text = Loc.resolve("CONNECTING_SCREEN_CONNECTED_SUCCESS")
	rpc_id(1, "rpc_register_client_puid", Globals.self_pu_id, Globals.self_nickname)

@rpc("any_peer", "call_local", "reliable")
func rpc_register_client_puid(pu_id_connected: String, client_nickname: String = "Player") -> void:
	if not multiplayer.is_server():
		return
	main_menu.host_scene_node_3d.rpc_register_client_puid(pu_id_connected, client_nickname)

func _on_connection_failed() -> void:
	print("Не удалось подключиться к серверу.")
	_unlock_connect_ui("CONNECTING_SCREEN_FAILED")

func _on_server_disconnected() -> void:
	print("Сервер разорвал соединение.")
	field.visible = false
	main_menu.gui.visible = false
	main_menu._show_screen("connect")
	_unlock_connect_ui("CONNECT")

func _unlock_connect_ui(button_key: String) -> void:
	var connect_btn: Button = main_menu.get_node("%connect_button")
	connect_btn.disabled = false
	connect_btn.text = Loc.resolve(button_key)
	main_menu.get_node("%IP_LineEdit").editable = true
	main_menu.get_node("%PORT_LineEdit").editable = true
	main_menu.get_node("%connect_nickname_LineEdit").editable = true
	if main_menu.connect_gui.visible:
		main_menu.back_button.visible = true

func _on_connect_button_pressed() -> void:
	join_game()

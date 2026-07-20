extends Node

const IP_ADDRESS = "127.0.0.1"
const PORT = 1234
@onready var main_menu: Node3D = $".."

@export var field: Node3D 

func _ready():
	field = main_menu.game_field
	# При старте игры клиент гарантированно грузит или создает свой pu_id
	Globals._load_or_generate_persistent_id()

func join_game():
	var peer = ENetMultiplayerPeer.new()
	var error = peer.create_client(IP_ADDRESS, PORT)
	
	if error != OK:
		print("Ошибка создания клиента: ", error)
		return
		
	multiplayer.multiplayer_peer = peer
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	
	print("Подключение к ", IP_ADDRESS, ":", PORT, "...")

func _on_connected_to_server():
	print("Успешное физическое подключение! Отправляем наш pu_id хосту...")
	# Как только подключились, дергаем RPC у сервера (id = 1) и передаем свой уникальный ID
	rpc_id(1, "rpc_register_client_puid", Globals.self_pu_id)


@rpc("any_peer","call_local","reliable")
func rpc_register_client_puid(pu_id_connected):
	main_menu.host_scene_node_3d.rpc_register_client_puid(pu_id_connected)

func _on_connection_failed():
	print("Не удалось подключиться к серверу.")

func _on_server_disconnected():
	print("Сервер разорвал соединение (хост отключился).")
	# Тут можно показать свое окно "Потеряна связь с сервером. Попытка переподключения..."

# ========================================================
# RPC: ПОЛУЧЕНИЕ ДАННЫХ ОТ ХОСТА (ПРИ РЕКОННЕКТЕ / ВХОДЕ)
# ========================================================

# Сервер (хост) вызывает эту функцию у нас после того, как зарегистрирует наш pu_id
@rpc("authority", "call_remote", "reliable")
func rpc_receive_game_state(current_seed: int):
	print("Получено состояние игры от хоста. Генерируем карту. Сид: ", current_seed)
	# Заставляем наш локальный генератор создать поле
	# (Предполагается, что в MapGenerator есть функция rpc_generate_map_with_seed, которую мы писали ранее)
	field.rpc_generate_map_with_seed(current_seed)
	
	# В БУДУЩЕМ: Здесь же хост может прислать массив созданных/удаленных дорог (connected_edges),
	# и мы применим их локально, чтобы карта была на 100% синхронизирована.


func _on_connect_button_pressed() -> void:
	join_game()
	pass # Replace with function body.

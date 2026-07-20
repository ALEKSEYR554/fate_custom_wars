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

func _ready():
	field = main_menu.game_field
	gui = main_menu.gui
	# Убедимся, что глобальный pu_id загружен (на случай если хост тоже играет)
	Globals._load_or_generate_persistent_id()

func start_host():
	var peer = ENetMultiplayerPeer.new()
	var error = peer.create_server(PORT, MAX_PLAYERS)
	if error != OK:
		print("Ошибка создания сервера: ", error)
		return
		
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	
	print("Сервер запущен на порту ", PORT)
	
	# Добавляем самого хоста в базу
	Globals.pu_id_player_info[Globals.self_pu_id] = PeerInfo.new(1)
	Globals.pu_id_player_info[Globals.self_pu_id].action_points = 0

# Срабатывает при любом физическом подключении (но мы еще не знаем pu_id игрока)
func _on_peer_connected(id: int):
	print("Кто-то подключился, ждем pu_id... peer_id: ", id)

# Срабатывает при физическом отключении
func _on_peer_disconnected(id: int):
	print("Игрок отключился. peer_id: ", id)
	var disconnected_puid = ""
	
	# Ищем pu_id по отвалившемуся peer_id
	for puid in Globals.pu_id_player_info.keys():
		if Globals.pu_id_player_info[puid].current_peer_id == id:
			disconnected_puid = puid
			break
			
	if disconnected_puid != "":
		# Обнуляем текущий peer_id
		Globals.pu_id_player_info[disconnected_puid].current_peer_id = 0
		print("Потеряна связь с pu_id: ", disconnected_puid, ". Запускаем таймер.")
		_start_disconnect_timer(disconnected_puid)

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
	# Удаляем таймер
	if disconnect_timers.has(puid):
		disconnect_timers[puid].queue_free()
		disconnect_timers.erase(puid)
		
	# Создаем окно подтверждения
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
	var puid = dialog.get_meta("pu_id")
	print("Игрок кикнут окончательно: ", puid)
	#Globals.pu_id_player_info.erase(puid)
	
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
func rpc_register_client_puid(client_puid: String):
	var sender_id = multiplayer.get_remote_sender_id()
	
	if not Globals.pu_id_player_info.has(client_puid):
		print("Новый игрок присоединился: ", client_puid)
		Globals.pu_id_player_info[client_puid] = PeerInfo.new(sender_id)
		Globals.pu_id_player_info[client_puid].action_points = 0
		
		Globals.peer_id_to_pu_id[sender_id] = client_puid
	else:
		print("Игрок ПЕРЕПОДКЛЮЧИЛСЯ: ", client_puid)
		Globals.pu_id_player_info[client_puid].current_peer_id = sender_id
		Globals.peer_id_to_pu_id[sender_id] = client_puid
		# 1. Отменяем таймер отключения, если он еще идет
		if disconnect_timers.has(client_puid):
			disconnect_timers[client_puid].queue_free()
			disconnect_timers.erase(client_puid)
			print("Таймер отключения отменен.")
			
		# 2. Если таймер уже вышел и окно висит на экране хоста - закрываем его автоматически!
		if active_dialogs.has(client_puid):
			active_dialogs[client_puid].queue_free()
			active_dialogs.erase(client_puid)
			print("Окно кика автоматически закрыто (игрок вернулся).")
			
		# ОТПРАВЛЯЕМ ИГРОКУ ТЕКУЩЕЕ СОСТОЯНИЕ КАРТЫ (для переподключения после полного вылета)
		# Вызываем функцию на стороне конкретно этого игрока
		rpc_id(sender_id, "rpc_receive_game_state", field.map_seed)


func _on_host_button_pressed() -> void:
	start_host()
	pass # Replace with function body.


func _on_start_game_button_pressed() -> void:
	main_menu.game_start_button_pressed_by_host()

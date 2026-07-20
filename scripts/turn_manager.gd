extends Node

# Возможные состояния игры
enum State {
	WAITING_FOR_PLAYERS, # Ожидание старта
	ROUND_START,         # Раздача баффов/дебаффов в начале раунда
	TURN_START,          # Начало хода конкретного юнита
	WAITING_MAIN_ACTION, # Ждем, пока активный игрок сделает ход
	WAITING_REACTION,    # Ждем реакцию (парирование/уклонение) от цели атаки
	RESOLVING_STACK,     # Просчет урона, анимации
	TURN_END             # Завершение хода юнита, передача следующему
}

var current_state: State = State.WAITING_FOR_PLAYERS

# СТЕК ДЕЙСТВИЙ: Сюда складываются атаки и реакции (LIFO - Последний зашел, первый вышел)
var action_stack: Array[GameAction] =[]

# Информация о текущем ходе
var active_pu_id: String = ""
var active_unit_id: int = -1
var expected_reaction_pu_id: String = "" # Кто должен нажать "Парировать" или "Пропустить"

# ==========================================
# УПРАВЛЕНИЕ СОСТОЯНИЯМИ (Только для Сервера)
# ==========================================

func change_state(new_state: State):
	if not multiplayer.is_server(): return
	current_state = new_state
	
	# Рассылаем всем клиентам, что фаза сменилась
	rpc("rpc_update_client_state", current_state, active_pu_id, active_unit_id)
	
	match current_state:
		State.WAITING_MAIN_ACTION:
			print("Ожидаем действия от игрока: ", active_pu_id, " (юнит ", active_unit_id, ")")
		State.RESOLVING_STACK:
			_resolve_action_stack()

# ==========================================
# ПРИЕМ ДЕЙСТВИЙ ОТ КЛИЕНТОВ (Входящие RPC)
# ==========================================

# Клиент вызывает эту функцию на сервере, чтобы заявить о своем действии
@rpc("any_peer", "call_remote", "reliable")
func rpc_request_action(action_dict: Dictionary):
	if not multiplayer.is_server(): return
	
	var sender_id = multiplayer.get_remote_sender_id()
	var action = GameAction.from_dictionary(action_dict)
	
	# БЕЗОПАСНОСТЬ: Проверяем, принадлежит ли юнит тому, кто послал запрос
	var expected_peer_id = Globals.pu_id_player_info[action.source_char.pu_id].current_peer_id
	if sender_id != expected_peer_id:
		push_warning("Игрок попытался сделать ход чужим юнитом!")
		return
		
	# Обработка в зависимости от текущей фазы
	if current_state == State.WAITING_MAIN_ACTION and action.source_char.pu_id == active_pu_id:
		_handle_main_action(action)
		
	elif current_state == State.WAITING_REACTION and action.source_char.pu_id == expected_reaction_pu_id:
		_handle_reaction(action)

func _handle_main_action(action: GameAction):
	# Кладем основное действие (например, Атаку) в стек
	action_stack.append(action)
	
	# Если действие направлено на врага, даем ему шанс на реакцию
	if action.target_char != null and action.action_name == "ATTACK":
		expected_reaction_pu_id = action.target_char.pu_id
		change_state(State.WAITING_REACTION)
	else:
		# Если это бафф на себя или просто движение, сразу резолвим
		change_state(State.RESOLVING_STACK)

func _handle_reaction(action: GameAction):
	# Цель выбрала "УКЛОНЕНИЕ", "ПАРИРОВАНИЕ" или "ПРОПУСК_РЕАКЦИИ"
	if action.action_name != "SKIP_REACTION":
		action_stack.append(action)
	
	# После реакции переходим к просчету стека
	expected_reaction_pu_id = ""
	change_state(State.RESOLVING_STACK)

# ==========================================
# РАЗРЕШЕНИЕ СТЕКА (Механика прерываний)
# ==========================================

func _resolve_action_stack():
	# Стек работает с конца (LIFO). 
	# Если Игрок А сделал ATTACK, а Игрок Б сделал PARRY, 
	# то PARRY лежит в конце массива и сработает ПЕРВЫМ!
	
	while action_stack.size() > 0:
		var current_action = action_stack.pop_back() # Берем с конца
		
		# Выполняем логику
		print("Сервер выполняет действие: ", current_action.action_name)
		
		# Здесь будет логика применения урона, кубиков и т.д.
		# ...
		
		# Рассылаем клиентам команду проиграть анимацию
		rpc("rpc_play_action_animation", current_action.to_dictionary())
		
	# Когда стек пуст, завершаем ход
	change_state(State.TURN_END)

# ==========================================
# МЕХАНИКА ПРОПУСКА ХОДА (SKIP) - Запрос от Хоста
# ==========================================

# Ведущий игрок (Host) может принудительно скипнуть зависшего игрока
@rpc("any_peer", "call_remote", "reliable")
func rpc_propose_skip_current_turn():
	if not multiplayer.is_server(): return
	
	var sender_id = multiplayer.get_remote_sender_id()
	# Проверяем, является ли отправитель Хостом/Лидером (например, его pu_id совпадает с сервером)
	var host_peer = Globals.pu_id_player_info[Globals.self_pu_id].current_peer_id
	
	if sender_id == host_peer:
		print("Хост принудительно завершает ход игрока: ", active_pu_id)
		
		# Создаем пустое действие "Пропуск" от лица зависшего игрока
		var skip_char = CharInfo.new(active_pu_id, active_unit_id)
		var skip_action = GameAction.new(skip_char, "SKIP_TURN")
		
		if current_state == State.WAITING_MAIN_ACTION:
			_handle_main_action(skip_action)
		elif current_state == State.WAITING_REACTION:
			skip_action.action_name = "SKIP_REACTION"
			_handle_reaction(skip_action)

# ==========================================
# RPC ДЛЯ КЛИЕНТОВ (Отображение интерфейса)
# ==========================================

@rpc("authority", "call_local", "reliable")
func rpc_update_client_state(new_state: int, act_pu_id: String, act_unit_id: int):
	current_state = new_state as State
	active_pu_id = act_pu_id
	active_unit_id = act_unit_id
	
	# Здесь клиент обновляет UI. 
	# Если current_state == WAITING_MAIN_ACTION и active_pu_id == Globals.self_pu_id:
	# -> Включаем кнопки умений
	# Если current_state == WAITING_REACTION и expected_reaction == Globals.self_pu_id:
	# -> Показываем окно "Вас атакуют! Уклониться / Парировать?"

@rpc("authority", "call_local", "reliable")
func rpc_play_action_animation(action_dict: Dictionary):
	var action = GameAction.from_dictionary(action_dict)
	# Клиент получает это и запускает анимацию персонажа, вылет циферок урона и т.д.
	print("Клиент: играю анимацию ", action.action_name)

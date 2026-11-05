extends Node3D

@export_group("Параметры генерации")
@export var max_cells: int = 40
@export var bounds_min: Vector2 = Vector2(2, 2)
@export var bounds_max: Vector2 = Vector2(30, 20)
@export var map_seed: int = 12345
@export var extra_lines_chance: float = 0.25

@export_group("Объекты")
@export var cell_scene: PackedScene



# --- ДАННЫЕ КАРТЫ ---
var cell_positions: Dictionary = {}
var connected_edges: Dictionary = {}
var points: PackedVector2Array
var connected: Dictionary = {}
var cell_nodes: Dictionary = {}
var highlighted_cells: Array =[]
var field_generated: bool = false

var cell_id_to_char_infos: Dictionary = {}
var cell_preference: Dictionary = {}
# Внутренние переменные
var rng: RandomNumberGenerator
var lines_mesh_instance: MeshInstance3D
@onready var servants_holder: Node3D = $servants_holder
@onready var fsm: Node = $"../FSM"
@onready var players_handler: Node3D = %players_handler
@onready var gui: CanvasLayer = %GUI

func _ready():
	if cell_scene == null:
		push_error("Не назначена сцена клетки (cell_scene)!")
		return
		
	# При запуске генерируем базовую карту (для тестов оффлайн).
	# В мультиплеере хост позже перезапишет её через RPC.
	#generate_map()

# ==========================================
# МУЛЬТИПЛЕЕР: СЕТЕВЫЕ ФУНКЦИИ (RPC)
# ==========================================

# 1. ГЕНЕРАЦИЯ КАРТЫ (Вызывает хост, выполняется у всех)
# call_local означает, что хост тоже выполнит этот код у себя
@rpc("authority", "call_local", "reliable")
func rpc_generate_map_with_seed(new_seed: int) -> void:
	map_seed = new_seed
	print("Сеть: Генерация карты с сидом ", map_seed)
	
	_clear_map()
	generate_map()

# 2. СОЗДАНИЕ ДОРОГИ ПО СЕТИ (Может вызвать любой игрок)
@rpc("any_peer", "call_local", "reliable")
func rpc_build_road(id1: int, id2: int) -> void:
	connect_cell_id_to_cell_id(id1, id2, true)

# 3. УДАЛЕНИЕ ДОРОГИ ПО СЕТИ (Может вызвать любой игрок)
@rpc("any_peer", "call_local", "reliable")
func rpc_destroy_road(id1: int, id2: int) -> void:
	disconnect_cell_id_from_cell_id(id1, id2, true)

# ==========================================
# ВНУТРЕННИЕ ФУНКЦИИ ЛОГИКИ
# ==========================================

func generate_map():
	rng = RandomNumberGenerator.new()
	rng.seed = map_seed
	
	_generate_points()
	_generate_edges()
	_spawn_cells()
	update_lines_visuals()

func connect_cell_id_to_cell_id(id1: int, id2: int, update_visuals: bool = true) -> bool:
	if id1 == id2: return false
	
	var edge = Vector2(min(id1, id2), max(id1, id2))
	
	if not connected_edges.has(edge):
		connected_edges[edge] = true
		connected[id1][id2] = true
		connected[id2][id1] = true
		if update_visuals:
			update_lines_visuals()
		return true
	return false

func disconnect_cell_id_from_cell_id(id1: int, id2: int, update_visuals: bool = true) -> bool:
	var edge = Vector2(min(id1, id2), max(id1, id2))
	
	if connected_edges.has(edge):
		connected_edges.erase(edge)
		connected[id1][id2] = false
		connected[id2][id1] = false
		if update_visuals:
			update_lines_visuals()
		return true
	return false

func _generate_points():
	points.clear()
	var min_distance = 3.0 
	
	for i in range(max_cells * 5): 
		if points.size() >= max_cells:
			break
			
		var px = max(0.1, rng.randf_range(bounds_min.x, bounds_max.x))
		var py = max(0.1, rng.randf_range(bounds_min.y, bounds_max.y))
		var new_point = Vector2(px, py)
		
		var too_close = false
		for p in points:
			if p.distance_to(new_point) < min_distance:
				too_close = true
				break
				
		if not too_close:
			points.append(new_point)

func _generate_edges():
	connected.clear()
	for i in range(points.size()):
		connected[i] = {}
		for j in range(points.size()):
			connected[i][j] = false
	connected_edges.clear()
	if points.size() < 3: return
	
	var triangles = Geometry2D.triangulate_delaunay(points)
	var all_edges_dict = {}
	
	for i in range(0, triangles.size(), 3):
		_add_edge_to_dict(all_edges_dict, triangles[i], triangles[i+1])
		_add_edge_to_dict(all_edges_dict, triangles[i+1], triangles[i+2])
		_add_edge_to_dict(all_edges_dict, triangles[i+2], triangles[i])
		
	var shuffled_edges = all_edges_dict.keys()
	
	for i in range(shuffled_edges.size() - 1, 0, -1):
		var j = rng.randi() % (i + 1)
		var temp = shuffled_edges[i]
		shuffled_edges[i] = shuffled_edges[j]
		shuffled_edges[j] = temp
	
	var parent = []
	var degrees = {} 
	for i in range(points.size()):
		parent.append(i)
		degrees[i] = 0
		
	var find_parent = func(i, p_array, self_func):
		if p_array[i] == i: return i
		p_array[i] = self_func.call(p_array[i], p_array, self_func)
		return p_array[i]

	var rejected_edges = []
	var add_edge = func(edge: Vector2):
		if connect_cell_id_to_cell_id(int(edge.x), int(edge.y), false):
			degrees[int(edge.x)] += 1
			degrees[int(edge.y)] += 1

	for edge in shuffled_edges:
		var root1 = find_parent.call(int(edge.x), parent, find_parent)
		var root2 = find_parent.call(int(edge.y), parent, find_parent)
		
		if root1 != root2:
			parent[root1] = root2
			add_edge.call(edge)
		else:
			rejected_edges.append(edge)
			
	var remaining_rejected = []
	for edge in rejected_edges:
		if rng.randf() < extra_lines_chance:
			add_edge.call(edge)
		else:
			remaining_rejected.append(edge)

	for i in range(points.size()):
		if degrees[i] < 2:
			for edge in remaining_rejected:
				var u = int(edge.x)
				var v = int(edge.y)
				if u == i or v == i:
					add_edge.call(edge)
					if degrees[i] >= 2:
						break

func _add_edge_to_dict(dict: Dictionary, a: int, b: int):
	var min_idx = min(a, b)
	var max_idx = max(a, b)
	dict[Vector2(min_idx, max_idx)] = true

func _spawn_cells():
	cell_positions.clear() 
	
	for i in range(points.size()):
		var p = points[i]
		var pos_3d = Vector3(p.x, p.y, 5.0)
		
		cell_positions[i] = pos_3d
		
		var cell = cell_scene.instantiate()
		add_child(cell)
		cell_nodes[i] = cell
		cell_preference[i] = {}
		cell.add_to_group("map_elements") 
		cell.position = pos_3d
		cell.cell_id = i

# ==========================================
# ВИЗУАЛИЗАЦИЯ И ОЧИСТКА
# ==========================================

func update_lines_visuals() -> void:
	if lines_mesh_instance == null:
		lines_mesh_instance = MeshInstance3D.new()
		lines_mesh_instance.add_to_group("map_elements")
		add_child(lines_mesh_instance)
		
	if connected_edges.is_empty():
		lines_mesh_instance.mesh = null
		return
		
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_LINES)
	
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.8, 0.9, 1.0) 
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	st.set_material(mat)
	
	for edge in connected_edges.keys():
		var p1 = points[int(edge.x)]
		var p2 = points[int(edge.y)]
		
		st.add_vertex(Vector3(p1.x, p1.y, 0.0))
		st.add_vertex(Vector3(p2.x, p2.y, 0.0))
		
	lines_mesh_instance.mesh = st.commit()

func _clear_map() -> void:
	var old_elements = get_tree().get_nodes_in_group("map_elements")
	for element in old_elements:
		element.queue_free()
		
	points.clear()
	cell_positions.clear()
	connected_edges.clear()
	lines_mesh_instance = null


# ==========================================
# РАСПРЕДЕЛЕНИЕ ИГРОКОВ (В начале матча)
# ==========================================

# Структура teams_data должна быть такой:
# { 
#   "team_1": ["puid_1", "puid_2"], 
#   "team_2": ["puid_3", "puid_4"],
#   "team_3": ["puid_5"] 
# }
func distribute_players(teams_data: Dictionary) -> Dictionary:
	var placement: Dictionary = {} # Результат: { "puid": cell_id }
	var occupied_cells: Dictionary = {}
	var num_teams = teams_data.size()
	
	if num_teams == 0 or points.is_empty():
		return placement

	# 1. Находим геометрический центр карты
	var center = Vector2.ZERO
	for p in points:
		center += p
	center /= points.size()

	# 2. Находим клетки на самом краю (Выпуклая оболочка)
	var hull_points = Geometry2D.convex_hull(points)
	var boundary_cell_ids =[]
	
	for hp in hull_points:
		# Ищем ID клетки, которой принадлежит эта координата
		for id in range(points.size()):
			if points[id].is_equal_approx(hp) and not id in boundary_cell_ids:
				boundary_cell_ids.append(id)
				break

	# 3. Определяем стартовые точки для каждой команды по кругу
	var team_start_cells =[]
	# Берем случайный сдвиг угла на основе сида карты, чтобы спавны всегда были разными
	var angle_offset = rng.randf() * TAU 
	
	for i in range(num_teams):
		# Идеальный угол для этой команды (в радианах)
		var target_angle = angle_offset + i * (TAU / float(num_teams))
		target_angle = wrapf(target_angle, -PI, PI)
		
		var best_id = -1
		var min_angle_diff = INF
		
		# Ищем крайнюю клетку, которая ближе всего к идеальному углу
		for id in boundary_cell_ids:
			if occupied_cells.has(id): continue
			
			var p_angle = center.angle_to_point(points[id])
			var diff = abs(angle_difference(target_angle, p_angle))
			
			if diff < min_angle_diff:
				min_angle_diff = diff
				best_id = id
				
		if best_id != -1:
			team_start_cells.append(best_id)
			occupied_cells[best_id] = true

	# 4. Расставляем игроков (Союзники появляются рядом)
	var team_keys = teams_data.keys()
	
	for t_idx in range(num_teams):
		var team_id = team_keys[t_idx]
		var players = teams_data[team_id].duplicate() # Копируем, чтобы безопасно удалять элементы
		
		if players.is_empty(): continue
			
		var start_cell = team_start_cells[t_idx]
		
		# Ставим первого игрока на стартовую крайнюю клетку
		placement[players.pop_front()] = start_cell
		
		# Если в команде есть еще люди, ищем соседние клетки (Поиск в ширину / BFS)
		if players.size() > 0:
			var queue = [start_cell]
			
			while queue.size() > 0 and players.size() > 0:
				var current_cell = queue.pop_front()
				var neighbors = get_cell_neighbors(current_cell)
				
				# Перемешиваем соседей для случайности (чтобы не строились всегда в линию)
				neighbors.shuffle()
				
				for n in neighbors:
					if not occupied_cells.has(n):
						placement[players.pop_front()] = n
						occupied_cells[n] = true
						queue.append(n)
						
						if players.size() == 0:
							break # Все из команды расставлены

	return placement

# Вспомогательная функция: получить массив ID всех соседей клетки
func get_cell_neighbors(cell_id: int) -> Array[int]:
	var neighbors: Array[int] =[]
	for edge in connected_edges.keys():
		if int(edge.x) == cell_id:
			neighbors.append(int(edge.y))
		elif int(edge.y) == cell_id:
			neighbors.append(int(edge.x))
	return neighbors

# Функция для спавна кастомных спрайтов на основе словаря placement
func spawn_player_placeholders(placement: Dictionary):
	# Логический квадрат, в который мы вписываем любую картинку
	var target_max_px = 1000.0 
	
	var board_scale_multiplier = 0.25 
	
	var tex_test_1 = load("res://servants/sprite_stage_1.png")
	var tex_test_2 = load("res://servants/sprite_stage_2.png")
	var use_first_tex = true
	
	for puid in placement:
		var cell_id = placement[puid]
		var pos_2d = points[cell_id]
		
		var sprite = Sprite3D.new()
		
		# --- 1. Назначаем текстуру ---
		# Чередуем текстуры для теста, чтобы наглядно увидеть, что они стали одного размера
		var current_tex = tex_test_1 if use_first_tex else tex_test_2
		use_first_tex = not use_first_tex
		
		# Если текстура не загрузилась, пропускаем (чтобы игра не вылетела)
		if current_tex == null:
			push_error("Текстура не найдена!")
			continue
			
		sprite.texture = current_tex
		sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		
		# --- 2. УМНОЕ МАСШТАБИРОВАНИЕ ---
		var tex_size = current_tex.get_size()
		var max_dim = max(tex_size.x, tex_size.y) # Берем самую длинную сторону (ширину или высоту)
		
		var normalize_scale = target_max_px / max_dim
		
		# Итоговый масштаб = Нормализация * Подгон под поле
		var final_scale = normalize_scale * board_scale_multiplier
		
		sprite.scale = Vector3(final_scale, final_scale, final_scale)
		

		sprite.position = Vector3(pos_2d.x, pos_2d.y, 6.0)
		sprite.offset = Vector2(0, current_tex.get_size().y / 2.0)

		sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		sprite.render_priority = 10
		
		# Добавляем в группу, чтобы удалялся при регенерации карты
		sprite.add_to_group("map_elements")
		add_child(sprite)
		
		print("Игрок ", puid, " заспавнен. Оригинальный размер: ", tex_size, " Итоговый scale: ", sprite.scale)

# Включает кликабельность и подсветку нужных клеток
@rpc("authority","call_local","reliable")
func highlight_cells(cell_ids: Array):
	clear_highlight() # Очищаем старое
	highlighted_cells = cell_ids
	
	for id in cell_ids:
		var cell = cell_nodes[id]
		cell.set_highlight(true)
		if not cell.cell_clicked.is_connected(_on_cell_selected):
			cell.cell_clicked.connect(_on_cell_selected)

# Отключает кликабельность и возвращает вид
func clear_highlight():
	for id in highlighted_cells:
		var cell = cell_nodes[id]
		cell.set_highlight(false)
		if cell.cell_clicked.is_connected(_on_cell_selected):
			cell.cell_clicked.disconnect(_on_cell_selected)
	highlighted_cells.clear()

# Вызывается при клике на выделенную клетку
func _on_cell_selected(id: int):
	print("Игрок выбрал клетку: ", id)
	clear_highlight() # Отключаем выделение после выбора
	NetworkManager.send_action("Glow Cell_id Clicked",null,{"cell_id":id})
	# Здесь передаем id в стейт-машину или отправляем RPC на сервер

func get_current_cell_id_for_char_info(char_info:CharInfo)->int:
	#current_player_name=""
	print("occupied_kletki=",cell_id_to_char_infos)
	for kletka_id in cell_id_to_char_infos:
		print_debug("kletka_id=",kletka_id)
		for char_info_in_kletka in cell_id_to_char_infos[kletka_id]:
			print_debug("char_info_in_kletka=",char_info_in_kletka)
			if char_info_in_kletka.get_uniq_id()==char_info.get_uniq_id():
				return kletka_id
	return -1


func get_cells_ids_available_to_move_to_for_char_info(char_info)->Array[int]:
	print_debug("get_cells_ids_available_to_move_to_for_char_info =",char_info," connected[get_current_cell_id_for_char_info(char_info)] = ", connected[get_current_cell_id_for_char_info(char_info)])
	var move_ck:Array[int]=[]
	var skip=false
	var connected_ = connected[get_current_cell_id_for_char_info(char_info)]
	for i in connected_:
		skip=false
		if not connected_[i]:
			continue
		if cell_id_to_char_infos.has(i):
			skip=true
		if skip:
			continue
		if cell_preference[i].has("Blocked"):
			continue
		move_ck.append(i)
	
	return move_ck

func get_cells_ids_with_enemies_available_to_attack_for_char_info_in_range(char_info: CharInfo, rrange: int, enemies_only:bool = false) -> Array:
	var output: Array =[]
	var start_cell_id = get_current_cell_id_for_char_info(char_info)
	
	if start_cell_id == -1: return output # На всякий случай
	
	var queue = [[start_cell_id, 0]]
	var visited = {start_cell_id: true}
	
	while not queue.is_empty():
		var current = queue.pop_front()
		var current_cell_id = current[0]
		var current_steps = current[1]
		
		# 1. Проверяем, есть ли враги на текущей клетке (не на стартовой)
		if current_cell_id != start_cell_id and cell_id_to_char_infos.has(current_cell_id):
			for target_info in cell_id_to_char_infos[current_cell_id]:
				if enemies_only:
					#TODO check for enemies
					pass
				else:
					output.append(current_cell_id)
					break # Одного врага на клетке достаточно, чтобы её выделить
		if current_steps >= rrange:
			continue
		for neighbor in connected[current_cell_id].keys():
			if not connected[current_cell_id][neighbor]:
				continue
			if cell_preference.has(neighbor) and cell_preference[neighbor].has("Blocked"):
				continue
				
			if not visited.has(neighbor):
				visited[neighbor] = true
				queue.append([neighbor, current_steps + 1])
	output.erase(start_cell_id)
	return output

func move_char_info_from_cell_id1_to_cell_id2(char_info_to_move: CharInfo, cell_id1: int, cell_id2: int):
	print("move_char_info_from_cell_id1_to_cell_id2")
	print("cell_id_to_char_infos = ",cell_id_to_char_infos)
	# 1. Обновляем логику (словари)

	if cell_id_to_char_infos.has(cell_id1):
		for char_info in cell_id_to_char_infos[cell_id1]:
			if char_info.get_node().unit_unique_id == char_info_to_move.get_node().unit_unique_id:
				cell_id_to_char_infos[cell_id1].erase(char_info)
				if cell_id_to_char_infos[cell_id1].is_empty():
					cell_id_to_char_infos.erase(cell_id1)
	

	if not cell_id_to_char_infos.has(cell_id2):
		cell_id_to_char_infos[cell_id2] = []
	cell_id_to_char_infos[cell_id2].append(char_info_to_move)

	# 2. Получаем 3D узел персонажа
	var node = char_info_to_move.get_node()
	if not is_instance_valid(node): return

	# 3. Вычисляем целевую позицию (Z = 6.0, так как персонажи стоят над полем)
	var target_2d = points[cell_id2]
	var target_3d = Vector3(target_2d.x, target_2d.y, 6.0)

	# 4. Создаем плавную анимацию (Tween)
	var tween = create_tween()
	tween.set_trans(Tween.TRANS_SINE) # Плавный старт и конец
	tween.set_ease(Tween.EASE_IN_OUT)
	
	# Перемещаем свойство "position" к target_3d за 0.5 секунд
	rpc("rpc_sync_movement",char_info_to_move.to_dictionary(),cell_id1,cell_id2)
	tween.tween_property(node, "position", target_3d, 0.5)

@rpc("authority", "call_remote", "reliable")
func rpc_sync_movement(char_info_dic:Dictionary, cell_id1: int, cell_id2: int):
	var char_to_move = CharInfo.from_dictionary(char_info_dic)
	var node = char_to_move.get_node()
	if char_to_move != null:
		var target_2d = points[cell_id2]
		var target_3d = Vector3(target_2d.x, target_2d.y, 6.0)

		# 4. Создаем плавную анимацию (Tween)
		var tween = create_tween()
		tween.set_trans(Tween.TRANS_SINE) # Плавный старт и конец
		tween.set_ease(Tween.EASE_IN_OUT)
		
		# Перемещаем свойство "position" к target_3d за 0.5 секунд
		tween.tween_property(node, "position", target_3d, 0.5)

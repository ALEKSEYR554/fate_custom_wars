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
var field_status: Dictionary = {
	"Default": ["City"],
	"Field Buffs": []
}
# Внутренние переменные
var rng: RandomNumberGenerator
var lines_mesh_instance: MeshInstance3D
@onready var servants_holder: Node3D = $servants_holder
@onready var fsm: Node = $"../FSM"
@onready var players_handler: Node3D = $"../players_handler"
@onready var gui: CanvasLayer =$"../GUI"


signal cell_selected(cell_id: int)

signal new_cell_position_selected(pos_2d: Vector2)
var is_placing_new_cell: bool = false
var _preview_cell_node: Node3D = null
var _preview_lines_mesh: MeshInstance3D = null
var _preview_connections_count: int = 2
var _preview_pos_valid: bool = false
const NEW_CELL_MIN_DISTANCE: float = 2.0

var _place_press_pos: Vector2 = Vector2.ZERO
var _place_pressed: bool = false
var _place_dragging: bool = false

var extra_cells_history: Array[Dictionary] = []
var _hovered_cell_id: int = -1
var _cell_tooltip_panel: PanelContainer = null
var _cell_tooltip_label: Label = null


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
	if not Globals.fast_sim:
		print("Сеть: Генерация карты с сидом ", map_seed)
	
	_clear_map()
	generate_map()

@rpc("authority", "call_local", "reliable")
func rpc_build_road(id1: int, id2: int) -> void:
	connect_cell_id_to_cell_id(id1, id2, true)

@rpc("authority", "call_local", "reliable")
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
	field_generated = true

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
		cell.cell_hovered.connect(_on_cell_hovered)
		cell.cell_unhovered.connect(_on_cell_unhovered)

# ==========================================
# ВИЗУАЛИЗАЦИЯ И ОЧИСТКА
# ==========================================

func update_lines_visuals() -> void:
	if Globals.fast_sim:
		return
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
	mat.albedo_color = Color(0.55, 0.57, 0.64, 0.85)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	st.set_material(mat)
	
	for edge in connected_edges.keys():
		var p1 = points[int(edge.x)]
		var p2 = points[int(edge.y)]
		
		st.add_vertex(Vector3(p1.x, p1.y, 4.92))
		st.add_vertex(Vector3(p2.x, p2.y, 4.92))
		
	lines_mesh_instance.mesh = st.commit()

func _clear_map() -> void:
	clear_highlight()
	_hide_cell_tooltip()
	var old_elements = get_tree().get_nodes_in_group("map_elements")
	for element in old_elements:
		element.remove_from_group("map_elements")
		element.queue_free()
	
	extra_cells_history.clear()
	points.clear()
	cell_positions.clear()
	connected_edges.clear()
	connected.clear()
	cell_nodes.clear()
	cell_preference.clear()
	cell_id_to_char_infos.clear()
	lines_mesh_instance = null
	field_generated = false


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
	var boundary_cell_ids = []
	
	for hp in hull_points:
		for id in range(points.size()):
			if points[id].is_equal_approx(hp) and not id in boundary_cell_ids:
				boundary_cell_ids.append(id)
				break

	# 3. Определяем стартовые точки для каждой команды по кругу
	var team_start_cells = []
	var angle_offset = rng.randf() * TAU 
	
	for i in range(num_teams):
		var target_angle = angle_offset + i * (TAU / float(num_teams))
		target_angle = wrapf(target_angle, -PI, PI)
		
		var best_id = -1
		var min_angle_diff = INF
		
		for id in boundary_cell_ids:
			if occupied_cells.has(id):
				continue
			var p_angle = center.angle_to_point(points[id])
			var diff = abs(angle_difference(target_angle, p_angle))
			if diff < min_angle_diff:
				min_angle_diff = diff
				best_id = id
				
		if best_id != -1:
			team_start_cells.append(best_id)
			occupied_cells[best_id] = true
	
	# Добираем стартовые клетки, если команд больше, чем крайних клеток
	if team_start_cells.size() < num_teams:
		for id in range(points.size()):
			if team_start_cells.size() >= num_teams:
				break
			if not occupied_cells.has(id):
				team_start_cells.append(id)
				occupied_cells[id] = true
	
	# 4. Расставляем игроков (Союзники появляются рядом)
	var team_keys = teams_data.keys()
	
	for t_idx in range(num_teams):
		var team_id = team_keys[t_idx]
		var players = teams_data[team_id].duplicate()
		
		if players.is_empty():
			continue
		if t_idx >= team_start_cells.size():
			break
			
		var start_cell = team_start_cells[t_idx]
		placement[players.pop_front()] = start_cell
		
		if players.size() > 0:
			var queue = [start_cell]
			var visited = {start_cell: true}
			
			while queue.size() > 0 and players.size() > 0:
				var current_cell = queue.pop_front()
				var neighbors = get_cell_neighbors(current_cell)
				neighbors.shuffle()
				
				for n in neighbors:
					if not visited.has(n):
						visited[n] = true
						queue.append(n)
					if not occupied_cells.has(n):
						placement[players.pop_front()] = n
						occupied_cells[n] = true
						if players.is_empty():
							break
							
		# Fallback на любые оставшиеся свободные клетки, если BFS-компонента закончилась
		if players.size() > 0:
			for id in range(points.size()):
				if not occupied_cells.has(id):
					placement[players.pop_front()] = id
					occupied_cells[id] = true
					if players.is_empty():
						break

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

# Включает кликабельность и подсветку нужных клеток
@rpc("authority", "call_local", "reliable")
func highlight_cells(cell_ids: Array) -> void:
	clear_highlight()
	highlighted_cells = cell_ids.duplicate()
	
	for id in cell_ids:
		var cid: int = int(id)
		if not cell_nodes.has(cid):
			continue
		var cell = cell_nodes[cid]
		cell.set_highlight(true)
		if not cell.cell_clicked.is_connected(_on_cell_selected):
			cell.cell_clicked.connect(_on_cell_selected)

# Отключает кликабельность и возвращает вид
func clear_highlight() -> void:
	for id in highlighted_cells:
		var cid: int = int(id)
		if not cell_nodes.has(cid):
			continue
		var cell = cell_nodes[cid]
		cell.set_highlight(false)
		if cell.cell_clicked.is_connected(_on_cell_selected):
			cell.cell_clicked.disconnect(_on_cell_selected)
	highlighted_cells.clear()

# Вызывается при клике на выделенную клетку
func _on_cell_selected(id: int):
	print("Игрок выбрал клетку: ", id)
	clear_highlight()
	cell_selected.emit(id)

func get_current_cell_id_for_char_info(char_info: CharInfo) -> int:
	if char_info == null:
		return -1
	var target_uniq_id: String = char_info.get_uniq_id()
	if target_uniq_id == "":
		return -1
	for kletka_id in cell_id_to_char_infos.keys():
		for char_info_in_kletka: CharInfo in cell_id_to_char_infos[kletka_id]:
			if char_info_in_kletka.get_uniq_id() == target_uniq_id:
				return int(kletka_id)
	return -1


func can_char_info_ride_mount(rider: CharInfo, mount_node: Node) -> bool:
	if not is_instance_valid(mount_node) or not mount_node.mount or mount_node.total_dead:
		return false
	if not rider.get_node().mounts_uniq_id_array.is_empty():
		return false
	if not mount_node.mounted_by_uniq_ids_array.is_empty():
		return false
	
	if rider.get_node().mount:
		return false
	# Можно садиться только на своего/союзного маунта
	var allies_pu_ids: Array = players_handler.teams_handler.get_allies_pu_ids(rider.pu_id)
	if not (mount_node.pu_id in allies_pu_ids):
		return false
	if not mount_node.require_riding_skill:
		return true
	for b in players_handler.buffs_handler.get_char_info_buffs(rider):
		if typeof(b) == TYPE_DICTIONARY and str(b.get("Name", "")).to_lower() == "riding":
			return true
	return false

func get_cells_ids_available_to_move_to_for_char_info(char_info: CharInfo) -> Array[int]:
	var current_cell_id: int = get_current_cell_id_for_char_info(char_info)
	var move_ck: Array[int] = []
	if current_cell_id == -1 or not connected.has(current_cell_id):
		return move_ck
		
	var connected_ = connected[current_cell_id]
	for i in connected_:
		if not connected_[i]:
			continue
		if cell_preference.has(i) and cell_preference[i].has("Blocked"):
			continue
		if cell_id_to_char_infos.has(i) and not cell_id_to_char_infos[i].is_empty():
			# Разрешаем шагнуть на клетку, если там стоит свободный маунт
			if cell_id_to_char_infos[i].size() == 1:
				var occupant: CharInfo = cell_id_to_char_infos[i][0]
				if occupant.is_valid() and can_char_info_ride_mount(char_info, occupant.get_node()):
					move_ck.append(int(i))
			continue
		move_ck.append(int(i))
	return move_ck

func get_unoccupied_cells() -> Array[int]:
	var out: Array[int] = []
	for cell_id in cell_nodes.keys():
		if cell_id_to_char_infos.has(cell_id) and not cell_id_to_char_infos[cell_id].is_empty():
			continue
		if cell_preference.has(cell_id) and cell_preference[cell_id].has("Blocked"):
			continue
		out.append(int(cell_id))
	return out




func start_new_cell_placement(connections_count: int = 2) -> void:
	stop_new_cell_placement()
	is_placing_new_cell = true
	_preview_connections_count = max(1, connections_count)
	
	_preview_cell_node = cell_scene.instantiate()
	_preview_cell_node.input_ray_pickable = false
	add_child(_preview_cell_node)
	
	_preview_lines_mesh = MeshInstance3D.new()
	add_child(_preview_lines_mesh)

func stop_new_cell_placement() -> void:
	is_placing_new_cell = false
	_preview_pos_valid = false
	_place_pressed = false
	_place_dragging = false
	if is_instance_valid(_preview_cell_node):
		_preview_cell_node.queue_free()
	_preview_cell_node = null
	if is_instance_valid(_preview_lines_mesh):
		_preview_lines_mesh.queue_free()
	_preview_lines_mesh = null

func _get_mouse_pos_on_board(screen_pos: Vector2) -> Variant:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return null
	var ray_origin: Vector3 = camera.project_ray_origin(screen_pos)
	var ray_dir: Vector3 = camera.project_ray_normal(screen_pos)
	if abs(ray_dir.z) < 0.0001:
		return null
	var t: float = (5.0 - ray_origin.z) / ray_dir.z
	if t <= 0.0:
		return null
	var hit: Vector3 = ray_origin + ray_dir * t
	return Vector2(hit.x, hit.y)


func _process(_delta: float) -> void:
	if is_instance_valid(_cell_tooltip_panel) and _cell_tooltip_panel.visible:
		if is_placing_new_cell or get_viewport().gui_get_hovered_control() != null:
			_cell_tooltip_panel.visible = false
		else:
			_position_cell_tooltip()
	if not is_placing_new_cell or not is_instance_valid(_preview_cell_node):
		return
	var mouse_pos: Vector2 = get_viewport().get_mouse_position()
	var pos_2d = _get_mouse_pos_on_board(mouse_pos)
	if pos_2d == null:
		return
		
	_preview_cell_node.position = Vector3(pos_2d.x, pos_2d.y, 5.0)
	
	# Проверяем, не слишком ли близко к существующим клеткам
	_preview_pos_valid = true
	for p in points:
		if p.distance_to(pos_2d) < NEW_CELL_MIN_DISTANCE:
			_preview_pos_valid = false
			break
			
	var preview_color: Color = Color(0.2, 1.0, 0.3) if _preview_pos_valid else Color(1.0, 0.25, 0.25)
	_preview_cell_node.set_base_color(preview_color)
	
	# Динамически рисуем будущие дороги к ближайшим N клеткам
	var nearest: Array[int] = get_cells_to_connect_for_new_cell(pos_2d, _preview_connections_count)
	if nearest.is_empty():
		_preview_lines_mesh.mesh = null
		return
		
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_LINES)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = preview_color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	st.set_material(mat)
	
	for neighbor_id in nearest:
		var np: Vector2 = points[neighbor_id]
		st.add_vertex(Vector3(pos_2d.x, pos_2d.y, 4.92))
		st.add_vertex(Vector3(np.x, np.y, 4.92))
	_preview_lines_mesh.mesh = st.commit()

func _unhandled_input(event: InputEvent) -> void:
	if not is_placing_new_cell:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_place_pressed = true
			_place_press_pos = event.position
			_place_dragging = false
		elif _place_pressed:
			var was_drag: bool = _place_dragging or (event.position.distance_to(_place_press_pos) >= 8.0)
			_place_pressed = false
			_place_dragging = false
			if was_drag or not _preview_pos_valid:
				return
			var pos_2d = _get_mouse_pos_on_board(event.position)
			if pos_2d == null:
				return
			stop_new_cell_placement()
			new_cell_position_selected.emit(pos_2d)
	elif event is InputEventMouseMotion and _place_pressed:
		if event.position.distance_to(_place_press_pos) >= 8.0:
			_place_dragging = true

func spawn_new_cell_at_position(pos_2d: Vector2, cell_config: Dictionary = {}, connections_count: int = 2) -> int:
	if not multiplayer.is_server():
		return -1
	var new_id: int = points.size()
	var nearest: Array[int] = get_cells_to_connect_for_new_cell(pos_2d, connections_count)
	rpc("rpc_spawn_new_cell", new_id, pos_2d, nearest, cell_config)
	return new_id

@rpc("authority", "call_local", "reliable")
func rpc_spawn_new_cell(new_id: int, pos_2d: Vector2, connect_to_ids: Array, cell_config: Dictionary) -> void:
	points.append(pos_2d)
	var pos_3d := Vector3(pos_2d.x, pos_2d.y, 5.0)
	cell_positions[new_id] = pos_3d
	
	var cell = cell_scene.instantiate()
	add_child(cell)
	cell.add_to_group("map_elements")
	cell.position = pos_3d
	cell.cell_id = new_id
	cell.cell_hovered.connect(_on_cell_hovered)
	cell.cell_unhovered.connect(_on_cell_unhovered)
	cell_nodes[new_id] = cell
	cell_preference[new_id] = cell_config.duplicate(true)
	
	# Расширяем матрицу смежности connected
	connected[new_id] = {}
	for existing_id in connected.keys():
		connected[new_id][existing_id] = false
		connected[existing_id][new_id] = false
	for neighbor_id in connect_to_ids:
		connect_cell_id_to_cell_id(new_id, int(neighbor_id), false)
	update_lines_visuals()
	_apply_cell_visual_from_preference(new_id)
	
	extra_cells_history.append({
		"id": new_id,
		"pos": pos_2d,
		"connect_to_ids": connect_to_ids.duplicate(),
		"config": cell_config.duplicate(true)
	})

# --- Захват / блокировка клеток с синхронизацией ---
func capture_cell_with_config(cell_id: int, config: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	rpc("rpc_sync_cell_preference", cell_id, config)

@rpc("authority", "call_local", "reliable")
func rpc_sync_cell_preference(cell_id: int, config: Dictionary) -> void:
	cell_preference[cell_id] = config.duplicate(true)
	_apply_cell_visual_from_preference(cell_id)
	Globals.record_event("cell_update", 
		{
			"id": cell_id, 
			"blocked": bool(config.get("Blocked", false)), 
			"owner": str(config.get("Owner", "")), 
			"stats_up": int(config.get("Stats Up By", 0))
		}
	)
	if cell_id == _hovered_cell_id:
		_update_cell_tooltip(cell_id)

func _apply_cell_visual_from_preference(cell_id: int) -> void:
	if not cell_nodes.has(cell_id):
		return
	var cfg: Dictionary = cell_preference.get(cell_id, {})
	if cfg.is_empty():
		cell_nodes[cell_id].set_base_color(Color.BLACK)
	elif cfg.get("Blocked", false):
		cell_nodes[cell_id].set_base_color(Color.FUCHSIA)
	else:
		var col: Color = cfg.get("Color", Color.CORNFLOWER_BLUE)
		cell_nodes[cell_id].set_base_color(col)

func get_nearest_cells_to_point(pos_2d: Vector2, count: int = 2) -> Array[int]:
	var dists: Array = []
	for cell_id in range(points.size()):
		dists.append({"id": cell_id, "dist": points[cell_id].distance_to(pos_2d)})
	dists.sort_custom(func(a, b): return a["dist"] < b["dist"])
	var out: Array[int] = []
	for i in range(min(count, dists.size())):
		out.append(int(dists[i]["id"]))
	return out


func _get_average_edge_length() -> float:
	if connected_edges.is_empty():
		return 5.0
	var total: float = 0.0
	for edge: Vector2 in connected_edges.keys():
		total += points[int(edge.x)].distance_to(points[int(edge.y)])
	return total / float(connected_edges.size())

func _segment_crosses_existing_edges(p_from: Vector2, target_cell_id: int) -> bool:
	var p_to: Vector2 = points[target_cell_id]
	for edge: Vector2 in connected_edges.keys():
		var u: int = int(edge.x)
		var v: int = int(edge.y)
		if u == target_cell_id or v == target_cell_id:
			continue
		if Geometry2D.segment_intersects_segment(p_from, p_to, points[u], points[v]) != null:
			return true
	return false

func get_cells_to_connect_for_new_cell(pos_2d: Vector2, min_connections: int = 2, max_connections: int = 5) -> Array[int]:
	var dists: Array = []
	for cell_id in range(points.size()):
		dists.append({"id": cell_id, "dist": points[cell_id].distance_to(pos_2d)})
	dists.sort_custom(func(a, b): return a["dist"] < b["dist"])
	
	var max_radius: float = _get_average_edge_length() * 1.45
	var selected: Array[int] = []
	
	# Проход 1: все непересекающиеся соседи в естественном радиусе (до max_connections)
	for entry in dists:
		if selected.size() >= max_connections:
			break
		if entry["dist"] > max_radius:
			break
		var cid: int = int(entry["id"])
		if not _segment_crosses_existing_edges(pos_2d, cid):
			selected.append(cid)
			
	# Проход 2: если на краю карты получилось меньше min_connections — добираем ближайших без пересечений
	if selected.size() < min_connections:
		for entry in dists:
			if selected.size() >= min_connections:
				break
			var cid: int = int(entry["id"])
			if cid in selected:
				continue
			if not _segment_crosses_existing_edges(pos_2d, cid):
				selected.append(cid)
				
	# Проход 3 (страховка): если совсем заперто — добираем просто ближайших до min_connections
	if selected.size() < min_connections:
		for entry in dists:
			if selected.size() >= min_connections:
				break
			var cid: int = int(entry["id"])
			if not (cid in selected):
				selected.append(cid)
				
	return selected

func _update_cell_occupancy_local(char_info_to_move: CharInfo, cell_id1: int, cell_id2: int) -> void:
	if cell_id_to_char_infos.has(cell_id1):
		var target_uniq_id: String = char_info_to_move.get_uniq_id()
		for char_info in cell_id_to_char_infos[cell_id1].duplicate():
			if char_info.get_uniq_id() == target_uniq_id:
				cell_id_to_char_infos[cell_id1].erase(char_info)
		if cell_id_to_char_infos[cell_id1].is_empty():
			cell_id_to_char_infos.erase(cell_id1)

	if not cell_id_to_char_infos.has(cell_id2):
		cell_id_to_char_infos[cell_id2] = []
	cell_id_to_char_infos[cell_id2].append(char_info_to_move)

func broadcast_cell_id_to_char_infos() -> void:
	if not multiplayer.is_server():
		return
	var serialized: Dictionary = {}
	for cell_id in cell_id_to_char_infos.keys():
		serialized[cell_id] = []
		for char_info: CharInfo in cell_id_to_char_infos[cell_id]:
			serialized[cell_id].append(char_info.to_dictionary())
	rpc("rpc_sync_cell_id_to_char_infos", serialized)


@rpc("authority", "call_remote", "reliable")
func rpc_sync_cell_id_to_char_infos(serialized: Dictionary) -> void:
	cell_id_to_char_infos.clear()
	for cell_id in serialized.keys():
		cell_id_to_char_infos[int(cell_id)] = []
		for char_info_dic in serialized[cell_id]:
			cell_id_to_char_infos[int(cell_id)].append(CharInfo.from_dictionary(char_info_dic))


func get_cells_ids_with_enemies_available_to_attack_for_char_info_in_range(char_info: CharInfo, rrange: int, enemies_only:bool = false) -> Array:
	var output: Array =[]
	var start_cell_id = get_current_cell_id_for_char_info(char_info)
	
	if start_cell_id == -1: return output # На всякий случай
	
	var queue = [[start_cell_id, 0]]
	var visited = {start_cell_id: true}
	
	var enemies_pu_ids: Array = players_handler.teams_handler.get_enemies_pu_ids(char_info.pu_id) if enemies_only else []
	
	while not queue.is_empty():
		var current = queue.pop_front()
		var current_cell_id = current[0]
		var current_steps = current[1]
		
		if current_cell_id != start_cell_id and cell_id_to_char_infos.has(current_cell_id):
			for target_info: CharInfo in cell_id_to_char_infos[current_cell_id]:
				if not target_info.is_valid() or target_info.get_node().total_dead:
					continue
				if enemies_only and not (target_info.pu_id in enemies_pu_ids):
					continue
				output.append(current_cell_id)
				break
		if current_steps >= rrange:
			continue
		if not connected.has(current_cell_id):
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

func move_char_info_from_cell_id1_to_cell_id2(char_info_to_move: CharInfo, cell_id1: int, cell_id2: int, move_mounts: bool = true) -> void:
	_update_cell_occupancy_local(char_info_to_move, cell_id1, cell_id2)
	Globals.record_event("move", {"uid": char_info_to_move.get_uniq_id(), "from": cell_id1, "to": cell_id2})
	var node = char_info_to_move.get_node()
	if not is_instance_valid(node):
		return
		
	var target_2d: Vector2 = points[cell_id2]
	var target_3d := Vector3(target_2d.x, target_2d.y, 6.0)
	
	rpc("rpc_sync_movement", char_info_to_move.to_dictionary(), cell_id1, cell_id2)
	
	if cell_id1 == -1 or Globals.fast_sim:
		# Мгновенное появление (спавн / выход из Presence Concealment)
		node.position = target_3d
	else:
		var tween = create_tween()
		tween.set_trans(Tween.TRANS_SINE)
		tween.set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(node, "position", target_3d, Globals.get_anim_duration(0.5, 0.02))
		
	if move_mounts and not node.mounts_uniq_id_array.is_empty():
		for mount_uid in node.mounts_uniq_id_array:
			var mount_ci: CharInfo = players_handler.get_char_info_from_uniq_id(mount_uid)
			if mount_ci != null and mount_ci.is_valid():
				move_char_info_from_cell_id1_to_cell_id2(mount_ci, cell_id1, cell_id2, false)
	
	if move_mounts and node.mount and not node.mounted_by_uniq_ids_array.is_empty():
		for rider_uid in node.mounted_by_uniq_ids_array:
			var rider_ci: CharInfo = players_handler.get_char_info_from_uniq_id(rider_uid)
			if rider_ci != null and rider_ci.is_valid():
				move_char_info_from_cell_id1_to_cell_id2(rider_ci, cell_id1, cell_id2, false)

@rpc("authority", "call_remote", "reliable")
func rpc_sync_movement(char_info_dic: Dictionary, cell_id1: int, cell_id2: int) -> void:
	var char_to_move: CharInfo = CharInfo.from_dictionary(char_info_dic)
	if char_to_move == null:
		return
	_update_cell_occupancy_local(char_to_move, cell_id1, cell_id2)
	var node = char_to_move.get_node()
	if not is_instance_valid(node):
		return
		
	var target_2d: Vector2 = points[cell_id2]
	var target_3d := Vector3(target_2d.x, target_2d.y, 6.0)
	if cell_id1 == -1:
		node.position = target_3d
	else:
		var tween = create_tween()
		tween.set_trans(Tween.TRANS_SINE)
		tween.set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(node, "position", target_3d, Globals.get_anim_duration(0.5, 0.02))


func get_current_fields() -> Array:
	var output: Array = []
	output.append_array(field_status.get("Default", ["City"]))
	for buff in field_status.get("Field Buffs", []):
		if typeof(buff) == TYPE_DICTIONARY and buff.has("Field Name"):
			output.append(buff["Field Name"])
	return output

func get_field_buffs_under_char_info(char_info: CharInfo) -> Array:
	var cell_id: int = get_current_cell_id_for_char_info(char_info)
	if cell_id == -1 or not cell_preference.has(cell_id):
		return []
	var cell_cfg: Dictionary = cell_preference[cell_id]
	if cell_cfg.is_empty():
		return []
		
	var out_buffs: Array = []
	var cell_buffs = cell_cfg.get("Buffs", [])
	if typeof(cell_buffs) != TYPE_ARRAY or cell_buffs.is_empty():
		return out_buffs
		
	var owner_uid: String = str(cell_cfg.get("Owner", ""))
	var owner_ci: CharInfo = players_handler.get_char_info_from_uniq_id(owner_uid) if owner_uid != "" else null
	
	for b in cell_buffs:
		if typeof(b) != TYPE_DICTIONARY:
			continue
		var apply_to: String = str(b.get("Apply To", "Owner")).to_lower()
		var allowed: bool = false
		match apply_to:
			"everyone":
				allowed = true
			"owner":
				allowed = (owner_uid != "" and char_info.get_uniq_id() == owner_uid)
			"allies":
				if owner_ci != null:
					allowed = (char_info.pu_id in players_handler.teams_handler.get_allies_pu_ids(owner_ci.pu_id))
			"enemies":
				if owner_ci != null:
					allowed = (char_info.pu_id in players_handler.teams_handler.get_enemies_pu_ids(owner_ci.pu_id))
		if allowed:
			var copy: Dictionary = b.duplicate(true)
			copy["Type"] = "Status"
			out_buffs.append(copy)
			
	return out_buffs

func reduce_field_buffs_for_char_info(char_info: CharInfo) -> void:
	var field_buffs: Array = field_status.get("Field Buffs", [])
	var owner_uniq_id: String = char_info.get_uniq_id()
	for i in range(field_buffs.size() - 1, -1, -1):
		var buff: Dictionary = field_buffs[i]
		if buff.get("OwnerUniqId", "") != owner_uniq_id:
			continue
		if buff.has("Duration") and (typeof(buff["Duration"]) == TYPE_INT or typeof(buff["Duration"]) == TYPE_FLOAT):
			buff["Duration"] -= 1
			if buff["Duration"] <= 0:
				field_buffs.remove_at(i)

func remove_expired_captured_cells(char_info: CharInfo, current_round: int) -> void:
	var owner_uniq_id: String = char_info.get_uniq_id()
	for cell_id in cell_preference.keys():
		var cfg: Dictionary = cell_preference[cell_id]
		if cfg.is_empty():
			continue
		if cfg.get("Owner", "") == owner_uniq_id and cfg.has("Duration"):
			var turn_casted: int = int(cfg.get("Turn Casted", 1))
			if current_round - turn_casted >= int(cfg["Duration"]):
				rpc("rpc_sync_cell_preference", cell_id, {})


func get_shortest_distance(start_cell: int, end_cell: int) -> int:
	if start_cell == -1 or end_cell == -1:
		return -1
	if start_cell == end_cell:
		return 0
	var queue: Array = [[start_cell, 0]]
	var visited: Dictionary = {start_cell: true}
	while not queue.is_empty():
		var current: Array = queue.pop_front()
		var cell_id: int = current[0]
		var dist: int = current[1]
		if not connected.has(cell_id):
			continue
		for neighbor in connected[cell_id].keys():
			if not connected[cell_id][neighbor]:
				continue
			if cell_preference.has(neighbor) and cell_preference[neighbor].has("Blocked"):
				continue
			if neighbor == end_cell:
				return dist + 1
			if not visited.has(neighbor):
				visited[neighbor] = true
				queue.append([neighbor, dist + 1])
	return -1

func remove_char_info_from_field(char_info: CharInfo) -> void:
	var cell_id: int = get_current_cell_id_for_char_info(char_info)
	if cell_id != -1 and cell_id_to_char_infos.has(cell_id):
		var uniq_id: String = char_info.get_uniq_id()
		for ci in cell_id_to_char_infos[cell_id].duplicate():
			if ci.get_uniq_id() == uniq_id:
				cell_id_to_char_infos[cell_id].erase(ci)
		if cell_id_to_char_infos[cell_id].is_empty():
			cell_id_to_char_infos.erase(cell_id)
		broadcast_cell_id_to_char_infos()

func get_cells_in_range(start_cell: int, max_range: int, include_start: bool = false) -> Array[int]:
	var result: Array[int] = []
	if start_cell == -1 or not connected.has(start_cell):
		return result
	if include_start:
		result.append(start_cell)
	var queue: Array = [[start_cell, 0]]
	var visited: Dictionary = {start_cell: true}
	while not queue.is_empty():
		var cur: Array = queue.pop_front()
		var cell_id: int = cur[0]
		var steps: int = cur[1]
		if steps >= max_range:
			continue
		for neighbor in connected[cell_id].keys():
			if not connected[cell_id][neighbor]:
				continue
			if cell_preference.has(neighbor) and cell_preference[neighbor].has("Blocked"):
				continue
			if not visited.has(neighbor):
				visited[neighbor] = true
				result.append(int(neighbor))
				queue.append([int(neighbor), steps + 1])
	return result

func get_shortest_path(start_cell: int, end_cell: int, max_steps: int = 999) -> Array[int]:
	var empty_path: Array[int] = []
	if start_cell == -1 or end_cell == -1:
		return empty_path
	if start_cell == end_cell:
		return [start_cell]
	var queue: Array = [[start_cell, 0]]
	var visited: Dictionary = {start_cell: true}
	var paths: Dictionary = {start_cell: [start_cell]}
	while not queue.is_empty():
		var cur: Array = queue.pop_front()
		var cell_id: int = cur[0]
		var steps: int = cur[1]
		if steps >= max_steps:
			continue
		if not connected.has(cell_id):
			continue
		for neighbor in connected[cell_id].keys():
			if not connected[cell_id][neighbor]:
				continue
			if cell_preference.get(neighbor, {}).has("Blocked"):
				continue
			if not visited.has(neighbor):
				visited[neighbor] = true
				var next_path: Array[int] = []
				next_path.assign(paths[cell_id])
				next_path.append(int(neighbor))
				if int(neighbor) == end_cell:
					return next_path
				paths[int(neighbor)] = next_path
				queue.append([int(neighbor), steps + 1])
	return empty_path

@rpc("authority", "call_local", "reliable")
func rpc_set_line_attack_cells_visual(cell_ids: Array, active: bool) -> void:
	for cid in cell_ids:
		var cell_id: int = int(cid)
		if not cell_nodes.has(cell_id):
			continue
		if active:
			cell_nodes[cell_id].set_base_color(Color.DARK_RED)
		else:
			_apply_cell_visual_from_preference(cell_id)

func find_nearest_free_cell(start_id: int) -> int:
	if start_id == -1:
		return -1
	var visited: Dictionary = {start_id: true}
	var queue: Array = [start_id]
	while not queue.is_empty():
		var current: int = queue.pop_front()
		if (not cell_id_to_char_infos.has(current) or cell_id_to_char_infos[current].is_empty()) \
		and not cell_preference.get(current, {}).has("Blocked"):
			return current
		for neighbor in get_cell_neighbors(current):
			if not visited.has(neighbor):
				visited[neighbor] = true
				queue.append(neighbor)
	return -1


func collect_map_state_for_reconnect() -> Dictionary:
	return {
		"map_seed": map_seed,
		"field_generated": field_generated,
		"extra_cells": extra_cells_history.duplicate(true),
		"cell_preference": cell_preference.duplicate(true),
		"field_status": field_status.duplicate(true),
		"connected_edges": connected_edges.keys()
	}

func apply_map_state_from_reconnect(map_state: Dictionary) -> void:
	if not map_state.get("field_generated", false):
		return
	rpc_generate_map_with_seed(int(map_state.get("map_seed", map_seed)))
	for extra in map_state.get("extra_cells", []):
		rpc_spawn_new_cell(int(extra["id"]), extra["pos"], extra["connect_to_ids"], extra["config"])
	var prefs: Dictionary = map_state.get("cell_preference", {})
	for cid in prefs.keys():
		if not prefs[cid].is_empty():
			rpc_sync_cell_preference(int(cid), prefs[cid])
	field_status = map_state.get("field_status", {"Default": ["City"], "Field Buffs": []}).duplicate(true)
	
	if map_state.has("connected_edges"):
		connected_edges.clear()
		for i in connected.keys():
			for j in connected[i].keys():
				connected[i][j] = false
		for edge in map_state["connected_edges"]:
			connect_cell_id_to_cell_id(int(edge.x), int(edge.y), false)
		update_lines_visuals()

func clear_captured_cells_for_owner(owner_uniq_id: String) -> void:
	if not multiplayer.is_server() or owner_uniq_id == "":
		return
	for cell_id in cell_preference.keys():
		var cfg: Dictionary = cell_preference[cell_id]
		if not cfg.is_empty() and cfg.get("Owner", "") == owner_uniq_id:
			rpc("rpc_sync_cell_preference", cell_id, {})

func clear_field_buffs_for_owner(owner_uniq_id: String) -> void:
	if owner_uniq_id == "":
		return
	var field_buffs: Array = field_status.get("Field Buffs", [])
	for i in range(field_buffs.size() - 1, -1, -1):
		if field_buffs[i].get("OwnerUniqId", "") == owner_uniq_id:
			field_buffs.remove_at(i)

func get_shortest_distance_avoiding_units(start_cell: int, end_cell: int) -> int:
	if start_cell == -1 or end_cell == -1:
		return -1
	if start_cell == end_cell:
		return 0
	var queue: Array = [[start_cell, 0]]
	var visited: Dictionary = {start_cell: true}
	while not queue.is_empty():
		var current: Array = queue.pop_front()
		var cell_id: int = current[0]
		var dist: int = current[1]
		if not connected.has(cell_id):
			continue
		for neighbor in connected[cell_id].keys():
			if not connected[cell_id][neighbor]:
				continue
			if cell_preference.has(neighbor) and cell_preference[neighbor].has("Blocked"):
				continue
			if neighbor == end_cell:
				return dist + 1
			if cell_id_to_char_infos.has(neighbor) and not cell_id_to_char_infos[neighbor].is_empty():
				continue
			if not visited.has(neighbor):
				visited[neighbor] = true
				queue.append([neighbor, dist + 1])
	return -1


func _ensure_cell_tooltip() -> void:
	if is_instance_valid(_cell_tooltip_panel) or not is_instance_valid(gui):
		return
	_cell_tooltip_panel = PanelContainer.new()
	_cell_tooltip_panel.name = "CellBuffTooltip"
	_cell_tooltip_panel.theme_type_variation = &"TooltipPanel"
	_cell_tooltip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cell_tooltip_panel.visible = false

	_cell_tooltip_label = Label.new()
	_cell_tooltip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cell_tooltip_label.theme_type_variation = &"TooltipLabel"
	_cell_tooltip_panel.add_child(_cell_tooltip_label)

	gui.add_child(_cell_tooltip_panel)

func _on_cell_hovered(cell_id: int) -> void:
	_hovered_cell_id = cell_id
	_update_cell_tooltip(cell_id)

func _on_cell_unhovered(cell_id: int) -> void:
	if _hovered_cell_id == cell_id:
		_hide_cell_tooltip()

func _hide_cell_tooltip() -> void:
	_hovered_cell_id = -1
	if is_instance_valid(_cell_tooltip_panel):
		_cell_tooltip_panel.visible = false

func _update_cell_tooltip(cell_id: int) -> void:
	if Globals.fast_sim:
		return
	var cfg: Dictionary = cell_preference.get(cell_id, {})
	if cfg.is_empty():
		if is_instance_valid(_cell_tooltip_panel):
			_cell_tooltip_panel.visible = false
		return
	var text: String = _format_cell_preference_tooltip(cell_id, cfg)
	if text == "":
		if is_instance_valid(_cell_tooltip_panel):
			_cell_tooltip_panel.visible = false
		return
	_ensure_cell_tooltip()
	if not is_instance_valid(_cell_tooltip_panel):
		return
	_cell_tooltip_label.text = text
	_cell_tooltip_panel.reset_size()
	_cell_tooltip_panel.visible = true
	_position_cell_tooltip()

func _position_cell_tooltip() -> void:
	if not is_instance_valid(_cell_tooltip_panel):
		return
	var mouse_pos: Vector2 = get_viewport().get_mouse_position()
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var tip_size: Vector2 = _cell_tooltip_panel.size
	var pos: Vector2 = mouse_pos + Vector2(16.0, 16.0)
	if pos.x + tip_size.x > vp_size.x - 8.0:
		pos.x = mouse_pos.x - tip_size.x - 12.0
	if pos.y + tip_size.y > vp_size.y - 8.0:
		pos.y = mouse_pos.y - tip_size.y - 12.0
	_cell_tooltip_panel.position = Vector2(max(8.0, pos.x), max(8.0, pos.y))


const CELL_TIP_INTERNAL_KEYS: Array[String] = [
	"Owner", "Turn Casted", "Color", "Unique ID", "Additional",
	"Blocked", "Stats Up By", "Ignore Magical Defence",
	"Np Up Every N Turn", "Np Up Amount", "Buffs", "Duration"
]

func _format_cell_preference_tooltip(cell_id: int, cfg: Dictionary) -> String:
	var lines: Array[String] = []

	var owner_uid: String = str(cfg.get("Owner", ""))
	var owner_name: String = ""
	if owner_uid != "" and is_instance_valid(players_handler):
		var owner_ci: CharInfo = players_handler.get_char_info_from_uniq_id(owner_uid)
		if owner_ci != null and owner_ci.is_valid():
			owner_name = owner_ci.get_node().name

	if cfg.get("Blocked", false):
		lines.append(Loc.resolve(Loc.t("CELL_TIP_BLOCKED_TITLE", {"id": cell_id})))
		lines.append(Loc.resolve("CELL_TIP_BLOCKED_DESC"))
	elif owner_name != "":
		lines.append(Loc.resolve(Loc.t("CELL_TIP_TERRITORY_TITLE", {"owner": owner_name, "id": cell_id})))
	else:
		lines.append(Loc.resolve(Loc.t("CELL_TIP_DEFAULT_TITLE", {"id": cell_id})))

	if cfg.has("Stats Up By") and int(cfg["Stats Up By"]) != 0:
		var stat_delta: int = int(cfg["Stats Up By"])
		lines.append(Loc.resolve(Loc.t("CELL_TIP_STATS_UP", {"power": "%+d" % stat_delta})))

	if cfg.get("Ignore Magical Defence", false):
		lines.append(Loc.resolve("CELL_TIP_IGNORE_MAG_DEF"))

	if cfg.has("Np Up Every N Turn"):
		var every_n: int = max(1, int(cfg["Np Up Every N Turn"]))
		var np_amount: int = int(cfg.get("Np Up Amount", 1))
		var np_key: String = "CELL_TIP_NP_EVERY_TURN" if every_n == 1 else "CELL_TIP_NP_EVERY_N_TURNS"
		lines.append(Loc.resolve(Loc.t(np_key, {"amount": "%+d" % np_amount, "turns": every_n})))

	var cell_buffs = cfg.get("Buffs", [])
	if typeof(cell_buffs) == TYPE_ARRAY:
		for b in cell_buffs:
			if typeof(b) != TYPE_DICTIONARY:
				continue
			var b_name: String = Loc.resolve(b.get("Display Name", b.get("Name", "Buff")))
			var power_part: String = Loc.resolve(Loc.t("CELL_TIP_BUFF_POWER", {"power": str(b["Power"])})) if b.has("Power") else ""
			var target_part: String = ""
			if b.has("Apply To"):
				var apply_key: String = "CELL_APPLY_" + str(b["Apply To"]).strip_edges().to_upper()
				var apply_label: String = Loc.resolve(apply_key)
				if apply_label == apply_key:
					apply_label = Loc.resolve(str(b["Apply To"]))
				target_part = Loc.resolve(Loc.t("CELL_TIP_BUFF_TARGET", {"target": apply_label}))
			lines.append(Loc.resolve(Loc.t("CELL_TIP_BUFF_LINE", {
				"name": b_name,
				"power": power_part,
				"target": target_part
			})))

	# Любые будущие кастомные ключи в конфиге клетки — тоже подхватываются через translations/*.json
	for key in cfg.keys():
		var k_str: String = str(key)
		if k_str in CELL_TIP_INTERNAL_KEYS or cfg[key] == null:
			continue
		lines.append(Loc.resolve(Loc.t("CELL_TIP_CUSTOM_KV", {
			"key": Loc.resolve(k_str),
			"value": str(cfg[key])
		})))

	if cfg.has("Duration"):
		var turn_casted: int = int(cfg.get("Turn Casted", Globals.current_round))
		var left: int = max(0, int(cfg["Duration"]) - (Globals.current_round - turn_casted))
		lines.append(Loc.resolve(Loc.t("CELL_TIP_TURNS_LEFT", {"turns": left})))

	return "\n".join(lines)

## Возвращает свободные незаблокированные клетки на минимальной дистанции от start_cell.
## Занятые клетки не останавливают поиск (проходим сквозь них к ближайшему свободному кольцу).
func get_nearest_unoccupied_cells(start_cell: int) -> Array[int]:
	var result: Array[int] = []
	if start_cell == -1 or not connected.has(start_cell):
		return result
	var visited: Dictionary = {start_cell: true}
	var current_layer: Array[int] = [start_cell]
	while not current_layer.is_empty():
		var next_layer: Array[int] = []
		for cid in current_layer:
			if not connected.has(cid):
				continue
			for neighbor in connected[cid].keys():
				if not connected[cid][neighbor]:
					continue
				var n_id: int = int(neighbor)
				if visited.has(n_id):
					continue
				if cell_preference.get(n_id, {}).has("Blocked"):
					continue
				visited[n_id] = true
				var is_occupied: bool = cell_id_to_char_infos.has(n_id) and not cell_id_to_char_infos[n_id].is_empty()
				if is_occupied:
					next_layer.append(n_id)
				else:
					result.append(n_id)
		if not result.is_empty():
			return result
		current_layer = next_layer
	return result

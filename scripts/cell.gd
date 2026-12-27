extends Area3D

# Быстрые варианты цвета подсветки доступных клеток для экспериментов:
# Красный (под SE.RA.PH UI): Color(0.88, 0.2, 0.25, 1.0)
# Золотой (как в Grail Front FGO): Color(0.92, 0.76, 0.30, 1.0)
# Изумрудный (классический): Color(0.25, 0.85, 0.45, 1.0)
const HIGHLIGHT_RING_COLOR: Color = Color(0.88, 0.2, 0.25, 1.0)
const DEFAULT_DISC_COLOR: Color = Color(0.075, 0.075, 0.09, 0.94)
const DEFAULT_RING_COLOR: Color = Color(0.72, 0.72, 0.76, 0.95)

var cell_id: int = -1
var base_color: Color = Color.BLACK
var is_highlighted: bool = false
signal cell_clicked(id)

var _press_pos: Vector2 = Vector2.ZERO
var _pressed_inside: bool = false
var _pulse_tween: Tween = null

signal cell_hovered(id: int)
signal cell_unhovered(id: int)

func _ready() -> void:
	_apply_visual()

func _input_event(_camera, event, _pos, _normal, _shape_idx):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pressed_inside = true
			_press_pos = event.position
		elif _pressed_inside:
			_pressed_inside = false
			if event.position.distance_to(_press_pos) < 8.0:
				cell_clicked.emit(cell_id)

func _ensure_mat(node_name: String) -> StandardMaterial3D:
	var mesh_inst: MeshInstance3D = get_node_or_null(node_name)
	if mesh_inst == null:
		return null
	if mesh_inst.material_override == null:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mesh_inst.material_override = mat
	return mesh_inst.material_override

func set_base_color(color: Color) -> void:
	base_color = color
	if not is_highlighted:
		_apply_visual()

func set_highlight(active: bool) -> void:
	is_highlighted = active
	_apply_visual()
	_update_pulse(active)

func _apply_visual() -> void:
	var disc_mat: StandardMaterial3D = _ensure_mat("MeshInstance3D")
	var ring_mat: StandardMaterial3D = _ensure_mat("RingMesh")
	var inner_mat: StandardMaterial3D = _ensure_mat("InnerRingMesh")
	if disc_mat == null or ring_mat == null or inner_mat == null:
		return
	
	var hightlight_ring_color: Color = Globals.get_highlight_ring_color()

	if is_highlighted:
		disc_mat.albedo_color = Color(
			hightlight_ring_color.r * 0.24,
			hightlight_ring_color.g * 0.24,
			hightlight_ring_color.b * 0.24,
			0.95
		)
		ring_mat.albedo_color = hightlight_ring_color
		inner_mat.albedo_color = Color(hightlight_ring_color.r, hightlight_ring_color.g, hightlight_ring_color.b, 0.45)
	elif base_color == Color.BLACK:
		disc_mat.albedo_color = DEFAULT_DISC_COLOR
		ring_mat.albedo_color = DEFAULT_RING_COLOR
		inner_mat.albedo_color = Color(DEFAULT_RING_COLOR.r, DEFAULT_RING_COLOR.g, DEFAULT_RING_COLOR.b, 0.22)
	elif base_color == Color.DARK_RED:
		disc_mat.albedo_color = Color(0.28, 0.04, 0.05, 0.96)
		ring_mat.albedo_color = Color(1.0, 0.22, 0.22, 1.0)
		inner_mat.albedo_color = Color(1.0, 0.35, 0.35, 0.45)
	else:
		disc_mat.albedo_color = Color(base_color.r * 0.22, base_color.g * 0.22, base_color.b * 0.22, 0.94)
		ring_mat.albedo_color = Color(base_color.r, base_color.g, base_color.b, 0.98)
		inner_mat.albedo_color = Color(base_color.r, base_color.g, base_color.b, 0.38)

func _update_pulse(active: bool) -> void:
	if Globals.fast_sim:
		return
	var ring_mesh: MeshInstance3D = get_node_or_null("RingMesh")
	if _pulse_tween != null:
		_pulse_tween.kill()
		_pulse_tween = null
	if ring_mesh == null:
		return
	ring_mesh.scale = Vector3.ONE
	if not active or not is_inside_tree():
		return
	_pulse_tween = create_tween().set_loops()
	_pulse_tween.tween_property(ring_mesh, "scale", Vector3(1.08, 1.08, 1.0), 0.55).set_trans(Tween.TRANS_SINE)
	_pulse_tween.tween_property(ring_mesh, "scale", Vector3.ONE, 0.55).set_trans(Tween.TRANS_SINE)

func _mouse_enter() -> void:
	cell_hovered.emit(cell_id)

func _mouse_exit() -> void:
	cell_unhovered.emit(cell_id)

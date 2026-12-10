extends Area3D

var cell_id: int = -1
var base_color: Color = Color.BLACK
var is_highlighted: bool = false
signal cell_clicked(id)

var _press_pos: Vector2 = Vector2.ZERO
var _pressed_inside: bool = false

func _input_event(_camera, event, _pos, _normal, _shape_idx):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pressed_inside = true
			_press_pos = event.position
		elif _pressed_inside:
			_pressed_inside = false
			if event.position.distance_to(_press_pos) < 8.0:
				cell_clicked.emit(cell_id)

func _ensure_material() -> StandardMaterial3D:
	var mesh_inst = $MeshInstance3D
	if mesh_inst.material_override == null:
		var mat = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mesh_inst.material_override = mat
	return mesh_inst.material_override

func set_base_color(color: Color) -> void:
	base_color = color
	if not is_highlighted:
		_ensure_material().albedo_color = base_color

func set_highlight(active: bool) -> void:
	is_highlighted = active
	_ensure_material().albedo_color = Color.GREEN if active else base_color

extends Area3D

var cell_id: int = -1
signal cell_clicked(id)

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.

func _input_event(_camera, event, _pos, _normal, _shape_idx):
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		cell_clicked.emit(cell_id)

# Пример визуального выделения (изменение цвета)
func set_highlight(active: bool):
	var mesh_inst = $MeshInstance3D
	
	# Создаем уникальный материал для этой клетки, если его еще нет
	if mesh_inst.material_override == null:
		var mat = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED # Игнорировать отсутствие света
		mesh_inst.material_override = mat
		
	mesh_inst.material_override.albedo_color = Color.GREEN if active else Color.BLACK

extends Camera3D

@export_group("Настройки перемещения")
@export var pan_speed: float = 0.05
# Если хочешь, чтобы камера двигалась за мышью, а не "тянула" карту, поставь галочку:
@export var invert_pan: bool = false 

@export_group("Настройки зума")
@export var zoom_speed: float = 2.0
@export var min_zoom: float = 5.0
@export var max_zoom: float = 60.0

var is_panning: bool = false

func _unhandled_input(event: InputEvent) -> void:
	# 1. Обработка кликов мыши (зум и нажатие колесика)
	if event is InputEventMouseButton:
		# Нажали или отпустили колесико мыши
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			is_panning = event.pressed
			
		# Прокрутка колесика для зума
		elif event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				_zoom(-zoom_speed)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_zoom(zoom_speed)

	# 2. Обработка движения мыши (перемещение камеры)
	elif event is InputEventMouseMotion and is_panning:
		
		# Узнаем текущий уровень отдаления камеры
		var current_zoom = size if projection == PROJECTION_ORTHOGONAL else position.z
		
		# Адаптируем скорость под зум (чем дальше камера, тем быстрее она должна двигаться,
		# чтобы визуальная скорость перемещения по экрану оставалась комфортной)
		var actual_pan_speed = pan_speed * (current_zoom / 20.0)
		
		var dir_x = 1.0 if invert_pan else -1.0
		var dir_y = -1.0 if invert_pan else 1.0
		
		# Смещаем позицию камеры по осям X и Y
		# relative.x/y - это смещение курсора мыши в пикселях с прошлого кадра
		position.x += event.relative.x * actual_pan_speed * dir_x
		position.y += event.relative.y * actual_pan_speed * dir_y

# Функция зума, которая сама определяет тип камеры
func _zoom(amount: float) -> void:
	if projection == PROJECTION_ORTHOGONAL:
		# Для ортографической меняем охват (Size)
		size = clamp(size + amount, min_zoom, max_zoom)
	else:
		# Для перспективной двигаем саму камеру по оси Z
		position.z = clamp(position.z + amount, min_zoom, max_zoom)

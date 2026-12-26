extends Camera3D

signal target_lock_changed(target_node: Node3D)

@export_group("Настройки перемещения")
@export var pan_speed: float = 0.05
@export var arrow_pan_speed: float = 20.0
@export var invert_pan: bool = false
@export var rotate_speed: float = 0.35

@export_group("Настройки зума")
@export var zoom_speed: float = 2.0
@export var min_zoom: float = 5.0
@export var max_zoom: float = 60.0

const DRAG_THRESHOLD_PX: float = 8.0
const DEFAULT_PITCH_25D: float = 42.0
const FOV_25D: float = 45.0

var locked_target: Node3D = null
var _focus_pos: Vector2 = Vector2.ZERO
var _ortho_size: float = 25.51
var _persp_dist: float = 29.0
var _is_25d: bool = false
var _yaw_deg: float = 0.0
var _pitch_deg: float = DEFAULT_PITCH_25D

var _lmb_pressed: bool = false
var _rmb_pressed: bool = false
var _mmb_pressed: bool = false
var _press_pos: Vector2 = Vector2.ZERO
var _is_dragging: bool = false




func _ready() -> void:
	_focus_pos = Vector2(position.x, position.y)
	_ortho_size = clamp(size, min_zoom, max_zoom)
	_persp_dist = clamp(_ortho_size * 1.15, 8.0, 70.0)
	apply_camera_settings()
	set_25d_mode(Globals.is_25d_mode)

func set_25d_mode(enabled: bool) -> void:
	if _is_25d != enabled:
		if enabled:
			_persp_dist = clamp(_ortho_size * 1.15, 8.0, 70.0)
		else:
			_ortho_size = clamp(_persp_dist / 1.15, min_zoom, max_zoom)
	_is_25d = enabled
	_apply_camera_transform()

func _apply_camera_transform() -> void:
	if _is_25d:
		projection = PROJECTION_PERSPECTIVE
		fov = FOV_25D
		var yaw_rad: float = deg_to_rad(_yaw_deg)
		var pitch_rad: float = deg_to_rad(_pitch_deg)
		var horiz_forward := Vector3(-sin(yaw_rad), cos(yaw_rad), 0.0)
		var dir_from_target: Vector3 = -horiz_forward * sin(pitch_rad) + Vector3(0.0, 0.0, 1.0) * cos(pitch_rad)
		var target := Vector3(_focus_pos.x, _focus_pos.y, 5.0)
		position = target + dir_from_target * _persp_dist
		look_at(target, Vector3(0.0, 0.0, 1.0))
	else:
		projection = PROJECTION_ORTHOGONAL
		size = _ortho_size
		rotation_degrees = Vector3.ZERO
		position = Vector3(_focus_pos.x, _focus_pos.y, 16.78)

func lock_on_node(node: Node3D) -> void:
	if not is_instance_valid(node):
		unlock_target()
		return
	locked_target = node
	target_lock_changed.emit(locked_target)

func unlock_target() -> void:
	if locked_target != null:
		locked_target = null
		target_lock_changed.emit(null)

func _get_field() -> Node:
	return get_parent().get_node_or_null("main_game_holder_node3d/GameField")

func _is_board_active() -> bool:
	var gf: Node = _get_field()
	return gf != null and gf.visible

func _is_text_input_focused() -> bool:
	var focus: Control = get_viewport().gui_get_focus_owner()
	return focus is LineEdit or focus is TextEdit or focus is SpinBox

func _process(delta: float) -> void:
	var current_zoom: float = _persp_dist / 1.15 if _is_25d else _ortho_size
	var zoom_scale: float = current_zoom / 20.0
	
	if _is_board_active() and not _is_text_input_focused():
		var dir := Vector2.ZERO
		if Input.is_key_pressed(KEY_LEFT): dir.x -= 1.0
		if Input.is_key_pressed(KEY_RIGHT): dir.x += 1.0
		if Input.is_key_pressed(KEY_UP): dir.y += 1.0
		if Input.is_key_pressed(KEY_DOWN): dir.y -= 1.0
		if dir != Vector2.ZERO:
			unlock_target()
			dir = dir.normalized()
			var axes: Dictionary = _get_screen_axes_2d()
			var move_2d: Vector2 = axes["right"] * dir.x + axes["forward"] * dir.y
			_focus_pos += move_2d * arrow_pan_speed * zoom_scale * delta
			_apply_camera_transform()
			return
			
	if locked_target != null:
		if not is_instance_valid(locked_target):
			unlock_target()
			return
		var t: float = 1.0 - exp(-10.0 * delta)
		_focus_pos.x = lerpf(_focus_pos.x, locked_target.position.x, t)
		_focus_pos.y = lerpf(_focus_pos.y, locked_target.position.y, t)
		_apply_camera_transform()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_lmb_pressed = false
		_rmb_pressed = false
		_mmb_pressed = false
		_is_dragging = false

func _try_pick_servant_at_screen_pos(screen_pos: Vector2) -> Node3D:
	var gf: Node = _get_field()
	if gf == null or not gf.visible:
		return null
	if gf.is_placing_new_cell or not gf.highlighted_cells.is_empty():
		return null
		
	var ray_origin: Vector3 = project_ray_origin(screen_pos)
	var ray_dir: Vector3 = project_ray_normal(screen_pos)
	var best_node: Node3D = null
	var best_t: float = INF
	
	for node in get_tree().get_nodes_in_group("servants_nodes"):
		if not is_instance_valid(node) or not node.visible:
			continue
		var spr: Sprite3D = node.get_node_or_null("servant_sprite_3D")
		if not is_instance_valid(spr) or spr.texture == null:
			continue
		var inv: Transform3D = spr.global_transform.affine_inverse()
		var local_origin: Vector3 = inv * ray_origin
		var local_dir: Vector3 = inv.basis * ray_dir
		if abs(local_dir.z) < 0.0001:
			continue
		var t: float = -local_origin.z / local_dir.z
		if t <= 0.0 or t >= best_t:
			continue
		var hit: Vector3 = local_origin + local_dir * t
		var tex_size: Vector2 = spr.texture.get_size()
		var half_w: float = tex_size.x * spr.pixel_size * 0.5
		var h: float = tex_size.y * spr.pixel_size
		if abs(hit.x) <= half_w and hit.y >= 0.0 and hit.y <= h:
			best_t = t
			best_node = node
	return best_node

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_lmb_pressed = true
				_press_pos = event.position
				_is_dragging = false
			else:
				var was_click: bool = _lmb_pressed and not _is_dragging and event.position.distance_to(_press_pos) < DRAG_THRESHOLD_PX
				_lmb_pressed = false
				_is_dragging = false
				if was_click:
					var picked: Node3D = _try_pick_servant_at_screen_pos(event.position)
					if picked != null:
						if locked_target == picked:
							unlock_target()
						else:
							lock_on_node(picked)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_rmb_pressed = event.pressed
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			_mmb_pressed = event.pressed
			if event.pressed:
				unlock_target()
		elif event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				_zoom(-zoom_speed)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_zoom(zoom_speed)
	elif event is InputEventMouseMotion:
		if _rmb_pressed and _is_25d:
			_yaw_deg = wrapf(_yaw_deg - event.relative.x * rotate_speed, -180.0, 180.0)
			_pitch_deg = clamp(_pitch_deg - event.relative.y * rotate_speed, 18.0, 75.0)
			_apply_camera_transform()
		if _lmb_pressed and not _is_dragging:
			if event.position.distance_to(_press_pos) >= DRAG_THRESHOLD_PX:
				_is_dragging = true
				unlock_target()
		if _is_dragging or _mmb_pressed:
			var current_zoom: float = _persp_dist / 1.15 if _is_25d else _ortho_size
			var actual_pan_speed: float = pan_speed * (current_zoom / 20.0)
			var dir_x: float = 1.0 if invert_pan else -1.0
			var dir_y: float = -1.0 if invert_pan else 1.0
			var axes: Dictionary = _get_screen_axes_2d()
			_focus_pos += axes["right"] * (event.relative.x * actual_pan_speed * dir_x)
			_focus_pos += axes["forward"] * (event.relative.y * actual_pan_speed * dir_y)
			_apply_camera_transform()

func _zoom(amount: float) -> void:
	if _is_25d:
		_persp_dist = clamp(_persp_dist + amount * 1.15, 8.0, 70.0)
	else:
		_ortho_size = clamp(_ortho_size + amount, min_zoom, max_zoom)
	_apply_camera_transform()


func _get_screen_axes_2d() -> Dictionary:
	if not _is_25d:
		return {"right": Vector2(1.0, 0.0), "forward": Vector2(0.0, 1.0)}
	var yaw_rad: float = deg_to_rad(_yaw_deg)
	return {
		"right": Vector2(cos(yaw_rad), sin(yaw_rad)),
		"forward": Vector2(-sin(yaw_rad), cos(yaw_rad))
	}

func apply_camera_settings() -> void:
	pan_speed = Globals.camera_pan_speed
	zoom_speed = Globals.camera_zoom_speed
	invert_pan = Globals.camera_invert_pan

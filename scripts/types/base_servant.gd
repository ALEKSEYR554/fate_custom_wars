extends Node3D

@onready var servant_sprite_3d: Sprite3D = $servant_sprite_3D
@onready var crosshair_sprite_3d: Sprite3D = $servant_sprite_3D/crosshair_Sprite3D

#region servant stats
var default_stats

var servant_class
var ideology
var attack_range
var attack_power
var agility#ловкость
var endurance#вынослиость
var hp
var luck
var magic 
var buffs=[]
var skill_cooldowns=[]# 0,1,2 - личные навыки, все далее это классовые
var additional_moves=0
var additional_attack=0
var traits
var strength
var phantasm_charge=0
var attribute
var gender
var ascension_stage
var costume_stage

var skills
var phantasms
var translation
var passive_skills
var can_magic_attack: bool = false
var current_weapon: String = ""
var items_owned: Dictionary = {}
#endregion

#region summon stats
var servant:bool = true

var skills_enabled:bool=true
var one_time_skills:bool = false
var can_use_phantasm:bool = true
var disappear_after_summoner_death:bool = false
var mount:bool = false
var require_riding_skill:bool = false
var can_attack:bool = true
var can_evade:bool = true
var can_parry:bool = true
var can_defence:bool = true
var move_points:int = 0
var attack_points:int = 0
var phantasm_points_farm:bool = false
var can_be_played:bool = true

var summoner_char_infodic:Dictionary={}

var skill_uniq_summon_id = ""
var summon_check = false
#endregion

#region useful
var unit_id = -1
var owner_pu_id = "pu_id"
var pu_id = "pu_id"

var CharInfoDic = {}

var char_info:CharInfo #does not sync

var unit_unique_id = "get_id_from_hostt"

##servant name if located in sub-folder then includes main folder name[br]
##summoner/summoned_servant
var servant_name = "servant_name"
##only servant name[br]
##summoned_servant
var servant_name_just_name = ""
var total_dead = false
var mounted_by_uniq_ids_array =[]
var mounts_uniq_id_array=[]

var last_rolled_dice: Dictionary = {}
var dice_history: Array[Dictionary] = []
var _stats_initialized: bool = false
var _pending_runtime_state: Dictionary = {}

var cs_bonus_moves_left: int = 0

var _turn_ring_mesh: MeshInstance3D = null
var _turn_ring_tween: Tween = null

var _sprite_base_scale: float = 1.0

var game_stats: Dictionary = {
	"total_kletki_moved": 0,
	"total_success_hit": 0,
	"kletki_moved_this_turn": 0,
	"attacked_this_turn": 0,
	"total_crit_hit": 0,
	"total_damage_dealt": 0,
	"total_damage_taken": 0,
	"skill_used_this_turn": 0,
	"total_skill_used": 0
}

#endregion

var counters: Dictionary = {}

signal image_got(image_data)

var _feedback_queue: Array[Dictionary] = []
var _is_pumping_feedback: bool = false
var mount_bonus_moves_left: int = 0
var mount_bonus_attacks_left: int = 0

var _pending_phantasms_merge: Dictionary = {}

var image_path:String="":#"bunyan/sprite.png"
	set(value):
		image_path=value
		on_image_path_set()
	get:
		return image_path

var script_path:String="":#"bunyan/bunyan.gd"
	set(value):
		script_path=value
		on_script_path_set()
	get:
		return script_path

signal script_get(script_code)

func _load_gdscript_from_local_path(rel_path: String) -> GDScript:
	var full_path: String = Globals.user_folder + "/servants/" + rel_path
	# 1. В редакторе/ресурсах — через ResourceLoader
	if ResourceLoader.exists(full_path):
		var res = load(full_path)
		if res is GDScript:
			return res
	# 2. В собранном билде (внешняя папка ОС) — читаем исходник с диска и компилируем GDScript!
	if FileAccess.file_exists(full_path):
		var src: String = FileAccess.get_file_as_string(full_path)
		if not src.is_empty():
			var compiled := GDScript.new()
			compiled.set_source_code(src)
			if compiled.reload() == OK:
				return compiled
	return null

func _await_remote_resource(sig: Signal, expected_path: String, timeout_sec: float = 8.0) -> Variant:
	var holder: Dictionary = {"done": false, "value": null}
	var cb := func(rel_path: String, payload):
		if rel_path == expected_path and not holder["done"]:
			holder["done"] = true
			holder["value"] = payload
	sig.connect(cb)
	var elapsed: float = 0.0
	while not holder["done"] and elapsed < timeout_sec:
		if not is_instance_valid(self) or not is_inside_tree():
			break
		await get_tree().create_timer(0.1).timeout
		elapsed += 0.1
	if sig.is_connected(cb):
		sig.disconnect(cb)
	return holder["value"]

func on_script_path_set():
	var requested_path: String = script_path
	var script: GDScript = _load_gdscript_from_local_path(requested_path)
	if script == null:
		if not is_inside_tree():
			call_deferred("on_script_path_set")
			return
		if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
			push_error("BaseServant: script not found on host/local at: ", requested_path)
			return
		var ph = get_parent()
		if ph == null or not ph.has_method("request_servant_script_rpc"):
			return
		ph.rpc_id(1, "request_servant_script_rpc", requested_path)
		var script_source_var = await _await_remote_resource(ph.remote_script_received, requested_path)
		if not is_instance_valid(self) or script_path != requested_path:
			return
		var script_source: String = str(script_source_var) if script_source_var != null else ""
		if script_source.is_empty():
			push_error("Received empty/timed-out script from host for: ", requested_path)
			return
		script = GDScript.new()
		script.set_source_code(script_source)
		if script.reload() != OK:
			push_error("Failed to reload remote script: ", requested_path)
			return
			
	var temp_servant = script.new()
	var const_map: Dictionary = script.get_script_constant_map()
	if const_map.has("default_stats") and typeof(const_map["default_stats"]) == TYPE_DICTIONARY:
		default_stats = const_map["default_stats"].duplicate(true)
	elif "default_stats" in temp_servant and typeof(temp_servant.default_stats) == TYPE_DICTIONARY:
		default_stats = temp_servant.default_stats.duplicate(true)
	else:
		default_stats = {}
		
	if "current_weapon" in temp_servant and typeof(temp_servant.current_weapon) == TYPE_STRING and temp_servant.current_weapon != "":
		current_weapon = temp_servant.current_weapon
		
	skills = temp_servant.skills.duplicate(true) if "skills" in temp_servant and temp_servant.skills != null else {}
	phantasms = temp_servant.phantasms.duplicate(true) if "phantasms" in temp_servant and temp_servant.phantasms != null else {}
	passive_skills = temp_servant.passive_skills.duplicate(true) if "passive_skills" in temp_servant and temp_servant.passive_skills != null else []
	translation = temp_servant.translation.duplicate(true) if "translation" in temp_servant and temp_servant.translation != null else {}
	
	if temp_servant is Object and not (temp_servant is RefCounted):
		temp_servant.free()
		
	if is_inside_tree():
		_apply_default_stats_and_translations()

func _ready() -> void:
	if Globals.fast_sim:
		$servant_sprite_3D.visible = false
		if default_stats != null:
			_apply_default_stats_and_translations()
		return
	_init_turn_ring()
	set_25d_mode(Globals.is_25d_mode)
	servant_sprite_3d = self.get_child(0)
	crosshair_sprite_3d = servant_sprite_3d.get_child(0)
	if default_stats != null:
		_apply_default_stats_and_translations()

func _init_turn_ring() -> void:
	_turn_ring_mesh = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.72
	torus.outer_radius = 0.92
	torus.rings = 24
	torus.ring_segments = 12
	_turn_ring_mesh.mesh = torus
	_turn_ring_mesh.rotation_degrees.x = 90.0
	_turn_ring_mesh.position = Vector3(0.0, 0.0, -0.8)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.2, 1.0, 0.45, 0.9)
	_turn_ring_mesh.material_override = mat
	_turn_ring_mesh.visible = false
	add_child(_turn_ring_mesh)

func set_active_turn_highlight(active: bool, is_mine: bool = false) -> void:
	if Globals.fast_sim:
		return
	if not is_instance_valid(_turn_ring_mesh):
		return
	if _turn_ring_tween != null:
		_turn_ring_tween.kill()
		_turn_ring_tween = null
	_turn_ring_mesh.visible = active
	if not active:
		_turn_ring_mesh.scale = Vector3.ONE
		return
	var mat: StandardMaterial3D = _turn_ring_mesh.material_override
	mat.albedo_color = Color(0.2, 1.0, 0.45, 0.95) if is_mine else Color(1.0, 0.75, 0.2, 0.9)
	_turn_ring_mesh.scale = Vector3.ONE
	_turn_ring_tween = create_tween().set_loops()
	_turn_ring_tween.tween_property(_turn_ring_mesh, "scale", Vector3(1.16, 1.16, 1.16), 0.65).set_trans(Tween.TRANS_SINE)
	_turn_ring_tween.tween_property(_turn_ring_mesh, "scale", Vector3(0.95, 0.95, 0.95), 0.65).set_trans(Tween.TRANS_SINE)

@rpc("any_peer", "call_local", "reliable")
func request_script_from_host(rel_script_path: String) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var full_path: String = Globals.user_folder + "/servants/" + rel_script_path
	var source: String = ""
	if FileAccess.file_exists(full_path):
		source = FileAccess.get_file_as_string(full_path)
	elif ResourceLoader.exists(full_path):
		var s = load(full_path)
		if s is GDScript:
			source = s.source_code
	rpc_id(sender_id, "get_script_to_client", source)

func _apply_default_stats_and_translations() -> void:
	if default_stats == null or typeof(default_stats) != TYPE_DICTIONARY:
		default_stats = {}
	if self.get_parent() and self.get_parent().name == "players_handler":
		var ph = get_parent()
		ph.add_servants_translations_for_servant_name(self, servant_name, servant_name_just_name)
		ph.apply_all_translation_codes(self)
		
	default_stats = ServantStatsResolver.resolve_stats(default_stats)
	servant_class = default_stats["servant_class"]
	ideology = default_stats["ideology"]
	attack_range = default_stats["attack_range"]
	attack_power = default_stats["attack_power"]
	agility = default_stats["agility"]
	endurance = default_stats["endurance"]
	hp = default_stats["hp"]
	magic = default_stats["magic"]
	can_magic_attack = default_stats["can_magic_attack"]
	luck = default_stats["luck"]
	traits = default_stats["traits"]
	attribute = default_stats["attribute"]
	gender = default_stats["gender"]
	strength = default_stats["strength"]
	
	var max_cd_size: int = skills.size() if skills != null else 0
	if skills != null:
		if skills.has("First Skill") or skills.has("Second Skill") or skills.has("Third Skill"):
			max_cd_size = max(max_cd_size, 3)
		for k in skills.keys():
			if str(k).begins_with("Class Skill "):
				var cls_num: int = int(str(k).trim_prefix("Class Skill "))
				max_cd_size = max(max_cd_size, 3 + cls_num)
	while skill_cooldowns.size() < max_cd_size:
		skill_cooldowns.append(0)
		
	_stats_initialized = true
	if not _pending_runtime_state.is_empty():
		var pending := _pending_runtime_state.duplicate(true)
		_pending_runtime_state.clear()
		apply_runtime_state_from_sync(pending)
	if not _pending_phantasms_merge.is_empty():
		var pending_p := _pending_phantasms_merge.duplicate(true)
		_pending_phantasms_merge.clear()
		merge_phantasms(pending_p)


func apply_runtime_state_from_sync(state_data: Dictionary) -> void:
	if not _stats_initialized:
		_pending_runtime_state.merge(state_data.duplicate(true), true)
		return
	for key in state_data.keys():
		if key in self:
			var val = state_data[key]
			set(key, val.duplicate(true) if typeof(val) in [TYPE_DICTIONARY, TYPE_ARRAY] else val)

func merge_phantasms(new_phantasms: Dictionary) -> void:
	if not _stats_initialized:
		_pending_phantasms_merge.merge(new_phantasms.duplicate(true), true)
		return
	if phantasms == null:
		phantasms = {}
	phantasms.merge(new_phantasms.duplicate(true), true)

@rpc("authority","call_local","reliable")
func get_script_to_client(script_text):
	await get_tree().create_timer(0.1).timeout
	script_get.emit(script_text)

func _load_image_from_local_path(rel_path: String) -> Image:
	var full_path: String = str(Globals.user_folder, "/servants/", rel_path)
	if FileAccess.file_exists(full_path):
		var disk_img := Image.new()
		if disk_img.load(full_path) == OK:
			return disk_img
	if ResourceLoader.exists(full_path):
		var res = load(full_path)
		if res is Texture2D:
			return res.get_image()
		if res is Image:
			return res
	return null

func on_image_path_set() -> void:
	if Globals.fast_sim:
		return
	var requested_path: String = image_path
	var img: Image = Globals.get_servant_image(requested_path)
			
	if img == null:
		if not is_inside_tree():
			call_deferred("on_image_path_set")
			return
		if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
			push_warning("BaseServant: sprite not found on host/local at: ", requested_path)
			return
		var ph = get_parent()
		if ph == null or not ph.has_method("request_servant_image_rpc"):
			return
		ph.rpc_id(1, "request_servant_image_rpc", requested_path)
		var png_var = await _await_remote_resource(ph.remote_image_received, requested_path)
		if not is_instance_valid(self) or image_path != requested_path:
			return
		if not (png_var is PackedByteArray) or png_var.is_empty():
			push_warning("BaseServant: host returned empty/timed-out sprite for: ", requested_path)
			return
		img = Image.new()
		if img.load_png_from_buffer(png_var) != OK:
			push_warning("BaseServant: failed to decode PNG buffer for: ", requested_path)
			return
		if Globals.choosen_store_type != Globals.Servants_store_type.Disk:
			Globals.local_path_to_servant_sprite[requested_path] = img
			
	var tex_size: Vector2 = img.get_size()
	var max_dim: float = max(1.0, max(tex_size.x, tex_size.y))
	var normalize_scale: float = Globals.SpriteTargetSize / max_dim
	var final_scale: float = normalize_scale * Globals.FieldScaleMultiplier
	
	var char_sprite: Sprite3D = self.get_child(0)
	_sprite_base_scale = final_scale
	char_sprite.texture = ImageTexture.create_from_image(img)
	char_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	char_sprite.scale = Vector3(final_scale, final_scale, final_scale)
	char_sprite.offset = Vector2(0.0, tex_size.y / 2.0)
	
	update_crosshair()
	set_25d_mode(Globals.is_25d_mode)

func set_25d_mode(enabled: bool) -> void:
	if is_instance_valid(servant_sprite_3d):
		if enabled:
			servant_sprite_3d.position.z = -0.45
			_align_banner_to_camera()
		else:
			servant_sprite_3d.position.z = 0.0
			servant_sprite_3d.rotation = Vector3.ZERO
			servant_sprite_3d.scale = Vector3.ONE * _sprite_base_scale
	if is_instance_valid(_turn_ring_mesh):
		_turn_ring_mesh.position.z = -0.47 if enabled else -0.8

func update_crosshair() -> void:
	var char_sprite: Sprite3D = $servant_sprite_3D
	var crosshair: Sprite3D = $servant_sprite_3D/crosshair_Sprite3D
	if not char_sprite.texture or not crosshair.texture:
		return
		
	var char_size: Vector2 = char_sprite.texture.get_size()
	var cross_size: Vector2 = crosshair.texture.get_size()
	var target_scale: float = max(char_size.x, char_size.y) / max(1.0, max(cross_size.x, cross_size.y))
	
	crosshair.scale = Vector3.ONE * (target_scale * 1.2)
	crosshair.offset = Vector2.ZERO
	crosshair.position = Vector3(0.0, char_size.y * char_sprite.pixel_size * 0.5, 0.01)


@rpc("any_peer", "call_local", "reliable")
func request_image_from_host(image_path_to_request: String) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var img: Image = _load_image_from_local_path(image_path_to_request)
	if img == null:
		push_warning("Host has no image at: ", image_path_to_request)
		return
	var image_data: Dictionary = img.data
	image_data["format"] = img.get_format()
	rpc_id(sender_id, "get_image_to_client", image_data)

func collect_all_data_for_sync()->Dictionary:
	return {
		"servant_name": servant_name,
		"servant_name_just_name": servant_name_just_name,
		"unit_unique_id": unit_unique_id,
		"CharInfoDic": CharInfoDic,
		"pu_id": pu_id,
		"unit_id": unit_id,
		"owner_pu_id": owner_pu_id,
		"image_path": image_path,
		"script_path": script_path,
		"ascension_stage": ascension_stage,
		"costume_stage": costume_stage,
		"total_dead": total_dead,
		
		"summon_check": summon_check,
		"mount": mount,
		"require_riding_skill": require_riding_skill,
		"can_be_played": can_be_played,
		"can_attack": can_attack,
		"can_evade": can_evade,
		"can_parry": can_parry,
		"can_defence": can_defence,
		"disappear_after_summoner_death": disappear_after_summoner_death,
		"summoner_char_infodic": summoner_char_infodic,
		"skill_uniq_summon_id": skill_uniq_summon_id,
		"servant": servant,
		"skills_enabled": skills_enabled,
		"one_time_skills": one_time_skills,
		"can_use_phantasm": can_use_phantasm,
		"move_points": move_points,
		"attack_points": attack_points,
		"phantasm_points_farm": phantasm_points_farm,
	}

func collect_runtime_state_for_sync() -> Dictionary:
	return {
		"hp": hp,
		"phantasm_charge": phantasm_charge,
		"buffs": buffs.duplicate(true),
		"skill_cooldowns": skill_cooldowns.duplicate(true),
		"additional_moves": additional_moves,
		"additional_attack": additional_attack,
		"attack_range": attack_range,
		"attack_power": attack_power,
		"total_dead": total_dead,
		"game_stats": game_stats.duplicate(true),
		"current_weapon": current_weapon,
		"items_owned": items_owned.duplicate(true),
		"counters": counters.duplicate(true),
		
		"mounted_by_uniq_ids_array": mounted_by_uniq_ids_array.duplicate(),
		"mounts_uniq_id_array": mounts_uniq_id_array.duplicate(),
	}



@rpc("authority","call_local","reliable")
func get_image_to_client(image_data):
	await get_tree().create_timer(0.1).timeout
	image_got.emit(image_data)

func _init() -> void:
	pass
	
func show_crosshair(show:bool = true):
	crosshair_sprite_3d.visible = show

func add_game_stat(stat_name: String, value_to_add: int, reset: bool = false) -> void:
	if not game_stats.has(stat_name):
		game_stats[stat_name] = 0
	if reset:
		game_stats[stat_name] = value_to_add
	else:
		game_stats[stat_name] += value_to_add

func reset_turn_game_stats() -> void:
	game_stats["kletki_moved_this_turn"] = 0
	game_stats["attacked_this_turn"] = 0
	game_stats["skill_used_this_turn"] = 0

func play_floating_feedback(text: String, text_color: Color = Color.WHITE, flash_color: Color = Color(2.5, 2.5, 2.5, 1.0)) -> void:
	if Globals.fast_sim:
		return
	_feedback_queue.append({
		"text": text,
		"text_color": text_color,
		"flash_color": flash_color
	})
	if not _is_pumping_feedback:
		_pump_feedback_queue()

func _pump_feedback_queue() -> void:
	_is_pumping_feedback = true
	while not _feedback_queue.is_empty():
		var item: Dictionary = _feedback_queue.pop_front()
		_spawn_single_floating_feedback(item["text"], item["text_color"], item["flash_color"])
		await get_tree().create_timer(0.55).timeout
	_is_pumping_feedback = false

func _spawn_single_floating_feedback(text: String, text_color: Color, flash_color: Color) -> void:
	# 1. Заметная плавная вспышка на 3D-спрайте (~0.85 сек)
	if is_instance_valid(servant_sprite_3d):
		var flash_tween = create_tween()
		servant_sprite_3d.modulate = flash_color
		flash_tween.tween_interval(0.2)
		flash_tween.tween_property(servant_sprite_3d, "modulate", Color.WHITE, 0.65).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		
	# 2. Всплывающий 3D-текст строго вверх относительно камеры (работает и в 2D, и под любым углом 2.5D)
	var up_dir: Vector3 = Vector3.UP
	var fwd_dir: Vector3 = Vector3(0.0, 0.0, 1.0)
	var cam: Camera3D = get_viewport().get_camera_3d()
	if is_instance_valid(cam):
		up_dir = cam.global_basis.y.normalized()
		fwd_dir = cam.global_basis.z.normalized()
		
	var base_pos: Vector3 = servant_sprite_3d.position if is_instance_valid(servant_sprite_3d) else Vector3.ZERO
	var visual_h: float = 2.4
	if is_instance_valid(servant_sprite_3d) and servant_sprite_3d.texture != null:
		visual_h = servant_sprite_3d.texture.get_size().y * servant_sprite_3d.pixel_size * _sprite_base_scale
		
	var start_pos: Vector3 = base_pos + up_dir * (visual_h + 0.15) + fwd_dir * 0.25
	var end_pos: Vector3 = start_pos + up_dir * 1.8
		
	var lbl := Label3D.new()
	lbl.text = text
	lbl.modulate = text_color
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.font_size = 64
	lbl.outline_size = 14
	lbl.position = start_pos
	add_child(lbl)
	
	var move_tween = create_tween()
	move_tween.set_parallel(true)
	move_tween.tween_property(lbl, "position", end_pos, 1.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	move_tween.tween_property(lbl, "modulate:a", 0.0, 1.0).set_delay(0.6)
	move_tween.chain().tween_callback(lbl.queue_free)

func get_counter(counter_name: String, default_val: int = 0) -> int:
	return int(counters.get(counter_name, default_val))

func modify_counter(counter_name: String, value: int, mode: String = "Add", min_val: int = 0, max_val: int = 9999) -> int:
	var cur: int = int(counters.get(counter_name, 0))
	match mode.to_lower():
		"set":
			cur = value
		"subtract", "sub":
			cur -= value
		_:
			cur += value
	cur = clamp(cur, min_val, max_val)
	counters[counter_name] = cur
	return cur

func _process(_delta: float) -> void:
	if Globals.is_25d_mode:
		_align_banner_to_camera()
		
func _align_banner_to_camera() -> void:
	if not is_instance_valid(servant_sprite_3d) or not is_inside_tree():
		return
	if total_dead:
		servant_sprite_3d.rotation = Vector3.ZERO
		servant_sprite_3d.scale = Vector3.ONE * _sprite_base_scale
		return
	var cam: Camera3D = get_viewport().get_camera_3d()
	if is_instance_valid(cam):
		servant_sprite_3d.global_basis = cam.global_basis.orthonormalized().scaled(Vector3.ONE * _sprite_base_scale)

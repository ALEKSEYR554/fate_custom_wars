extends Node

var self_pu_id: String = ""
var host_or_user = "host"
const PUID_SAVE_PATH = "user://persistent_game_id.dat"
const UUID = preload("res://scripts/uuid/uuid.gd")

## Dictionary representing pu_id's all game info. 
##[codeblock]pu_id =>{
##"current_peer_id":int,
##"starting_servant_info":{
##	"name": char_name,
##	"ascension": current_ascension_index,
##	"costume": current_costume_index
##},
##"units":{0:Node3D (base_servant.gd)}
##}[/codeblock]
var pu_id_player_info: Dictionary = {}


const Maximum_units_per_player = 50
var is_game_started: bool = false
const SpriteTargetSize = 1000.0
const FieldScaleMultiplier = 0.25
var user_folder="user:/"

var current_self_char_info:CharInfo = null

var peer_id_to_pu_id:Dictionary

var characters_names:Array = []

var is_my_turn = false

var self_action_points: int = 0
var current_round: int = 1
var current_time_of_day: String = "Day"

var current_action

var is_game_over: bool = false
var is_in_char_select: bool = false

var GAME_VERSION: String = "0.5.0"
var saved_resolution: String = "1280x720"
var _preload_token: int = 0
var last_connect_ip: String = "127.0.0.1"
var last_connect_port: String = "1234"

enum Actions{
	Idle,
	Move,
	Attack,
	Choosing_Attack_Target,
	Skill
}

const DAMAGE_TYPE= {PHYSICAL="Physical", MAGICAL="Magical", PHANTASM="Phantasm"}

const SETTINGS_SAVE_PATH: String = "user://settings.cfg"
const SPRITE_MEMORY_WARNING_MB: float = 500.0
const SPRITE_COMPRESSED_MAX_DIM: int = 1024

enum Servants_store_type{
	Memory,
	Memory_Compressed,
	Disk
}

var choosen_store_type: Servants_store_type = Servants_store_type.Memory
var store_type_confirmed: bool = false
var needs_memory_warning_prompt: bool = false
var total_sprites_count: int = 0
var estimated_sprites_ram_mb: float = 0.0
var estimated_compressed_ram_mb: float = 0.0

var characters

var available_locales: Array[String] = ["en", "ru"]

var teams_amount:int = 2
var players_per_team:int = 1
var uniqq_ids=[]

var self_nickname: String = "Player"
const MAX_NICKNAME_SIZE: int = 20

var unit_uniq_id_to_action:Dictionary = {}

#region Settings 
var is_25d_mode: bool = false
var ui_scale: float = 1.0
var window_mode_index: int = 0       # 0 = Windowed, 1 = Borderless Fullscreen, 2 = Exclusive Fullscreen
var vsync_enabled: bool = true
var fps_limit: int = 0               # 0 = Unlimited
var bg_tone_index: int = 0           # 0 = Dark, 1 = Graphite, 2 = Grey
var highlight_color_index: int = 0   # 0 = Red, 1 = Gold (Grail Front), 2 = Green
var anim_speed_mult: float = 1.0     # 0.5, 1.0, 2.0, 0.0 (Instant)
var show_fsm_state: bool = false
var advanced_buffs_default: bool = false
var confirm_attack: bool = true
var camera_autofocus_mode: int = 1   # 0 = Off, 1 = Only Mine, 2 = Always
var camera_pan_speed: float = 0.05
var camera_zoom_speed: float = 2.0
var camera_invert_pan: bool = false
var master_volume: float = 100.0
var sfx_volume: float = 100.0
var music_volume: float = 100.0
var turn_sound_enabled: bool = true
#endregion

const RANKS: Array[String] = [
	"EX",
	"A+++", "A++", "A+", "A", "A-",
	"B+++", "B++", "B+", "B", "B-",
	"C+++", "C++", "C+", "C", "C-",
	"D+++", "D++", "D+", "D", "D-",
	"E+++", "E++", "E+", "E", "E-"
]

const CLASS_NAMES: Array[String] = [
	"Saber", "Archer", "Lancer", "Rider", "Caster", "Assassin", "Berserker",
	"Ruler", "Avenger", "Moon Cancer", "Alter Ego", "Foreigner", "Pretender", "Shielder", "Beast"
]

var hide_dead_units_nodes: bool = false # если true — скрывать спрайт после смерти (настройка на будущее)

var fast_sim: bool = false
var max_training_rounds: int = 40
var match_recorder: MatchRecorder = MatchRecorder.new()
var record_matches_by_default: bool = true

##[code]res://servants/[/code]
var servants_folder
var bot_weights_folder: String = ""
func _ready() -> void:
	if !OS.has_feature("mobile"):
		Globals.user_folder = OS.get_executable_path().get_base_dir()
	if OS.has_feature("editor"):
		Globals.user_folder = "res:/"
	
	GAME_VERSION = str(ProjectSettings.get_setting("application/config/version", "0.5.0"))
	servants_folder = Globals.user_folder + "/servants/"
	bot_weights_folder = Globals.user_folder + "/bot_weights/"
	var user_args: PackedStringArray = OS.get_cmdline_user_args()
	if ("--fast-sim" in user_args) or ("--train" in user_args):
		fast_sim = true
	load_translation_files()
	if not fast_sim:
		load_user_settings()
	characters_names = get_all_servants_subfolders_name()
	if fast_sim:
		choosen_store_type = Servants_store_type.Disk
	preload_all_servant_sprites()

func sleep(seconds:float):
	await get_tree().create_timer(seconds).timeout

func generate_unique_ids(amount: int = 200) -> Array:
	var added: int = 0
	while added < amount:
		var new_id = UUID.v4()
		if not (new_id in uniqq_ids):
			uniqq_ids.append(new_id)
			added += 1
	return uniqq_ids

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_F11:
		var is_fs: bool = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if is_fs else DisplayServer.WINDOW_MODE_FULLSCREEN)

## Return all servants name, Recursive function, 
##do not pass arguments unless you know what you are doing[br]
##returns in format ["MHXA", "gray"]
func get_all_servants_subfolders_name(path:String=""):
	var dir = DirAccess.open(Globals.user_folder+"/servants/"+path)
	var output=[]
	if dir == null:
		push_warning("Servants directory not found: ", Globals.user_folder + "/servants/" + path)
		return output
	for folder in dir.get_directories():
		output.append(path+folder)
		output.append_array(get_all_servants_subfolders_name(str(path+folder+"/")))
	return output

func char_info_to_peer_id(char_info:CharInfo)->int:
	if char_info == null or not pu_id_player_info.has(char_info.pu_id):
		return -1
	return pu_id_player_info[char_info.pu_id].current_peer_id

##{ "gray/sprite_stage_1.png": ():<Image#-9223372000968309262>,[br] "MHXA/sprite_stage_1.png": ():<Image#-9223372000817314325>,[br] "MHXA/sprite_stage_2.png": ():<Image#-9223372000683096598>,[br] "MHXA/sprite_stage_3.png": ():<Image#-9223372000548878868>,[br] "bunyan/sprite_stage_1.png": ():<Image#-9223372000397883923>,[br] "bunyan/sprite_stage_1_costume_1.png": ():<Image#-9223372000397883923>,[br] "bunyan/sprite_stage_2.png": ():<Image#-9223372000146225702>,[br] "bunyan/sprite_stage_3.png": ():<Image#-9223372000012007973> }
var local_path_to_servant_sprite:Dictionary={}

func _servant_file_exists(full_path: String) -> bool:
	if full_path.begins_with("res://") and ResourceLoader.exists(full_path):
		return true
	return FileAccess.file_exists(full_path)

## Читает размеры PNG из первых 24 байт файла (0 МБ RAM, мгновенно)
func _read_png_dimensions(full_path: String) -> Vector2i:
	var f := FileAccess.open(full_path, FileAccess.READ)
	if f == null:
		return Vector2i.ZERO
	var header: PackedByteArray = f.get_buffer(24)
	f.close()
	if header.size() < 24:
		return Vector2i.ZERO
	if header[0] != 0x89 or header[1] != 0x50 or header[2] != 0x4E or header[3] != 0x47:
		return Vector2i.ZERO
	var w: int = (header[16] << 24) | (header[17] << 16) | (header[18] << 8) | header[19]
	var h: int = (header[20] << 24) | (header[21] << 16) | (header[22] << 8) | header[23]
	return Vector2i(w, h)

func _accumulate_sprite_ram_estimate(full_path: String) -> void:
	total_sprites_count += 1
	if fast_sim: return
	var dims: Vector2i = _read_png_dimensions(full_path)
	if dims.x <= 0 or dims.y <= 0:
		estimated_sprites_ram_mb += 10.0
		estimated_compressed_ram_mb += 3.0
		return
	# RGBA8 (4 байта/пиксель) + ~33% под mipmaps
	estimated_sprites_ram_mb += (float(dims.x) * float(dims.y) * 4.0 * 1.33) / (1024.0 * 1024.0)
	var largest: int = max(dims.x, dims.y)
	var scale_f: float = min(1.0, float(SPRITE_COMPRESSED_MAX_DIM) / float(largest))
	var cw: float = max(1.0, float(dims.x) * scale_f)
	var ch: float = max(1.0, float(dims.y) * scale_f)
	estimated_compressed_ram_mb += (cw * ch * 4.0 * 1.33) / (1024.0 * 1024.0)

##Preloads all sprites in /servants/ folder and sorts by ascensions and costumes[br]
##If [param choosen_store_type] is set to [enum Servants_store_type.Memory] then will preload all images to memory and store in [param local_path_to_servant_sprite]
##[br][br]Writes data to [param characters] example:[br][code]{ "Name": "bunyan", "ascensions": [["bunyan/sprite_stage_1.png", "bunyan/sprite_stage_1_costume_1.png"], ["bunyan/sprite_stage_2.png"], ["bunyan/sprite_stage_3.png"]], "Text": "Character bunyan Description" }[/code]
##
func preload_all_servant_sprites() -> void:
	characters = []
	total_sprites_count = 0
	estimated_sprites_ram_mb = 0.0
	estimated_compressed_ram_mb = 0.0
	needs_memory_warning_prompt = false
	
	var base_servants_dir: String = "res://servants/" if OS.has_feature("editor") else (Globals.user_folder + "/servants/")
	for folder in get_all_servants_subfolders_name():
		var ascensions: Array = load_character_sprites(base_servants_dir, folder)
		if not ascensions.is_empty():
			characters.append({
				"Name": folder,
				"ascensions": ascensions,
				"Text": "Character " + str(folder) + " Description"
			})
			
	print("Scanned %d sprites. Estimated RAM: full=%.1f MB, compressed(1024px)=%.1f MB" % [
		total_sprites_count, estimated_sprites_ram_mb, estimated_compressed_ram_mb
	])
	
	if choosen_store_type == Servants_store_type.Disk:
		local_path_to_servant_sprite.clear()
		return
	if not store_type_confirmed and choosen_store_type == Servants_store_type.Memory and estimated_sprites_ram_mb > SPRITE_MEMORY_WARNING_MB:
		# Не тратим 600+ МБ молча — сначала спросим игрока в главном меню
		needs_memory_warning_prompt = true
		return
	preload_sprites_to_memory()

func preload_sprites_to_memory() -> void:
	preload_sprites_to_memory_async()

func preload_sprites_to_memory_async(progress_cb: Callable = Callable()) -> void:
	_preload_token += 1
	var my_token: int = _preload_token
	local_path_to_servant_sprite.clear()
	if choosen_store_type == Servants_store_type.Disk:
		return
	var max_dim: int = SPRITE_COMPRESSED_MAX_DIM if choosen_store_type == Servants_store_type.Memory_Compressed else 0
	var all_paths: Array[String] = []
	for ch in characters:
		for asc in ch.get("ascensions", []):
			for local_path in asc:
				all_paths.append(str(local_path))
				
	var total: int = all_paths.size()
	for i in range(total):
		if my_token != _preload_token or choosen_store_type == Servants_store_type.Disk:
			return
		var local_path: String = all_paths[i]
		var img: Image = _load_image_from_disk(local_path, max_dim)
		if my_token != _preload_token or choosen_store_type == Servants_store_type.Disk:
			return
		if img != null:
			local_path_to_servant_sprite[local_path] = img
		if progress_cb.is_valid():
			progress_cb.call(i + 1, total, local_path)
		if i % 2 == 1:
			await get_tree().process_frame

func generate_1024_variants_for_all_sprites_async(progress_cb: Callable = Callable()) -> Dictionary:
	var all_paths: Array[String] = []
	for ch in characters:
		for asc in ch.get("ascensions", []):
			for local_path in asc:
				all_paths.append(str(local_path))
				
	var generated: int = 0
	var skipped_small: int = 0
	var skipped_exists: int = 0
	var failed: int = 0
	var total: int = all_paths.size()
	
	for i in range(total):
		var local_path: String = all_paths[i]
		var src_full: String = Globals.servants_folder + local_path
		var src_disk: String = ProjectSettings.globalize_path(src_full) if src_full.begins_with("res://") else src_full
		var dst_local: String = get_1024_local_path(local_path)
		var dst_full: String = Globals.servants_folder + dst_local
		var dst_disk: String = ProjectSettings.globalize_path(dst_full) if dst_full.begins_with("res://") else dst_full
		
		var dims: Vector2i = _read_png_dimensions(src_disk)
		if dims.x <= 0 or dims.y <= 0:
			failed += 1
		elif max(dims.x, dims.y) <= SPRITE_COMPRESSED_MAX_DIM:
			# Маленькие спрайты НИКОГДА не увеличиваем
			skipped_small += 1
		elif FileAccess.file_exists(dst_disk):
			skipped_exists += 1
		else:
			var img: Image = Image.load_from_file(src_disk)
			if img != null:
				var ratio: float = float(SPRITE_COMPRESSED_MAX_DIM) / float(max(img.get_width(), img.get_height()))
				img.resize(
					max(1, int(round(img.get_width() * ratio))),
					max(1, int(round(img.get_height() * ratio))),
					Image.INTERPOLATE_LANCZOS
				)
				if img.save_png(dst_disk) == OK:
					generated += 1
				else:
					failed += 1
			else:
				failed += 1
				
		if progress_cb.is_valid():
			progress_cb.call(i + 1, total, local_path)
		await get_tree().process_frame
		
	return {
		"total": total,
		"generated": generated,
		"skipped_small": skipped_small,
		"skipped_exists": skipped_exists,
		"failed": failed
	}


func optimize_servant_png_files_on_disk(max_dim: int = SPRITE_COMPRESSED_MAX_DIM) -> int:
	var resized_count: int = 0
	for ch in characters:
		for asc in ch.get("ascensions", []):
			for local_path in asc:
				var full_path: String = Globals.servants_folder + local_path
				var disk_path: String = ProjectSettings.globalize_path(full_path) if full_path.begins_with("res://") else full_path
				if not FileAccess.file_exists(disk_path):
					continue
				var dims: Vector2i = _read_png_dimensions(disk_path)
				if max(dims.x, dims.y) <= max_dim:
					continue
				var img: Image = Image.load_from_file(disk_path)
				if img == null:
					continue
				var ratio: float = float(max_dim) / float(max(img.get_width(), img.get_height()))
				img.resize(
					max(1, int(round(img.get_width() * ratio))),
					max(1, int(round(img.get_height() * ratio))),
					Image.INTERPOLATE_LANCZOS
				)
				if img.save_png(disk_path) == OK:
					resized_count += 1
	print("Optimized %d PNG files on disk to max %dpx" % [resized_count, max_dim])
	return resized_count

func apply_store_type(new_type: Servants_store_type, mark_confirmed: bool = true) -> void:
	_preload_token += 1
	choosen_store_type = new_type
	if mark_confirmed:
		store_type_confirmed = true
	needs_memory_warning_prompt = false
	save_user_settings()
	if new_type == Servants_store_type.Disk:
		local_path_to_servant_sprite.clear()
	else:
		preload_sprites_to_memory_async()

func get_servant_image(local_path: String) -> Image:
	if choosen_store_type != Servants_store_type.Disk and local_path_to_servant_sprite.has(local_path):
		return local_path_to_servant_sprite[local_path]
	var max_dim: int = SPRITE_COMPRESSED_MAX_DIM if choosen_store_type == Servants_store_type.Memory_Compressed else 0
	var img: Image = _load_image_from_disk(local_path, max_dim)
	if img != null and choosen_store_type != Servants_store_type.Disk:
		local_path_to_servant_sprite[local_path] = img
	return img


func get_servant_texture(local_path: String) -> Texture2D:
	var img: Image = get_servant_image(local_path)
	if img == null:
		return null
	return ImageTexture.create_from_image(img)

func get_1024_local_path(local_path: String) -> String:
	return local_path.get_basename() + "_1024." + local_path.get_extension()

func _load_image_from_disk(local_path: String, max_dim: int = 0) -> Image:
	# Если нужен 1024px и заранее сгенерированный *_1024.png уже есть — грузим его напрямую (0% CPU на ресайз!)
	var target_local: String = local_path
	var need_resize: bool = (max_dim > 0)
	if max_dim == SPRITE_COMPRESSED_MAX_DIM:
		var cached_1024_local: String = get_1024_local_path(local_path)
		if _servant_file_exists(Globals.servants_folder + cached_1024_local):
			target_local = cached_1024_local
			need_resize = false
			
	var full_path: String = Globals.servants_folder + target_local
	var img: Image = null
	if full_path.begins_with("res://") and ResourceLoader.exists(full_path):
		var res = ResourceLoader.load(full_path)
		if res is Texture2D:
			img = res.get_image()
		elif res is Image:
			img = res.duplicate()
	if img == null and FileAccess.file_exists(full_path):
		img = Image.load_from_file(full_path)
	if img == null:
		return null
	if img.is_compressed():
		img.decompress()
	if need_resize:
		var largest: int = max(img.get_width(), img.get_height())
		if largest > max_dim:
			var ratio: float = float(max_dim) / float(largest)
			img.resize(
				max(1, int(round(img.get_width() * ratio))),
				max(1, int(round(img.get_height() * ratio))),
				Image.INTERPOLATE_LANCZOS
			)
	return img

func load_user_settings() -> void:
	var cfg := ConfigFile.new()
	var path: String = get_settings_path()
	var loaded: bool = (cfg.load(path) == OK) or (cfg.load(SETTINGS_SAVE_PATH) == OK)
	if not loaded:
		# Пункт 9: при первом запуске выбираем язык ОС (ru / en)
		var os_lang: String = OS.get_locale_language().to_lower()
		set_language("ru" if os_lang == "ru" else "en")
		return
	
	var saved_res: String = str(cfg.get_value("video", "resolution", "")).strip_edges()
	if saved_res.contains("x"):
		saved_resolution = saved_res
		
	var saved_lang: String = str(cfg.get_value("general", "language", ""))
	if saved_lang != "":
		set_language(saved_lang)
	else:
		set_language("ru" if OS.get_locale_language().to_lower() == "ru" else "en")
	
	choosen_store_type = int(cfg.get_value("memory", "store_type", int(Servants_store_type.Memory))) as Servants_store_type
	store_type_confirmed = bool(cfg.get_value("memory", "store_type_confirmed", false))
	is_25d_mode = bool(cfg.get_value("video", "mode_25d", false))
	apply_ui_scale(float(cfg.get_value("video", "ui_scale", 1.0)))
	window_mode_index = int(cfg.get_value("video", "window_mode", 1 if bool(cfg.get_value("video", "fullscreen", false)) else 0))
	vsync_enabled = bool(cfg.get_value("video", "vsync", true))
	fps_limit = int(cfg.get_value("video", "fps_limit", 0))
	bg_tone_index = int(cfg.get_value("video", "bg_tone", 0))
	highlight_color_index = int(cfg.get_value("video", "highlight_color", 0))
	anim_speed_mult = float(cfg.get_value("gameplay", "anim_speed", 1.0))
	hide_dead_units_nodes = bool(cfg.get_value("gameplay", "hide_dead_units", false))
	show_fsm_state = bool(cfg.get_value("gameplay", "show_fsm_state", false))
	advanced_buffs_default = bool(cfg.get_value("gameplay", "advanced_buffs_default", false))
	confirm_attack = bool(cfg.get_value("gameplay", "confirm_attack", true))
	camera_autofocus_mode = int(cfg.get_value("camera", "autofocus_mode", 1))
	camera_pan_speed = float(cfg.get_value("camera", "pan_speed", 0.05))
	camera_zoom_speed = float(cfg.get_value("camera", "zoom_speed", 2.0))
	camera_invert_pan = bool(cfg.get_value("camera", "invert_pan", false))
	master_volume = float(cfg.get_value("audio", "master_volume", 100.0))
	sfx_volume = float(cfg.get_value("audio", "sfx_volume", 100.0))
	music_volume = float(cfg.get_value("audio", "music_volume", 100.0))
	turn_sound_enabled = bool(cfg.get_value("audio", "turn_sound", true))
	record_matches_by_default = bool(cfg.get_value("general", "record_matches", true))
	call_deferred("apply_all_settings")
	
	
	var saved_nick: String = str(cfg.get_value("network", "nickname", "")).strip_edges()
	if saved_nick != "":
		self_nickname = saved_nick.substr(0, MAX_NICKNAME_SIZE)
	var saved_ip: String = str(cfg.get_value("network", "last_ip", "")).strip_edges()
	if saved_ip != "":
		last_connect_ip = saved_ip
	var saved_port: String = str(cfg.get_value("network", "last_port", "")).strip_edges()
	if saved_port.is_valid_int():
		last_connect_port = saved_port


func save_user_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("general", "language", TranslationServer.get_locale().left(2).to_lower())
	cfg.set_value("general", "record_matches", record_matches_by_default)
	cfg.set_value("video", "fullscreen", DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN)
	cfg.set_value("memory", "store_type", int(choosen_store_type))
	cfg.set_value("memory", "store_type_confirmed", store_type_confirmed)
	cfg.set_value("network", "nickname", self_nickname)
	cfg.set_value("network", "last_ip", last_connect_ip)
	cfg.set_value("network", "last_port", last_connect_port)
	cfg.set_value("video", "resolution", saved_resolution)
	cfg.set_value("video", "mode_25d", is_25d_mode)
	cfg.set_value("video", "ui_scale", ui_scale)
	cfg.set_value("video", "window_mode", window_mode_index)
	cfg.set_value("video", "vsync", vsync_enabled)
	cfg.set_value("video", "fps_limit", fps_limit)
	cfg.set_value("video", "bg_tone", bg_tone_index)
	cfg.set_value("video", "highlight_color", highlight_color_index)
	cfg.set_value("gameplay", "anim_speed", anim_speed_mult)
	cfg.set_value("gameplay", "hide_dead_units", hide_dead_units_nodes)
	cfg.set_value("gameplay", "show_fsm_state", show_fsm_state)
	cfg.set_value("gameplay", "advanced_buffs_default", advanced_buffs_default)
	cfg.set_value("gameplay", "confirm_attack", confirm_attack)
	cfg.set_value("camera", "autofocus_mode", camera_autofocus_mode)
	cfg.set_value("camera", "pan_speed", camera_pan_speed)
	cfg.set_value("camera", "zoom_speed", camera_zoom_speed)
	cfg.set_value("camera", "invert_pan", camera_invert_pan)
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "turn_sound", turn_sound_enabled)
	if cfg.save(get_settings_path()) != OK:
		cfg.save(SETTINGS_SAVE_PATH)

func reset_match_state() -> void:
	pu_id_player_info.clear()
	peer_id_to_pu_id.clear()
	unit_uniq_id_to_action.clear()
	current_self_char_info = null
	is_game_started = false
	is_in_char_select = false
	is_game_over = false
	is_my_turn = false
	self_action_points = 0
	current_round = 1
	current_time_of_day = "Day"
	if match_recorder != null:
		match_recorder.stop()

func load_character_sprites(servants_folder_path: String, folder: String) -> Array:
	var ascensions: Array = []
	var stage: int = 1
	
	while true:
		var stage_sprites: Array = []
		var base_stage_name: String = "sprite_stage_" + str(stage)
		var stage_path: String = servants_folder_path + str(folder) + "/" + base_stage_name + ".png"
		var local_path: String = str(folder) + "/" + base_stage_name + ".png"
		
		if not _servant_file_exists(stage_path):
			break
		_accumulate_sprite_ram_estimate(stage_path)
		stage_sprites.append(local_path)
		
		var costume: int = 1
		while true:
			var costume_path: String = servants_folder_path + str(folder) + "/" + base_stage_name + "_costume_" + str(costume) + ".png"
			var local_costume_path: String = str(folder) + "/" + base_stage_name + "_costume_" + str(costume) + ".png"
			if not _servant_file_exists(costume_path):
				break
			_accumulate_sprite_ram_estimate(costume_path)
			stage_sprites.append(local_costume_path)
			costume += 1
			
		ascensions.append(stage_sprites)
		stage += 1
		
	return ascensions


func _generate_new_puid() -> String:
	return UUID.v4()

func _load_or_generate_persistent_id():
	if fast_sim:
		return
	print("_load_or_generate_persistent_id\n\n")
	var file = FileAccess.open(PUID_SAVE_PATH, FileAccess.READ)

	print(file)
	if file:
		self_pu_id = file.get_line().strip_edges()
		print("self_pu_id=",self_pu_id)
		file.close()
		if not self_pu_id.is_empty() and not OS.has_feature("editor"):
			print("Loaded Persistent ID: ", self_pu_id)
			return

	self_pu_id = _generate_new_puid()
	file = FileAccess.open(PUID_SAVE_PATH, FileAccess.WRITE)
	if file:
		file.store_line(self_pu_id)
		file.close()
		print("Generated and saved new Persistent ID: ", self_pu_id)
	else:
		push_error("Failed to save Persistent ID to: " + PUID_SAVE_PATH)

		if self_pu_id.is_empty(): # Если генерация выше тоже дала пустую строку
			self_pu_id = "temp_puid_" + str(Time.get_ticks_msec())

func load_translation_files() -> void:
	var candidate_dirs: Array[String] = [
		Globals.user_folder + "/translations",
		Globals.user_folder + "/translation",
		"res://translations",
		"res://translation"
	]
	var loaded_locales: Array[String] = []
	for dir_path in candidate_dirs:
		var dir := DirAccess.open(dir_path)
		if dir == null:
			continue
		dir.list_dir_begin()
		var file_name: String = dir.get_next()
		while file_name != "":
			if not dir.current_is_dir() and file_name.get_extension() == "json":
				var locale_code: String = file_name.get_basename().to_lower()
				var full_path: String = dir.get_current_dir() + "/" + file_name
				var json_as_dict = JSON.parse_string(FileAccess.get_file_as_string(full_path))
				if typeof(json_as_dict) == TYPE_DICTIONARY:
					var tr_obj := Translation.new()
					tr_obj.locale = locale_code
					for key in json_as_dict.keys():
						tr_obj.add_message(str(key), str(json_as_dict[key]))
					TranslationServer.add_translation(tr_obj)
					if not (locale_code in loaded_locales):
						loaded_locales.append(locale_code)
					print("Loaded translation locale: ", tr_obj.locale, " from ", full_path)
			file_name = dir.get_next()
		dir.list_dir_end()
		if not loaded_locales.is_empty():
			break
	if not loaded_locales.is_empty():
		available_locales = loaded_locales

func set_language(locale_code: String) -> void:
	TranslationServer.set_locale(locale_code)

func cycle_language() -> String:
	var cur: String = TranslationServer.get_locale().left(2).to_lower()
	var idx: int = available_locales.find(cur)
	var next_locale: String = available_locales[(idx + 1) % available_locales.size()]
	set_language(next_locale)
	return next_locale

func get_game_root_dir() -> String:
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path("res://")
	if OS.has_feature("mobile"):
		return ProjectSettings.globalize_path("user://")
	return OS.get_executable_path().get_base_dir()

func get_settings_path() -> String:
	return get_game_root_dir().path_join("settings.cfg")


func set_25d_mode(enabled: bool) -> void:
	is_25d_mode = enabled
	save_user_settings()
	var tree := get_tree()
	if tree == null:
		return
	var cam: Camera3D = tree.root.get_viewport().get_camera_3d()
	if is_instance_valid(cam) and cam.has_method("set_25d_mode"):
		cam.set_25d_mode(enabled)
	for node in tree.get_nodes_in_group("servants_nodes"):
		if is_instance_valid(node) and node.has_method("set_25d_mode"):
			node.set_25d_mode(enabled)

# Добавить метод применения масштаба:
func apply_ui_scale(new_scale: float) -> void:
	ui_scale = clampf(new_scale, 0.75, 1.5)
	if get_tree() != null and get_tree().root != null:
		get_tree().root.content_scale_factor = ui_scale

func get_bg_tone_color() -> Color:
	match bg_tone_index:
		1: return Color(0.149, 0.149, 0.169, 1.0)
		2: return Color(0.302, 0.302, 0.302, 1.0)
		_: return Color(0.09, 0.09, 0.11, 1.0)

func get_highlight_ring_color() -> Color:
	match highlight_color_index:
		1: return Color(0.92, 0.76, 0.30, 1.0)
		2: return Color(0.25, 0.85, 0.45, 1.0)
		_: return Color(0.88, 0.2, 0.25, 1.0)

func get_anim_duration(base_seconds: float, min_seconds: float = 0.05) -> float:
	if anim_speed_mult <= 0.0:
		return min_seconds
	return max(min_seconds, base_seconds / anim_speed_mult)

func apply_all_settings() -> void:
	apply_window_mode(window_mode_index)
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED
	)
	Engine.max_fps = fps_limit
	apply_bg_tone()
	apply_highlight_color()
	apply_camera_settings()
	apply_audio_settings()
	apply_ui_scale(ui_scale)

func apply_window_mode(mode_idx: int) -> void:
	window_mode_index = clampi(mode_idx, 0, 2)
	match window_mode_index:
		1: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		2: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		_: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)

func apply_bg_tone() -> void:
	RenderingServer.set_default_clear_color(get_bg_tone_color())

func apply_highlight_color() -> void:
	var tree := get_tree()
	if tree == null:
		return
	for node in tree.get_nodes_in_group("map_elements"):
		if is_instance_valid(node) and node.has_method("refresh_highlight_color"):
			node.refresh_highlight_color()

func apply_camera_settings() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var cam: Camera3D = tree.root.get_viewport().get_camera_3d()
	if is_instance_valid(cam) and cam.has_method("apply_camera_settings"):
		cam.apply_camera_settings()

func apply_audio_settings() -> void:
	_set_bus_volume_pct("Master", master_volume)
	_set_bus_volume_pct("SFX", sfx_volume)
	_set_bus_volume_pct("Music", music_volume)

func _set_bus_volume_pct(bus_name: String, pct: float) -> void:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	var lin: float = clampf(pct / 100.0, 0.0, 1.0)
	AudioServer.set_bus_mute(idx, lin <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(max(0.001, lin)))

func reset_settings_to_defaults() -> void:
	saved_resolution = "1280x720"
	window_mode_index = 0
	vsync_enabled = true
	fps_limit = 0
	bg_tone_index = 0
	highlight_color_index = 0
	ui_scale = 1.0
	is_25d_mode = false
	anim_speed_mult = 1.0
	hide_dead_units_nodes = false
	show_fsm_state = false
	advanced_buffs_default = false
	confirm_attack = true
	camera_autofocus_mode = 1
	camera_pan_speed = 0.05
	camera_zoom_speed = 2.0
	camera_invert_pan = false
	master_volume = 100.0
	sfx_volume = 100.0
	music_volume = 100.0
	turn_sound_enabled = true
	apply_all_settings()
	set_25d_mode(false)
	save_user_settings()

func record_event(event_type: String, data: Dictionary = {}) -> void:
	if match_recorder != null:
		match_recorder.record(event_type, data)

func _exit_tree() -> void:
	if match_recorder != null:
		match_recorder.stop()

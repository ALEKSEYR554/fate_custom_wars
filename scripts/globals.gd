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

enum Actions{
	Idle,
	Move,
	Attack,
	Choosing_Attack_Target,
	Skill
}

const DAMAGE_TYPE= {PHYSICAL="Physical", MAGICAL="Magical", PHANTASM="Phantasm"}

enum Servants_store_type{
	Memory,
	Disk
}

var choosen_store_type = Servants_store_type.Memory

var characters

var available_locales: Array[String] = ["en", "ru"]

var teams_amount:int = 2
var players_per_team:int = 1
var uniqq_ids=[]

var self_nickname: String = "Player"
const MAX_NICKNAME_SIZE: int = 20

var unit_uniq_id_to_action:Dictionary = {}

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

##[code]res://servants/[/code]
var servants_folder
func _ready() -> void:
	if !OS.has_feature("mobile"):
		Globals.user_folder=OS.get_executable_path().get_base_dir()
	if OS.has_feature("editor"):
		Globals.user_folder="res:/"
	
	generate_unique_ids()
	servants_folder = Globals.user_folder+"/servants/"
	characters_names = get_all_servants_subfolders_name()
	preload_all_servant_sprites()
	print(characters)
	load_translation_files()
	
	print("local_path_to_servant_sprite=",local_path_to_servant_sprite)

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

func load_character_sprites(servants_folder_path: String, folder: String) -> Array:
	var ascensions = []
	var stage = 1
	
	#servants_folder_path ex.:res://servants/ or C:/users/blah/fcw/servants/

	# Keep checking stages until we don't find any more
	while true:
		var stage_sprites = []
		var base_stage_name = "sprite_stage_" + str(stage)
		var stage_path = servants_folder_path + str(folder) + "/" + base_stage_name + ".png"

		var local_path=str(folder) + "/" + base_stage_name + ".png"
		
		# Try to load base stage sprite
		if !FileAccess.file_exists(stage_path):
			break # No more stages found
			
		var stage_img = Image.new()
		var memory_before = OS.get_static_memory_usage()
		
		if stage_img.load(stage_path) == OK:
			#stage_img.compress()
			var memory_used = OS.get_static_memory_usage() - memory_before
			print("local_path=",local_path," memory_used=",memory_used*1.0/1024/1024)
			
			if choosen_store_type == Servants_store_type.Memory:
				local_path_to_servant_sprite[local_path]=stage_img
			#stage_sprites.append(stage_img)

			stage_sprites.append(local_path)
			
			# Check for costumes for this stage
			var costume = 1
			while true:
				#costume_path=         res://servants/katsushika_hokusai/obstacle/sprite_stage_1_costume_1.png 
				#folder=               katsushika_hokusai/obstacle 
				#servants_folder_path= res://servants/
				var costume_path = servants_folder_path + str(folder) + "/" + base_stage_name + "_costume_" + str(costume) + ".png"
				var local_costume_path=str(folder) + "/" + base_stage_name + "_costume_" + str(costume) + ".png"
				
				print("costume_path=",costume_path, " folder=",folder, " servant_folder_path=",servants_folder_path)
				
				if !FileAccess.file_exists(costume_path):
					break # No more costumes for this stage
					
				var image = Image.new()
				if image.load(costume_path) == OK:
					if choosen_store_type == Servants_store_type.Memory:
						local_path_to_servant_sprite[local_costume_path] = image
					stage_sprites.append(local_costume_path)
				costume += 1

		if !stage_sprites.is_empty():
			ascensions.append(stage_sprites)
		stage += 1
	
	return ascensions

##Preloads all sprites in /servants/ folder and sorts by ascensions and costumes[br]
##If [param choosen_store_type] is set to [enum Servants_store_type.Memory] then will preload all images to memory and store in [param local_path_to_servant_sprite]
##[br][br]Writes data to [param characters] example:[br][code]{ "Name": "bunyan", "ascensions": [["bunyan/sprite_stage_1.png", "bunyan/sprite_stage_1_costume_1.png"], ["bunyan/sprite_stage_2.png"], ["bunyan/sprite_stage_3.png"]], "Text": "Character bunyan Description" }[/code]
##
func preload_all_servant_sprites():
	print(str("\n\n\n EDITOR=", OS.has_feature("editor"), " \n\n"))
	characters = []
	
	var base_servants_dir: String = "res://servants/" if OS.has_feature("editor") else (Globals.user_folder + "/servants/")
	var all_folder_with_sprites_to_load: Array = get_all_servants_subfolders_name()
	
	for folder in all_folder_with_sprites_to_load:
		print("Processing character folder: " + folder)
		var ascensions = load_character_sprites(base_servants_dir, folder)
		if not ascensions.is_empty():
			characters.append({
				"Name": folder,
				"ascensions": ascensions,
				"Text": "Character " + str(folder) + " Description"
			})
			print("Added character " + folder + " with " + str(ascensions.size()) + " ascension stages")


func _generate_new_puid() -> String:
	return UUID.v4()

func _load_or_generate_persistent_id():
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

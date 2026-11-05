extends Node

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
var total_dead = true
var mounted_by_uniq_ids_array =[]
var mounts_uniq_id_array=[]

var last_rolled_dice: Dictionary = {}
var dice_history: Array[Dictionary] = []

#endregion

signal image_got(image_data)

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

func on_script_path_set():
	print("\n\n---on_script_path_set---")
	
	var full_path=Globals.user_folder+'/servants/'+script_path
	print("script_path=",script_path," full_path=",full_path)
	
	var script:GDScript=load(full_path)
	if script:
		pass
	else:
		rpc_id(1,"request_script_from_host",full_path,Globals.self_pu_id)
		var script_source = await script_get
		script = GDScript.new()
		script.set_source_code(script_source)
	
	var temp_servant=script.new()
	
	print("temp_servant.get_property_list() = ",temp_servant.get_property_list())
	
	for property:Dictionary in temp_servant.get_property_list():
		var property_name = property["name"]
		if (property_name in self) and (property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE):
			print("property_name = ",property_name," in self")
			if property_name in ["skills","phantasms","passive_skills","translation"]:
				continue
			set(property_name,temp_servant.get(property_name))
	
	skills=temp_servant.skills.duplicate(true)
	phantasms=temp_servant.phantasms.duplicate(true)
	if "passive_skills" in temp_servant:
		passive_skills=temp_servant.passive_skills.duplicate(true)
	translation=temp_servant.translation.duplicate(true)
	
	print("---on_script_path_set ENDED---\n\n")

func _ready() -> void:
	
	servant_sprite_3d = self.get_child(0)
	crosshair_sprite_3d = servant_sprite_3d.get_child(0)
	
	
	print("baseservant _ready")
	if self.get_parent():
		print("applying translations")
		var players_handler = get_parent()
		if players_handler.name=="players_handler":
			
			players_handler.add_servants_translations_for_servant_name(self,servant_name,servant_name_just_name)
			players_handler.apply_all_translation_codes(self)
	
	servant_class = default_stats["servant_class"]
	ideology = default_stats["ideology"]
	attack_range = default_stats["attack_range"]
	attack_power = default_stats["attack_power"]
	agility = default_stats["agility"]
	endurance = default_stats["endurance"]
	hp = default_stats["hp"]
	magic = default_stats["magic"]
	luck = default_stats["luck"]
	traits = default_stats["traits"]
	attribute = default_stats["attribute"]
	gender = default_stats["gender"]
	strength = default_stats["strength"]

	#on_image_path_set()
	for i in skills.size():
		skill_cooldowns.append(0)

@rpc("any_peer","call_local","reliable")
func request_script_from_host(path,_pu_id):
	var peer_id = Globals.pu_id_player_info[_pu_id].current_peer_id
	var script=load(path)
	rpc_id(peer_id,"get_script_to_client",script.source_code)
	pass

@rpc("authority","call_local","reliable")
func get_script_to_client(script_text):
	await get_tree().create_timer(0.1).timeout
	script_get.emit(script_text)

func on_image_path_set():
	print("----on_image_path_set----")
	var img:Image
	print("Globals.local_path_to_servant_sprite=",Globals.local_path_to_servant_sprite," image_path=",image_path)
	var image_set = false
	if Globals.choosen_store_type == Globals.Servants_store_type.Memory:
		if Globals.local_path_to_servant_sprite.has(image_path):
			img = Globals.local_path_to_servant_sprite[image_path]
			image_set = true
		else:
			img = load(str(Globals.user_folder,"/servants/",image_path))
			if img:
				image_set = true
	else:
		img = load(str(Globals.user_folder,"/servants/",image_path))
		if img:
			image_set = true
		
	if not image_set:
		rpc("request_image_from_host",image_path)
		var tmp_img = await image_got
		img = Image.create_from_data(tmp_img["width"], tmp_img["height"], tmp_img["mipmaps"], tmp_img["format"], tmp_img["data"])
		#TODO decide whether save got image to disk or not
		if Globals.choosen_store_type == Globals.Servants_store_type.Memory:
			Globals.local_path_to_servant_sprite[image_path]=img
	
	var tex_size = img.get_size()
	var max_dim = max(tex_size.x, tex_size.y)
	var normalize_scale = Globals.SpriteTargetSize / max_dim
	var final_scale = normalize_scale * Globals.FieldScaleMultiplier
	
	
	self.get_child(0).texture=ImageTexture.create_from_image(img)
	self.get_child(0).texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	self.get_child(0).scale = Vector3(final_scale, final_scale, final_scale)
	self.get_child(0).offset = Vector2(0, Globals.SpriteTargetSize / 1.0) #/2.0
	
	update_crosshair()

func update_crosshair():
	var char_sprite = $servant_sprite_3D
	var crosshair = $servant_sprite_3D/crosshair_Sprite3D
	
	if not char_sprite.texture or not crosshair.texture: return
	
	var char_size = char_sprite.texture.get_size()
	var cross_size = crosshair.texture.get_size()
	
	# Считаем нужный масштаб по наибольшей стороне (с запасом 20%)
	var target_scale = max(char_size.x, char_size.y) / max(cross_size.x, cross_size.y)
	crosshair.scale = Vector3.ONE * (target_scale * 1.2)
	
	# Так как пивот (0,0) сейчас в ногах, поднимаем прицел в центр тела
	crosshair.offset.y = Globals.SpriteTargetSize / 10


@rpc("any_peer","call_local","reliable")
func request_image_from_host(image_path_to_request)->void:
	var full_path=Globals.user_folder+'/servants/'+image_path_to_request
	
	var image = Image.new()
	image.load(full_path)

	var imageData = image.data
	imageData["format"] = image.get_format()
	
	rpc("get_image_to_client",imageData)
	pass

func collect_all_data_for_sync()->Dictionary:
	return {
		"servant_name":servant_name,
		"servant_name_just_name":servant_name_just_name,
		"unit_unique_id":unit_unique_id,
		"CharInfoDic":CharInfoDic,
		"pu_id":pu_id,
		"unit_id":unit_id,
		"owner_pu_id":owner_pu_id,
		"image_path":image_path,
		"script_path":script_path
	}

@rpc("authority","call_local","reliable")
func get_image_to_client(image_data):
	await get_tree().create_timer(0.1).timeout
	image_got.emit(image_data)

func _init() -> void:
	pass
	
func show_crosshair(show:bool = true):
	crosshair_sprite_3d.visible = show

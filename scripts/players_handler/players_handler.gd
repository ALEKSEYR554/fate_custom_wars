extends Node3D
@onready var gui: CanvasLayer = %GUI

@onready var game_field: Node3D = %GameField
@onready var damage_calculation: Node = %damage_calculation
@onready var buffs_handler: Node = %buffs_handler
@onready var stats_handler: Node = %stats_handler
@onready var turns_handler: Node = %turns_handler
@onready var fsm: Node = $"../FSM"

@onready var are_you_sure_agree_button: Button = %are_you_sure_agree_Button
const BaseServant = preload("uid://d1i4syd3nyykf")

const BASE_SERVANT_NODE = preload("uid://ut7ocm464vdd")

var teams_placement

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.

@rpc("authority","call_local","reliable")
func hide_servant_choose_rpc():
	$"../GUI/char_choosing_VBoxContainer".visible = false

func generate_servants_nodes_for_all_players(_teams_placement):
	rpc("hide_servant_choose_rpc")
	
	teams_placement=_teams_placement
	print("teams_placement = ",teams_placement)
	for pu_id in Globals.pu_id_player_info.keys():
		
		print("generate_servants_nodes_for_all_players, pu_id=",pu_id)
		var servant_ascension_info = Globals.pu_id_player_info[pu_id].starting_servant_info
		
		
		load_servant_for_pu_id(pu_id,servant_ascension_info)

##Loads servant's image and script then adds it to pu_id units[br]servant_full_name ex.: Iskander; Iskander/soldier
func load_servant_for_pu_id(pu_id:String,servant_ascension_with_full_name:Dictionary,summon=false):
	print("\n\n---loading servant for pu_id=",pu_id," servant_ascension_with_full_name=",servant_ascension_with_full_name," summon=",summon)
	var servant_full_name:String = servant_ascension_with_full_name["name"]
	var ascension_id:int = servant_ascension_with_full_name["ascension"]
	var costume_id:int = servant_ascension_with_full_name["costume"]
	
	var sprite:Image = Image.new()
	var sprite_local_path = str(servant_full_name,"/sprite_stage_",ascension_id)
	var servant_name_just_name:String
	if servant_full_name.contains("/"):
		servant_name_just_name = servant_full_name.split("/", false)[0]
	else:
		servant_name_just_name = servant_full_name+""
	
	if costume_id>0:
		sprite_local_path = sprite_local_path+"costume"+costume_id+".png"
	else:
		sprite_local_path+=".png"
	
	if Globals.choosen_store_type == Globals.Servants_store_type.Memory:
		if Globals.local_path_to_servant_sprite.has(sprite_local_path):
			sprite = Globals.local_path_to_servant_sprite[sprite_local_path]
		else:
			#attempting to load it from disk anyways
			var full_sprite_path = Globals.servants_folder+sprite_local_path
			if sprite.load(full_sprite_path) == OK:
				pass
			else:
				push_error("no sprite found at path=",full_sprite_path)
	else:
		var full_sprite_path = Globals.servants_folder+sprite_local_path
		if sprite.load(full_sprite_path) == OK:
			pass
		else:
			push_error("no sprite found at path=",full_sprite_path)
	
	var servant_node = BASE_SERVANT_NODE.instantiate()
	
	
	
	servant_node.set_script(BaseServant)
	servant_node.add_to_group("servants_nodes")
	servant_node.name = servant_name_just_name
	
	#print("Player ", pu_id, " spawned. Orig texture size: ", tex_size, " final scale: ", servant_node.scale)
	
	#setting servant script
	var script_local_path = servant_full_name+"/"+servant_name_just_name+".gd"
	
	
	servant_node.pu_id = pu_id
	servant_node.servant_name = servant_full_name
	servant_node.servant_name_just_name = servant_name_just_name
	
	servant_node.script_path = script_local_path
	
	
	#await Globals.sleep(0.01)
	
	#image after add_child 
	servant_node.image_path = sprite_local_path
	servant_node.unit_unique_id = Globals.uniqq_ids.pop_back()
	
	
	var cell_id = teams_placement[pu_id]
	var pos_2d = game_field.points[cell_id]
	
	
	var servant_position = Vector3(pos_2d.x, pos_2d.y, 6.0)
	print("servant_position = ",servant_position," pos_2d=",pos_2d)
	servant_node.position = servant_position
	
	
	
	if not summon:
		if Globals.pu_id_player_info[pu_id].units[0]!=null:
			push_error("attempt to load main servant while main servants already loaded for pu_id=,",pu_id,", check summon info")
			return
		Globals.pu_id_player_info[pu_id].units[0] = servant_node
		servant_node.unit_id = 0
	else:
		for i in range(1,Globals.Maximum_units_per_player):
			if Globals.pu_id_player_info[pu_id].units.has(i):
				continue
			else:
				Globals.pu_id_player_info[pu_id].units[i] = servant_node
				servant_node.unit_id = i
				break
			push_warning("\nMAXIMUM UNITS PER PLAYER REACHED FOR PU_ID=",pu_id," HOW DID WE GET HERE!?!?!!?!?")
	
	var char_info:CharInfo = CharInfo.new(pu_id,servant_node.unit_id)
	servant_node.CharInfoDic = char_info.to_dictionary()
	servant_node.char_info = char_info
	
	game_field.cell_id_to_char_infos[cell_id]=[char_info]
	
	var servant_data = servant_node.collect_all_data_for_sync()
	
	servant_data["servant_node.position"] = servant_position
	servant_data["unit_unique_id"] = servant_node.unit_unique_id
	
	if servant_data["pu_id"] == Globals.self_pu_id:
		print(servant_data["pu_id"]," == ",Globals.self_pu_id )
		Globals.current_self_char_info = servant_node.char_info
	else:
		print("Not Globals.self_pu_id")
	
	add_child(servant_node,true)
	rpc("load_servant_rpc",servant_data)
	print("--------done loading servant for pu_id = ",pu_id,"--------\n\n")

@rpc("authority","call_remote","reliable")
func load_servant_rpc(servant_data):
	var servant = BASE_SERVANT_NODE.instantiate()
	
	servant.name = servant_data["servant_name_just_name"]
	servant.set_script(BaseServant)
	
	
	
	for data_to_sync_name in servant_data.keys():
		servant.set(data_to_sync_name,servant_data[data_to_sync_name])
	#servant.servant_name = servant_data["servant_name"]
	#servant.servant_name_just_name = servant_data["servant_name_just_name"]
	#servant.unit_unique_id = servant_data["unit_unique_id"]
	#servant.CharInfoDic = servant_data["CharInfoDic"]
	#servant.pu_id = servant_data["pu_id"]
	#servant.unit_id = servant_data["unit_id"]
	#servant.unit_unique_id = servant_data["unit_unique_id"]
	
	
	
	
	if not Globals.pu_id_player_info.has(servant_data["pu_id"]):
		Globals.pu_id_player_info[servant_data["pu_id"]] = PeerInfo.new(-1)
		Globals.pu_id_player_info[servant_data["pu_id"]].units = {servant_data["unit_id"]:servant}
	else:
		Globals.pu_id_player_info[servant_data["pu_id"]].units[servant_data["unit_id"]] = servant
	
	servant.owner_pu_id = servant_data["owner_pu_id"]
	
	servant.char_info = CharInfo.from_dictionary(servant_data["CharInfoDic"])
	if servant_data["pu_id"] == Globals.self_pu_id:
		print(servant_data["pu_id"]," == ",Globals.self_pu_id )
		Globals.current_self_char_info = servant.char_info
	else:
		print("Not Globals.self_pu_id")
	
	servant.image_path = servant_data["image_path"]
	servant.script_path = servant_data["script_path"]
	
	servant.position = servant_data["servant_node.position"]
	
	add_child(servant,true)
	pass

func check_if_all_players_choosed_servants():
	var count = 0
	
	for pu_id in Globals.pu_id_player_info.keys():
		if Globals.pu_id_player_info[pu_id].starting_servant_info != {}:
			count+=1
	
	if count == Globals.pu_id_player_info.keys().size():
		$"../GUI/left_up_VBoxContainer/begin_turns_button".disabled = false
	pass


func add_servants_translations_for_servant_name(servant_node,servant_path:String,servant_name_just_name:String)->void:
	var servant_folder=Globals.user_folder+"/servants/"+str(servant_path)

	var dir = DirAccess.open(servant_folder)
	var file_name = dir.get_next()
	while file_name != "":
		if not dir.current_is_dir():
			print("Found file: " + file_name)
			#only languages 2 chars long supported e.x.: en, ru, jp, ch, fr, ge, ...
			if file_name.get_extension() == "json" and file_name.get_basename().get_file().length() == 2:
				print("found translation for lang="+file_name.get_basename().get_file()+" for servant="+servant_name_just_name)
				var json_as_text = FileAccess.get_file_as_string(servant_folder+'/'+file_name)
				var json_as_dict = JSON.parse_string(json_as_text)
				servant_node.translation[file_name.get_basename()] = json_as_dict
		file_name = dir.get_next()

	pass


func apply_all_translation_codes(servant_node:Node)->void:
	print("apply_all_translation_codes for servant = ",servant_node.name)
	_recursive_merge_descriptions(servant_node.skills, servant_node.translation)
	_recursive_merge_descriptions(servant_node.phantasms, servant_node.translation)
	if servant_node.passive_skills:
		_recursive_merge_descriptions(servant_node.passive_skills, servant_node.translation)
	
	#print_debug("_recursive_merge_descriptions skills=",servant_node.skills)


func _recursive_merge_descriptions(data, translations_map):
	match typeof(data):
		TYPE_DICTIONARY:
			if data.has("Description ID"):
				var desc_id = data["Description ID"]
				var descriptions = {}
				
				for lang_code in translations_map:
					if translations_map[lang_code].has(desc_id):
						descriptions[lang_code] = translations_map[lang_code][desc_id]
				
				if not descriptions.is_empty():
					data["Description"] = descriptions
			
			for value in data.values():
				_recursive_merge_descriptions(value, translations_map)
		
		TYPE_ARRAY:
			for item in data:
				_recursive_merge_descriptions(item, translations_map)

func get_all_char_infos():
	var out_arr:Array=[]
	for pu_id in Globals.pu_id_player_info:
		for unit_id in Globals.pu_id_player_info[pu_id].units.keys():
			out_arr.append(CharInfo.new(pu_id,unit_id))
	return out_arr

func highlight_enemies(enemies_char_infos: Array):
	clear_enemies_highlight()
	
	for char_info in enemies_char_infos:
		char_info.get_node().show_crosshair()

func clear_enemies_highlight():
	for char_info in get_all_char_infos():
		char_info.get_node().show_crosshair(false)

func client_pre_attack_dice_roll():
	var data:Dictionary =  are_you_sure_agree_button.get_meta("callback_data",{})
	if data.is_empty():
		push_error(" callback data is empty in client_pre_attack_dice_roll")
	
	

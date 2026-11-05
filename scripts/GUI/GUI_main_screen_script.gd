extends CanvasLayer

@onready var camera_3d: Camera3D = %MainCamera
@onready var field: Node3D = %GameField
@onready var fsm: Node = %FSM

@onready var main_menu: Node3D = %main_menu
@onready var players_handler: Node3D = %players_handler
var cells_hightlighted = false

@onready var info_panel_container: PanelContainer = $info_PanelContainer
@onready var info_label: Label = $info_PanelContainer/InfoLabel

@onready var actions_choose_v_box_container: VBoxContainer = $actions_choose_VBoxContainer
@onready var move_action_button: Button = %move_action_Button
@onready var attack_action_button: Button = %attack_action_Button
@onready var skill_action_button: Button = %skill_action_Button
@onready var cancel_action_button: Button = %cancel_action_Button

@onready var first_skill_text_edit: TextEdit = %first_skill_TextEdit
@onready var second_skill_text_edit: TextEdit = %second_skill_TextEdit
@onready var third_skill_text_edit: TextEdit = %third_skill_TextEdit
@onready var class_skills_tab_container: TabContainer = %class_skills_TabContainer

@onready var skills_v_box_container: VBoxContainer = $skills_VBoxContainer
@onready var skill_cooldown_label: Label = $skills_VBoxContainer/use_skill_VBoxContainer/skill_cooldown_Label
@onready var use_skill_button: Button = $skills_VBoxContainer/use_skill_VBoxContainer/use_skill_Button
@onready var skills_tab_container: TabContainer = $skills_VBoxContainer/skills_TabContainer
@onready var type_of_damage_choose_panel_container: PanelContainer = $type_of_damage_choosePanelContainer

@onready var right_botton_vbox: VBoxContainer = $right_botton_vbox
@onready var show_skills_button: Button = $right_botton_vbox/show_skills_Button
@onready var end_turn_button: Button = %end_turn_Button
@onready var choose_sprite_main_v_box_container: VBoxContainer = $choose_sprite_main_VBoxContainer


@onready var are_you_sure_panel_container: PanelContainer = %are_you_sure_PanelContainer
@onready var are_you_sure_agree_button: Button = %are_you_sure_agree_Button
@onready var are_you_sure_disagree_button: Button = %are_you_sure_disagree_button
@onready var are_you_sure_label: Label = %are_you_sure_Label

@onready var you_were_attacked_question_panel: PanelContainer = %you_were_attacked_question_panel


var gui_windows_dictionary:Dictionary={}
var blocked_previous_iteration=[]
# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	gui_windows_dictionary={
		"skill_info_tab_container":[skills_v_box_container],
		"actions_buttons":[actions_choose_v_box_container],
	}
	
	


func _on_regenerate_field_button_pressed(_source: BaseButton=null) -> void:
	field.rpc("rpc_generate_map_with_seed",randi_range(1,1000))


func _on_begin_turns_button_pressed(_source: BaseButton) -> void:
	var _test_teams = { 
	   "team_1": ["puid_1", "puid_2"], 
	   "team_2": ["puid_3", "puid_4"],
	   "team_3": ["puid_5"] 	}
	
	var teams = split_into_teams(Globals.pu_id_player_info.keys(),Globals.teams_amount,Globals.players_per_team)
	print("teams = ",teams)
	if not field.field_generated:
		_on_regenerate_field_button_pressed()
		
	var teams_placement = field.distribute_players(teams)
	print("teams_placement = ",teams_placement)
	#field.spawn_player_placeholders(teams_placement)
	players_handler.generate_servants_nodes_for_all_players(teams_placement)
	players_handler.turns_handler.start_turns()
	pass # Replace with function body.

func split_into_teams(pu_ids: Array, num_teams: int, max_per_team: int) -> Dictionary:
	var teams: Dictionary = {}
	var current_index: int = 0
	var total_ids: int = pu_ids.size()
	pu_ids.shuffle()
	print("max_per_team = ",max_per_team)
	#  2          1              5
	if num_teams*max_per_team < pu_ids.size():
		max_per_team = ceil((pu_ids.size()*1.0/num_teams))
	print("max_per_team2 = ",max_per_team)
	for i in range(1, num_teams + 1):
		var team_name = "team_" + str(i)
		var team_members: Array =[]
		
		# Заполняем команду до M участников
		for j in range(max_per_team):
			if current_index < total_ids:
				team_members.append(pu_ids[current_index])
				current_index += 1
			else:
				break # Если игроки закончились, прерываем цикл
				
		# Добавляем команду в словарь (даже если она пустая, либо можно добавить условие if team_members.size() > 0:)
		if team_members.size() > 0:
			teams[team_name] = team_members
		
		# Если все игроки распределены, можно выйти из цикла раньше
		if current_index >= total_ids:
			break
			
	return teams

func _on_highlight_all_button_pressed() -> void:
	print("_on_highlight_all_button_pressed")
	if cells_hightlighted:
		field.clear_highlight()
	else:
		var cell_amount = field.cell_nodes.size()
		var cells_id_to_higtlight:Array[int] = []
		for i in range(cell_amount):
			cells_id_to_higtlight.append(i)
		
		field.highlight_cells(cells_id_to_higtlight)
	
	cells_hightlighted = not cells_hightlighted
	pass # Replace with function body.


func _on_confirm_choosen_servant_button_pressed(source: BaseButton) -> void:
	var choosen_servant = $char_choosing_VBoxContainer/_HBoxContainer_3.get_current_servant()
	source.disabled = true
	NetworkManager.send_initial_servant(choosen_servant)
	pass # Replace with function body.

func show_info_label_with_text(info_text:String):
	info_panel_container.visible = true
	info_label.text = info_text
	pass


func _on_make_action_button_pressed() -> void:
	actions_choose_v_box_container.visible = !actions_choose_v_box_container.visible 
	
	move_action_button.disabled = not Globals.is_my_turn
	attack_action_button.disabled = not Globals.is_my_turn
	skill_action_button.disabled = not Globals.is_my_turn
		
	pass # Replace with function body.

func _on_cancel_action_button_pressed() -> void:
	actions_choose_v_box_container.visible = false
	pass # Replace with function body.


func _on_move_action_button_pressed() -> void:
	actions_choose_v_box_container.visible = false
	NetworkManager.request_cells_to_move_from_server()
	Globals.current_action = Globals.Actions.Move
	pass # Replace with function body.


func get_item_description(item)->String:
	#print_debug("TranslationServer.get_locale()=",TranslationServer.get_locale())
	var out=item.get("Description","")
	if out:
		if typeof(out)==TYPE_DICTIONARY:
			if out.get(TranslationServer.get_locale(),""):
				out=out.get(TranslationServer.get_locale())
			else:
				out=out.get("ru")
		else:
			return ""
	return out

func show_skill_info_tab()->void:
	print("=====================")
	#var servant_skills:Dictionary=Globals.pu_id_player_info[pu_id]["servant_node"].skills
	var char_info:CharInfo = Globals.current_self_char_info
	
	var servant_skills:Dictionary = char_info.get_node().skills
	
	#print(servant_nod)
	print("servant_skills=",servant_skills)
	print_debug("TranslationServer.get_locale()=",TranslationServer.get_locale())
	#first_skill_text_edit.text=servant_skills.get("First Skill").get("Description").get(TranslationServer.get_locale(),"ru")
	#second_skill_text_edit.text=servant_skills.get("Second Skill").get("Description").get(TranslationServer.get_locale(),"ru")
	#third_skill_text_edit.text=servant_skills.get("Third Skill").get("Description").get(TranslationServer.get_locale(),"ru")
	
	
	
	
	first_skill_text_edit.text=get_item_description(servant_skills.get("First Skill"))
	second_skill_text_edit.text=get_item_description(servant_skills.get("Second Skill"))
	third_skill_text_edit.text=get_item_description(servant_skills.get("Third Skill"))


	#print("third_skill_text_edit.text="+str(third_skill_text_edit.text))
	var cct=1
	for children in class_skills_tab_container.get_children():
		class_skills_tab_container.remove_child(children)
		children.queue_free() 
	class_skills_tab_container.visible = false
	#var class_skill_count=1
	for class_skill_count in range(1,10):
		var class_skill_name="Class Skill "+str(class_skill_count)
		if !servant_skills.has(class_skill_name):
			break
		var skill_info=servant_skills[class_skill_name]
		
		var t_edit=TextEdit.new()
		t_edit.editable=false
		t_edit.name="Class skill "+str(cct)
		t_edit.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY
		t_edit.text=get_item_description(skill_info)
		class_skills_tab_container.add_child(t_edit)
		
		class_skills_tab_container.visible = true
		
		cct+=1
	pass


func _on_show_skills_button_pressed() -> void:
	if skills_v_box_container.visible:
		skills_v_box_container.visible = false
	else:
		skills_v_box_container.visible = true
		show_skill_info_tab()
	pass # Replace with function body.


func _on_use_skill_button_pressed() -> void:
	var class_skill_id = 0
	var skill_id = skills_tab_container.current_tab
	
	if skill_id == 3:#if class skill choosen
		class_skill_id = class_skills_tab_container.current_tab+1
	
	if skill_id >= 4:
		push_error("wrong skill id = ",skill_id)
	
	NetworkManager.send_action("Skill Usage Request",null,{"skill_id":skill_id,"class_skill_id":class_skill_id})
	pass # Replace with function body.


func _on_end_turn_button_pressed() -> void:
	NetworkManager.send_action("End Turn")
	pass # Replace with function body.


func _on_attack_action_button_pressed() -> void:
	type_of_damage_choose_panel_container.visible = true
	actions_choose_v_box_container.visible = false
	pass # Replace with function body.


func _on_physical_damage_button_pressed() -> void:
	type_of_damage_choose_panel_container.visible = false
	NetworkManager.send_action("Attack Pressed",null,{"damage_type":Globals.DAMAGE_TYPE.PHYSICAL})
	pass # Replace with function body.


func _on_magical_damage_button_pressed() -> void:
	type_of_damage_choose_panel_container.visible = false
	NetworkManager.send_action("Attack Pressed",null,{"damage_type":Globals.DAMAGE_TYPE.MAGICAL})
	pass # Replace with function body.

func _on_cancel_damage_type_button_pressed() -> void:
	type_of_damage_choose_panel_container.visible = false
	pass # Replace with function body.

func get_all_children(in_node,arr:=[]):
	arr.push_back(in_node)
	for child in in_node.get_children():
		arr = get_all_children(child,arr)
	return arr

func disable_every_button(block=true):
	hide_all_gui_windows("all")
	var blocked_this_iteration=[]
	if block:
		for child in get_all_children(%GUI):
			if "Button" in str(child.get_class()):
				if child.is_visible_in_tree():
					child.disabled=block
					blocked_this_iteration.append(child)
	else:
		for button in blocked_previous_iteration:
			button.disabled=false
		if players_handler.current_player_pu_id_turn==Globals.self_pu_id:
			end_turn_button.disabled=false
	#%Chat_send_button.disabled=false
	
	blocked_previous_iteration=blocked_this_iteration
	pass
	
func hide_all_gui_windows(except_name="all"):
	if except_name!="servant_info_main_container":
		players_handler.player_info_button_current_pu_id=""
	print("hide_all_gui_windows= "+str(except_name))
	var dictio=gui_windows_dictionary
	
	var did_changed=false
	for key in dictio:
		if key==except_name:
			did_changed=true
			for item in dictio[key]:
				item.visible=!item.visible
		else:
			for item in dictio[key]:
				item.visible=false
	if not did_changed and except_name!="all":
		push_error("wrong hide_all_gui_windows=",except_name)


@rpc("authority","call_local","reliable")
func show_char_infos_available_to_attack(cell_id_to_char_info_dics_available_to_attack:Dictionary):
	print("cell_id_to_char_info_dics_available_to_attack = ",cell_id_to_char_info_dics_available_to_attack)
	if cell_id_to_char_info_dics_available_to_attack.is_empty():
		show_info_label_with_text("No chars to attack")
		return
	
	var cell_id_to_char_infos_available_to_attack:Dictionary = {}
	var all_char_infos_to_attack = []
	for cell_id in  cell_id_to_char_info_dics_available_to_attack.keys():
		cell_id_to_char_infos_available_to_attack[cell_id] = []
		for char_info_dic in cell_id_to_char_info_dics_available_to_attack[cell_id]:
			var char_info = CharInfo.from_dictionary(char_info_dic)
			all_char_infos_to_attack.append(char_info)
			cell_id_to_char_infos_available_to_attack[cell_id].append(char_info)
	
	choose_sprite_main_v_box_container.char_info_selected_confirmed.connect(char_info_choosen_to_attack.bind(cell_id_to_char_infos_available_to_attack))
	
	print("all_char_infos_to_attack = ",all_char_infos_to_attack)
	choose_sprite_main_v_box_container.add_char_infos(all_char_infos_to_attack)
	choose_sprite_main_v_box_container.visible = true


func char_info_choosen_to_attack(char_info:CharInfo,cell_id_to_char_infos_available_to_attack):
	print("char info presed to attack = ",char_info)
	players_handler.highlight_enemies([char_info])
	NetworkManager.send_status("are_you_sure_you_want_to_attack_choice")
	
	var question = str("Are you sure you want to attack ",char_info,"?")
	
	print(" self path = ",self.get_path())
	var path_to_send = str("",self.get_path())
	var callback_data = {
		"node_path_where_to_call_function":path_to_send,
		"agree_data":{
			"function_name_to_call":"client_pre_attack_dice_roll",
			"function_args":{
				"char_info_dic_to_attack":char_info.to_dictionary(),
				"cell_id_to_char_infos_available_to_attack":cell_id_to_char_infos_available_to_attack
				}
		},
		"disagree_data":{
			"function_name_to_call":"hide_all_gui_windows",
			#"function_args":{	}
		}
	}
	ask_question_with_agree_and_disagree(question,"Yes","No",callback_data)

func ask_question_with_agree_and_disagree(question:String,agree_text:String,disagree_text:String,callback_data:Dictionary):
	
	are_you_sure_label.text = question
	are_you_sure_agree_button.text = agree_text
	are_you_sure_disagree_button.text = disagree_text
	
	are_you_sure_panel_container.visible = true
	
	are_you_sure_agree_button.set_meta("callback_data",callback_data)

func _on_are_you_sure_disagree_button_pressed() -> void:
	are_you_sure_panel_container.visible = false
	var callback_data = are_you_sure_agree_button.get_meta("callback_data")
	are_you_sure_agree_button.remove_meta("callback_data")
	
	
	ask_question_with_agree_and_disagree_handler(false,callback_data)
	pass # Replace with function body.

func _on_are_you_sure_agree_button_pressed() -> void:
	are_you_sure_panel_container.visible = false
	var callback_data = are_you_sure_agree_button.get_meta("callback_data")
	are_you_sure_agree_button.remove_meta("callback_data")
	ask_question_with_agree_and_disagree_handler(true,callback_data)
	pass # Replace with function body.

func ask_question_with_agree_and_disagree_handler(agreed:bool,callback_data:Dictionary):
	#var callback_data = {
		#"node_path_where_to_call_function":self.get_path(),
		#"agree_data":{
			#"function_name_to_call":"client_pre_attack_dice_roll",
			#"function_args":{
				#"char_info_dic_to_attack":char_info.to_dictionary(),
				#"cell_id_to_char_infos_available_to_attack":cell_id_to_char_infos_available_to_attack
				#}
		#},
		#"disagree_data":{
			#"function_name_to_call":"hide_all_gui_windows",
			##"function_args":{	}
		#}
	#}
	var callback_data_
	if agreed:
		callback_data_ = callback_data["agree_data"]
	else:
		callback_data_ = callback_data["disagree_data"]

	var node_path_where_to_call_function:String = callback_data.get("node_path_where_to_call_function")
	var function_name_to_call:String = callback_data_.get("function_name_to_call")
	var function_args:Dictionary = callback_data_.get("function_args",null)
	
	var node_where_to_call_function = get_node(NodePath(node_path_where_to_call_function))
	node_where_to_call_function.call(function_name_to_call,function_args)

@onready var dices_main_panel_container: PanelContainer = $dices_main_PanelContainer

@rpc("authority","call_local","reliable")
func roll_dice_from_server(data:Dictionary):
	dices_main_panel_container.roll_dices_with_result_data(data)

func client_pre_attack_dice_roll(data:Dictionary):
	NetworkManager.send_status("Dice Rolling Before Attack",data)
	_on_dice_show_button_pressed()
	#then player presses _on_dices_main_panel_container_roll_dices_button_pressed()

@rpc("authority","call_local","reliable")
func show_dices_panel_from_server() -> void:
	dices_main_panel_container.visible = true

func _on_dice_show_button_pressed() -> void:
	dices_main_panel_container.visible = !dices_main_panel_container.visible
	pass # Replace with function body.

func _on_dices_main_panel_container_roll_dices_button_pressed() -> void:
	NetworkManager.request_dice_roll_result_from_server()
	pass # Replace with function body.

@rpc("authority","call_local","reliable")
func show_current_state_on_client(state:int):
	var state_text: String = fsm.State.find_key(state)
	info_label.text = str(state_text)

func block_all_buttons():
	pass


@rpc("authority","call_local","reliable")
func hide_all_windows_from_server():
	hide_all_gui_windows("all")
	pass

extends Node

@onready var players_handler: Node3D = %players_handler
@onready var damage_calculation: Node = %damage_calculation
@onready var buffs_handler: Node = %buffs_handler
@onready var stats_handler: Node = %stats_handler
@onready var turns_handler: Node = %turns_handler

@onready var fsm: Node = $"../../FSM"
@onready var fsm_glow_cells_id_handler: Node = $"../../FSM/fsm_glow_cells_id_handler"



# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass

func check_if_char_info_can_use_skill(char_info:CharInfo,skill_id:int,class_skill_id:int=0) -> bool:
	var servant_node = char_info.get_node()
	#TODO MUST DO check cost of all subskills here
	if servant_node.skill_cooldowns[skill_id+class_skill_id] == 0:
		return true
	
	#if '"Madness Enhancement"' in str(skill_info_hash):
			#print_debug('"Madness Enhancement" in str(skill_info_hash)')
			#if can_use_mandness_enhancement():
				#pass
			#else:
				#field.info_table_show(tr("CANT_APPLY_MAD_ENCHANCEMENT_BUFFS"))
				#await field.info_ok_button.pressed
				#continue
	
	return false


func char_info_requested_skill_id_usage(action:GameAction):
	var source_char_info:CharInfo = action.source_char
	var pu_id_submited_action = action.source_char.pu_id
	var net_data = action.net_data
	
	var skill_id = net_data["skill_id"]
	var class_skill_id = net_data["class_skill_id"]
	
	if check_if_char_info_can_use_skill(source_char_info,skill_id,class_skill_id):
		use_skill_id_for_char_info_from_action(action)
	

func use_skill_id_for_char_info_from_action(action:GameAction):
	var source_char_info:CharInfo = action.source_char
	var pu_id_submited_action = action.source_char.pu_id
	var net_data = action.net_data
	
	var skill_id = net_data["skill_id"]
	var class_skill_id = net_data["class_skill_id"]
	
	
	var was_skill_used=false
	var skill_name_to_use:String = ""
	match skill_id+class_skill_id:
		0:
			skill_name_to_use = "First Skill"
		1:
			skill_name_to_use = "Second Skill"
		2:
			skill_name_to_use = "Third Skill"
		3:
			skill_name_to_use = "Class Skill "+str(class_skill_id)
	
	var skill_info_to_use:Dictionary = source_char_info.get_node().skills.get("skill_name_to_use",{})
	
	if skill_info_to_use.is_empty():
		push_warning("skill to use is empty for name = ",skill_name_to_use)
		
	
	print("\n\nuse_skill="+str(skill_info_to_use)+"\n")
	rpc("zoom_out_in_camera_before_buff",true)
	
	var skill_effects:Array = skill_info_to_use.get("Effect",[])
	if skill_effects.is_empty():
		push_warning("skill effect to use is empty for name = ",skill_name_to_use)
	
	var new_id=Globals.UUID.v4()
	
	
	skill_effects.reverse()#so skill in stack were added in right order
	for single_skill_effect in skill_effects:
		var game_action = GameAction.new(source_char_info,"Skill using",null,{"skill_usage_id":new_id,"single_skill_effect":single_skill_effect})
		
		fsm.actions_stack.push_front(game_action)
	
	fsm._resolve_action_stack()

func check_if_char_info_has_skill_currency(char_info:CharInfo,currency:String,amount:int)->bool:
	match currency:
		"NP":
			if char_info.get_node().phantasm_charge>=amount:
				return true
		"HP":
			if char_info.get_node().hp>=amount and char_info.get_node().hp-amount!=0:
				return true
		_:
			push_warning("UNKNOWN CURRENCY:"+str(currency))
	return false


func fill_choose_effect_for_char_info_and_wait_for_answer(char_info:CharInfo,single_skill_effect:Dictionary):
	pass
	

func use_skill_from_game_action(action:GameAction):
	var source_char_info:CharInfo = action.source_char
	var target_char_info:CharInfo = action.target_char
	var net_data:Dictionary = action.net_data
	
	var skill_usage_id:String = net_data.get("skill_usage_id","")
	if skill_usage_id == "":
		push_warning("skill_usage_id = \"\" for action = ",action)
	
	var single_skill_effect:Dictionary = net_data.get("single_skill_effect",{})
	if single_skill_effect.is_empty():
		push_warning("single_skill_effect is empty for action = ",action)
	
	var cost:Dictionary = single_skill_effect.get("Cost",{})
	if not cost.is_empty():
		print("checking cost")
		var currency_name:String = cost.get("Currency","")
		var currency_amount:int = cost.get("Amount",0)
		if check_if_char_info_has_skill_currency(source_char_info,currency_name,currency_amount):
			print_debug("source_char_info = ",source_char_info," has currency=",currency_name," currency_amount = ",currency_amount)
			#TODO push_front stack add_buff (?) remove currency
		
			#reduce_char_info_currency(self_char_info,curr,amount)
	
	var choose_buff:Dictionary = single_skill_effect.get("Choose Buff",{})
	if not choose_buff.is_empty():
		fill_choose_effect_for_char_info_and_wait_for_answer(source_char_info, single_skill_effect)
		pass
	
	var cast:String = single_skill_effect.get("Cast","")
	var cast_range:String = single_skill_effect.get("Cast Range","")
	var cast_condition:String = single_skill_effect.get("Cast Condition","")
	
	var replace_with_dice = single_skill_effect.get("Replace Value With Dice Result",[])
	
	#return here after dice rolling is done
	pass
	#print(str("using skills=",skill_info_dictionary))
	#for skill_info_hash:Dictionary in skill_info_dictionary:
		#var skill_info_array=skill_info_hash["Buffs"]
#
		#if replace_with_dice:
			#for replace in replace_with_dice:
				#skill_info_array=await replace_value_with_dice_result(replace,skill_info_array)
		#
		#if typeof(skill_info_array)==TYPE_DICTIONARY:
			#skill_info_array=[skill_info_array]
		#print("1 cast=",cast)
		#match cast.to_lower():
			#"all allies":
				#cast=get_allies_char_info()
			#"all allies except self":
				#cast=get_allies_char_info()
				#cast.erase(self_char_info)
			#"all allies in range":
				#cast=get_all_allies_in_range(cast_range)
			#"all allies in range except self":
				#cast=get_all_allies_in_range(cast_range)
				#cast.erase(self_char_info)
			#"self":
				#cast=[self_char_info]
			#"all enemies":
				#cast=get_enemies_teams_char_info()
			#"single allie":
				#cast=await choose_allie()
			#"single allie in range":
				#cast=await choose_allie(cast_range)
			#"single enemie":
				#cast=await choose_enemie()
			#"single enemie in range":
				#cast=await choose_enemie(cast_range)
			#"everyone":
				#cast=get_all_char_infos()
			#"single in range":
				#cast=await choose_single_in_range(cast_range)
			#"all enemies in range":
				#cast=get_all_enemies_in_range(cast_range)
			#"phantasm attacked":
				#if not custom_cast.is_empty():
					#cast=custom_cast
				#else:
					##cast=[Globals.self_peer_id]
					#continue
			#"trigger initiator":
				#if not custom_cast.is_empty():
					#cast=custom_cast
				#else:
					##cast=[Globals.self_peer_id]
					#continue
		##casts always array even if one
		#print("2 cast=",cast)
		#if cast==[]:
			#continue
		#print("cast_condition=",cast_condition)
		#if not cast_condition.is_empty():
			#var new_cast=get_char_infos_satisfying_condition(cast,cast_condition)
			#print_debug("New cast=",new_cast)
			#if new_cast.is_empty():
				#continue
			#cast=new_cast
		#for single_skill_info in skill_info_array:
			#print("single_skill_info="+str(single_skill_info))
			#match single_skill_info["Name"]:
				#"Potion creation":
					#usage_successful = await create_potion(single_skill_info["Potions"])
				#"Field Change":
					#usage_successful = change_field(single_skill_info,self_char_info)
				#"Field Creation":
					#usage_successful = await field.capture_field_kletki(single_skill_info["Amount"],single_skill_info["Config"],self_char_info)
				#"Field Manipulation":
					#usage_successful = await field.field_manipulation(single_skill_info)
				#"Roll dice for effect":
					#usage_successful = await roll_dice_for_result(single_skill_info,cast)
				#"Summon":
					#usage_successful = await summon_someone(self_char_info,single_skill_info)
				#"Create New Field Cell":
					#usage_successful = await field.create_new_cell(single_skill_info)
				#"Appearance Change":
					#usage_successful = await change_appearance_for_char_info(self_char_info,single_skill_info)
				#"Attacking Phantasm Absorb":
					#usage_successful = absorb_attacking_phantasm_from_cast(self_char_info,cast)
				#"Attack Restrict Against Player":
					#single_skill_info["player_id"]=field.get_current_self_char_info().get_uniq_id()
					#var new_cast=[]
					#for cast_single in cast:
						#new_cast=cast_single.to_dictionary()
					#rpc("add_buff",new_cast,single_skill_info)
					#usage_successful=true
				#_:#default/else
					#var new_cast=[]
					#for cast_single in cast:
						#new_cast=cast_single.to_dictionary()
					#rpc("add_buff",new_cast,single_skill_info)
					#usage_successful=true
		#was_skill_used=true
		#print_debug("remove_currency=",remove_currency," usage_successful=",usage_successful)
		#if remove_currency and usage_successful:
			#var curr=skill_info_hash["Cost"].get("Currency","")
			#var amount=skill_info_hash["Cost"].get("Amount",0)
			#reduce_char_info_currency(self_char_info,curr,amount)
	#await get_tree().create_timer(2).timeout
	#rpc("zoom_out_in_camera_before_buff",false)
	#print("use skill ending was_skill_used=",was_skill_used)
	#return was_skill_used

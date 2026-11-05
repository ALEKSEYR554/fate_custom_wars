extends Control

@onready var you_were_attacked_main_label: Label = %you_were_attacked_main_Label
@onready var buttons_holder_h_box_container: HBoxContainer = %buttons_holder_HBoxContainer
@onready var evade_button: Button = %evade_button
@onready var parry_button: Button = %parry_button
@onready var defence_button: Button = %defence_button

signal evade_action_choosen
signal parry_action_choosen
signal defence_action_choosen

func set_label_text_from_game_action(action_data:Dictionary) -> void:
	var action:GameAction = GameAction.from_dictionary(action_data)
	var net_data = action.net_data
	#dice_roll_result_list
	var dice_roll_result_list = net_data.get("dice_roll_result_list",{})
	var parse_vars:Dictionary = {
		"attacker_name":action.source_char.servant_name,
		"attacker_dice_roll_result":str("Main:",dice_roll_result_list["main_dice"]," Crit:",dice_roll_result_list["crit_dice"])
	}
	var target_text:String = """You were Attacked by {attacker_name}
With dices {attacker_dice_roll_result}
What are you gonna do?"""
	target_text.format(parse_vars)
	pass

func _on_evade_button_pressed() -> void:
	#evade_action_choosen.emit()
	NetworkManager.send_status("Evade_button_pressed")
	pass # Replace with function body.


func _on_parry_button_pressed() -> void:
	#parry_action_choosen.emit()
	NetworkManager.send_status("Parry_button_pressed")
	pass # Replace with function body.


func _on_defence_button_pressed() -> void:
	#defence_action_choosen.emit()
	NetworkManager.send_status("Defence_button_pressed")
	pass # Replace with function body.

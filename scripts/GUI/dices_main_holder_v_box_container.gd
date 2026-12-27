extends Control


@onready var main_dice: Control = %main_dice
@onready var crit_dice: Control = %crit_dice
@onready var defence_dice: Control = %defence_dice

@onready var roll_dices_button: Button = %roll_dices_button

signal roll_dices_button_pressed

func _init() -> void:
	if not Globals.fast_sim:
		print("inited my_name=", self.name)

##data={"main_dice":1<=int<=6, [br] 
##"crit_dice":1<=int<=6 [br] 
##"defence_dice":1<=int<=6}
func roll_dices_with_result_data(data:Dictionary)->void:
	var main_dice_result_to_show = data.get("main_dice",0)
	var crit_dice_result_to_show = data.get("crit_dice",0)
	var defence_dice_result_to_show = data.get("defence_dice",0)
	var additional_d6 = data.get("additional_d6",0)
	var additional_d6_2 = data.get("additional_d6_2",0)
	var additional_d100 = data.get("additional_d100",0)
	
	if main_dice_result_to_show == 0 or crit_dice_result_to_show == 0 or defence_dice_result_to_show == 0:
		push_error("roll_dices_with_result_data has empty data = ",data)
	
	if main_dice_result_to_show>6 or main_dice_result_to_show<1:
		print("main dice has invalid result = ",main_dice_result_to_show, "data = ",data)
	
	if crit_dice_result_to_show>6 or crit_dice_result_to_show<1:
		print("crit dice has invalid result = ",crit_dice_result_to_show, "data = ",data)
	
	if defence_dice_result_to_show>6 or defence_dice_result_to_show<1:
		print("defence dice has invalid result = ",defence_dice_result_to_show, "data = ",data)
	
	main_dice.roll(main_dice_result_to_show)
	crit_dice.roll(crit_dice_result_to_show)
	defence_dice.roll(defence_dice_result_to_show)
	
	

func _on_roll_dices_button_pressed(_source: BaseButton) -> void:
	roll_dices_button.disabled = true
	roll_dices_button_pressed.emit()
	
func prepare_for_roll() -> void:
	roll_dices_button.disabled = false

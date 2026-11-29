extends Control

@onready var you_were_attacked_main_label: Label = %you_were_attacked_main_Label
@onready var buttons_holder_h_box_container: HBoxContainer = %buttons_holder_HBoxContainer
@onready var evade_button: Button = %evade_button
@onready var parry_button: Button = %parry_button
@onready var defence_button: Button = %defence_button

signal defense_action_chosen(action_name: String)

func show_for_request(payload: Dictionary) -> void:
	var dice_roll_result_list: Dictionary = payload.get("attacker_dices", {})
	var dices_str: String = Loc.resolve(Loc.t("UI_ATTACKED_DICES", {
		"main": int(dice_roll_result_list.get("main_dice", 0)),
		"crit": int(dice_roll_result_list.get("crit_dice", 0))
	}))
	you_were_attacked_main_label.text = Loc.resolve(Loc.t("UI_YOU_WERE_ATTACKED", {
		"attacker": payload.get("attacker_name", "Enemy"),
		"dices": dices_str
	}))
	
	evade_button.disabled = not payload.get("can_evade", true)
	parry_button.disabled = not payload.get("can_parry", true)
	defence_button.disabled = not payload.get("can_defence", true)
	visible = true

func _on_evade_button_pressed() -> void:
	visible = false
	defense_action_chosen.emit("Evade")

func _on_parry_button_pressed() -> void:
	visible = false
	defense_action_chosen.emit("Parry")

func _on_defence_button_pressed() -> void:
	visible = false
	defense_action_chosen.emit("Defence")

class_name InputRequest

enum Type {
	CELL_SELECT,       # Выбор клетки на GameField
	CHAR_SELECT,       # Выбор персонажа в choose_sprite_main_VBoxContainer
	CONFIRM,           # Окно Да/Нет (are_you_sure_PanelContainer)
	DICE_ROLL,         # Бросок кубиков (dices_main_PanelContainer)
	DEFENSE_REACTION,  # Окно Уклонение/Парирование/Защита
	DAMAGE_TYPE,       # Выбор Физ/Маг урона
	CHOICE_LIST,       # Выбор вкладки (Choose Buff, Фантазмы, Зелья, Оружие)
	NEW_CELL_PLACE     # Клик по 3D-полю для создания новой клетки
}

var request_id: String
var type: Type
var target_char: CharInfo
var payload: Dictionary
var allow_cancel: bool

# Эти два поля живут только на сервере (клиенту не отправляются)
var resume_action_name: String = ""
var resume_context: Dictionary = {}

func _init(
	_request_id: String,
	_type: Type,
	_target_char: CharInfo,
	_payload: Dictionary = {},
	_allow_cancel: bool = false
) -> void:
	request_id = _request_id
	type = _type
	target_char = _target_char
	payload = _payload
	allow_cancel = _allow_cancel

func to_dictionary() -> Dictionary:
	return {
		"request_id": request_id,
		"type": int(type),
		"target_char": target_char.to_dictionary() if target_char != null else null,
		"payload": payload,
		"allow_cancel": allow_cancel
	}

static func from_dictionary(dict: Dictionary) -> InputRequest:
	var target: CharInfo = null
	if dict.get("target_char", null) != null:
		target = CharInfo.from_dictionary(dict["target_char"])
	return InputRequest.new(
		dict.get("request_id", ""),
		dict.get("type", Type.CONFIRM) as Type,
		target,
		dict.get("payload", {}),
		dict.get("allow_cancel", false)
	)

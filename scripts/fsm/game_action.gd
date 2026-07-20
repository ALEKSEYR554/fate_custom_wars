##[code]var source_char: CharInfo[/code][br]
##[code]var target_char: CharInfo[/code][br]
##[code]var action_name: String[/code][br]
##[code]var net_data: Dictionary[/code]
class_name GameAction

var source_char: CharInfo
var target_char: CharInfo
var action_name: String
var net_data: Dictionary

func _init(_source: CharInfo, _action_name: String, _target: CharInfo = null, _net_data: Dictionary = {}):
	source_char = _source
	action_name = _action_name
	target_char = _target
	net_data = _net_data

# Для отправки по сети (RPC поддерживают только базовые типы, массивы и словари)
func to_dictionary() -> Dictionary:
	var dict = {
		"action_name": action_name,
		"source": source_char.to_dictionary(),
		"net_data": net_data
	}
	if target_char != null:
		dict["target"] = target_char.to_dictionary()
	else:
		dict["target"] = null
	return dict

# Для сборки объекта на сервере/клиенте после получения по сети
static func from_dictionary(dict: Dictionary) -> GameAction:
	var source = CharInfo.from_dictionary(dict["source"])
	var target = null
	if dict["target"] != null:
		target = CharInfo.from_dictionary(dict["target"])
		
	return GameAction.new(source, dict["action_name"], target, dict["net_data"])
	
	
func _to_string() -> String:
	return "{GameAction name: %s, from: %s, to: %s, with data: %s}" % [action_name,source_char,target_char,net_data]

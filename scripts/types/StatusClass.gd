extends Resource
## Holds data of fsm.unit_uniq_id_to_current_status[char_info.get_uniq_id()]
## [br] name:String [br] data:dictionary
class_name PlayerStatus

var name:String

var data:Dictionary

func _init(_name:String,_data:Dictionary) -> void:
	name = _name
	data = _data
	pass

func _to_string() -> String:
	return str(name,"=",data)

class_name StackItem
## unused
var type: String
var data: Dictionary
var initiator: CharInfo

var action: GameAction

func _init(_type:String,_initiator:CharInfo,_data:Dictionary) -> void:
	type = _type
	initiator = _initiator
	data = _data
	pass

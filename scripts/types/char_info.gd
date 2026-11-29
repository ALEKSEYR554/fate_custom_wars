class_name CharInfo

var pu_id:String
var unit_id:int
var servant_name: String = "":
	get:
		if servant_name == "" and Globals.is_game_started:
			var node = get_node()
			if is_instance_valid(node):
				servant_name = node.name
		return servant_name


var peer_id = -1:
	get:
		if Globals.pu_id_player_info.has(pu_id):
			return Globals.pu_id_player_info[pu_id].current_peer_id
		return -1

func _init(_pu_id:String, _unit_id:int):
	pu_id = _pu_id
	unit_id = _unit_id
	
	if Globals.is_game_started:
		var node = get_node()
		if is_instance_valid(node):
			servant_name = node.name

func equals(other: CharInfo) -> bool:
	if other == null:
		return false
	return pu_id == other.pu_id and unit_id == other.unit_id

func is_valid()->bool:
	return pu_id!="" and unit_id>=0 and get_node() != null

func get_node()->Node3D:
	if not Globals.pu_id_player_info.has(pu_id):
		return null
	var units: Dictionary = Globals.pu_id_player_info[pu_id].units
	if not units.has(unit_id):
		return null
	return units[unit_id]

func get_uniq_id()->String:
	var node = get_node()
	if not is_instance_valid(node):
		return ""
	return node.unit_unique_id

func get_phantasm_charge_points()->int:
	var node = get_node()
	if not is_instance_valid(node):
		return 0
	return node.phantasm_charge

static func from_dictionary(info:Dictionary)->CharInfo:
	if not (info.has("pu_id") and info.has("unit_id")):
		push_error("Wrong Dictionary keys for CharInfo=",info)
		return null
	return CharInfo.new(info["pu_id"],info["unit_id"])

func get_texture():
	var node = get_node()
	if not is_instance_valid(node) or node.get_child_count() == 0:
		return null
	return node.get_child(0).texture

func to_dictionary()->Dictionary:
	return {
		"pu_id":pu_id,
		"unit_id":unit_id
	}

func get_servant_name()->String:
	var node = get_node()
	if not is_instance_valid(node):
		return ""
	return node.servant_name_just_name

func is_bot() -> bool:
	if Globals.pu_id_player_info.has(pu_id):
		return Globals.pu_id_player_info[pu_id].is_bot
	return false

func _to_string():
	if servant_name == "" and Globals.is_game_started:
		var node = get_node()
		if is_instance_valid(node):
			servant_name = node.name
	
	return "{CharInfo name: %s, pu_id: %s, unit_id: %s}" % [servant_name, pu_id.substr(0, 6), unit_id]

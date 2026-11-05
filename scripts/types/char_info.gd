class_name CharInfo

var pu_id:String
var unit_id:int
var servant_name:String = "":
	get:
		if servant_name == "":
			if Globals.is_game_started:
				servant_name = get_node().name
		return servant_name

var dice_rolls_history:Array=[]

var peer_id = -1:
	get:
		return Globals.pu_id_player_info[pu_id]["current_peer_id"]

func _init(_pu_id:String, _unit_id:int):
	pu_id = _pu_id
	unit_id = _unit_id
	
	if Globals.is_game_started:
		servant_name = get_node().name

func is_valid()->bool:
	return pu_id!="" and unit_id>=0# and node!=null

func get_node()->Node3D:
	return Globals.pu_id_player_info[pu_id].units[unit_id]

func get_uniq_id()->String:

	return get_node().unit_unique_id

func get_phantasm_charge_points()->int:
	return get_node().phantasm_charge

static func from_dictionary(info:Dictionary)->CharInfo:
	if not (info.has("pu_id") and info.has("unit_id")):
		push_error("Wrong Dictionary keys for CharInfo=",info)
	return CharInfo.new(info["pu_id"],info["unit_id"])

func get_texture():
	return get_node().get_child(0).texture

func to_dictionary()->Dictionary:

	return {
		"pu_id":pu_id,
		"unit_id":unit_id
	}

func get_latest_dice_roll()->Dictionary:
	return dice_rolls_history[-1]

func get_servant_name()->String:
	return get_node().get_script().get_file().get_basename()

func _to_string():
	if servant_name == "":
		if Globals.is_game_started:
			servant_name = get_node().name
	
	return "{CharInfo name: %s}" % [servant_name]

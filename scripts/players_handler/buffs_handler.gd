extends Node


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.


func char_info_has_buff(char_info:CharInfo,buff_name:String):
	#for buff in Globals.pu_id_player_info[pu_id]["servant_node"].buffs:
	for buff in get_char_info_buffs(char_info):
		if buff.name.to_lower() == buff_name.to_lower():
			return buff
	return false


func get_char_info_buffs(char_info:CharInfo):
	return char_info.get_node().buffs

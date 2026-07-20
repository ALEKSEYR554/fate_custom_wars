class_name PeerInfo

var current_peer_id: int = -1

var units: Dictionary = {0:null}

var starting_servant_info: Dictionary = {}

var action_points: int = 0

func _init(_current_peer_id:int):
	current_peer_id = _current_peer_id

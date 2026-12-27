class_name PeerInfo

var current_peer_id: int = -1
var is_bot: bool = false

var units: Dictionary = {0: null}
var starting_servant_info: Dictionary = {}

var action_points: int = 0
var command_spells: int = 3

var active_unit_id: int = 0
var played_unit_ids_this_turn: Array[int] = []

var territory_color: Color = Color.CORNFLOWER_BLUE

var max_command_spells: int = 3

var nickname: String = "Player"

var bot_difficulty: String = "Normal"
var bot_weights: Dictionary = {}
var bot_profile_name: String = ""

func _init(_current_peer_id: int, _is_bot: bool = false):
	current_peer_id = _current_peer_id
	is_bot = _is_bot
	territory_color = Color.from_hsv(randf(), 0.75, 0.9)

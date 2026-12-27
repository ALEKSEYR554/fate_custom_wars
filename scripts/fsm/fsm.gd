extends Node

@onready var players_handler: Node3D = %players_handler
@onready var damage_calculation: Node = %damage_calculation
@onready var buffs_handler: Node = %buffs_handler
@onready var stats_handler: Node = %stats_handler
@onready var turns_handler: Node = %turns_handler
@onready var field: Node3D = %GameField
@onready var fsm_glow_cells_id_handler: Node = $fsm_glow_cells_id_handler
@onready var fsm_fight_handler: Node = $fsm_fight_handler
@onready var gui: CanvasLayer = %GUI

enum State {
	Waiting_for_action,
	Waiting_for_input,
	Resolving_stack
}

const CLIENT_ALLOWED_ACTIONS: Array[String] = [
	"Move Requested",
	"Attack Requested",
	"Skill Usage Request",
	"Phantasm Menu Requested",
	"Unmount Requested",
	"End Turn",
	"Teams Menu Requested",
	"Diplomacy Direct Request",
	"Command Spell Menu Requested",
	"Use Item Requested"
]

#current char_info turn
var active_pu_id_turn: String = ""
var active_char_info_turn: CharInfo  = null

#awaiting responce from this char info. ex: from attack
#can be the same as active char info
var expecting_reaction_from_char_info: CharInfo = null

var actions_stack: Array[GameAction]
var current_action_being_handled: GameAction = null


var active_input_request: InputRequest = null
var is_waiting_animation: bool = false
var _is_resolving: bool = false

var cancelled_interrupt_ids: Dictionary = {}

var current_state = State.Waiting_for_action:
	set(value):
		current_state=value
		broadcast_current_state()
	get:
		return current_state

var bot_controller: BotController

func _ready() -> void:
	bot_controller = BotController.new()
	bot_controller.name = "bot_controller"
	add_child(bot_controller)
	bot_controller.setup(self)

func broadcast_current_state() -> void:
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		gui.rpc("show_current_state_on_client", current_state)

func change_current_state(new_state:State):
	current_state = new_state


# ==========================================
# УПРАВЛЕНИЕ LIFO-СТЕКОМ (Только на сервере)
# ==========================================


func push_action(action: GameAction) -> void:
	actions_stack.push_back(action)

## Кладёт массив действий так, чтобы actions[0] выполнилось ПЕРВЫМ (LIFO)
func push_actions_in_order(actions: Array) -> void:
	for i in range(actions.size() - 1, -1, -1):
		actions_stack.push_back(actions[i])

#LIFO
func resolve_action_stack() -> void:
	if not multiplayer.is_server():
		return
	if _is_resolving or active_input_request != null or is_waiting_animation:
		return
		
	_is_resolving = true
	current_state = State.Resolving_stack
	
	
	while actions_stack.size() > 0:
		if turns_handler.is_game_over:
			actions_stack.clear()
			active_input_request = null
			break
		if active_input_request != null or is_waiting_animation:
			break
		var current_action: GameAction = actions_stack.pop_back()
		
		if not Globals.fast_sim: print("FSM resolving stack action = ", current_action)
		handle_game_action(current_action)
		
	_is_resolving = false
	
	if turns_handler.is_game_over:
		current_state = State.Waiting_for_action
		return
		
	if active_input_request != null or is_waiting_animation:
		current_state = State.Waiting_for_input
	else:
		# Если активный юнит погиб в свой ход — передаём ход только когда стек (Cleanup/Finalize) пуст!
		if active_char_info_turn != null and active_char_info_turn.is_valid() and active_char_info_turn.get_node().total_dead:
			turns_handler.finish_unit_turn(active_char_info_turn)
			return
		expecting_reaction_from_char_info = active_char_info_turn
		current_state = State.Waiting_for_action
		if active_char_info_turn != null and active_char_info_turn.is_valid() and active_char_info_turn.is_bot():
			bot_controller.schedule_next_turn_action(active_char_info_turn)


# ==========================================
# ЗАПРОСЫ ВВОДА ОТ КЛИЕНТА (Pause / Resume)
# ==========================================


func request_input(
	target_char: CharInfo,
	request_type: InputRequest.Type,
	payload: Dictionary,
	resume_action_name: String,
	resume_context: Dictionary = {},
	allow_cancel: bool = false
) -> void:
	if not multiplayer.is_server():
		return
	if target_char == null or not target_char.is_valid():
		push_error("FSM.request_input: invalid target_char = ", target_char)
		return
		
	var req_id: String = Globals.UUID.v4()
	var req := InputRequest.new(req_id, request_type, target_char, payload, allow_cancel)
	req.resume_action_name = resume_action_name
	req.resume_context = resume_context.duplicate(true)
	
	active_input_request = req
	expecting_reaction_from_char_info = target_char
	current_state = State.Waiting_for_input
	
	if target_char.is_bot():
		bot_controller.on_input_requested(req)
		return
	var target_peer_id: int = target_char.peer_id
	if not Globals.fast_sim: 
		print("FSM -> Sending InputRequest ", InputRequest.Type.find_key(request_type), " to ", target_char, " (peer ", target_peer_id, ")")
	if not NetworkManager.safe_rpc_to_char(gui, target_char, "handle_input_request_from_server", [req.to_dictionary()]):
		gui.rpc(
			"add_battle_log_rpc",
			"Waiting for disconnected player %s (Host can Skip Turn)" % target_char.servant_name
		)


@rpc("any_peer", "call_local", "reliable")
func submit_input_response_rpc(request_id: String, response_data: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	if active_input_request == null:
		push_warning("FSM: received input response when no active_input_request")
		return
	if active_input_request.request_id != request_id:
		push_warning("FSM: request_id mismatch. Expected ", active_input_request.request_id, ", got ", request_id)
		return
		
	var sender_peer_id: int = multiplayer.get_remote_sender_id()
	if sender_peer_id != active_input_request.target_char.peer_id:
		push_warning("FSM: input response from wrong peer ", sender_peer_id)
		return
		
	var req: InputRequest = active_input_request
	active_input_request = null
	
	# Обработка отмены (если разрешена)
	if response_data.get("cancelled", false) and req.allow_cancel:
		print("FSM: InputRequest cancelled by ", req.target_char)
		players_handler.rpc("clear_enemies_highlight_rpc")
		resolve_action_stack()
		return
	
	if not _validate_input_response(req, response_data):
		push_warning("FSM: rejected invalid InputRequest response from peer ", sender_peer_id, " data=", response_data)
		active_input_request = req # возвращаем запрос, чтобы честный клиент не завис при случайном сбое
		NetworkManager.safe_rpc_to_char(gui, req.target_char, "handle_input_request_from_server", [req.to_dictionary()])
		return
	
	# Особая обработка DICE_ROLL: бросок на сервере + пауза на анимацию
	if req.type == InputRequest.Type.DICE_ROLL:
		_handle_dice_roll_response(req)
		return
	
	_resume_after_input(req, response_data)

func _build_safe_fallback_response(req: InputRequest) -> Dictionary:
	match req.type:
		InputRequest.Type.DEFENSE_REACTION:
			if bool(req.payload.get("can_defence", false)): return {"reaction": "Defence"}
			if bool(req.payload.get("can_evade", false)): return {"reaction": "Evade"}
			if bool(req.payload.get("can_parry", false)): return {"reaction": "Parry"}
			return {"reaction": "None"}
		InputRequest.Type.DICE_ROLL:
			return {"roll_requested": true}
		InputRequest.Type.CONFIRM:
			return {"agreed": false}
		InputRequest.Type.DAMAGE_TYPE:
			return {"damage_type": Globals.DAMAGE_TYPE.PHYSICAL}
		InputRequest.Type.CELL_SELECT:
			var cells: Array = req.payload.get("cells", [])
			return {"cell_id": int(cells[0])} if not cells.is_empty() else {"cancelled": true}
		InputRequest.Type.CHAR_SELECT:
			var dics: Array = req.payload.get("char_info_dics", [])
			return {"char_info_dic": dics[0]} if not dics.is_empty() else {"cancelled": true}
		InputRequest.Type.CHOICE_LIST:
			for ch in req.payload.get("choices", []):
				if bool(ch.get("can_use", true)):
					return {"choice_id": str(ch.get("id", ""))}
			return {"cancelled": true}
		_:
			return {"cancelled": true}

func submit_bot_input_response(request_id: String, response_data: Dictionary) -> void:
	if not multiplayer.is_server() or active_input_request == null:
		return
	if active_input_request.request_id != request_id or not active_input_request.target_char.is_bot():
		return
	var req: InputRequest = active_input_request
	active_input_request = null
	
	var final_resp: Dictionary = response_data
	if final_resp.get("cancelled", false) and req.allow_cancel:
		resolve_action_stack()
		return
	if not _validate_input_response(req, final_resp):
		push_warning("FSM: invalid bot response for ", req.resume_action_name, ", applying safe fallback")
		final_resp = _build_safe_fallback_response(req)
		if final_resp.get("cancelled", false):
			resolve_action_stack()
			return
	if req.type == InputRequest.Type.DICE_ROLL:
		_handle_dice_roll_response(req)
		return
	_resume_after_input(req, final_resp)


func _validate_input_response(req: InputRequest, response_data: Dictionary) -> bool:
	match req.type:
		InputRequest.Type.CELL_SELECT:
			var cell_id: int = int(response_data.get("cell_id", -1))
			var allowed_cells: Array = req.payload.get("cells", [])
			for c in allowed_cells:
				if int(c) == cell_id:
					return true
			return false
			
		InputRequest.Type.CHAR_SELECT:
			var chosen: Dictionary = response_data.get("char_info_dic", {})
			if chosen.is_empty():
				return false
			for allowed_dic in req.payload.get("char_info_dics", []):
				if str(allowed_dic.get("pu_id", "")) == str(chosen.get("pu_id", "")) \
				and int(allowed_dic.get("unit_id", -1)) == int(chosen.get("unit_id", -2)):
					return true
			return false
			
		InputRequest.Type.CHOICE_LIST:
			var choice_id: String = str(response_data.get("choice_id", ""))
			for ch in req.payload.get("choices", []):
				if str(ch.get("id", "")) == choice_id:
					return bool(ch.get("can_use", true))
			return false
			
		InputRequest.Type.DEFENSE_REACTION:
			var reaction: String = str(response_data.get("reaction", ""))
			match reaction:
				"Evade": return bool(req.payload.get("can_evade", false))
				"Parry": return bool(req.payload.get("can_parry", false))
				"Defence": return bool(req.payload.get("can_defence", false))
				_: return false
				
		InputRequest.Type.DAMAGE_TYPE:
			var dt: String = str(response_data.get("damage_type", ""))
			if dt == Globals.DAMAGE_TYPE.PHYSICAL:
				return true
			if dt == Globals.DAMAGE_TYPE.MAGICAL:
				return bool(req.payload.get("can_magic", false))
			return false
			
		InputRequest.Type.NEW_CELL_PLACE:
			var px: float = float(response_data.get("pos_x", NAN))
			var py: float = float(response_data.get("pos_y", NAN))
			if not is_finite(px) or not is_finite(py):
				return false
			var min_b: Vector2 = field.bounds_min - Vector2(15.0, 15.0)
			var max_b: Vector2 = field.bounds_max + Vector2(15.0, 15.0)
			if px < min_b.x or px > max_b.x or py < min_b.y or py > max_b.y:
				return false
			var pos_2d := Vector2(px, py)
			for p in field.points:
				if p.distance_to(pos_2d) < field.NEW_CELL_MIN_DISTANCE:
					return false
			return true
			
		_:
			return true


func _handle_dice_roll_response(req: InputRequest) -> void:
	is_waiting_animation = true
	var dice_action_type: String = str(req.payload.get("dice_action_type", ""))
	var dice_result: Dictionary = _roll_dices_for_char_info(req.target_char, dice_action_type)
	var roller_peer_id: int = req.target_char.peer_id
	var action_label: String = dice_action_type if dice_action_type != "" else "Roll"
	
	Globals.record_event("dice", {
		"uid": req.target_char.get_uniq_id(),
		"action": action_label,
		"main": int(dice_result["main_dice"]),
		"crit": int(dice_result["crit_dice"]),
		"def": int(dice_result["defence_dice"])
	})
	
	NetworkManager.safe_rpc_to_peer(gui, roller_peer_id, "hide_dices_panel_from_server")
	NetworkManager.safe_rpc_to_peer(gui, roller_peer_id, "update_previous_roll_rpc", [dice_result])
	gui.rpc("show_shared_dice_roll_rpc", req.target_char.to_dictionary(), action_label, dice_result)
	
	gui.rpc("show_info_label_with_text_rpc", Loc.t("MSG_ROLLED_DICE", {
		"servant": req.target_char.servant_name,
		"action": action_label,
		"main": int(dice_result["main_dice"]),
		"crit": int(dice_result["crit_dice"]),
		"def": int(dice_result["defence_dice"])
	}))
	var float_txt: String = ("Def d4: %d" % int(dice_result["defence_dice"])) if dice_action_type == "Defence" \
		else ("Roll: %d (Crit %d)" % [int(dice_result["main_dice"]), int(dice_result["crit_dice"])])
	players_handler.rpc(
		"play_unit_feedback_rpc",
		req.target_char.to_dictionary(),
		float_txt,
		Color(0.85, 0.95, 1.0), Color(1.5, 1.8, 2.2, 1.0)
	)
	
	gui.rpc("add_battle_log_rpc", "%s rolled: Main=%d, Crit=%d, Def=%d (%s)" % [
		req.target_char.servant_name,
		dice_result["main_dice"], dice_result["crit_dice"], dice_result["defence_dice"],
		action_label
	])
	
	if Globals.fast_sim:
		is_waiting_animation = false
		call_deferred("_finish_dice_roll_response", req, dice_result, dice_action_type)
		return

	var wait_time: float = 0.85 if req.target_char.is_bot() else 1.5
	await get_tree().create_timer(wait_time).timeout
	is_waiting_animation = false
	_finish_dice_roll_response(req, dice_result, dice_action_type)
	

func _finish_dice_roll_response(req: InputRequest, dice_result: Dictionary, dice_action_type: String) -> void:
	if turns_handler.is_game_over or req.target_char == null or not req.target_char.is_valid() or req.target_char.get_node().total_dead:
		resolve_action_stack()
		return

	var rerolls_left: int = 0
	if req.payload.has("rerolls_left"):
		rerolls_left = int(req.payload["rerolls_left"])
	elif dice_action_type != "":
		for buff in buffs_handler.get_all_buffs_with_name(req.target_char, "Dice Reroll"):
			if str(buff.get("Action", "")).to_lower() == dice_action_type.to_lower():
				rerolls_left += int(buff.get("Power", 1))

	if rerolls_left > 0:
		request_input(
			req.target_char,
			InputRequest.Type.CONFIRM,
			{
				"question": Loc.t("PROMPT_REROLL_DICE", {
					"main": dice_result["main_dice"],
					"crit": dice_result["crit_dice"],
					"def": dice_result["defence_dice"],
					"left": rerolls_left
				}),
				"agree_text": "BTN_REROLL",
				"disagree_text": "BTN_KEEP"
			},
			"Dice Reroll Confirmed",
			{
				"original_payload": req.payload.duplicate(true),
				"original_resume_action": req.resume_action_name,
				"original_resume_context": req.resume_context.duplicate(true),
				"dice_result": dice_result,
				"rerolls_left": rerolls_left
			}
		)
		return

	_resume_after_input(req, {"dice_result": dice_result})


func _handle_dice_reroll_confirmed(action: GameAction) -> void:
	var agreed: bool = action.net_data.get("input_response", {}).get("agreed", false)
	var orig_resume_action: String = action.net_data.get("original_resume_action", "")
	var orig_resume_context: Dictionary = action.net_data.get("original_resume_context", {})
	
	if agreed:
		var new_payload: Dictionary = action.net_data.get("original_payload", {}).duplicate(true)
		new_payload["rerolls_left"] = int(action.net_data.get("rerolls_left", 1)) - 1
		request_input(action.source_char, InputRequest.Type.DICE_ROLL, new_payload, orig_resume_action, orig_resume_context)
	else:
		var merged: Dictionary = orig_resume_context.duplicate(true)
		merged["input_response"] = {"dice_result": action.net_data.get("dice_result", {})}
		push_action(GameAction.new(action.source_char, orig_resume_action, null, merged))

func _roll_dices_for_char_info(char_info: CharInfo, dice_action_type: String = "") -> Dictionary:
	randomize()
	var dice_roll_result_list: Dictionary = {}
	
	# Проверка Faceless Moon (фиксирует прошлый бросок)
	var faceless_buff: Dictionary = buffs_handler.char_info_has_active_buff(char_info, "Faceless Moon")
	if not faceless_buff.is_empty() and not faceless_buff.get("Dices", {}).is_empty():
		dice_roll_result_list = faceless_buff["Dices"].duplicate(true)
		var base_raw: int = int(dice_roll_result_list.get("raw_main_dice", dice_roll_result_list.get("main_dice", 1)))
		dice_roll_result_list["raw_main_dice"] = base_raw
		dice_roll_result_list["main_dice"] = base_raw
		dice_roll_result_list["is_locked"] = true
		gui.rpc("add_battle_log_rpc", "%s used Faceless Moon locked dices!" % char_info.servant_name)
	else:
		var main_roll: int = randi_range(1, 6)
		dice_roll_result_list = {
			"main_dice": main_roll,
			"raw_main_dice": main_roll,
			"crit_dice": randi_range(1, 6),
			"defence_dice": randi_range(1, 4),
			"additional_d6": randi_range(1, 6),
			"additional_d6_2": randi_range(1, 6),
			"additional_d100": randi_range(1, 100),
			"is_locked": false
		}
	
	# Проверка баффа Dice + (применяется ровно один раз поверх чистого raw_main_dice)
	if dice_action_type != "":
		for buff in buffs_handler.get_all_buffs_with_name(char_info, "Dice +"):
			if str(buff.get("Action", "")).to_lower() == dice_action_type.to_lower():
				var bonus: int = int(buff.get("Power", 1))
				dice_roll_result_list["main_dice"] = min(6, int(dice_roll_result_list["main_dice"]) + bonus)
				gui.rpc("add_battle_log_rpc", "%s Dice +%d applied (%s) -> Main=%d" % [
					char_info.servant_name, bonus, dice_action_type, dice_roll_result_list["main_dice"]
				])
				
	var node = char_info.get_node()
	if is_instance_valid(node):
		node.last_rolled_dice = dice_roll_result_list.duplicate(true)
		node.dice_history.append(dice_roll_result_list.duplicate(true))
		
	return dice_roll_result_list

func _resume_after_input(req: InputRequest, response_data: Dictionary) -> void:
	var merged_data: Dictionary = req.resume_context.duplicate(true)
	merged_data["input_response"] = response_data
	
	var resume_action := GameAction.new(req.target_char, req.resume_action_name, null, merged_data)
	push_action(resume_action)
	
	if req.type != InputRequest.Type.DICE_ROLL:
		Globals.record_event("input", 
			{
				"uid": req.target_char.get_uniq_id() if req.target_char != null else "",
				"type": InputRequest.Type.find_key(req.type),
				"resume": req.resume_action_name,
				"resp": response_data
			}
		)
	
	resolve_action_stack()


# ==========================================
# ПРИЁМ ВЕРХНЕУРОВНЕВЫХ ДЕЙСТВИЙ ОТ КЛИЕНТОВ
# ==========================================

func submit_action_from_server(action: GameAction) -> void:
	if not multiplayer.is_server():
		return
	
	Globals.record_event("intent", {
	 	"uid": action.source_char.get_uniq_id() if action.source_char != null else "",
	 	"pu_id": action.source_char.pu_id if action.source_char != null else "",
	 	"ap": turns_handler.get_action_points(action.source_char.pu_id) if action.source_char != null else 0,
	 	"action": action.action_name,
	 	"data": action.net_data
	 })
	
	push_action(action)
	resolve_action_stack()

@rpc("any_peer", "call_local", "reliable")
func char_info_submited_action_rpc(action_data: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	if turns_handler.is_game_over or is_waiting_animation:
		return
	if active_char_info_turn == null or not active_char_info_turn.is_valid():
		push_warning("FSM: active_char_info_turn is invalid")
		return
	if active_char_info_turn.get_node().total_dead:
		return
		
	var sender_peer_id: int = multiplayer.get_remote_sender_id()
	if sender_peer_id != active_char_info_turn.peer_id:
		print("FSM: attempt of action in wrong turn from pu_id = ", Globals.peer_id_to_pu_id.get(sender_peer_id, "unknown"))
		return
		
	var action: GameAction = GameAction.from_dictionary(action_data)
	if action == null or action.source_char == null or not action.source_char.equals(active_char_info_turn):
		push_warning("FSM: rejected action with mismatched source_char from peer ", sender_peer_id)
		return
	
	var allowed: bool = (action.action_name in CLIENT_ALLOWED_ACTIONS) or (OS.has_feature("editor") and action.action_name == "Debug Add NP")
	if not allowed:
		push_warning("FSM: rejected disallowed client action '", action.action_name, "' from peer ", sender_peer_id)
		return
	
	var immob_reason: String = buffs_handler.get_immobilizing_buff_reason(active_char_info_turn)
	if immob_reason != "" and not (action.action_name in ["End Turn", "Teams Menu Requested", "Diplomacy Direct Request", "Command Spell Menu Requested"]):
		NetworkManager.safe_rpc_to_char(gui, active_char_info_turn, "show_info_label_with_text_rpc", [Loc.t("MSG_IMMOBILIZED", {"reason": immob_reason})])
		return
	
	if active_input_request != null:
		if active_input_request.allow_cancel and active_input_request.target_char.peer_id == sender_peer_id and actions_stack.is_empty():
			active_input_request = null
			NetworkManager.safe_rpc_to_peer(gui, sender_peer_id, "cancel_current_input_request_from_server")
		else:
			return
			
	submit_action_from_server(action)


# ==========================================
# ДИСПЕТЧЕР ДЕЙСТВИЙ СТЕКА
# ==========================================

func handle_game_action(action:GameAction) -> void:
	current_action_being_handled = action 
	var source_char_info: CharInfo = action.source_char
	var pu_id_submitted: String = source_char_info.pu_id
	
	match action.action_name:
		# --- Ходы ---
		"Turn Unit Selected":
			turns_handler.handle_turn_unit_selected(action)
		"Unit Turn Start":
			bot_controller.reset_turn_memory()
			buffs_handler.on_unit_turn_start(source_char_info)
		"Unit Turn End":
			buffs_handler.on_unit_turn_end(source_char_info)
		"Finish Unit Turn":
			turns_handler.finish_unit_turn(source_char_info, bool(action.net_data.get("silent", false)))
		"End Turn":
			if active_pu_id_turn != pu_id_submitted or active_char_info_turn == null:
				return
			var bypass_bot_stuck: bool = active_char_info_turn.is_bot() and bot_controller._non_progress_steps >= 5
			if not bypass_bot_stuck:
				var taunt_check: Dictionary = players_handler.can_char_info_end_turn_under_taunt(active_char_info_turn)
				if not taunt_check.get("allowed", true):
					NetworkManager.safe_rpc_to_char(gui, active_char_info_turn, "show_info_label_with_text_rpc", [taunt_check.get("reason", "")])
					return
			push_actions_in_order([
				GameAction.new(active_char_info_turn, "Unit Turn End"),
				GameAction.new(active_char_info_turn, "Finish Unit Turn")
			])
		
		# --- Броски ---
		"Dice Reroll Confirmed":
			_handle_dice_reroll_confirmed(action)
		
		# --- Передвижение ---
		"Move Requested":
			fsm_glow_cells_id_handler.handle_move_requested(action)
		"Move Cell Selected":
			fsm_glow_cells_id_handler.handle_move_cell_selected(action)
			
		# --- Бой ---
		"Attack Requested":
			fsm_fight_handler.handle_attack_requested(action)
		"Attack Target Selected":
			fsm_fight_handler.handle_attack_target_selected(action)
		"Attack Confirmed":
			fsm_fight_handler.handle_attack_confirmed(action)
		"Execute Attack":
			fsm_fight_handler.handle_execute_attack(action)
		"Attack Attacker Rolled":
			fsm_fight_handler.handle_attack_attacker_rolled(action)
		"Attack Send To Defender":
			fsm_fight_handler.handle_attack_send_to_defender(action)
		"Attack Defender Reacted":
			fsm_fight_handler.handle_attack_defender_reacted(action)
		"Attack Defender Rolled":
			fsm_fight_handler.handle_attack_defender_rolled(action)
		"Attack Finalize":
			fsm_fight_handler.handle_attack_finalize(action)
		"Counter Attack Prompt":
			fsm_fight_handler.handle_counter_attack_prompt(action)
		"Counter Attack Confirmed":
			fsm_fight_handler.handle_counter_attack_confirmed(action)
		"Counter Attack Damage Type Chosen":
			fsm_fight_handler.handle_counter_attack_damage_type_chosen(action)
			
		# --- Навыки ---
		"Skill Usage Request":
			players_handler.skills_handler.char_info_requested_skill_id_usage(action)
		"Execute Skill Effect":
			players_handler.skills_handler.execute_single_skill_effect(action)
		"Execute Single Buff Entry":
			players_handler.skills_handler.execute_single_buff_entry(action)
		"Skill Weapon Selected":
			players_handler.skills_handler.handle_weapon_selected(action)
		"Skill Choose Buff Selected":
			players_handler.skills_handler.handle_choose_buff_selected(action)
		"Skill Replace Dice Rolled":
			players_handler.skills_handler.handle_replace_dice_rolled(action)
		"Skill Target Selected":
			players_handler.skills_handler.handle_skill_target_selected(action)
		"Skill Roll Dice Effect Attacker Rolled":
			players_handler.skills_handler.handle_roll_dice_effect_attacker_rolled(action)
		"Skill Roll Dice Effect Defender Step":
			players_handler.skills_handler.handle_roll_dice_effect_defender_step(action)
		"Skill Roll Dice Effect Defender Rolled":
			players_handler.skills_handler.handle_roll_dice_effect_defender_rolled(action)
		"Skill Potion Created":
			players_handler.skills_handler.handle_potion_created(action)
		"Skill Appearance Selected":
			players_handler.skills_handler.handle_appearance_selected(action)
		"Pull Enemy Requested":
			players_handler.skills_handler.handle_pull_enemy_requested(action)
		"Pull Enemy Cell Selected":
			players_handler.skills_handler.handle_pull_enemy_cell_selected(action)
		
		
		"Unmount Requested":
			fsm_glow_cells_id_handler.handle_unmount_requested(action)
		"Unmount Cell Selected":
			fsm_glow_cells_id_handler.handle_unmount_cell_selected(action)
		"Skill Summon Cell Selected":
			players_handler.skills_handler.handle_summon_cell_selected(action)
		"Skill Field Creation Step":
			players_handler.skills_handler.handle_field_creation_step(action)
		"Skill Field Creation Cell Selected":
			players_handler.skills_handler.handle_field_creation_cell_selected(action)
		"Skill Field Manipulation Step":
			players_handler.skills_handler.handle_field_manipulation_step(action)
		"Skill Field Manipulation Mode Chosen":
			players_handler.skills_handler.handle_field_manipulation_mode_chosen(action)
		"Skill Field Manipulation Cell Selected":
			players_handler.skills_handler.handle_field_manipulation_cell_selected(action)
		"Skill New Cell Placed":
			players_handler.skills_handler.handle_new_cell_placed(action)
		"Presence Concealment Choice":
			players_handler.skills_handler.handle_presence_concealment_choice(action)
		"Presence Concealment Emerge":
			players_handler.skills_handler.handle_presence_concealment_emerge(action)
		"Presence Concealment Cell Selected":
			players_handler.skills_handler.handle_presence_concealment_cell_selected(action)
			
			
		# --- Фантазмы ---
		"Phantasm Menu Requested":
			players_handler.phantasms_handler.handle_phantasm_menu_requested(action)
		"Phantasm Selected":
			players_handler.phantasms_handler.handle_phantasm_selected(action)
		"Phantasm Target Selected":
			players_handler.phantasms_handler.handle_phantasm_target_selected(action)
		"Phantasm Bomb Center Selected":
			players_handler.phantasms_handler.handle_phantasm_bomb_center_selected(action)
		"Phantasm Line Step":
			players_handler.phantasms_handler.handle_phantasm_line_step(action)
		"Phantasm Line Cell Selected":
			players_handler.phantasms_handler.handle_phantasm_line_cell_selected(action)
		"Phantasm Targets Resolved":
			players_handler.phantasms_handler.handle_phantasm_targets_resolved(action)
		"Phantasm Dice Rolled":
			players_handler.phantasms_handler.handle_phantasm_dice_rolled(action)
		"Phantasm Cleanup":
			players_handler.phantasms_handler.handle_phantasm_cleanup(action)
		"Debug Add NP":
			if OS.has_feature("editor"):
				buffs_handler.charge_np_for_char_info(source_char_info, 6, "debug")
		
		
		# --- Команды / Дипломатия ---
		"Teams Menu Requested":
			players_handler.teams_handler.handle_teams_menu_requested(action)
		"Diplomacy Action Chosen":
			players_handler.teams_handler.handle_diplomacy_action_chosen(action)
		"Diplomacy Target Selected":
			players_handler.teams_handler.handle_diplomacy_target_selected(action)
		"Diplomacy Alliance Answered":
			players_handler.teams_handler.handle_diplomacy_alliance_answered(action)
		"Diplomacy One Sided Choice":
			players_handler.teams_handler.handle_diplomacy_one_sided_choice(action)
		"Diplomacy Public Choice":
			players_handler.teams_handler.handle_diplomacy_public_choice(action)
		"Diplomacy Direct Request":
			players_handler.teams_handler.handle_diplomacy_direct_request(action)
			
		# --- Командные Заклинания и Предметы ---
		"Command Spell Menu Requested":
			players_handler.skills_handler.handle_command_spell_menu_requested(action)
		"Command Spell Selected":
			players_handler.skills_handler.handle_command_spell_selected(action)
		"Command Spell Target Selected":
			players_handler.skills_handler.handle_command_spell_target_selected(action)
		"Use Item Requested":
			players_handler.skills_handler.handle_use_item_requested(action)
		"Item Selected":
			players_handler.skills_handler.handle_item_selected(action)
			
		
		# --- Мгновенная смерть ---
		"Instant Kill Fixed Rolled":
			players_handler.skills_handler.handle_instant_kill_fixed_rolled(action)
		"Instant Kill Attacker Rolled":
			players_handler.skills_handler.handle_instant_kill_attacker_rolled(action)
		"Instant Kill Defender Step":
			players_handler.skills_handler.handle_instant_kill_defender_step(action)
		"Instant Kill Defender Rolled":
			players_handler.skills_handler.handle_instant_kill_defender_rolled(action)
			
		# --- Окно прерываний (PRE_ATTACK / ON_ENEMY_NP_CAST) ---
		"Process Interrupt Entry":
			_handle_process_interrupt_entry(action)
		"Interrupt Prompt Answered":
			_handle_interrupt_prompt_answered(action)
			
		_:
			push_error("FSM: No handler for action_name = ", action.action_name)

func host_force_skip() -> void:
	if not multiplayer.is_server() or is_waiting_animation or turns_handler.is_game_over:
		return
		
	if active_input_request != null:
		var req: InputRequest = active_input_request
		var target_peer: int = req.target_char.peer_id
		gui.rpc("add_battle_log_rpc", "[Host] Force-skipped pending input for %s" % req.target_char.servant_name)
		NetworkManager.safe_rpc_to_peer(gui, target_peer, "cancel_current_input_request_from_server")
		
		if req.type == InputRequest.Type.DEFENSE_REACTION:
			active_input_request = null
			_resume_after_input(req, {"reaction": "None"})
			return
		elif req.type == InputRequest.Type.DICE_ROLL:
			active_input_request = null
			_handle_dice_roll_response(req)
			return
		elif req.resume_action_name in ["Interrupt Prompt Answered", "Counter Attack Confirmed", "Presence Concealment Choice", "Dice Reroll Confirmed"]:
			active_input_request = null
			_resume_after_input(req, {"agreed": false})
			return
		elif req.resume_action_name == "Turn Unit Selected":
			active_input_request = null
			var dics: Array = req.payload.get("char_info_dics", [])
			if not dics.is_empty():
				_resume_after_input(req, {"char_info_dic": dics[0]})
			else:
				turns_handler._advance_to_next_player(active_pu_id_turn)
			return
		else:
			active_input_request = null
			var req_line_cells: Array = req.resume_context.get("line_cells", [])
			if not req_line_cells.is_empty():
				field.rpc("rpc_set_line_attack_cells_visual", req_line_cells, false)
			for pending_act in actions_stack:
				if pending_act.action_name == "Phantasm Cleanup":
					players_handler.phantasms_handler.handle_phantasm_cleanup(pending_act)
			actions_stack.clear()
			players_handler.rpc("clear_enemies_highlight_rpc")
			expecting_reaction_from_char_info = active_char_info_turn
			current_state = State.Waiting_for_action
			if active_char_info_turn != null and active_char_info_turn.is_valid() and active_char_info_turn.is_bot():
				bot_controller.schedule_next_turn_action(active_char_info_turn)
			return
			
	if active_char_info_turn != null and active_char_info_turn.is_valid():
		gui.rpc("add_battle_log_rpc", "[Host] Force-ended turn for %s" % active_char_info_turn.servant_name)
		push_actions_in_order([
			GameAction.new(active_char_info_turn, "Unit Turn End"),
			GameAction.new(active_char_info_turn, "Finish Unit Turn")
		])
		resolve_action_stack()

# ==========================================
# ОКНО РЕАКТИВНЫХ ПРЕРЫВАНИЙ (PRE_ATTACK / ON_ENEMY_NP_CAST)
# ==========================================

func consume_interrupt_cancelled(interrupt_id: String) -> bool:
	if interrupt_id != "" and cancelled_interrupt_ids.has(interrupt_id):
		cancelled_interrupt_ids.erase(interrupt_id)
		return true
	return false

func _matches_interrupt_scope(
	unit_ci: CharInfo,
	initiator: CharInfo,
	target_dics: Array,
	scope: String,
	exclude_self: bool
) -> bool:
	if exclude_self and unit_ci.equals(initiator):
		return false
	match scope.to_lower():
		"self":
			for td in target_dics:
				var t_ci: CharInfo = CharInfo.from_dictionary(td)
				if t_ci != null and unit_ci.equals(t_ci):
					return true
			return false
		"ally":
			for td in target_dics:
				var t_ci: CharInfo = CharInfo.from_dictionary(td)
				if t_ci != null and (unit_ci.pu_id in players_handler.teams_handler.get_allies_pu_ids(t_ci.pu_id)):
					return true
			return false
		"enemy":
			return (unit_ci.pu_id in players_handler.teams_handler.get_enemies_pu_ids(initiator.pu_id))
		_:
			return true

func try_open_interrupt_window(
	trigger_name: String,
	initiator: CharInfo,
	target_dics: Array,
	interrupt_id: String,
	resume_action: GameAction
) -> bool:
	if not multiplayer.is_server() or initiator == null or not initiator.is_valid():
		return false
		
	var auto_actions: Array[GameAction] = []
	var interactive_entries: Array[Dictionary] = []
	var init_cell: int = field.get_current_cell_id_for_char_info(initiator)
	var default_scope: String = "Self" if trigger_name == "PRE_ATTACK" else "Enemy"
	
	for unit_ci: CharInfo in players_handler.get_all_char_infos():
		if not unit_ci.is_valid() or unit_ci.get_node().total_dead:
			continue
		var node = unit_ci.get_node()
		var unit_cell: int = field.get_current_cell_id_for_char_info(unit_ci)
		
		# 1. Реактивные баффы / пассивки ("Reactive Interrupt")
		for buff in buffs_handler.get_char_info_buffs(unit_ci):
			if typeof(buff) != TYPE_DICTIONARY or str(buff.get("Name", "")) != "Reactive Interrupt":
				continue
			var b_trig: String = str(buff.get("Interrupt Trigger", ""))
			var trig_ok: bool = (b_trig == trigger_name) or (b_trig == "ON_ANY_NP_CAST" and trigger_name == "ON_ENEMY_NP_CAST")
			if not trig_ok:
				continue
			var scope: String = str(buff.get("Scope", "Any" if b_trig == "ON_ANY_NP_CAST" else default_scope))
			if not _matches_interrupt_scope(unit_ci, initiator, target_dics, scope, bool(buff.get("Exclude Self", false))):
				continue
			if buff.has("Range"):
				var dist: int = field.get_shortest_distance(unit_cell, init_cell)
				if dist < 0 or dist > int(buff["Range"]):
					continue
			if buff.has("Condition") and not ConditionEvaluator.check_condition(buff["Condition"], unit_ci, players_handler, initiator):
				continue
				
			if bool(buff.get("Auto Trigger", false)):
				if buff.has("Effect On Trigger"):
					var effs = buff["Effect On Trigger"]
					var list: Array = effs if typeof(effs) == TYPE_ARRAY else [effs]
					for single_eff in list:
						auto_actions.append(GameAction.new(unit_ci, "Execute Skill Effect", initiator, {
							"single_skill_effect": single_eff.duplicate(true),
							"custom_cast_dics": [initiator.to_dictionary()]
						}))
			else:
				interactive_entries.append({
					"entry_kind": "buff",
					"interrupter_dic": unit_ci.to_dictionary(),
					"initiator_dic": initiator.to_dictionary(),
					"interrupt_id": interrupt_id,
					"display_name": str(buff.get("Display Name", "Reactive Skill")),
					"buff_data": buff.duplicate(true),
					"cancel_action": bool(buff.get("Cancel Triggering Action", false))
				})
				
		# 2. Реактивные Небесные Фантазмы ("Activation Type": "Reactive")
		if node.can_use_phantasm and node.phantasms != null and buffs_handler.char_info_has_active_buff(unit_ci, "NP Seal").is_empty():
			for p_name in node.phantasms.keys():
				var p_data: Dictionary = node.phantasms[p_name]
				if str(p_data.get("Activation Type", "")) != "Reactive":
					continue
				if str(p_data.get("Interrupt Trigger", "")) != trigger_name:
					continue
				var scope: String = str(p_data.get("Scope", default_scope))
				if not _matches_interrupt_scope(unit_ci, initiator, target_dics, scope, true):
					continue
				var best_oc: Dictionary = players_handler.phantasms_handler.get_best_overcharge_for_char_info(unit_ci, p_data.get("Overcharges", {}))
				if not best_oc.get("can_use", false):
					continue
				var cfg: Dictionary = best_oc["config"]
				if cfg.has("Range"):
					var dist: int = field.get_shortest_distance(unit_cell, init_cell)
					if dist < 0 or dist > int(cfg["Range"]):
						continue
				interactive_entries.append({
					"entry_kind": "phantasm",
					"interrupter_dic": unit_ci.to_dictionary(),
					"initiator_dic": initiator.to_dictionary(),
					"interrupt_id": interrupt_id,
					"display_name": "%s (%s)" % [p_name, best_oc["tier_name"]],
					"phantasm_name": p_name,
					"cost_to_pay": int(best_oc["cost_to_pay"]),
					"phantasm_config": cfg,
					"cancel_action": bool(cfg.get("Cancel Triggering Action", false))
				})
				
	if auto_actions.is_empty() and interactive_entries.is_empty():
		return false
		
	var sequence: Array[GameAction] = []
	sequence.append_array(auto_actions)
	for entry in interactive_entries:
		var interrupter_ci: CharInfo = CharInfo.from_dictionary(entry["interrupter_dic"])
		sequence.append(GameAction.new(interrupter_ci, "Process Interrupt Entry", initiator, entry))
	sequence.append(resume_action)
	push_actions_in_order(sequence)
	return true

func _handle_process_interrupt_entry(action: GameAction) -> void:
	var ctx: Dictionary = action.net_data.duplicate(true)
	var interrupt_id: String = str(ctx.get("interrupt_id", ""))
	if cancelled_interrupt_ids.has(interrupt_id):
		return
	var interrupter: CharInfo = CharInfo.from_dictionary(ctx["interrupter_dic"])
	var initiator: CharInfo = CharInfo.from_dictionary(ctx["initiator_dic"])
	if interrupter == null or not interrupter.is_valid() or interrupter.get_node().total_dead:
		return
	if initiator == null or not initiator.is_valid() or initiator.get_node().total_dead:
		return
		
	var cost_suffix: String = ""
	if ctx.get("entry_kind", "") == "phantasm":
		cost_suffix = " (Cost: %d NP)" % int(ctx.get("cost_to_pay", 6))
	request_input(
		interrupter,
		InputRequest.Type.CONFIRM,
		{
			"question": Loc.t("PROMPT_INTERRUPT", {"skill": str(ctx.get("display_name", "Interrupt")), "initiator": initiator.servant_name, "cost": cost_suffix}),
			"agree_text": "BTN_ACTIVATE",
			"disagree_text": "BTN_SKIP"
		},
		"Interrupt Prompt Answered",
		ctx
	)

func _handle_interrupt_prompt_answered(action: GameAction) -> void:
	if not action.net_data.get("input_response", {}).get("agreed", false):
		return
	var ctx: Dictionary = action.net_data.duplicate(true)
	var interrupter: CharInfo = CharInfo.from_dictionary(ctx["interrupter_dic"])
	var initiator: CharInfo = CharInfo.from_dictionary(ctx["initiator_dic"])
	var interrupt_id: String = str(ctx.get("interrupt_id", ""))
	if interrupter == null or not interrupter.is_valid() or interrupter.get_node().total_dead:
		return
		
	var to_push: Array[GameAction] = []
	if ctx.get("entry_kind", "") == "phantasm":
		var cost: int = int(ctx.get("cost_to_pay", 6))
		if int(interrupter.get_node().phantasm_charge) < cost:
			return
		buffs_handler.charge_np_for_char_info(interrupter, -cost, "phantasm")
		var cfg: Dictionary = ctx.get("phantasm_config", {})
		gui.rpc("add_battle_log_rpc", "%s activated reactive NP: %s!" % [interrupter.servant_name, str(ctx.get("display_name", ""))])
		gui.rpc("show_info_label_with_text_rpc", Loc.t("MSG_INTERCEPT", {"interrupter": interrupter.servant_name, "skill": str(ctx.get("display_name", ""))}))
		for key in ["Effect Before Attack", "Effect", "effect_after_attack"]:
			if not cfg.has(key):
				continue
			var raw = cfg[key]
			var list: Array = raw if typeof(raw) == TYPE_ARRAY else [raw]
			for single_eff in list:
				to_push.append(GameAction.new(interrupter, "Execute Skill Effect", initiator, {
					"single_skill_effect": single_eff.duplicate(true),
					"custom_cast_dics": [initiator.to_dictionary()]
				}))
		if int(cfg.get("Damage", 0)) > 0 and initiator.is_valid() and not initiator.get_node().total_dead:
			to_push.append(GameAction.new(interrupter, "Execute Attack", initiator, {
				"attacker_char_dic": interrupter.to_dictionary(),
				"defender_char_dic": initiator.to_dictionary(),
				"damage_type": Globals.DAMAGE_TYPE.PHANTASM,
				"consume_action_point": false,
				"is_counter_attack": true,
				"is_parry_retry": false,
				"pre_attack_checked": true,
				"parry_left": 0,
				"phantasm_config": cfg.duplicate(true),
				"attacker_dices": {}
			}))
	else:
		var b_data: Dictionary = ctx.get("buff_data", {})
		if b_data.has("Uses"):
			buffs_handler.reduce_buff_param_by_name(interrupter, "Reactive Interrupt", "Uses", true)
		gui.rpc("add_battle_log_rpc", "%s activated reactive skill: %s!" % [interrupter.servant_name, str(ctx.get("display_name", ""))])
		if b_data.has("Effect On Trigger"):
			var raw = b_data["Effect On Trigger"]
			var list: Array = raw if typeof(raw) == TYPE_ARRAY else [raw]
			for single_eff in list:
				to_push.append(GameAction.new(interrupter, "Execute Skill Effect", initiator, {
					"single_skill_effect": single_eff.duplicate(true),
					"custom_cast_dics": [initiator.to_dictionary()]
				}))
				
	if bool(ctx.get("cancel_action", false)) and interrupt_id != "":
		cancelled_interrupt_ids[interrupt_id] = true
		gui.rpc("add_battle_log_rpc", "%s cancelled %s's action!" % [interrupter.servant_name, initiator.servant_name])
		
	if not to_push.is_empty():
		push_actions_in_order(to_push)

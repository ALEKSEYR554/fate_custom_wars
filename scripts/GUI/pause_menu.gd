extends Control

signal teams_requested
signal log_requested
signal skip_turn_requested
signal surrender_requested
signal return_to_menu_requested
signal language_changed

@onready var menu_panel: PanelContainer = %MenuPanel
@onready var settings_overlay: Control = %SettingsOverlay
@onready var confirm_panel: PanelContainer = %ConfirmPanel
@onready var confirm_label: Label = %ConfirmLabel
@onready var confirm_yes_button: Button = %ConfirmYesButton
@onready var confirm_no_button: Button = %ConfirmNoButton

@onready var resume_button: Button = %ResumeButton
@onready var settings_button: Button = %SettingsButton
@onready var teams_button: Button = %TeamsButton
@onready var log_button: Button = %LogButton
@onready var host_separator: HSeparator = %HostSeparator
@onready var skip_turn_button: Button = %SkipTurnButton
@onready var surrender_button: Button = %SurrenderButton
@onready var return_menu_button: Button = %ReturnMenuButton
@onready var quit_button: Button = %QuitButton

var _players_handler: Node3D = null
var _pending_confirm_action: String = ""

func _ready() -> void:
	visible = false
	settings_overlay.set_show_back_button(true)
	settings_overlay.close_requested.connect(_close_settings)
	settings_overlay.language_option_button.item_selected.connect(func(_idx): language_changed.emit())

	resume_button.pressed.connect(close_menu)
	settings_button.pressed.connect(_open_settings)
	teams_button.pressed.connect(func():
		close_menu()
		teams_requested.emit()
	)
	log_button.pressed.connect(func():
		close_menu()
		log_requested.emit()
	)
	skip_turn_button.pressed.connect(func():
		close_menu()
		skip_turn_requested.emit()
	)
	surrender_button.pressed.connect(func(): _ask_confirm("surrender", "PAUSE_SURRENDER_CONFIRM"))
	return_menu_button.pressed.connect(func():
		if Globals.is_game_over:
			close_menu()
			return_to_menu_requested.emit()
		else:
			_ask_confirm("return_menu", "UI_RETURN_MENU_CONFIRM")
	)
	quit_button.pressed.connect(func(): _ask_confirm("quit", "PAUSE_QUIT_CONFIRM"))

	confirm_yes_button.pressed.connect(_on_confirm_yes)
	confirm_no_button.pressed.connect(_close_confirm)

func setup(players_handler_node: Node3D) -> void:
	_players_handler = players_handler_node

func open_menu() -> void:
	visible = true
	menu_panel.visible = true
	settings_overlay.visible = false
	confirm_panel.visible = false
	_pending_confirm_action = ""
	_refresh_buttons()

func close_menu() -> void:
	visible = false
	settings_overlay.visible = false
	confirm_panel.visible = false
	_pending_confirm_action = ""

## Возвращает true, если Esc был обработан внутри меню паузы
func handle_escape() -> bool:
	if not visible:
		return false
	if confirm_panel.visible:
		_close_confirm()
	elif settings_overlay.visible:
		_close_settings()
	else:
		close_menu()
	return true

func _refresh_buttons() -> void:
	var is_host: bool = multiplayer.has_multiplayer_peer() and multiplayer.is_server()
	var can_skip: bool = is_host and Globals.is_game_started and not Globals.is_game_over
	host_separator.visible = can_skip
	skip_turn_button.visible = can_skip

	var already_dead: bool = true
	if is_instance_valid(_players_handler) and Globals.is_game_started:
		already_dead = _players_handler.check_if_all_pu_id_units_dead(Globals.self_pu_id)
	surrender_button.disabled = (not Globals.is_game_started) or Globals.is_game_over or already_dead

func _open_settings() -> void:
	menu_panel.visible = false
	settings_overlay.refresh_ui()
	settings_overlay.visible = true

func _close_settings() -> void:
	settings_overlay.visible = false
	menu_panel.visible = true
	_refresh_buttons()

func _ask_confirm(action_id: String, msg_key: String) -> void:
	_pending_confirm_action = action_id
	confirm_label.text = Loc.resolve(msg_key)
	menu_panel.visible = false
	confirm_panel.visible = true

func _close_confirm() -> void:
	_pending_confirm_action = ""
	confirm_panel.visible = false
	menu_panel.visible = true

func _on_confirm_yes() -> void:
	var act: String = _pending_confirm_action
	close_menu()
	match act:
		"surrender":
			surrender_requested.emit()
		"return_menu":
			return_to_menu_requested.emit()
		"quit":
			get_tree().quit()
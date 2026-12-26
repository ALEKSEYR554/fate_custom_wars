extends PanelContainer

signal choice_confirmed(choice_id: String)
signal cancel_requested

@onready var header_label: Label = %ChoiceHeaderLabel
@onready var close_button: Button = %CloseButton
@onready var tab_container: TabContainer = %ChoiceTabContainer
@onready var cost_label: Label = %CostLabel
@onready var cancel_button: Button = %CancelButton
@onready var use_button: Button = %UseButton

var _players_handler: Node3D = null
var _last_payload: Dictionary = {}
var _allow_cancel: bool = false

func _ready() -> void:
	visible = false
	close_button.pressed.connect(func(): cancel_requested.emit())
	cancel_button.pressed.connect(func(): cancel_requested.emit())
	use_button.pressed.connect(_on_use_pressed)
	tab_container.tab_changed.connect(_on_tab_changed)

func setup(players_handler_node: Node3D) -> void:
	_players_handler = players_handler_node

func open_with_payload(payload: Dictionary, allow_cancel: bool) -> void:
	_last_payload = payload.duplicate(true)
	_allow_cancel = allow_cancel
	_rebuild_from_payload(0)
	visible = true

func refresh_language() -> void:
	if not visible or _last_payload.is_empty():
		return
	var saved_tab: int = maxi(0, tab_container.current_tab)
	_rebuild_from_payload(saved_tab)

func _rebuild_from_payload(target_tab: int) -> void:
	header_label.text = _resolve_header_title(_last_payload)
	cancel_button.text = Loc.resolve("Cancel")
	use_button.text = Loc.resolve("USE")
	close_button.visible = _allow_cancel
	cancel_button.visible = _allow_cancel

	for child in tab_container.get_children():
		tab_container.remove_child(child)
		child.queue_free()

	var summary_prefix: String = ""
	if bool(_last_payload.get("prepend_teams_summary", false)) and is_instance_valid(_players_handler):
		summary_prefix = _players_handler.teams_handler._format_relations_summary(Globals.self_pu_id) + "\n\n"

	var choices: Array = _last_payload.get("choices", [])
	for i in range(choices.size()):
		var choice: Dictionary = choices[i]
		var title_str: String = Loc.resolve(choice.get("title", "Option"))
		var desc_edit := TextEdit.new()
		desc_edit.name = "choice_tab_%d" % i
		desc_edit.editable = false
		desc_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		desc_edit.text = summary_prefix + Loc.resolve(choice.get("description", ""))
		desc_edit.set_meta("choice_id", str(choice.get("id", title_str)))
		desc_edit.set_meta("cost_text", Loc.resolve(choice.get("cost_text", "")))
		desc_edit.set_meta("can_use", bool(choice.get("can_use", true)))
		tab_container.add_child(desc_edit)
		tab_container.set_tab_title(tab_container.get_tab_count() - 1, title_str)

	if tab_container.get_child_count() > 0:
		var clamped_tab: int = clampi(target_tab, 0, tab_container.get_tab_count() - 1)
		tab_container.current_tab = clamped_tab
		_on_tab_changed(clamped_tab)
	else:
		cost_label.text = ""
		use_button.disabled = true

func _resolve_header_title(payload: Dictionary) -> String:
	if payload.has("title") and str(payload["title"]) != "":
		return Loc.resolve(payload["title"])
	match str(payload.get("menu_id", "")):
		"phantasm": return Loc.resolve("Phantasm")
		"command_spells": return Loc.resolve("HUD_CS_SHORT")
		"teams": return Loc.resolve("Teams")
		"weapon_change": return Loc.resolve("Skill")
		"items": return Loc.resolve("Items")
		_: return Loc.resolve("Choose")

func _on_tab_changed(tab: int) -> void:
	if tab < 0 or tab >= tab_container.get_child_count():
		return
	var tab_node: Control = tab_container.get_tab_control(tab)
	if tab_node == null:
		return
	cost_label.text = str(tab_node.get_meta("cost_text", ""))
	use_button.disabled = not bool(tab_node.get_meta("can_use", true))

func _on_use_pressed() -> void:
	var current_tab_node: Control = tab_container.get_current_tab_control()
	var choice_id: String = str(current_tab_node.get_meta("choice_id", "")) if current_tab_node != null else ""
	visible = false
	choice_confirmed.emit(choice_id)

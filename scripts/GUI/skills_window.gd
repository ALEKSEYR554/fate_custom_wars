extends PanelContainer

signal use_skill_requested(skill_id: int, class_skill_id: int)
signal close_requested

@onready var header_label: Label = %SkillsHeaderLabel
@onready var close_button: Button = %CloseButton
@onready var skills_tab_container: TabContainer = %skills_TabContainer
@onready var first_skill_text_edit: TextEdit = %first_skill_TextEdit
@onready var second_skill_text_edit: TextEdit = %second_skill_TextEdit
@onready var third_skill_text_edit: TextEdit = %third_skill_TextEdit
@onready var class_skills_tab_container: TabContainer = %class_skills_TabContainer
@onready var skill_cooldown_label: Label = %skill_cooldown_Label
@onready var use_skill_button: Button = %use_skill_Button

var _gui: CanvasLayer = null
var _players_handler: Node3D = null
var _current_char_info: CharInfo = null

func _ready() -> void:
	close_button.pressed.connect(func(): close_requested.emit())
	use_skill_button.pressed.connect(_on_use_skill_pressed)
	skills_tab_container.tab_changed.connect(_on_tab_changed)
	class_skills_tab_container.tab_changed.connect(_on_tab_changed)

func setup(gui_node: CanvasLayer, players_handler_node: Node3D) -> void:
	_gui = gui_node
	_players_handler = players_handler_node

func refresh_for_char_info(char_info: CharInfo) -> void:
	_current_char_info = char_info
	header_label.text = Loc.resolve("Skills")
	use_skill_button.text = Loc.resolve("USE SKILL")
	skills_tab_container.set_tab_title(0, Loc.resolve("First Skill"))
	skills_tab_container.set_tab_title(1, Loc.resolve("Second Skill"))
	skills_tab_container.set_tab_title(2, Loc.resolve("Third Skill"))
	skills_tab_container.set_tab_title(3, Loc.resolve("Class Skills"))

	for child in class_skills_tab_container.get_children():
		class_skills_tab_container.remove_child(child)
		child.queue_free()

	if char_info == null or not char_info.is_valid():
		first_skill_text_edit.text = ""
		second_skill_text_edit.text = ""
		third_skill_text_edit.text = ""
		skills_tab_container.set_tab_hidden(3, true)
		_update_cooldown_ui()
		return

	var servant_skills: Dictionary = char_info.get_node().skills
	if servant_skills == null:
		servant_skills = {}

	first_skill_text_edit.text = _get_desc(servant_skills.get("First Skill"))
	second_skill_text_edit.text = _get_desc(servant_skills.get("Second Skill"))
	third_skill_text_edit.text = _get_desc(servant_skills.get("Third Skill"))

	var cct: int = 1
	for i in range(1, 100):
		var class_skill_name: String = "Class Skill " + str(i)
		if not servant_skills.has(class_skill_name):
			break
		var t_edit := TextEdit.new()
		t_edit.editable = false
		t_edit.name = "Class skill " + str(cct)
		t_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		t_edit.text = _get_desc(servant_skills[class_skill_name])
		class_skills_tab_container.add_child(t_edit)
		cct += 1

	var has_class_skills: bool = (class_skills_tab_container.get_child_count() > 0)
	skills_tab_container.set_tab_hidden(3, not has_class_skills)
	if not has_class_skills and skills_tab_container.current_tab == 3:
		skills_tab_container.current_tab = 0

	_update_cooldown_ui()

func _get_desc(item) -> String:
	if is_instance_valid(_gui):
		return _gui.get_item_description(item)
	return ""

func _on_tab_changed(_tab: int) -> void:
	_update_cooldown_ui()

func _update_cooldown_ui() -> void:
	if _current_char_info == null or not _current_char_info.is_valid():
		use_skill_button.disabled = true
		skill_cooldown_label.text = Loc.resolve(Loc.t("UI_COOLDOWN", {"cooldown": "-"}))
		return

	var node = _current_char_info.get_node()
	var skill_id: int = skills_tab_container.current_tab
	var class_skill_id: int = (class_skills_tab_container.current_tab + 1) if skill_id == 3 else 0
	var skill_name: String = ""
	match skill_id:
		0: skill_name = "First Skill"
		1: skill_name = "Second Skill"
		2: skill_name = "Third Skill"
		3: skill_name = "Class Skill " + str(class_skill_id)

	var skill_info: Dictionary = node.skills.get(skill_name, {}) if node.skills != null else {}
	var cd_idx: int = (2 + class_skill_id) if skill_id == 3 else skill_id
	if skill_info.is_empty() or cd_idx < 0 or cd_idx >= node.skill_cooldowns.size():
		use_skill_button.disabled = true
		skill_cooldown_label.text = Loc.resolve(Loc.t("UI_COOLDOWN", {"cooldown": "-"}))
		return

	var cd = node.skill_cooldowns[cd_idx]
	var cd_str: String = Loc.resolve("UI_COOLDOWN_USED") if is_nan(cd) else str(cd)
	skill_cooldown_label.text = Loc.resolve(Loc.t("UI_COOLDOWN", {"cooldown": cd_str}))

	var free_unequip: bool = (skill_info.get("Type", "") == "Weapon Change" and skill_info.get("free_unequip", false))
	var needs_ap: bool = skill_info.get("Consume Action", true)
	var ap_ok: bool = (not needs_ap) or (Globals.self_action_points >= 1)
	var cd_ok: bool = free_unequip or (not is_nan(cd) and cd <= 0)
	var is_immob: bool = is_instance_valid(_players_handler) and (_players_handler.buffs_handler.get_immobilizing_buff_reason(_current_char_info) != "")
	var summon_skill_ok: bool = (not node.summon_check) or (int(node.game_stats.get("skill_used_this_turn", 0)) < 1)
	use_skill_button.disabled = (not Globals.is_my_turn) or is_immob or (not node.skills_enabled) or (not ap_ok) or (not cd_ok) or (not summon_skill_ok)

func _on_use_skill_pressed() -> void:
	var skill_id: int = skills_tab_container.current_tab
	var class_skill_id: int = (class_skills_tab_container.current_tab + 1) if skill_id == 3 else 0
	if skill_id >= 4:
		push_error("wrong skill id = ", skill_id)
		return
	use_skill_requested.emit(skill_id, class_skill_id)

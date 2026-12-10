extends Control

@onready var creator_tab_container: TabContainer = %creator_TabContainer
@onready var existing_servants_option: OptionButton = %existing_servants_OptionButton
@onready var folder_name_edit: LineEdit = %folder_name_LineEdit
@onready var status_footer_label: Label = %status_footer_Label
@onready var http_request: HTTPRequest = %http_request

# Вкладка 1: Atlas Academy
@onready var region_option: OptionButton = %region_OptionButton
@onready var atlas_query_edit: LineEdit = %atlas_query_LineEdit
@onready var atlas_results_list: ItemList = %atlas_results_ItemList
@onready var atlas_import_btn: Button = %atlas_import_selected_Button
@onready var atlas_status_label: Label = %atlas_status_Label
@onready var atlas_notes_edit: TextEdit = %atlas_notes_TextEdit

# Вкладка 2: Профиль и статы
@onready var class_option: OptionButton = %class_OptionButton
@onready var attribute_option: OptionButton = %attribute_OptionButton
@onready var gender_option: OptionButton = %gender_OptionButton
@onready var ideology_1_option: OptionButton = %ideology_1_OptionButton
@onready var ideology_2_option: OptionButton = %ideology_2_OptionButton
@onready var can_magic_checkbox: CheckBox = %can_magic_CheckBox
@onready var str_option: OptionButton = %str_OptionButton
@onready var end_option: OptionButton = %end_OptionButton
@onready var agi_option: OptionButton = %agi_OptionButton
@onready var mag_option: OptionButton = %mag_OptionButton
@onready var lck_option: OptionButton = %lck_OptionButton
@onready var resolved_preview_label: Label = %resolved_preview_Label
@onready var traits_edit: LineEdit = %traits_LineEdit

# Вкладка 3: Навыки и баффы
@onready var skill_slot_option: OptionButton = %skill_slot_OptionButton
@onready var skill_rank_edit: LineEdit = %skill_rank_LineEdit
@onready var skill_cd_spin: SpinBox = %skill_cd_SpinBox
@onready var skill_once_check: CheckBox = %skill_once_CheckBox
@onready var skill_consume_ap_check: CheckBox = %skill_consume_ap_CheckBox
@onready var skill_desc_ru_edit: TextEdit = %skill_desc_ru_TextEdit
@onready var skill_desc_en_edit: TextEdit = %skill_desc_en_TextEdit
@onready var buff_name_option: OptionButton = %buff_name_OptionButton
@onready var buff_cast_option: OptionButton = %buff_cast_OptionButton
@onready var buff_power_spin: SpinBox = %buff_power_SpinBox
@onready var buff_duration_spin: SpinBox = %buff_duration_SpinBox
@onready var buff_extra_edit: LineEdit = %buff_extra_LineEdit
@onready var buff_cond_option: OptionButton = %buff_cond_OptionButton
@onready var skill_buffs_list: ItemList = %skill_buffs_ItemList

# Вкладка 4: Небесные Фантазмы
@onready var np_select_option: OptionButton = %np_select_OptionButton
@onready var np_name_edit: LineEdit = %np_name_LineEdit
@onready var np_type_option: OptionButton = %np_type_OptionButton
@onready var np_range_spin: SpinBox = %np_range_SpinBox
@onready var np_dmg_def_spin: SpinBox = %np_dmg_def_SpinBox
@onready var np_dmg_oc_spin: SpinBox = %np_dmg_oc_SpinBox
@onready var np_cost_def_spin: SpinBox = %np_cost_def_SpinBox
@onready var np_ig_def_check: CheckBox = %np_ig_def_CheckBox
@onready var np_ig_buffs_check: CheckBox = %np_ig_buffs_CheckBox
@onready var np_ig_inv_check: CheckBox = %np_ig_inv_CheckBox
@onready var np_ig_ap_check: CheckBox = %np_ig_ap_CheckBox
@onready var np_ig_evade_check: CheckBox = %np_ig_evade_CheckBox
@onready var np_desc_ru_edit: TextEdit = %np_desc_ru_TextEdit
@onready var np_desc_en_edit: TextEdit = %np_desc_en_TextEdit
@onready var np_effects_list: ItemList = %np_effects_ItemList
@onready var np_add_field_edit: LineEdit = %np_add_field_LineEdit

# Вкладка 5: Спрайты (1024px) и код
@onready var sprite_stats_label: Label = %sprite_stats_Label
@onready var generate_1024_btn: Button = %generate_1024_Button
@onready var sprite_tools_progress: ProgressBar = %sprite_tools_ProgressBar
@onready var sprite_tools_log: TextEdit = %sprite_tools_log_TextEdit
@onready var gdscript_preview_edit: TextEdit = %gdscript_preview_TextEdit

const ATTRIBUTES: Array[String] = ["Human", "Earth", "Sky", "Star", "Beast"]
const GENDERS: Array[String] = ["Female", "Male", "Unknown"]
const IDEOLOGY_1: Array[String] = ["Lawful", "Neutral", "Chaotic", "Balanced"]
const IDEOLOGY_2: Array[String] = ["Good", "Neutral", "Evil", "Balanced", "Summer", "Madness"]
const CAST_OPTIONS: Array[String] = [
	"Self", "Single Allie", "All Allies", "All Allies Except Self",
	"Single Enemie", "Single Enemie In Range", "All Enemies", "All Enemies In Range", "Everyone"
]
const NP_ATTACK_TYPES: Array[String] = [
	"Single In Range", "All Enemies In Range", "All Field Enemies", "Line", "Dash", "Bomb", "Buff Granting"
]

const COND_OPTIONS: Array[String] = [
	"No Condition",
	"Field == extra",
	"Time == Night",
	"Time == Day",
	"Trigger: On Attack -> Enemy",
	"Trigger: On Attack -> Self",
	"Trigger: On Damage -> Self"
]

var current_model: Dictionary = {
	"folder_name": "custom_servant",
	"default_stats": {},
	"passive_skills": [],
	"skills": {},
	"phantasms": {},
	"translation": {"ru": {}, "en": {}}
}

var _atlas_search_results: Array = []
var _http_mode: String = ""
var _suppress_ui_sync: bool = false
var _skill_buff_refs: Array[Dictionary] = []
var _sub_skill_queue: Array[int] = []

func _ready() -> void:
	http_request.request_completed.connect(_on_http_request_completed)
	_init_dropdowns()
	_connect_live_signals()
	refresh_tab_titles()
	refresh_existing_servants()
	refresh_sprite_stats()
	_sync_model_from_ui()

func refresh_tab_titles() -> void:
	creator_tab_container.set_tab_title(0, Loc.resolve("CREATOR_TAB_ATLAS"))
	creator_tab_container.set_tab_title(1, Loc.resolve("CREATOR_TAB_PROFILE"))
	creator_tab_container.set_tab_title(2, Loc.resolve("CREATOR_TAB_SKILLS"))
	creator_tab_container.set_tab_title(3, Loc.resolve("CREATOR_TAB_NP"))
	creator_tab_container.set_tab_title(4, Loc.resolve("CREATOR_TAB_SPRITES"))

func _init_dropdowns() -> void:
	region_option.clear()
	region_option.add_item("NA")
	region_option.add_item("JP")
	
	_fill_option(class_option, Globals.CLASS_NAMES)
	_fill_option(attribute_option, ATTRIBUTES)
	_fill_option(gender_option, GENDERS)
	_fill_option(ideology_1_option, IDEOLOGY_1)
	_fill_option(ideology_2_option, IDEOLOGY_2)
	for opt in [str_option, end_option, agi_option, mag_option, lck_option]:
		_fill_option(opt, Globals.RANKS)
		_select_option_text(opt, "C")
		
	var buff_names: Array[String] = []
	for k in BuffDatabase.TYPES.keys():
		buff_names.append(str(k))
	buff_names.append("Field Change")
	buff_names.sort()
	_fill_option(buff_name_option, buff_names)
	_select_option_text(buff_name_option, "ATK Up")
	_fill_option(buff_cast_option, CAST_OPTIONS)
	_fill_option(buff_cond_option, COND_OPTIONS)
	_fill_option(np_type_option, NP_ATTACK_TYPES)

func _fill_option(opt: OptionButton, items: Array[String]) -> void:
	opt.clear()
	for it in items:
		opt.add_item(it)

func _select_option_text(opt: OptionButton, target: String) -> void:
	for i in range(opt.item_count):
		if opt.get_item_text(i).to_lower() == target.to_lower():
			opt.select(i)
			return

func _connect_live_signals() -> void:
	for opt in [class_option, attribute_option, gender_option, ideology_1_option, ideology_2_option, str_option, end_option, agi_option, mag_option, lck_option]:
		opt.item_selected.connect(func(_idx): _sync_model_from_ui())
	can_magic_checkbox.toggled.connect(func(_on): _sync_model_from_ui())
	traits_edit.text_changed.connect(func(_t): _sync_model_from_ui())
	folder_name_edit.text_changed.connect(func(_t): _sync_model_from_ui())
	
	# Живое сохранение полей навыка
	skill_rank_edit.text_changed.connect(func(_t): _save_current_skill_fields())
	skill_cd_spin.value_changed.connect(func(_v): _save_current_skill_fields())
	skill_once_check.toggled.connect(func(_on): _save_current_skill_fields())
	skill_consume_ap_check.toggled.connect(func(_on): _save_current_skill_fields())
	skill_desc_ru_edit.text_changed.connect(_save_current_skill_fields)
	skill_desc_en_edit.text_changed.connect(_save_current_skill_fields)
	
	# Живое сохранение полей НФ
	np_type_option.item_selected.connect(func(_i): _save_current_np_fields())
	np_range_spin.value_changed.connect(func(_v): _save_current_np_fields())
	np_dmg_def_spin.value_changed.connect(func(_v): _save_current_np_fields())
	np_dmg_oc_spin.value_changed.connect(func(_v): _save_current_np_fields())
	np_cost_def_spin.value_changed.connect(func(_v): _save_current_np_fields())
	for cb in [np_ig_def_check, np_ig_buffs_check, np_ig_inv_check, np_ig_ap_check, np_ig_evade_check]:
		cb.toggled.connect(func(_on): _save_current_np_fields())
	np_desc_ru_edit.text_changed.connect(_save_current_np_fields)
	np_desc_en_edit.text_changed.connect(_save_current_np_fields)
	
	np_name_edit.text_submitted.connect(_on_np_name_submitted)

func refresh_existing_servants() -> void:
	existing_servants_option.clear()
	for folder in Globals.get_all_servants_subfolders_name():
		if not str(folder).contains("/"):
			existing_servants_option.add_item(str(folder))

func refresh_sprite_stats() -> void:
	sprite_stats_label.text = Loc.resolve(Loc.t("CREATOR_SPRITE_STATS", {
		"count": Globals.total_sprites_count,
		"mb_full": int(round(Globals.estimated_sprites_ram_mb)),
		"mb_small": int(round(Globals.estimated_compressed_ram_mb))
	}))

# ==========================================
# ЗАГРУЗКА / СОХРАНЕНИЕ СЛУГИ (.gd)
# ==========================================

func _on_load_existing_button_pressed() -> void:
	if existing_servants_option.selected < 0:
		return
	var folder: String = existing_servants_option.get_item_text(existing_servants_option.selected)
	var rel_script: String = "%s/%s.gd" % [folder, folder.get_file()]
	var full_path: String = Globals.servants_folder + rel_script
	var disk_path: String = ProjectSettings.globalize_path(full_path) if full_path.begins_with("res://") else full_path
	if not FileAccess.file_exists(disk_path):
		status_footer_label.text = "Script not found: " + disk_path
		return
	var src: String = FileAccess.get_file_as_string(disk_path)
	var compiled := GDScript.new()
	compiled.set_source_code(src)
	if compiled.reload() != OK:
		status_footer_label.text = "Failed to parse script: " + rel_script
		return
	var inst = compiled.new()
	var const_map: Dictionary = compiled.get_script_constant_map()
	var ds: Dictionary = const_map["default_stats"].duplicate(true) if const_map.has("default_stats") else (inst.default_stats.duplicate(true) if "default_stats" in inst and inst.default_stats != null else {})
	current_model = {
		"folder_name": folder,
		"default_stats": ds,
		"passive_skills": inst.passive_skills.duplicate(true) if "passive_skills" in inst and inst.passive_skills != null else [],
		"skills": inst.skills.duplicate(true) if "skills" in inst and inst.skills != null else {},
		"phantasms": inst.phantasms.duplicate(true) if "phantasms" in inst and inst.phantasms != null else {},
		"translation": inst.translation.duplicate(true) if "translation" in inst and inst.translation != null else {"ru": {}, "en": {}}
	}
	if inst is Object and not (inst is RefCounted):
		inst.free()
	_apply_model_to_ui()
	creator_tab_container.current_tab = 1
	status_footer_label.text = "Loaded: " + folder

func _apply_model_to_ui() -> void:
	_suppress_ui_sync = true
	folder_name_edit.text = str(current_model.get("folder_name", "custom_servant"))
	var ds: Dictionary = ServantStatsResolver.resolve_stats(current_model.get("default_stats", {}))
	_select_option_text(class_option, str(ds.get("servant_class", "Saber")))
	_select_option_text(attribute_option, str(ds.get("attribute", "Human")))
	_select_option_text(gender_option, str(ds.get("gender", "Unknown")))
	var ideo: Array = ds.get("ideology", ["Neutral", "Neutral"])
	if ideo.size() >= 1: _select_option_text(ideology_1_option, str(ideo[0]))
	if ideo.size() >= 2: _select_option_text(ideology_2_option, str(ideo[1]))
	can_magic_checkbox.button_pressed = bool(ds.get("can_magic_attack", false))
	_select_option_text(str_option, str(ds.get("strength", "C")))
	_select_option_text(end_option, str(ds.get("endurance", "C")))
	_select_option_text(agi_option, str(ds.get("agility", "C")))
	_select_option_text(lck_option, str(ds.get("luck", "C")))
	var mag_rank: String = str(ds.get("magic", {}).get("Rank", "C")) if typeof(ds.get("magic", {})) == TYPE_DICTIONARY else str(ds.get("magic", "C"))
	_select_option_text(mag_option, mag_rank)
	
	var t_strs: Array[String] = []
	for t in ds.get("traits", []):
		t_strs.append(str(t))
	traits_edit.text = ", ".join(t_strs)
	_suppress_ui_sync = false
	
	_refresh_skills_tab()
	_refresh_phantasms_tab()
	_sync_model_from_ui()

func _sync_model_from_ui() -> void:
	if _suppress_ui_sync:
		return
	current_model["folder_name"] = folder_name_edit.text.strip_edges()
	var traits_out: Array[String] = []
	for part in traits_edit.text.split(","):
		var clean: String = part.strip_edges()
		if clean != "":
			traits_out.append(clean)
			
	var raw_stats: Dictionary = {
		"servant_class": class_option.get_item_text(class_option.selected),
		"attribute": attribute_option.get_item_text(attribute_option.selected),
		"gender": gender_option.get_item_text(gender_option.selected),
		"ideology": [
			ideology_1_option.get_item_text(ideology_1_option.selected),
			ideology_2_option.get_item_text(ideology_2_option.selected)
		],
		"strength": str_option.get_item_text(str_option.selected),
		"endurance": end_option.get_item_text(end_option.selected),
		"agility": agi_option.get_item_text(agi_option.selected),
		"luck": lck_option.get_item_text(lck_option.selected),
		"can_magic_attack": can_magic_checkbox.button_pressed,
		"magic": {"Rank": mag_option.get_item_text(mag_option.selected)},
		"traits": traits_out
	}
	var resolved: Dictionary = ServantStatsResolver.resolve_stats(raw_stats)
	current_model["default_stats"] = raw_stats
	resolved_preview_label.text = "Resolved -> HP: %d | ATK: %d | Range: %d | Magic Pow: %d / Res: %d" % [
		int(resolved["hp"]), int(resolved["attack_power"]), int(resolved["attack_range"]),
		int(resolved["magic"]["Power"]), int(resolved["magic"]["Resistance"])
	]
	_refresh_gdscript_preview()

func _refresh_gdscript_preview() -> void:
	gdscript_preview_edit.text = AtlasAcademyImporter.serialize_servant_to_gdscript(current_model)

func _on_save_servant_button_pressed() -> void:
	_sync_model_from_ui()
	var folder: String = str(current_model.get("folder_name", "")).strip_edges()
	if folder == "" or folder.contains("/") or folder.contains(".."):
		status_footer_label.text = "Invalid folder name!"
		return
	var base_dir: String = ProjectSettings.globalize_path(Globals.servants_folder) if Globals.servants_folder.begins_with("res://") else Globals.servants_folder
	var target_dir: String = base_dir + folder
	DirAccess.make_dir_recursive_absolute(target_dir)
	var file_path: String = target_dir + "/" + folder + ".gd"
	var f := FileAccess.open(file_path, FileAccess.WRITE)
	if f == null:
		status_footer_label.text = "Failed to write file: " + file_path
		return
	f.store_string(AtlasAcademyImporter.serialize_servant_to_gdscript(current_model))
	f.close()
	Globals.preload_all_servant_sprites()
	refresh_existing_servants()
	status_footer_label.text = "Saved: %s (add sprite_stage_1.png manually into this folder)" % file_path

# ==========================================
# ВКЛАДКА 3: РЕДАКТОР НАВЫКОВ И БАФФОВ
# ==========================================

func _ensure_translation_dicts() -> void:
	if not current_model.has("translation") or typeof(current_model["translation"]) != TYPE_DICTIONARY:
		current_model["translation"] = {"ru": {}, "en": {}}
	if not current_model["translation"].has("ru"):
		current_model["translation"]["ru"] = {}
	if not current_model["translation"].has("en"):
		current_model["translation"]["en"] = {}

func _refresh_skills_tab() -> void:
	var sk_dict: Dictionary = current_model.get("skills", {})
	for req_slot in ["First Skill", "Second Skill", "Third Skill"]:
		if not sk_dict.has(req_slot):
			sk_dict[req_slot] = {"Type": "Buff Granting", "Rank": "C", "Cooldown": 7, "Description ID": req_slot, "Effect": []}
	current_model["skills"] = sk_dict
	
	var prev_key: String = skill_slot_option.get_item_text(skill_slot_option.selected) if skill_slot_option.selected >= 0 else "First Skill"
	skill_slot_option.clear()
	var ordered: Array[String] = ["First Skill", "Second Skill", "Third Skill"]
	for k in sk_dict.keys():
		if not (str(k) in ordered):
			ordered.append(str(k))
	for k in ordered:
		skill_slot_option.add_item(k)
	_select_option_text(skill_slot_option, prev_key)
	_load_selected_skill_into_ui()

func _get_current_skill_key() -> String:
	return skill_slot_option.get_item_text(max(0, skill_slot_option.selected))

func _on_skill_slot_selected(_index: int) -> void:
	_load_selected_skill_into_ui()

func _on_add_class_skill_button_pressed() -> void:
	var sk_dict: Dictionary = current_model.get("skills", {})
	var idx: int = 1
	while sk_dict.has("Class Skill %d" % idx):
		idx += 1
	var key: String = "Class Skill %d" % idx
	sk_dict[key] = {"Type": "Buff Granting", "Rank": "B", "Cooldown": 8, "Description ID": key, "Effect": []}
	_refresh_skills_tab()
	_select_option_text(skill_slot_option, key)
	_load_selected_skill_into_ui()
	_refresh_gdscript_preview()

func _load_selected_skill_into_ui() -> void:
	_suppress_ui_sync = true
	_ensure_translation_dicts()
	var key: String = _get_current_skill_key()
	var sk: Dictionary = current_model["skills"].get(key, {})
	skill_rank_edit.text = str(sk.get("Rank", "C"))
	var cd = sk.get("Cooldown", 7)
	skill_once_check.button_pressed = (typeof(cd) == TYPE_FLOAT and is_nan(cd))
	skill_cd_spin.value = 0.0 if skill_once_check.button_pressed else float(cd)
	skill_consume_ap_check.button_pressed = bool(sk.get("Consume Action", true))
	var desc_id: String = str(sk.get("Description ID", key))
	skill_desc_ru_edit.text = str(current_model["translation"]["ru"].get(desc_id, ""))
	skill_desc_en_edit.text = str(current_model["translation"]["en"].get(desc_id, ""))
	_suppress_ui_sync = false
	_refresh_skill_buffs_list()

func _save_current_skill_fields() -> void:
	if _suppress_ui_sync:
		return
	_ensure_translation_dicts()
	var key: String = _get_current_skill_key()
	if not current_model["skills"].has(key):
		return
	var sk: Dictionary = current_model["skills"][key]
	sk["Rank"] = skill_rank_edit.text.strip_edges()
	sk["Cooldown"] = NAN if skill_once_check.button_pressed else int(skill_cd_spin.value)
	if not skill_consume_ap_check.button_pressed:
		sk["Consume Action"] = false
	else:
		sk.erase("Consume Action")
	var desc_id: String = str(sk.get("Description ID", key))
	sk["Description ID"] = desc_id
	current_model["translation"]["ru"][desc_id] = skill_desc_ru_edit.text
	current_model["translation"]["en"][desc_id] = skill_desc_en_edit.text
	_refresh_gdscript_preview()

func _refresh_skill_buffs_list() -> void:
	skill_buffs_list.clear()
	_skill_buff_refs.clear()
	var key: String = _get_current_skill_key()
	var effs: Array = current_model["skills"].get(key, {}).get("Effect", [])
	for ei in range(effs.size()):
		var eff = effs[ei]
		if typeof(eff) != TYPE_DICTIONARY or not eff.has("Buffs"):
			continue
		var cast_s: String = str(eff.get("Cast", "Self"))
		var b_raw = eff["Buffs"]
		var b_list: Array = b_raw if typeof(b_raw) == TYPE_ARRAY else [b_raw]
		for bi in range(b_list.size()):
			var b = b_list[bi]
			if typeof(b) != TYPE_DICTIONARY:
				continue
			_skill_buff_refs.append({"eff_idx": ei, "buff_idx": bi})
			skill_buffs_list.add_item("[%s] %s" % [cast_s, str(b)])

func _on_add_buff_button_pressed() -> void:
	var key: String = _get_current_skill_key()
	if not current_model["skills"].has(key):
		return
	var b_name: String = buff_name_option.get_item_text(buff_name_option.selected)
	var cast_s: String = buff_cast_option.get_item_text(buff_cast_option.selected)
	var extra_s: String = buff_extra_edit.text.strip_edges()
	var buff: Dictionary = {"Name": b_name}
	if b_name == "Field Change":
		buff["Field Name"] = extra_s if extra_s != "" else "Burning"
		buff["Duration"] = max(1, int(buff_duration_spin.value))
	else:
		if b_name == "Guts":
			buff["HP To Recover"] = max(1, int(buff_power_spin.value))
		elif buff_power_spin.value > 0:
			buff["Power"] = int(buff_power_spin.value)
		if buff_duration_spin.value > 0:
			buff["Duration"] = buff_duration_spin.value if abs(buff_duration_spin.value - round(buff_duration_spin.value)) > 0.01 else int(buff_duration_spin.value)
		if "Trait" in b_name and extra_s != "":
			buff["Trait"] = extra_s
		elif b_name == "Critical Hit Rate Up":
			buff["Crit Chances"] = [1, 6]
			buff.erase("Power")
			
	var cond_mode: String = buff_cond_option.get_item_text(buff_cond_option.selected)
	match cond_mode:
		"Field == extra":
			if extra_s != "":
				buff["Condition"] = {"Who To Check": "Self", "What To Check": "Field", "Exact": [extra_s]}
		"Time == Night":
			buff["Condition"] = {"Who To Check": "Self", "What To Check": "Time", "Exact": ["Night"]}
		"Time == Day":
			buff["Condition"] = {"Who To Check": "Self", "What To Check": "Time", "Exact": ["Day"]}
		"Trigger: On Attack -> Enemy":
			buff = {
				"Name": "%s on Attack" % b_name,
				"Types": ["Buff Positive Effect"],
				"Trigger": "Success Attack",
				"Duration": max(1, int(buff_duration_spin.value)),
				"Effect On Trigger": [{"Buffs": [buff], "Cast": "Trigger Initiator"}]
			}
		"Trigger: On Attack -> Self":
			buff = {
				"Name": "%s on Attack" % b_name,
				"Types": ["Buff Positive Effect"],
				"Trigger": "Success Attack",
				"Duration": max(1, int(buff_duration_spin.value)),
				"Effect On Trigger": [{"Buffs": [buff], "Cast": "Self"}]
			}
		"Trigger: On Damage -> Self":
			buff = {
				"Name": "%s on Damage Taken" % b_name,
				"Types": ["Buff Positive Effect"],
				"Trigger": "Damage Taken",
				"Duration": max(1, int(buff_duration_spin.value)),
				"Effect On Trigger": [{"Buffs": [buff], "Cast": "Self"}]
			}
	var eff_entry: Dictionary = {"Buffs": [buff], "Cast": cast_s}
	if "In Range" in cast_s:
		eff_entry["Cast Range"] = 3
	if not current_model["skills"][key].has("Effect"):
		current_model["skills"][key]["Effect"] = []
	current_model["skills"][key]["Effect"].append(eff_entry)
	_refresh_skill_buffs_list()
	_refresh_gdscript_preview()

func _on_remove_buff_button_pressed() -> void:
	var sel: PackedInt32Array = skill_buffs_list.get_selected_items()
	if sel.is_empty():
		return
	var ref: Dictionary = _skill_buff_refs[sel[0]]
	var key: String = _get_current_skill_key()
	var effs: Array = current_model["skills"][key].get("Effect", [])
	var ei: int = int(ref["eff_idx"])
	var bi: int = int(ref["buff_idx"])
	if ei < effs.size():
		var b_raw = effs[ei].get("Buffs", [])
		if typeof(b_raw) == TYPE_ARRAY and bi < b_raw.size():
			b_raw.remove_at(bi)
			if b_raw.is_empty():
				effs.remove_at(ei)
		else:
			effs.remove_at(ei)
	_refresh_skill_buffs_list()
	_refresh_gdscript_preview()

# ==========================================
# ВКЛАДКА 4: РЕДАКТОР НЕБЕСНЫХ ФАНТАЗМОВ
# ==========================================

func _refresh_phantasms_tab() -> void:
	var nps: Dictionary = current_model.get("phantasms", {})
	np_select_option.clear()
	for k in nps.keys():
		np_select_option.add_item(str(k))
	if np_select_option.item_count > 0:
		np_select_option.select(0)
		_load_selected_np_into_ui()
	else:
		np_name_edit.text = ""
		np_effects_list.clear()

func _get_current_np_key() -> String:
	if np_select_option.selected < 0:
		return ""
	return np_select_option.get_item_text(np_select_option.selected)

func _on_np_selected(_index: int) -> void:
	_load_selected_np_into_ui()

func _on_add_np_button_pressed() -> void:
	var new_name: String = np_name_edit.text.strip_edges()
	if new_name == "":
		new_name = "Noble Phantasm %d" % (current_model["phantasms"].size() + 1)
	current_model["phantasms"][new_name] = {
		"Rank": "A",
		"Description ID": new_name,
		"Overcharges": {
			"Default": {"Cost": 6, "Attack Type": "Single In Range", "Range": 3, "Damage": 7},
			"Overcharge": {"Cost": 12, "Attack Type": "Single In Range", "Range": 3, "Damage": 14}
		}
	}
	_refresh_phantasms_tab()
	_select_option_text(np_select_option, new_name)
	_load_selected_np_into_ui()
	_refresh_gdscript_preview()

func _on_del_np_button_pressed() -> void:
	var key: String = _get_current_np_key()
	if key != "":
		current_model["phantasms"].erase(key)
		_refresh_phantasms_tab()
		_refresh_gdscript_preview()

func _load_selected_np_into_ui() -> void:
	_suppress_ui_sync = true
	_ensure_translation_dicts()
	var key: String = _get_current_np_key()
	if key == "" or not current_model["phantasms"].has(key):
		_suppress_ui_sync = false
		return
	var np: Dictionary = current_model["phantasms"][key]
	np_name_edit.text = key
	var ocs: Dictionary = np.get("Overcharges", {})
	var def_cfg: Dictionary = ocs.get("Default", ocs.values()[0] if not ocs.is_empty() else {})
	var oc_cfg: Dictionary = ocs.get("Overcharge", def_cfg)
	
	_select_option_text(np_type_option, str(def_cfg.get("Attack Type", "Single In Range")))
	np_range_spin.value = float(def_cfg.get("Range", 3))
	np_dmg_def_spin.value = float(def_cfg.get("Damage", 7))
	np_dmg_oc_spin.value = float(oc_cfg.get("Damage", 14))
	np_cost_def_spin.value = float(def_cfg.get("Cost", 6))
	
	var ig: Array = def_cfg.get("Ignore", [])
	np_ig_def_check.button_pressed = ("Defence" in ig)
	np_ig_buffs_check.button_pressed = ("Buff Increase Defence" in ig)
	np_ig_inv_check.button_pressed = ("Buff Invincible" in ig)
	np_ig_ap_check.button_pressed = (int(def_cfg.get("Pierce Tier", 0)) >= 5)
	np_ig_evade_check.button_pressed = ("Ignore Evade" in ig or "Evade" in ig)
	
	var desc_id: String = str(np.get("Description ID", key))
	np_desc_ru_edit.text = str(current_model["translation"]["ru"].get(desc_id, ""))
	np_desc_en_edit.text = str(current_model["translation"]["en"].get(desc_id, ""))
	_suppress_ui_sync = false
	_refresh_np_effects_list()

func _save_current_np_fields() -> void:
	if _suppress_ui_sync:
		return
	_ensure_translation_dicts()
	var key: String = _get_current_np_key()
	if key == "" or not current_model["phantasms"].has(key):
		return
	var np: Dictionary = current_model["phantasms"][key]
	var ocs: Dictionary = np.get("Overcharges", {})
	if not ocs.has("Default"): ocs["Default"] = {}
	if not ocs.has("Overcharge"): ocs["Overcharge"] = {}
	
	var ig: Array[String] = []
	if np_ig_def_check.button_pressed: ig.append("Defence")
	if np_ig_buffs_check.button_pressed: ig.append("Buff Increase Defence")
	if np_ig_inv_check.button_pressed: ig.append("Buff Invincible")
	if np_ig_evade_check.button_pressed: ig.append("Ignore Evade")
	
	var atk_type: String = np_type_option.get_item_text(np_type_option.selected)
	for tier in ["Default", "Overcharge"]:
		var cfg: Dictionary = ocs[tier]
		cfg["Attack Type"] = atk_type
		cfg["Range"] = int(np_range_spin.value)
		cfg["Damage"] = int(np_dmg_def_spin.value) if tier == "Default" else int(np_dmg_oc_spin.value)
		cfg["Cost"] = int(np_cost_def_spin.value) if tier == "Default" else min(12, int(np_cost_def_spin.value) * 2)
		if not ig.is_empty():
			cfg["Ignore"] = ig.duplicate()
		else:
			cfg.erase("Ignore")
		if np_ig_ap_check.button_pressed:
			cfg["Pierce Tier"] = 5
		else:
			cfg.erase("Pierce Tier")
			
	var desc_id: String = str(np.get("Description ID", key))
	np["Description ID"] = desc_id
	current_model["translation"]["ru"][desc_id] = np_desc_ru_edit.text
	current_model["translation"]["en"][desc_id] = np_desc_en_edit.text
	_refresh_gdscript_preview()

func _refresh_np_effects_list() -> void:
	np_effects_list.clear()
	var key: String = _get_current_np_key()
	if key == "" or not current_model["phantasms"].has(key):
		return
	var def_cfg: Dictionary = current_model["phantasms"][key].get("Overcharges", {}).get("Default", {})
	for pb in def_cfg.get("Phantasm Buffs", []):
		np_effects_list.add_item("[Phantasm Buff] " + str(pb))
	for eff_key in ["Effect Before Attack", "Effect", "effect_after_attack"]:
		for eff in def_cfg.get(eff_key, []):
			np_effects_list.add_item("[%s] %s" % [eff_key, str(eff)])

func _on_np_add_field_button_pressed() -> void:
	var key: String = _get_current_np_key()
	var fname: String = np_add_field_edit.text.strip_edges()
	if key == "" or fname == "":
		return
	var ocs: Dictionary = current_model["phantasms"][key].get("Overcharges", {})
	for tier in ocs.keys():
		var cfg: Dictionary = ocs[tier]
		if not cfg.has("effect_after_attack"):
			cfg["effect_after_attack"] = []
		cfg["effect_after_attack"].append({
			"Buffs": [{"Name": "Field Change", "Field Name": fname, "Duration": 3}],
			"Cast": "Self"
		})
	_refresh_np_effects_list()
	_refresh_gdscript_preview()

func _on_np_clear_after_button_pressed() -> void:
	var key: String = _get_current_np_key()
	if key == "":
		return
	var ocs: Dictionary = current_model["phantasms"][key].get("Overcharges", {})
	for tier in ocs.keys():
		ocs[tier].erase("Effect Before Attack")
		ocs[tier].erase("effect_after_attack")
		ocs[tier].erase("Phantasm Buffs")
	_refresh_np_effects_list()
	_refresh_gdscript_preview()

# ==========================================
# ИМПОРТ ПО API ATLAS ACADEMY (FGO)
# ==========================================

func _get_selected_region() -> String:
	return region_option.get_item_text(max(0, region_option.selected))

func _on_atlas_search_button_pressed() -> void:
	var q: String = atlas_query_edit.text.strip_edges()
	if q == "":
		return
	_http_mode = "search"
	atlas_status_label.text = "Searching Atlas Academy..."
	var url: String = "https://api.atlasacademy.io/basic/%s/servant/search?name=%s" % [_get_selected_region(), q.uri_encode()]
	_sub_skill_queue.clear()
	http_request.cancel_request()
	http_request.request(url)

func _on_atlas_fetch_id_button_pressed() -> void:
	var q: String = atlas_query_edit.text.strip_edges()
	if not q.is_valid_int():
		atlas_status_label.text = "Enter numeric Servant ID / CollectionNo!"
		return
	_fetch_servant_by_id(q)

func _fetch_servant_by_id(id_str: String) -> void:
	_http_mode = "fetch_servant"
	atlas_status_label.text = "Loading servant #%s..." % id_str
	var url: String = "https://api.atlasacademy.io/nice/%s/servant/%s?lore=true" % [_get_selected_region(), id_str]
	http_request.cancel_request()
	http_request.request(url)

func _on_atlas_results_item_selected(_index: int) -> void:
	atlas_import_btn.disabled = false

func _on_atlas_import_selected_button_pressed() -> void:
	var sel: PackedInt32Array = atlas_results_list.get_selected_items()
	if sel.is_empty():
		return
	var entry: Dictionary = _atlas_search_results[sel[0]]
	_fetch_servant_by_id(str(entry.get("collectionNo", entry.get("id", ""))))


func _fetch_next_sub_skill() -> void:
	if _sub_skill_queue.is_empty():
		AtlasAcademyImporter.strip_internal_keys_recursive(current_model)
		_apply_model_to_ui()
		atlas_status_label.text = "Imported: %s (all triggers resolved!)" % str(current_model.get("display_name", ""))
		creator_tab_container.current_tab = 2
		return
	var sub_id: int = _sub_skill_queue[0]
	_http_mode = "fetch_sub_skill"
	atlas_status_label.text = "Resolving trigger sub-skill #%d..." % sub_id
	var url: String = "https://api.atlasacademy.io/nice/%s/skill/%d" % [_get_selected_region(), sub_id]
	http_request.cancel_request()
	http_request.request(url)

func _on_http_request_completed(_result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if response_code != 200:
		if _http_mode == "fetch_sub_skill" and not _sub_skill_queue.is_empty():
			_sub_skill_queue.pop_front()
			_fetch_next_sub_skill()
			return
		atlas_status_label.text = "HTTP error %d" % response_code
		return
	match _http_mode:
		"search":
			var parsed = JSON.parse_string(body.get_string_from_utf8())
			atlas_results_list.clear()
			_atlas_search_results.clear()
			atlas_import_btn.disabled = true
			if typeof(parsed) == TYPE_ARRAY:
				for item in parsed:
					if typeof(item) != TYPE_DICTIONARY:
						continue
					if not (str(item.get("type", "")) in ["normal", "heroine"]):
						continue
					_atlas_search_results.append(item)
					atlas_results_list.add_item("#%s | %s (%s, %d*)" % [
						str(item.get("collectionNo", "")),
						str(item.get("name", "")),
						AtlasAcademyImporter.normalize_class_name(str(item.get("className", ""))),
						int(item.get("rarity", 0))
					])
			atlas_status_label.text = "Found: %d" % _atlas_search_results.size()
		"fetch_servant":
			var parsed = JSON.parse_string(body.get_string_from_utf8())
			if typeof(parsed) != TYPE_DICTIONARY:
				atlas_status_label.text = "Invalid JSON response"
				return
			current_model = AtlasAcademyImporter.parse_nice_servant_json(parsed)
			var notes: Array = current_model.get("unmapped_notes", [])
			if notes.is_empty():
				atlas_notes_edit.text = "All skills & NP effects mapped cleanly! Add battle sprites manually into servants/%s/." % str(current_model.get("folder_name", ""))
			else:
				atlas_notes_edit.text = "Imported with %d custom/unmapped FGO effects (tweak in Skills/NP tabs):\n- %s" % [notes.size(), "\n- ".join(notes)]
			_sub_skill_queue.assign(current_model.get("pending_sub_skill_ids", []))
			if not _sub_skill_queue.is_empty():
				_fetch_next_sub_skill()
			else:
				_apply_model_to_ui()
				atlas_status_label.text = "Imported: %s" % str(current_model.get("display_name", ""))
				creator_tab_container.current_tab = 2
		"fetch_sub_skill":
			if not _sub_skill_queue.is_empty():
				var sub_id: int = _sub_skill_queue.pop_front()
				var parsed = JSON.parse_string(body.get_string_from_utf8())
				if typeof(parsed) == TYPE_DICTIONARY:
					AtlasAcademyImporter.inject_resolved_sub_skill(current_model, sub_id, parsed)
			_fetch_next_sub_skill()

# ==========================================
# УТИЛИТА: ГЕНЕРАЦИЯ 1024px-ВАРИАЦИЙ (БЕЗ УВЕЛИЧЕНИЯ МАЛЕНЬКИХ)
# ==========================================

func _on_generate_1024_button_pressed() -> void:
	generate_1024_btn.disabled = true
	sprite_tools_progress.value = 0.0
	sprite_tools_log.text = "Scanning and generating *_1024.png variants (skipping <= 1024px)...\n"
	
	var summary: Dictionary = await Globals.generate_1024_variants_for_all_sprites_async(
		func(done: int, total: int, path: String):
			sprite_tools_progress.value = (float(done) / max(1.0, float(total))) * 100.0
			status_footer_label.text = "%d / %d: %s" % [done, total, path]
	)
	sprite_tools_log.text += "Done! Total: %d | Generated: %d | Skipped (already <=1024px): %d | Already existed: %d | Failed: %d\n" % [
		int(summary["total"]), int(summary["generated"]), int(summary["skipped_small"]),
		int(summary["skipped_exists"]), int(summary["failed"])
	]
	status_footer_label.text = "1024px generation complete!"
	generate_1024_btn.disabled = false
	refresh_sprite_stats()

func _on_np_name_submitted(new_name_raw: String) -> void:
	var old_key: String = _get_current_np_key()
	var new_key: String = new_name_raw.strip_edges()
	if old_key == "" or new_key == "" or old_key == new_key:
		return
	if not current_model["phantasms"].has(old_key) or current_model["phantasms"].has(new_key):
		return
	var np_data: Dictionary = current_model["phantasms"][old_key]
	current_model["phantasms"].erase(old_key)
	var old_desc_id: String = str(np_data.get("Description ID", old_key))
	np_data["Description ID"] = new_key
	current_model["phantasms"][new_key] = np_data
	_ensure_translation_dicts()
	for lang in ["ru", "en"]:
		if current_model["translation"][lang].has(old_desc_id):
			current_model["translation"][lang][new_key] = current_model["translation"][lang][old_desc_id]
			current_model["translation"][lang].erase(old_desc_id)
	_refresh_phantasms_tab()
	_select_option_text(np_select_option, new_key)
	_load_selected_np_into_ui()
	_refresh_gdscript_preview()

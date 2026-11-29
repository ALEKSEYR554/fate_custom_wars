extends Control

@onready var servant_icon: TextureRect = $PanelContainer/VBoxContainer/HBoxContainer/VBoxContainer/PanelContainer/servant_icon_texturRect
@onready var np_bar: TextureProgressBar = $PanelContainer/VBoxContainer/HBoxContainer/VBoxContainer2/noble_phantasm_TextureProgressBar
@onready var name_label: Label = $PanelContainer/VBoxContainer/HBoxContainer/VBoxContainer2/HBoxContainer/Label
@onready var hp_label: Label = $PanelContainer/VBoxContainer/HBoxContainer/VBoxContainer2/HBoxContainer/Label2
@onready var command_spells_label: Label = $PanelContainer/VBoxContainer/HBoxContainer/VBoxContainer2/Label
@onready var hp_bar: TextureProgressBar = $PanelContainer/VBoxContainer/HP_TextureProgressBar

func _ready() -> void:
	servant_icon.custom_minimum_size = Vector2(96, 96)
	servant_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	servant_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED

func update_for_char_info(char_info: CharInfo, stats_handler: Node = null) -> void:
	if char_info == null or not char_info.is_valid():
		visible = false
		return
	var node = char_info.get_node()
	visible = true
	var tex: Texture2D = char_info.get_texture()
	if tex != null:
		servant_icon.texture = tex
		
	var max_hp: int = stats_handler.get_char_info_max_hp(char_info) if is_instance_valid(stats_handler) else (int(node.default_stats.get("hp", node.hp)) if node.default_stats != null else int(node.hp))
	var cur_hp: int = int(node.hp)
	
	name_label.text = node.name
	hp_label.text = "%d/%d" % [cur_hp, max_hp]
	hp_bar.max_value = max(1, max_hp)
	hp_bar.value = clamp(cur_hp, 0, max_hp)
	
	np_bar.max_value = 12.0
	np_bar.value = clamp(int(node.phantasm_charge), 0, 12)
	
	var cmd_spells: int = 3
	if Globals.pu_id_player_info.has(char_info.pu_id):
		cmd_spells = Globals.pu_id_player_info[char_info.pu_id].command_spells
	command_spells_label.text = Loc.resolve(Loc.t("HUD_COMMAND_SPELLS", {"count": cmd_spells}))

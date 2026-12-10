extends Control

var char_info_selected:CharInfo

@onready var choose_sprite_sub_v_box_container: VBoxContainer = %choose_sprite_sub_VBoxContainer
@onready var char_info_choose_button: Button = $char_info_choose_Button
@onready var char_info_choose_scroll_container: ScrollContainer = %char_info_choose_scroll_container

signal char_info_selected_confirmed(char_info_selected:CharInfo)

func _ready():
	pass # Replace with function body.

func add_char_infos(char_info_array:Array):
	for child in choose_sprite_sub_v_box_container.get_children():
		choose_sprite_sub_v_box_container.remove_child(child)
		child.queue_free()
	print("choose char info cleared")
	if char_info_array.is_empty():
		return
	
	var counter=0
	var max_size: float = self.size.x if self.size.x > 0.0 else get_viewport_rect().size.x * 0.7
	var amount_in_line: int = max(1, int(floor(max_size / 200.0)))
	var hbox = HBoxContainer.new()
	
	char_info_selected=char_info_array[0]
	for char_info:CharInfo in char_info_array:
		var node = char_info.get_node()
		var char_name: String = node.name if is_instance_valid(node) else "Unknown"
		var gui_parent = get_parent()
		if gui_parent != null and "game_hud" in gui_parent and is_instance_valid(gui_parent.game_hud):
			char_name = gui_parent.game_hud._format_char_display_name(char_info)
		
		var texture = char_info.get_texture()
		
		var char_info_vbox:VBoxContainer=VBoxContainer.new()
		char_info_vbox.modulate=Color(0.5, 0.5, 0.5)
		
		var char_info_name_label:Label = Label.new()
		char_info_name_label.text=char_name
		
		var char_info_TextureButton:TextureButton=TextureButton.new()
		char_info_TextureButton.texture_normal = texture
		char_info_TextureButton.ignore_texture_size = true
		char_info_TextureButton.stretch_mode = TextureButton.STRETCH_SCALE
		char_info_TextureButton.custom_minimum_size = Vector2(200,200)
		
		char_info_TextureButton.pressed.connect(char_pressed.bind(char_info.to_dictionary(),char_info_vbox))
		
		char_info_vbox.add_child(char_info_name_label)
		char_info_vbox.add_child(char_info_TextureButton)
		
		hbox.add_child(char_info_vbox)
		
		counter+=1

		if counter == amount_in_line:
			choose_sprite_sub_v_box_container.add_child(hbox)
			hbox = HBoxContainer.new()
			counter = 0
	if counter > 0:
		choose_sprite_sub_v_box_container.add_child(hbox)
	#1 bc there is example node on index 0
	if choose_sprite_sub_v_box_container.get_child_count() > 0:
		var first_row = choose_sprite_sub_v_box_container.get_child(0)
		if first_row.get_child_count() > 0:
			first_row.get_child(0).modulate = Color(1, 1, 1)
	pass


func char_pressed(char_info_dic: Dictionary, char_info_vbox):
	char_info_selected = CharInfo.from_dictionary(char_info_dic)
	for line in choose_sprite_sub_v_box_container.get_children():
		for child in line.get_children():
			child.modulate = Color(0.5, 0.5, 0.5)
	char_info_vbox.modulate = Color(1, 1, 1)

func get_char_info_selected()->CharInfo:
	char_info_selected_confirmed.emit(char_info_selected)
	return char_info_selected


func _on_char_info_choose_button_pressed() -> void:
	if char_info_selected == null:
		return
	char_info_selected_confirmed.emit(char_info_selected)

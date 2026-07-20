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
	var counter=0
	var max_size=self.size.x
	var amount_in_line=int(floor(max_size/200))
	var hbox = HBoxContainer.new()
	
	char_info_selected=char_info_array[0]
	for char_info:CharInfo in char_info_array:
		var node = char_info.get_node()
		var char_name = node.name
		var texture = char_info.get_texture()
		
		var char_info_vbox:VBoxContainer=VBoxContainer.new()
		char_info_vbox.modulate=Color(0.5, 0.5, 0.5)
		
		var char_info_name_label:Label = Label.new()
		char_info_name_label.text=char_name
		
		var char_info_TextureButton:TextureButton=TextureButton.new()
		char_info_TextureButton.texture_normal=texture
		char_info_TextureButton.ignore_texture_size=true
		char_info_TextureButton.stretch_mode=TextureButton.STRETCH_SCALE
		char_info_TextureButton.custom_minimum_size=Vector2(200,200)
		
		char_info_TextureButton.pressed.connect(char_pressed.bind(char_info.to_dictionary(),char_info_vbox))
		
		char_info_vbox.add_child(char_info_name_label)
		char_info_vbox.add_child(char_info_TextureButton)
		
		hbox.add_child(char_info_vbox)
		
		counter+=1
		print("counter=",counter," amount_in_line=",amount_in_line)
		if counter == amount_in_line:
			choose_sprite_sub_v_box_container.add_child(hbox)
			hbox = HBoxContainer.new()
			counter = 0
	if counter != amount_in_line:
		choose_sprite_sub_v_box_container.add_child(hbox)
	#1 bc there is example node on index 0
	char_info_choose_scroll_container.get_child(0).get_child(0).modulate=Color(1, 1, 1)
	pass


func char_pressed(char_info_dic:Dictionary,char_info_vbox):
	var char_info = CharInfo.from_dictionary(char_info_dic)
	char_info_selected=char_info
	for containner in char_info_choose_scroll_container.get_children():
		for line in containner.get_children():
			for child in line.get_children():
				child.modulate=Color(0.5, 0.5, 0.5)
	char_info_vbox.modulate=Color(1, 1, 1)
	return

func get_char_info_selected()->CharInfo:
	char_info_selected_confirmed.emit(char_info_selected)
	return char_info_selected


func _on_char_info_choose_button_pressed() -> void:
	char_info_selected_confirmed.emit(char_info_selected)

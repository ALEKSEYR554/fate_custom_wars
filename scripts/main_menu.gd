extends Node3D

@onready var connect_scene_node_3d: Node3D = %connect_scene_node3d
@onready var host_scene_node_3d: Node3D = %host_scene_node3d

@onready var main_menu_gui: CanvasLayer = %main_menu_gui
@onready var host_gui: CanvasLayer = %HOST_GUI
@onready var connect_gui: CanvasLayer = %CONNECT_GUI

@onready var regenerate_field_button: Button = %regenerate_field_button

@onready var game_field: Node3D = %GameField
@onready var gui: CanvasLayer = %GUI

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	var host_ui = get_tree().get_nodes_in_group("host_ui")
	for node in host_ui:
		node.visible = false
	main_menu_gui.visible = true
	connect_gui.visible = false
	host_gui.visible = false
	pass # Replace with function body.


func game_start_button_pressed_by_host() -> void:
	rpc("hide_host_and_user_gui_and_show_main_gui")
	pass

@rpc("authority","reliable","call_local")
func hide_host_and_user_gui_and_show_main_gui():
	connect_gui.visible = false
	host_gui.visible = false
	gui.visible = true

func _on_connect_button_pressed() -> void:
	Globals.host_or_user = "user"
	main_menu_gui.visible = false
	connect_gui.visible = true
	host_gui.visible = false
	pass # Replace with function body.


func _on_host_button_pressed() -> void:
	Globals.host_or_user = "host"
	main_menu_gui.visible = false
	connect_gui.visible = false
	host_gui.visible = true
	pass # Replace with function body.


func _on_server_start_button_pressed() -> void:
	$main_menu_gui/HOST_GUI/HOST_GUI_vbox/server_start_button.visible = false
	$main_menu_gui/HOST_GUI/HOST_GUI_vbox/start_game_button.visible = true
	pass # Replace with function body.

func _on_start_game_button_pressed() -> void:
	var host_ui = get_tree().get_nodes_in_group("host_ui")
	for node in host_ui:
		node.visible = true
	rpc("show_game_field")
	pass # Replace with function body.

@rpc("authority","reliable","call_local")
func show_game_field():
	game_field.visible = true
	$"../main_game_holder_node3d/GUI/char_choosing_VBoxContainer".visible = true

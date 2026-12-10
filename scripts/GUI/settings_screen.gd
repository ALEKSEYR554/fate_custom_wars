extends Control

@onready var resolution_choice: OptionButton = %resolution_choice
@onready var full_screen_toggle: CheckButton = %full_screen_toggle
@onready var language_option_button: OptionButton = %language_OptionButton
@onready var storage_option_button: OptionButton = %storage_OptionButton
@onready var mode_25d_toggle: CheckButton = %mode_25d_toggle
@onready var ui_scale_option_button: OptionButton = %ui_scale_OptionButton


const UI_SCALES: Array[float] = [0.85, 0.95, 1.0, 1.15, 1.3]
const RESOLUTIONS: Array[String] = [
	"1280x720",
	"1366x768",
	"1600x900",
	"1920x1080",
	"2560x1440"
]

func _ready() -> void:
	resolution_choice.clear()
	for res in RESOLUTIONS:
		resolution_choice.add_item(res)
		
	language_option_button.clear()
	for i in range(Globals.available_locales.size()):
		var loc: String = Globals.available_locales[i]
		language_option_button.add_item(loc.to_upper())
		language_option_button.set_item_metadata(i, loc)
		
	storage_option_button.clear()
	storage_option_button.add_item("SETTINGS_STORAGE_MEMORY")
	storage_option_button.set_item_metadata(0, int(Globals.Servants_store_type.Memory))
	storage_option_button.add_item("SETTINGS_STORAGE_MEMORY_COMPRESSED")
	storage_option_button.set_item_metadata(1, int(Globals.Servants_store_type.Memory_Compressed))
	storage_option_button.add_item("SETTINGS_STORAGE_DISK")
	storage_option_button.set_item_metadata(2, int(Globals.Servants_store_type.Disk))
	
	ui_scale_option_button.clear()
	for i in range(UI_SCALES.size()):
		ui_scale_option_button.add_item("%d%%" % int(round(UI_SCALES[i] * 100.0)))
		ui_scale_option_button.set_item_metadata(i, UI_SCALES[i])
	refresh_ui()

func refresh_ui() -> void:
	var current_loc: String = TranslationServer.get_locale().left(2).to_lower()
	for i in range(resolution_choice.item_count):
		if resolution_choice.get_item_text(i) == Globals.saved_resolution:
			resolution_choice.select(i)
			break
	for i in range(language_option_button.item_count):
		if str(language_option_button.get_item_metadata(i)) == current_loc:
			language_option_button.select(i)
			break
	full_screen_toggle.button_pressed = (DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN)
	for i in range(storage_option_button.item_count):
		if int(storage_option_button.get_item_metadata(i)) == int(Globals.choosen_store_type):
			storage_option_button.select(i)
			break
	for i in range(ui_scale_option_button.item_count):
		if absf(float(ui_scale_option_button.get_item_metadata(i)) - Globals.ui_scale) < 0.02:
			ui_scale_option_button.select(i)
			break
	mode_25d_toggle.set_pressed_no_signal(Globals.is_25d_mode)

func _on_full_screen_toggle_toggled(toggled_on: bool) -> void:
	DisplayServer.window_set_mode(
		DisplayServer.WINDOW_MODE_FULLSCREEN if toggled_on else DisplayServer.WINDOW_MODE_WINDOWED
	)
	Globals.save_user_settings()

func _on_ui_scale_option_button_item_selected(index: int) -> void:
	Globals.apply_ui_scale(float(ui_scale_option_button.get_item_metadata(index)))
	Globals.save_user_settings()

func _on_language_option_button_item_selected(index: int) -> void:
	var loc: String = str(language_option_button.get_item_metadata(index))
	if loc != "":
		Globals.set_language(loc)
		Globals.save_user_settings()

func _on_storage_option_button_item_selected(index: int) -> void:
	var mode: Globals.Servants_store_type = int(storage_option_button.get_item_metadata(index)) as Globals.Servants_store_type
	Globals.apply_store_type(mode, true)

func _on_apply_button_pressed() -> void:
	if full_screen_toggle.button_pressed:
		return
		
	var res_text: String = resolution_choice.get_item_text(resolution_choice.get_selected_id())
	var parts: PackedStringArray = res_text.split("x")
	Globals.saved_resolution = res_text
	Globals.save_user_settings()
	if parts.size() == 2:
		DisplayServer.window_set_size(Vector2i(int(parts[0]), int(parts[1])))

func _on_mode_25d_toggle_toggled(toggled_on: bool) -> void:
	Globals.set_25d_mode(toggled_on)

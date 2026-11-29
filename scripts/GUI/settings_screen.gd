extends Control

@onready var resolution_choice: OptionButton = %resolution_choice
@onready var full_screen_toggle: CheckButton = %full_screen_toggle
@onready var language_option_button: OptionButton = %language_OptionButton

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
	var current_loc: String = TranslationServer.get_locale().left(2).to_lower()
	var selected_idx: int = 0
	for i in range(Globals.available_locales.size()):
		var loc: String = Globals.available_locales[i]
		language_option_button.add_item(loc.to_upper())
		language_option_button.set_item_metadata(i, loc)
		if loc == current_loc:
			selected_idx = i
	if language_option_button.item_count > 0:
		language_option_button.select(selected_idx)
		
	full_screen_toggle.button_pressed = (DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN)

func _on_full_screen_toggle_toggled(toggled_on: bool) -> void:
	DisplayServer.window_set_mode(
		DisplayServer.WINDOW_MODE_FULLSCREEN if toggled_on else DisplayServer.WINDOW_MODE_WINDOWED
	)

func _on_language_option_button_item_selected(index: int) -> void:
	var loc: String = str(language_option_button.get_item_metadata(index))
	if loc != "":
		Globals.set_language(loc)

func _on_apply_button_pressed() -> void:
	if full_screen_toggle.button_pressed:
		return
	var res_text: String = resolution_choice.get_item_text(resolution_choice.get_selected_id())
	var parts: PackedStringArray = res_text.split("x")
	if parts.size() == 2:
		DisplayServer.window_set_size(Vector2i(int(parts[0]), int(parts[1])))

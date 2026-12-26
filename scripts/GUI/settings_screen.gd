extends Control

signal close_requested
signal settings_changed

@onready var resolution_choice: OptionButton = %resolution_choice
@onready var window_mode_option: OptionButton = %window_mode_OptionButton
@onready var vsync_toggle: CheckButton = %vsync_toggle
@onready var fps_limit_option: OptionButton = %fps_limit_OptionButton
@onready var ui_scale_slider: HSlider = %ui_scale_HSlider
@onready var ui_scale_value_label: Label = %ui_scale_value_Label
@onready var storage_option_button: OptionButton = %storage_OptionButton
@onready var mode_25d_toggle: CheckButton = %mode_25d_toggle
@onready var bg_tone_option: OptionButton = %bg_tone_OptionButton
@onready var highlight_color_option: OptionButton = %highlight_color_OptionButton

@onready var language_option_button: OptionButton = %language_OptionButton
@onready var anim_speed_option: OptionButton = %anim_speed_OptionButton
@onready var hide_dead_toggle: CheckButton = %hide_dead_toggle
@onready var show_fsm_state_toggle: CheckButton = %show_fsm_state_toggle
@onready var advanced_buffs_toggle: CheckButton = %advanced_buffs_toggle
@onready var confirm_attack_toggle: CheckButton = %confirm_attack_toggle

@onready var camera_autofocus_option: OptionButton = %camera_autofocus_OptionButton
@onready var pan_speed_slider: HSlider = %pan_speed_HSlider
@onready var pan_speed_value_label: Label = %pan_speed_value_Label
@onready var zoom_speed_slider: HSlider = %zoom_speed_HSlider
@onready var zoom_speed_value_label: Label = %zoom_speed_value_Label
@onready var invert_pan_toggle: CheckButton = %invert_pan_toggle

@onready var master_vol_slider: HSlider = %master_vol_HSlider
@onready var master_vol_value_label: Label = %master_vol_value_Label
@onready var sfx_vol_slider: HSlider = %sfx_vol_HSlider
@onready var sfx_vol_value_label: Label = %sfx_vol_value_Label
@onready var music_vol_slider: HSlider = %music_vol_HSlider
@onready var music_vol_value_label: Label = %music_vol_value_Label
@onready var turn_sound_toggle: CheckButton = %turn_sound_toggle

@onready var reset_button: Button = %reset_Button
@onready var back_button: Button = %settings_back_Button
@onready var apply_button: Button = %apply_button

const RESOLUTIONS: Array[String] = ["1280x720", "1366x768", "1600x900", "1920x1080", "2560x1440"]
const FPS_LIMITS: Array[int] = [0, 30, 60, 120, 144]
const ANIM_SPEEDS: Array[float] = [0.5, 1.0, 2.0, 0.0]

func _ready() -> void:
	_populate_options()
	_connect_signals()
	refresh_ui()

func set_show_back_button(show_btn: bool) -> void:
	if is_instance_valid(back_button):
		back_button.visible = show_btn

func _populate_options() -> void:
	resolution_choice.clear()
	for res in RESOLUTIONS:
		resolution_choice.add_item(res)

	window_mode_option.clear()
	window_mode_option.add_item("SETTINGS_WIN_WINDOWED")
	window_mode_option.add_item("SETTINGS_WIN_BORDERLESS")
	window_mode_option.add_item("SETTINGS_WIN_FULLSCREEN")

	fps_limit_option.clear()
	for fps in FPS_LIMITS:
		fps_limit_option.add_item("SETTINGS_FPS_UNLIMITED" if fps == 0 else str(fps))
		fps_limit_option.set_item_metadata(fps_limit_option.item_count - 1, fps)

	storage_option_button.clear()
	storage_option_button.add_item("SETTINGS_STORAGE_MEMORY")
	storage_option_button.set_item_metadata(0, int(Globals.Servants_store_type.Memory))
	storage_option_button.add_item("SETTINGS_STORAGE_MEMORY_COMPRESSED")
	storage_option_button.set_item_metadata(1, int(Globals.Servants_store_type.Memory_Compressed))
	storage_option_button.add_item("SETTINGS_STORAGE_DISK")
	storage_option_button.set_item_metadata(2, int(Globals.Servants_store_type.Disk))

	bg_tone_option.clear()
	bg_tone_option.add_item("SETTINGS_BG_DARK")
	bg_tone_option.add_item("SETTINGS_BG_GRAPHITE")
	bg_tone_option.add_item("SETTINGS_BG_GREY")

	highlight_color_option.clear()
	highlight_color_option.add_item("SETTINGS_HL_RED")
	highlight_color_option.add_item("SETTINGS_HL_GOLD")
	highlight_color_option.add_item("SETTINGS_HL_GREEN")

	language_option_button.clear()
	for i in range(Globals.available_locales.size()):
		var loc: String = Globals.available_locales[i]
		language_option_button.add_item(loc.to_upper())
		language_option_button.set_item_metadata(i, loc)

	anim_speed_option.clear()
	for i in range(ANIM_SPEEDS.size()):
		var sp: float = ANIM_SPEEDS[i]
		var lbl: String = "SETTINGS_SPEED_INSTANT" if sp <= 0.0 else ("%sx" % str(sp))
		anim_speed_option.add_item(lbl)
		anim_speed_option.set_item_metadata(i, sp)

	camera_autofocus_option.clear()
	camera_autofocus_option.add_item("SETTINGS_FOCUS_OFF")
	camera_autofocus_option.add_item("SETTINGS_FOCUS_MINE")
	camera_autofocus_option.add_item("SETTINGS_FOCUS_ALL")

func _connect_signals() -> void:
	window_mode_option.item_selected.connect(func(idx: int):
		Globals.apply_window_mode(idx)
		Globals.save_user_settings()
	)
	vsync_toggle.toggled.connect(func(on: bool):
		Globals.vsync_enabled = on
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if on else DisplayServer.VSYNC_DISABLED)
		Globals.save_user_settings()
	)
	fps_limit_option.item_selected.connect(func(idx: int):
		Globals.fps_limit = int(fps_limit_option.get_item_metadata(idx))
		Engine.max_fps = Globals.fps_limit
		Globals.save_user_settings()
	)
	# Ползунок UI Scale: текст обновляем сразу, а сам масштаб применяем при отпускании (чтобы ползунок не убегал из-под курсора)
	ui_scale_slider.value_changed.connect(func(v: float):
		ui_scale_value_label.text = "%d%%" % int(round(v * 100.0))
	)
	ui_scale_slider.drag_ended.connect(func(changed: bool):
		if changed:
			Globals.apply_ui_scale(ui_scale_slider.value)
			Globals.save_user_settings()
			settings_changed.emit()
	)
	storage_option_button.item_selected.connect(func(idx: int):
		var mode: Globals.Servants_store_type = int(storage_option_button.get_item_metadata(idx)) as Globals.Servants_store_type
		Globals.apply_store_type(mode, true)
	)
	mode_25d_toggle.toggled.connect(func(on: bool):
		Globals.set_25d_mode(on)
		settings_changed.emit()
	)
	bg_tone_option.item_selected.connect(func(idx: int):
		Globals.bg_tone_index = idx
		Globals.apply_bg_tone()
		Globals.save_user_settings()
	)
	highlight_color_option.item_selected.connect(func(idx: int):
		Globals.highlight_color_index = idx
		Globals.apply_highlight_color()
		Globals.save_user_settings()
	)
	language_option_button.item_selected.connect(func(idx: int):
		var loc: String = str(language_option_button.get_item_metadata(idx))
		if loc != "":
			Globals.set_language(loc)
			Globals.save_user_settings()
			settings_changed.emit()
	)
	anim_speed_option.item_selected.connect(func(idx: int):
		Globals.anim_speed_mult = float(anim_speed_option.get_item_metadata(idx))
		Globals.save_user_settings()
	)
	hide_dead_toggle.toggled.connect(func(on: bool):
		Globals.hide_dead_units_nodes = on
		Globals.save_user_settings()
	)
	show_fsm_state_toggle.toggled.connect(func(on: bool):
		Globals.show_fsm_state = on
		Globals.save_user_settings()
		settings_changed.emit()
	)
	advanced_buffs_toggle.toggled.connect(func(on: bool):
		Globals.advanced_buffs_default = on
		Globals.save_user_settings()
	)
	confirm_attack_toggle.toggled.connect(func(on: bool):
		Globals.confirm_attack = on
		Globals.save_user_settings()
	)
	camera_autofocus_option.item_selected.connect(func(idx: int):
		Globals.camera_autofocus_mode = idx
		Globals.save_user_settings()
	)
	pan_speed_slider.value_changed.connect(func(v: float):
		pan_speed_value_label.text = "%.2f" % v
		Globals.camera_pan_speed = v
		Globals.apply_camera_settings()
	)
	pan_speed_slider.drag_ended.connect(func(_c: bool): Globals.save_user_settings())
	zoom_speed_slider.value_changed.connect(func(v: float):
		zoom_speed_value_label.text = "%.1f" % v
		Globals.camera_zoom_speed = v
		Globals.apply_camera_settings()
	)
	zoom_speed_slider.drag_ended.connect(func(_c: bool): Globals.save_user_settings())
	invert_pan_toggle.toggled.connect(func(on: bool):
		Globals.camera_invert_pan = on
		Globals.apply_camera_settings()
		Globals.save_user_settings()
	)
	master_vol_slider.value_changed.connect(func(v: float):
		master_vol_value_label.text = "%d%%" % int(round(v))
		Globals.master_volume = v
		Globals.apply_audio_settings()
	)
	master_vol_slider.drag_ended.connect(func(_c: bool): Globals.save_user_settings())
	sfx_vol_slider.value_changed.connect(func(v: float):
		sfx_vol_value_label.text = "%d%%" % int(round(v))
		Globals.sfx_volume = v
		Globals.apply_audio_settings()
	)
	sfx_vol_slider.drag_ended.connect(func(_c: bool): Globals.save_user_settings())
	music_vol_slider.value_changed.connect(func(v: float):
		music_vol_value_label.text = "%d%%" % int(round(v))
		Globals.music_volume = v
		Globals.apply_audio_settings()
	)
	music_vol_slider.drag_ended.connect(func(_c: bool): Globals.save_user_settings())
	turn_sound_toggle.toggled.connect(func(on: bool):
		Globals.turn_sound_enabled = on
		Globals.save_user_settings()
	)

	reset_button.pressed.connect(func():
		Globals.reset_settings_to_defaults()
		refresh_ui()
		settings_changed.emit()
	)
	back_button.pressed.connect(func(): close_requested.emit())
	apply_button.pressed.connect(_on_apply_button_pressed)

func refresh_ui() -> void:
	for i in range(resolution_choice.item_count):
		if resolution_choice.get_item_text(i) == Globals.saved_resolution:
			resolution_choice.select(i)
			break
	window_mode_option.select(clampi(Globals.window_mode_index, 0, window_mode_option.item_count - 1))
	vsync_toggle.set_pressed_no_signal(Globals.vsync_enabled)
	for i in range(fps_limit_option.item_count):
		if int(fps_limit_option.get_item_metadata(i)) == Globals.fps_limit:
			fps_limit_option.select(i)
			break
	ui_scale_slider.set_value_no_signal(Globals.ui_scale)
	ui_scale_value_label.text = "%d%%" % int(round(Globals.ui_scale * 100.0))
	for i in range(storage_option_button.item_count):
		if int(storage_option_button.get_item_metadata(i)) == int(Globals.choosen_store_type):
			storage_option_button.select(i)
			break
	mode_25d_toggle.set_pressed_no_signal(Globals.is_25d_mode)
	bg_tone_option.select(clampi(Globals.bg_tone_index, 0, bg_tone_option.item_count - 1))
	highlight_color_option.select(clampi(Globals.highlight_color_index, 0, highlight_color_option.item_count - 1))

	var current_loc: String = TranslationServer.get_locale().left(2).to_lower()
	for i in range(language_option_button.item_count):
		if str(language_option_button.get_item_metadata(i)) == current_loc:
			language_option_button.select(i)
			break
	for i in range(anim_speed_option.item_count):
		if absf(float(anim_speed_option.get_item_metadata(i)) - Globals.anim_speed_mult) < 0.05:
			anim_speed_option.select(i)
			break
	hide_dead_toggle.set_pressed_no_signal(Globals.hide_dead_units_nodes)
	show_fsm_state_toggle.set_pressed_no_signal(Globals.show_fsm_state)
	advanced_buffs_toggle.set_pressed_no_signal(Globals.advanced_buffs_default)
	confirm_attack_toggle.set_pressed_no_signal(Globals.confirm_attack)

	camera_autofocus_option.select(clampi(Globals.camera_autofocus_mode, 0, camera_autofocus_option.item_count - 1))
	pan_speed_slider.set_value_no_signal(Globals.camera_pan_speed)
	pan_speed_value_label.text = "%.2f" % Globals.camera_pan_speed
	zoom_speed_slider.set_value_no_signal(Globals.camera_zoom_speed)
	zoom_speed_value_label.text = "%.1f" % Globals.camera_zoom_speed
	invert_pan_toggle.set_pressed_no_signal(Globals.camera_invert_pan)

	master_vol_slider.set_value_no_signal(Globals.master_volume)
	master_vol_value_label.text = "%d%%" % int(round(Globals.master_volume))
	sfx_vol_slider.set_value_no_signal(Globals.sfx_volume)
	sfx_vol_value_label.text = "%d%%" % int(round(Globals.sfx_volume))
	music_vol_slider.set_value_no_signal(Globals.music_volume)
	music_vol_value_label.text = "%d%%" % int(round(Globals.music_volume))
	turn_sound_toggle.set_pressed_no_signal(Globals.turn_sound_enabled)

func _on_apply_button_pressed() -> void:
	# Применяем UI Scale на случай, если ползунок двигали стрелками клавиатуры
	Globals.apply_ui_scale(ui_scale_slider.value)
	Globals.save_user_settings()
	settings_changed.emit()

	if Globals.window_mode_index != 0:
		return
	var sel_idx: int = maxi(0, resolution_choice.get_selected())
	var res_text: String = resolution_choice.get_item_text(sel_idx)
	var parts: PackedStringArray = res_text.split("x")
	Globals.saved_resolution = res_text
	Globals.save_user_settings()
	if parts.size() == 2:
		DisplayServer.window_set_size(Vector2i(int(parts[0]), int(parts[1])))

extends Control

@onready var filter_edit: LineEdit = %FilterLineEdit
@onready var copy_button: Button = %CopyButton
@onready var close_button: Button = %CloseButton
@onready var log_text_edit: TextEdit = %LogTextEdit

var _full_text: String = ""

func _ready() -> void:
	visible = false
	close_button.pressed.connect(close_window)
	copy_button.pressed.connect(func(): DisplayServer.clipboard_set(log_text_edit.text))
	filter_edit.text_changed.connect(func(_t): _apply_filter())

func open_with_text(full_text: String) -> void:
	_full_text = full_text
	visible = true
	_apply_filter()
	call_deferred("_scroll_to_bottom")

func append_live(full_text: String) -> void:
	_full_text = full_text
	if visible:
		_apply_filter()
		call_deferred("_scroll_to_bottom")

func close_window() -> void:
	visible = false

func _apply_filter() -> void:
	var q: String = filter_edit.text.strip_edges().to_lower()
	if q == "":
		log_text_edit.text = _full_text
		return
	var matched: Array[String] = []
	for line in _full_text.split("\n"):
		if q in line.to_lower():
			matched.append(line)
	log_text_edit.text = "\n".join(matched)

func _scroll_to_bottom() -> void:
	if not is_instance_valid(log_text_edit):
		return
	var last_line: int = max(0, log_text_edit.get_line_count() - 1)
	log_text_edit.set_caret_line(last_line)
	var vbar: VScrollBar = log_text_edit.get_v_scroll_bar()
	if is_instance_valid(vbar):
		log_text_edit.scroll_vertical = vbar.max_value
class_name MatchRecorder
extends RefCounted

const FORMAT_VERSION: int = 2

var enabled: bool = false
var _file: FileAccess = null
var _seq: int = 0
var _round: int = 1
var output_path: String = ""

var on_event_callback: Callable = Callable()

func start_recording(file_path: String, header: Dictionary) -> bool:
	stop()
	var dir_path: String = file_path.get_base_dir()
	var disk_dir: String = ProjectSettings.globalize_path(dir_path) if dir_path.begins_with("res://") else dir_path
	DirAccess.make_dir_recursive_absolute(disk_dir)

	var disk_file: String = ProjectSettings.globalize_path(file_path) if file_path.begins_with("res://") else file_path
	_file = FileAccess.open(disk_file, FileAccess.WRITE)
	if _file == null:
		push_warning("MatchRecorder: cannot open ", disk_file)
		return false

	output_path = disk_file
	_seq = 0
	_round = 1
	enabled = true

	var full_header: Dictionary = header.duplicate(true)
	full_header["format_version"] = FORMAT_VERSION
	record("match_start", full_header)
	_file.flush()
	return true

func set_round(round_num: int) -> void:
	_round = round_num

func record(event_type: String, data: Dictionary = {}) -> void:
	if not enabled and not on_event_callback.is_valid():
		return
	_seq += 1
	var entry: Dictionary = {
		"seq": _seq,
		"round": _round,
		"t": event_type,
		"d": data
	}
	if enabled and _file != null:
		_file.store_line(JSON.stringify(entry))
		if _seq % 5 == 0:
			_file.flush()
	if on_event_callback.is_valid():
		on_event_callback.call(entry)

func finish(result: Dictionary) -> void:
	if enabled or on_event_callback.is_valid():
		record("match_end", result)
	stop()

func stop() -> void:
	enabled = false
	if _file != null:
		_file.flush()
		_file.close()
		_file = null

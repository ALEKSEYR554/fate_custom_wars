@tool
extends EditorPlugin

var _export_plugin: ExternalFoldersExportPlugin

func _enter_tree() -> void:
	_export_plugin = ExternalFoldersExportPlugin.new()
	add_export_plugin(_export_plugin)

func _exit_tree() -> void:
	if _export_plugin != null:
		remove_export_plugin(_export_plugin)
		_export_plugin = null


class ExternalFoldersExportPlugin extends EditorExportPlugin:
	const FOLDERS_TO_COPY: Array[String] = [
		"servants",
		"translations",
		"command_spells"
	]
	# Файлы, на которые напрямую ссылаются .tscn — их оставляем в .pck, чтобы сцены грузились без ошибок
	const KEEP_IN_PCK: Array[String] = [
		"res://servants/gray/sprite_stage_1.png",
		"res://servants/MHXA/portrait.png"
	]
	const SKIP_EXTENSIONS: Array[String] = ["import", "uid"]

	var _export_dir: String = ""
	var _is_desktop: bool = true

	func _get_name() -> String:
		return "ExternalFoldersExportPlugin"

	func _export_begin(features: PackedStringArray, _is_debug: bool, path: String, _flags: int) -> void:
		_is_desktop = not (("android" in features) or ("ios" in features) or ("web" in features))
		_export_dir = path.get_base_dir()

	func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
		if not _is_desktop:
			return
		# Не раздуваем .pck тяжёлыми спрайтами/скриптами из servants/, т.к. они копируются рядом с .exe
		if path.begins_with("res://servants/") and not (path in KEEP_IN_PCK):
			skip()

	func _export_end() -> void:
		if not _is_desktop or _export_dir == "":
			return
		var project_root: String = ProjectSettings.globalize_path("res://")
		var total_copied: int = 0
		for folder_name in FOLDERS_TO_COPY:
			var src_dir: String = project_root.path_join(folder_name)
			var dst_dir: String = _export_dir.path_join(folder_name)
			if DirAccess.dir_exists_absolute(src_dir):
				total_copied += _copy_dir_recursive(src_dir, dst_dir)
		print("[ExportExternalFolders] Copied %d files next to executable in: %s" % [total_copied, _export_dir])

	func _copy_dir_recursive(src_dir: String, dst_dir: String) -> int:
		DirAccess.make_dir_recursive_absolute(dst_dir)
		var dir := DirAccess.open(src_dir)
		if dir == null:
			return 0
		var copied: int = 0
		dir.list_dir_begin()
		var item: String = dir.get_next()
		while item != "":
			if item != "." and item != "..":
				var src_path: String = src_dir.path_join(item)
				var dst_path: String = dst_dir.path_join(item)
				if dir.current_is_dir():
					copied += _copy_dir_recursive(src_path, dst_path)
				elif not (item.get_extension().to_lower() in SKIP_EXTENSIONS):
					if DirAccess.copy_absolute(src_path, dst_path) == OK:
						copied += 1
			item = dir.get_next()
		dir.list_dir_end()
		return copied
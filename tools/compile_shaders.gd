extends SceneTree
## Проверка: все .gdshader проекта собираются (godot --headless --path . --script res://tools/compile_shaders.gd).
## Ошибка сборки печатается строкой SHADER ERROR сразу после имени файла. addons/ и скрытые папки не смотрим.


func _initialize() -> void:
	var paths := _find("res://", "gdshader")
	for path in paths:
		print("compiling ", path)
		var shader := load(path) as Shader
		if shader != null:
			shader.get_shader_uniform_list()
	print("Compiled %d shaders" % paths.size())
	quit(0)


func _find(dir: String, ext: String) -> PackedStringArray:
	var found := PackedStringArray()
	for file in DirAccess.get_files_at(dir):
		if file.get_extension() == ext:
			found.append(dir.path_join(file))
	for sub in DirAccess.get_directories_at(dir):
		if not sub.begins_with(".") and sub != "addons" and sub != "build":
			found.append_array(_find(dir.path_join(sub), ext))
	return found

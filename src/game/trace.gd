class_name Trace
extends RefCounted
## «Чёрный ящик»: короткий след игры в user://logs/trace.log со сбросом на диск после каждой строки.
## Обычный лог Godot может не успеть записать хвост, если движок падает (так пропал хвост лога 20.11.2026).
## Здесь последняя строка перед падением всегда на диске. Прошлый след сохраняется в trace_prev.log.

const PATH := "user://logs/trace.log"
const PREV := "user://logs/trace_prev.log"
const MAX_LINES := 20000   # дальше начинаем файл заново, чтобы он не рос бесконечно

static var _f: FileAccess
static var _lines := 0


static func line(text: String) -> void:
	if _f == null:
		_open()
		if _f == null:
			return
	_f.store_line("%s %s" % [Time.get_time_string_from_system(), text])
	_f.flush()
	_lines += 1
	if _lines >= MAX_LINES:
		_f.close()
		_f = null


## Одно событие стола: тип, кто, на кого, клетка — ровно столько, чтобы понять, на чём оборвалось.
static func event(ev: Dictionary) -> void:
	var parts := PackedStringArray([str(ev.get("type", "?"))])
	for k in ["source", "target", "kind", "text"]:
		if ev.has(k):
			parts.append("%s=%s" % [k, RulesUtil.clip(str(ev[k]), 40)])
	if ev.has("cell"):
		parts.append("cell=%s" % RulesUtil.cell_to_str(ev["cell"]) if ev["cell"] is Vector2i else "cell=?")
	line("ev " + " ".join(parts))


static func _open() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://logs"))
	if _lines == 0 and FileAccess.file_exists(PATH):
		DirAccess.rename_absolute(ProjectSettings.globalize_path(PATH), ProjectSettings.globalize_path(PREV))
	_f = FileAccess.open(PATH, FileAccess.WRITE)
	_lines = 0
	if _f != null:
		_f.store_line("--- %s · Godot %s" % [Time.get_datetime_string_from_system(), Engine.get_version_info().get("string", "")])

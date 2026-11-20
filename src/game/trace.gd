class_name Trace
extends RefCounted
## «Чёрный ящик»: короткий след игры в user://logs/trace.log со сбросом на диск после каждой строки.
## Обычный лог Godot может не успеть записать хвост, если движок падает (так пропал хвост лога 20.11.2026).
## При нормальном выходе в конце пишется «--- exit». Если при следующем запуске этой строки нет — прошлый запуск
## упал, и его след сохраняется в trace_crash_<дата>.log (хранятся последние MAX_CRASH). Прошлый обычный след — trace_prev.log.

const DIR := "user://logs"
const PATH := "user://logs/trace.log"
const PREV := "user://logs/trace_prev.log"
const EXIT_MARK := "--- exit"
const MAX_LINES := 20000   # дальше начинаем файл заново, чтобы он не рос бесконечно
const MAX_CRASH := 5

static var _f: FileAccess
static var _lines := 0
static var _started := false
static var _closed := false


static func line(text: String) -> void:
	if _closed:
		return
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


## Нормальный выход: отметка в конце следа (её отсутствие при следующем запуске значит «упало»).
static func close() -> void:
	if _closed:
		return
	if _f != null:
		_f.store_line(EXIT_MARK)
		_f.flush()
		_f.close()
		_f = null
	_closed = true


static func _open() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	if not _started:
		_started = true
		keep_crash(PATH, DIR)
		if FileAccess.file_exists(PATH):
			DirAccess.rename_absolute(ProjectSettings.globalize_path(PATH), ProjectSettings.globalize_path(PREV))
	_f = FileAccess.open(PATH, FileAccess.WRITE)
	_lines = 0
	if _f != null:
		_f.store_line("--- %s · Godot %s" % [Time.get_datetime_string_from_system(), Engine.get_version_info().get("string", "")])


## Прошлый запуск не дописал «--- exit» — значит, упал: копия его следа остаётся надолго.
## Возвращает имя сохранённой копии или "" (путь и папка — параметрами, чтобы тест не трогал настоящий след).
static func keep_crash(path: String, dir: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var text := FileAccess.get_file_as_string(path).strip_edges()
	if text == "" or text.ends_with(EXIT_MARK):
		return ""
	var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var name := "trace_crash_%s_%06d.log" % [stamp, Time.get_ticks_usec() % 1000000]
	DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path("%s/%s" % [dir, name]))
	var crashes: Array = []
	for f in DirAccess.get_files_at(dir):
		if f.begins_with("trace_crash_"):
			crashes.append(f)
	crashes.sort()
	while crashes.size() > MAX_CRASH:
		DirAccess.remove_absolute(ProjectSettings.globalize_path("%s/%s" % [dir, crashes.pop_front()]))
	return name

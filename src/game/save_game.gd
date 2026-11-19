class_name SaveGame
extends RefCounted
## Сохранения: user://saves/<id>.json + <id>.png (снимок экрана). F5 — сохранить, F9 — загрузить последнее,
## при входе на этаж — автосохранение. Хранится забег (этаж, здоровье, тлеющие слова), состояние комнаты
## (где ученик, здоровье и мана, кто из врагов уже пал, открыт ли проход) и снимок экрана для истории.

const DIR := "user://saves"
const MAX_SAVES := 40
const MAX_AUTO := 6


static func _ensure_dir() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)


## Записать сохранение. data — словарь состояния, shot — снимок экрана (уменьшается до 480×270).
static func write(data: Dictionary, shot: Image) -> String:
	_ensure_dir()
	var id := "%d_%03d" % [int(Time.get_unix_time_from_system() * 1000.0), randi() % 1000]
	data["id"] = id
	data["time"] = Time.get_unix_time_from_system()   # с долями секунды: сохранения в одну секунду не путаются
	data["date"] = Time.get_datetime_string_from_system(false, true)
	if shot != null:
		var img := shot.duplicate() as Image
		img.resize(480, 270, Image.INTERPOLATE_LANCZOS)
		img.save_png("%s/%s.png" % [DIR, id])
	var f := FileAccess.open("%s/%s.json" % [DIR, id], FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(JSON.stringify(data, "  "))
	f.close()
	_prune()
	return id


## Все сохранения, новые сверху: [{...данные, "thumb": путь к снимку или ""}].
static func list() -> Array:
	_ensure_dir()
	var out: Array = []
	var d := DirAccess.open(DIR)
	if d == null:
		return out
	for fn in d.get_files():
		if not fn.ends_with(".json"):
			continue
		var f := FileAccess.open("%s/%s" % [DIR, fn], FileAccess.READ)
		if f == null:
			continue
		var data = JSON.parse_string(f.get_as_text())
		f.close()
		if typeof(data) != TYPE_DICTIONARY:
			continue
		var png := "%s/%s.png" % [DIR, fn.get_basename()]
		data["thumb"] = png if FileAccess.file_exists(png) else ""
		out.append(data)
	out.sort_custom(func(a, b): return float(a.get("time", 0)) > float(b.get("time", 0)))
	return out


static func latest() -> Dictionary:
	var l := list()
	return l[0] if not l.is_empty() else {}


static func remove(id: String) -> void:
	for ext in ["json", "png"]:
		var p := "%s/%s.%s" % [DIR, id, ext]
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


## Не копим бесконечно: автосохранений — последние MAX_AUTO, всего — MAX_SAVES.
static func _prune() -> void:
	var l := list()
	var autos := 0
	for i in l.size():
		var s: Dictionary = l[i]
		if bool(s.get("auto", false)):
			autos += 1
			if autos > MAX_AUTO:
				remove(str(s["id"]))
				continue
		if i >= MAX_SAVES:
			remove(str(s["id"]))

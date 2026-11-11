extends Node
## Весь контент из data/: враги, предметы, комнаты, словарь, рассказы, промпты, секретные слова.
## Новое секретное слово — это запись в JSON, а не правка кода.

var enemies := {}
var props := {}
var lexicon := {}
var narration := {}
var secret_words := {}
var room_order: Array = []
var _prompts := {}
var errors: Array = []


func _ready() -> void:
	reload()


func reload() -> void:
	errors.clear()
	enemies = load_json("res://data/enemies.json")
	props = load_json("res://data/props.json")
	lexicon = load_json("res://data/lexicon.json")
	narration = load_json("res://data/narration.json")
	secret_words = load_json("res://data/secret_words.json")
	room_order = Array(load_json("res://data/rooms/index.json").get("order", []))
	_prompts.clear()
	for e in errors:
		push_error(e)


func room(id: String) -> Dictionary:
	var r := load_json("res://data/rooms/%s.json" % id)
	if r.is_empty():
		return r
	r["id"] = id
	return r


func prompt(name: String) -> String:
	if not _prompts.has(name):
		_prompts[name] = read_text("res://data/prompts/%s.txt" % name)
	return _prompts[name]


## Всё, что нужно офлайн-интерпретатору.
func offline_pack() -> Dictionary:
	return {"lexicon": lexicon, "narration": narration, "enemies": enemies, "props": props}


func load_json(path: String) -> Dictionary:
	var text := read_text(path)
	if text == "":
		errors.append("Нет файла или он пуст: " + path)
		return {}
	var json := JSON.new()
	if json.parse(text) != OK:
		errors.append("%s: строка %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return {}
	if typeof(json.data) != TYPE_DICTIONARY:
		errors.append(path + ": ожидался объект {}")
		return {}
	var d: Dictionary = json.data
	d.erase("_comment")
	return d


static func read_text(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	return f.get_as_text()

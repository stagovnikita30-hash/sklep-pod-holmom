extends Node
## Весь контент из data/: враги, предметы, персонажи, реплики, звук, катсцены, секретные слова джема.
## Новое секретное слово — это запись в JSON, а не правка кода.

var enemies := {}
## Предметы (data/items.json → items).
var items := {}
var secret_words := {}
## Говорящие персонажи и таблица реплик для круглого окна (data/characters.json, data/dialogue/lines.json).
var characters := {}
var dialogue_lines := {}
## Профили звуков (data/audio.json): разброс высоты и громкости, лимиты одновременных звуков, приоритеты.
var audio_cfg := {}
## Катсцены (data/cutscenes.json).
var cutscenes := {}
var errors: Array = []


func _ready() -> void:
	reload()


func reload() -> void:
	errors.clear()
	enemies = load_json("res://data/enemies.json")
	items = Dictionary(load_json("res://data/items.json").get("items", {}))
	secret_words = load_json("res://data/secret_words.json")
	characters = load_json("res://data/characters.json")
	audio_cfg = load_json("res://data/audio.json")
	dialogue_lines = load_json("res://data/dialogue/lines.json")
	cutscenes = load_json("res://data/cutscenes.json")
	_apply_secret_words()
	for e in errors:
		push_error(e)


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


## Заполненные секретные слова джема (data/secret_words.json).
func secret_list() -> Array:
	var out: Array = []
	for w in secret_words.get("words", []):
		if typeof(w) == TYPE_DICTIONARY and str(w.get("word", "")).strip_edges() != "":
			out.append(w)
	return out


## Секретное слово может стать фишкой: врагу или предмету даётся новое имя (поле name).
func _apply_secret_words() -> void:
	for w in secret_list():
		var new_name := str(w.get("name", "")).strip_edges()
		if new_name == "":
			continue
		for pair in [["enemy", enemies], ["item", items]]:
			var id := str(w.get(pair[0], "")).strip_edges()
			var defs: Dictionary = pair[1]
			if id != "" and defs.has(id) and typeof(defs[id]) == TYPE_DICTIONARY:
				defs[id]["name"] = new_name

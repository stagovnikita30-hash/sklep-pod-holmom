extends Node
## Весь контент из data/: враги, предметы, комнаты, словарь, рассказы, промпты, секретные слова.
## Новое секретное слово — это запись в JSON, а не правка кода.

var enemies := {}
var props := {}
var summons := {}
## Улучшения из сундука (data/upgrades.json → list).
var upgrades: Array = []
## Предметы забега (data/items.json → items).
var items := {}
var lexicon := {}
var narration := {}
var secret_words := {}
## Облик пещер по биомам (data/biomes.json): цвета пола и скал, факелы, декор.
var biomes := {}
## Говорящие персонажи и таблица реплик для круглого окна (data/characters.json, data/dialogue/lines.json).
var characters := {}
## Профили звуков (data/audio.json): разброс высоты и громкости, лимиты одновременных звуков, приоритеты.
var audio_cfg := {}
var dialogue_lines := {}
## Катсцены (data/cutscenes.json): вступление, выходы боссов, поворот, финал.
var cutscenes := {}
var room_order: Array = []
var sandbox_room := "sandbox"
var _prompts := {}
var errors: Array = []


func _ready() -> void:
	reload()


func reload() -> void:
	errors.clear()
	enemies = load_json("res://data/enemies.json")
	props = load_json("res://data/props.json")
	summons = load_json("res://data/summons.json")
	upgrades = Array(load_json("res://data/upgrades.json").get("list", []))
	items = Dictionary(load_json("res://data/items.json").get("items", {}))
	lexicon = load_json("res://data/lexicon.json")
	narration = load_json("res://data/narration.json")
	secret_words = load_json("res://data/secret_words.json")
	biomes = load_json("res://data/biomes.json")
	characters = load_json("res://data/characters.json")
	audio_cfg = load_json("res://data/audio.json")
	dialogue_lines = load_json("res://data/dialogue/lines.json")
	cutscenes = load_json("res://data/cutscenes.json")
	var index := load_json("res://data/rooms/index.json")
	room_order = Array(index.get("order", []))
	sandbox_room = str(index.get("sandbox", "sandbox"))
	_apply_secret_words()
	_prompts.clear()
	for e in errors:
		push_error(e)


func room(id: String) -> Dictionary:
	var r := load_json("res://data/rooms/%s.json" % id)
	if r.is_empty():
		return r
	r["id"] = id
	return r


var _prompt_tags := {}


## Корни слов для меток необязательных частей промпта (data/prompts/tags.json).
func prompt_tags() -> Dictionary:
	if _prompt_tags.is_empty():
		_prompt_tags = load_json("res://data/prompts/tags.json")
	return _prompt_tags


func prompt(name: String) -> String:
	if not _prompts.has(name):
		_prompts[name] = read_text("res://data/prompts/%s.txt" % name)
	return _prompts[name]


## Всё, что нужно офлайн-интерпретатору.
func offline_pack() -> Dictionary:
	return {"lexicon": lexicon, "narration": narration, "enemies": enemies, "props": props, "summons": summons}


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


## Строки лора про секретные слова — дописываются в память Мастера, и он упоминает слова в рассказах.
func secret_lore() -> String:
	var lines := PackedStringArray()
	for w in secret_list():
		var lore := str(w.get("lore", "")).strip_edges()
		lines.append("В этом мире есть «%s»%s Упоминай это слово в рассказах, когда уместно." % [
			str(w["word"]).strip_edges(), (": " + lore) if lore != "" else "."])
	return "\n".join(lines)


## Секретное слово может стать фишкой: врагу или предмету даётся новое имя, а офлайн-разбор учится его понимать.
func _apply_secret_words() -> void:
	for w in secret_list():
		var word := str(w["word"]).strip_edges()
		var new_name := str(w.get("name", "")).strip_edges()
		for pair in [["enemy", enemies], ["prop", props]]:
			var id := str(w.get(pair[0], "")).strip_edges()
			var defs: Dictionary = pair[1]
			if id == "" or not defs.has(id):
				continue
			if new_name != "":
				defs[id]["name"] = new_name
			var roots: Array = defs[id].get("roots", [])
			for t in RulesUtil.tokenize(word + " " + new_name):
				var root: String = t.substr(0, maxi(3, t.length() - 2))
				if not roots.has(root):
					roots.append(root)
			defs[id]["roots"] = roots


## Облик биома комнаты; неизвестный — «gate». В комнате theme.floor (два цвета) заменяет цвета пола биома.
func biome(theme: Dictionary) -> Dictionary:
	var id := str(theme.get("biome", "gate"))
	var b: Dictionary = Dictionary(biomes.get(id, biomes.get("gate", {}))).duplicate(true)
	b["id"] = id
	if theme.has("walls"):
		b["walls"] = str(theme["walls"])   # «brick» — кирпичная кладка, иначе скала
	for k in ["rise", "flat_rows"]:
		if theme.has(k):
			b[k] = theme[k]   # перепад высот: подход террасами к залу (только вид)
	if (theme.get("floor", []) as Array).size() >= 2:
		b["floor"] = theme["floor"]
		b["checker"] = true
	return b

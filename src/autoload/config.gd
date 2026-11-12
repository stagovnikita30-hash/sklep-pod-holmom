extends Node
## Настройки ИИ: config/ai_config.cfg (в git) + config/ai_secret.cfg (ключ, вне git)
## + user://ai_settings.cfg (что игрок ввёл в окне F1). Последний перекрывает остальные.

const BASE_PATH := "res://config/ai_config.cfg"
const SECRET_PATH := "res://config/ai_secret.cfg"
const USER_PATH := "user://ai_settings.cfg"

signal changed

var _layers: Array = []  # ConfigFile по возрастанию приоритета


func _ready() -> void:
	reload()


func reload() -> void:
	_layers.clear()
	for p in [BASE_PATH, SECRET_PATH, USER_PATH]:
		var cf := ConfigFile.new()
		if FileAccess.file_exists(p) and cf.load(p) == OK:
			_layers.append(cf)
	changed.emit()


func value(section: String, key: String, fallback = null):
	for i in range(_layers.size() - 1, -1, -1):
		var cf: ConfigFile = _layers[i]
		if cf.has_section_key(section, key):
			return cf.get_value(section, key)
	return fallback


func gemini_key() -> String:
	var k := str(value("gemini", "api_key", "")).strip_edges()
	if k == "":
		k = OS.get_environment("GEMINI_API_KEY").strip_edges()
	return k


func gemini_models() -> Array:
	var m = value("gemini", "models", ["gemini-3.1-flash-lite"])
	if typeof(m) == TYPE_STRING:
		return [m]
	return Array(m)


func cloud_enabled() -> bool:
	return RulesUtil.to_bool(value("gemini", "enabled", true), true) and gemini_key() != ""


func server_enabled(section: String = "server") -> bool:
	return RulesUtil.to_bool(value(section, "enabled", false), false) and str(value(section, "base_url", "")) != ""


## Сохраняет то, что игрок ввёл в окне настроек. Пример: {"gemini": {"api_key": "..."}}
func save_user(sections: Dictionary) -> void:
	var cf := ConfigFile.new()
	if FileAccess.file_exists(USER_PATH):
		cf.load(USER_PATH)
	for sec in sections.keys():
		for k in sections[sec].keys():
			cf.set_value(sec, k, sections[sec][k])
	cf.save(USER_PATH)
	reload()

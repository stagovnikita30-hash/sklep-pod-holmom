extends Node
## Настройки ИИ: config/ai_config.cfg (в git) + config/ai_secret.cfg (ключ, вне git)
## + user://ai_settings.cfg (что игрок ввёл в окне F1). Последний перекрывает остальные.
## Сборка джема: ключей в ней нет (ai_secret.cfg исключён из экспорта), все облака идут через посредника —
## Cloudflare Worker из [proxy] url (worker/ai-proxy.js). Он сам подставляет ключи джема. Посредник включается,
## если файла ключей нет, либо служебно: -- --proxy или -- --proxy=<адрес>. Свой ключ из F1 идёт напрямую в Google.

const BASE_PATH := "res://config/ai_config.cfg"
const SECRET_PATH := "res://config/ai_secret.cfg"
const USER_PATH := "user://ai_settings.cfg"
const PLAYER_ID_PATH := "user://player_id.txt"
const PROXY_KEY := "proxy"   # заглушка ключа: посредник её выбрасывает

signal changed

var _layers: Array = []  # ConfigFile по возрастанию приоритета
var proxy_url := ""        # адрес посредника, если он сейчас используется


func _ready() -> void:
	reload()


func reload() -> void:
	_layers.clear()
	var user := ConfigFile.new()
	var has_user := FileAccess.file_exists(USER_PATH) and user.load(USER_PATH) == OK
	for p in [BASE_PATH, SECRET_PATH]:
		var cf := ConfigFile.new()
		if FileAccess.file_exists(p) and cf.load(p) == OK:
			_layers.append(cf)
	proxy_url = _proxy_target()
	if proxy_url != "":
		_layers.append(proxy_layer(proxy_url, has_user and str(user.get_value("gemini", "api_key", "")).strip_edges() != ""))
		AiProvider.proxy_prefix = proxy_url
		AiProvider.proxy_headers = PackedStringArray(["X-Slovoplet-App: 1", "X-Slovoplet-Player: " + player_id()])
	else:
		AiProvider.proxy_prefix = ""
	if has_user:
		_layers.append(user)
	changed.emit()


## Адрес посредника или "" (тогда — прямые запросы с ключами из ai_secret.cfg).
func _proxy_target() -> String:
	var url := ""
	var forced := false
	for a in OS.get_cmdline_user_args():
		if a == "--proxy":
			forced = true
		elif a.begins_with("--proxy="):
			forced = true
			url = a.trim_prefix("--proxy=")
	if url == "":
		url = str(value("proxy", "url", "")).strip_edges()
	if url == "" or not RulesUtil.to_bool(value("proxy", "enabled", true), true):
		return ""
	if forced or not FileAccess.file_exists(SECRET_PATH):
		return url.trim_suffix("/")
	return ""


## Настройки «через посредника»: адреса облаков — пути Worker'а, ключи — заглушки.
## own_gemini_key — игрок вписал свой ключ в F1: тогда Gemini идёт напрямую в Google с его ключом.
static func proxy_layer(url: String, own_gemini_key: bool) -> ConfigFile:
	var cf := ConfigFile.new()
	if not own_gemini_key:
		cf.set_value("gemini", "api_key", PROXY_KEY)
		cf.set_value("gemini", "endpoint", url + "/gemini/v1beta")
	cf.set_value("server", "enabled", true)
	cf.set_value("server", "base_url", url + "/groq/openai/v1")
	cf.set_value("server", "model", "openai/gpt-oss-120b")
	cf.set_value("server", "extra_prompt", "server_hints")
	cf.set_value("server", "api_key", PROXY_KEY)
	cf.set_value("server", "timeout_sec", 10.0)
	cf.set_value("server2", "enabled", true)
	cf.set_value("server2", "base_url", url + "/cf/client/v4/accounts/jam/ai/v1")
	cf.set_value("server2", "model", "@cf/meta/llama-3.3-70b-instruct-fp8-fast")
	cf.set_value("server2", "extra_prompt", "server_hints")
	cf.set_value("server2", "api_key", PROXY_KEY)
	cf.set_value("server2", "timeout_sec", 10.0)
	cf.set_value("server3", "enabled", false)
	return cf


## Анонимный id этой копии игры (для лимита запросов у посредника). Ничего личного.
func player_id() -> String:
	if FileAccess.file_exists(PLAYER_ID_PATH):
		var s := FileAccess.get_file_as_string(PLAYER_ID_PATH).strip_edges()
		if s.length() >= 16:
			return s
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var id := "%08x%08x%08x" % [rng.randi(), rng.randi(), Time.get_ticks_usec() & 0xffffffff]
	var f := FileAccess.open(PLAYER_ID_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(id)
	return id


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


## Адрес Gemini API: свой (если посредник) или Google.
func gemini_endpoint() -> String:
	return str(value("gemini", "endpoint", "https://generativelanguage.googleapis.com/v1beta")).trim_suffix("/")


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

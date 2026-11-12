extends Node
## Цепочка «облако → совместимый сервер → офлайн». Один запрос на ход.
## ИИ никогда не меняет состояние игры: отсюда выходит только проверенный словарь-намерение.

signal source_changed(source: String, detail: String, ms: int)

var _gemini := ProviderGemini.new()
var _server := ProviderOpenAI.new()
var _fail_streak := 0
var _cloud_off_until := 0
var busy := false
## Только офлайн-словарь (служебный запуск, презентация без сети).
var force_offline := false
var last_source := "offline"
var last_error := ""


func _ready() -> void:
	Config.changed.connect(_apply_config)
	_apply_config()


func _apply_config() -> void:
	_gemini.api_key = Config.gemini_key()
	_gemini.models = Config.gemini_models()
	_gemini.endpoint = str(Config.value("gemini", "endpoint", _gemini.endpoint))
	_gemini.thinking_level = str(Config.value("gemini", "thinking_level", "minimal"))
	_gemini.temperature = float(Config.value("gemini", "temperature", 0.9))
	_gemini.timeout = float(Config.value("gemini", "timeout_sec", 6.0))
	_server.base_url = str(Config.value("server", "base_url", _server.base_url))
	_server.model = str(Config.value("server", "model", ""))
	_server.api_key = str(Config.value("server", "api_key", ""))
	_server.timeout = float(Config.value("server", "timeout_sec", 8.0))
	_fail_streak = 0
	_cloud_off_until = 0


func cloud_state() -> String:
	if not Config.cloud_enabled():
		return "нет ключа"
	if Time.get_ticks_msec() < _cloud_off_until:
		return "пауза %d с" % ceili((_cloud_off_until - Time.get_ticks_msec()) / 1000.0)
	return "готово"


## Разобрать заклинание. Возвращает {"intent", "source": cloud/server/offline, "detail", "ms", "error"}.
func interpret(spell: String, board: BoardState, burn: WordBurn) -> Dictionary:
	busy = true
	var t0 := Time.get_ticks_msec()
	var system := SpellPrompt.system_prompt(Content.prompt("system"), Content.prompt("world") + "\n" + Content.secret_lore())
	var user := SpellPrompt.user_message(Content.prompt("scene"), SpellPrompt.board_description(board, burn), spell)
	var schema := SpellSchema.response_schema()
	var intent := {}
	var source := "offline"
	var detail := "офлайн-словарь"
	last_error = ""

	if not force_offline and Config.cloud_enabled() and Time.get_ticks_msec() >= _cloud_off_until:
		var r: Dictionary = await _gemini.request_spell(self, system, user, schema)
		# Бывает, что запрос просто завис: один раз повторяем, пока не истёк общий срок
		if not r.get("ok", false) and "тайм-аут" in str(r.get("error", "")):
			r = await _gemini.request_spell(self, system, user, schema)
		intent = _to_intent(r, board)
		if not intent.is_empty():
			source = "cloud"
			detail = _gemini.display_name()
			_fail_streak = 0
		else:
			last_error = str(r.get("error", "невалидный JSON"))
			_fail_streak += 1
			if _fail_streak >= int(Config.value("fallback", "fail_streak_limit", 2)):
				_cloud_off_until = Time.get_ticks_msec() + int(float(Config.value("fallback", "cooldown_sec", 60.0)) * 1000.0)
				_fail_streak = 0

	if intent.is_empty() and not force_offline and Config.server_enabled():
		var r2: Dictionary = await _server.request_spell(self, system, user, schema)
		intent = _to_intent(r2, board)
		if not intent.is_empty():
			source = "server"
			detail = _server.display_name()
		else:
			last_error += ("; " if last_error != "" else "") + str(r2.get("error", "невалидный JSON"))

	if intent.is_empty():
		intent = offline(spell, board)
	var ms := Time.get_ticks_msec() - t0
	last_source = source
	busy = false
	source_changed.emit(source, detail, ms)
	return {"intent": intent, "source": source, "detail": detail, "ms": ms, "error": last_error}


func offline(spell: String, board: BoardState) -> Dictionary:
	var raw := OfflineInterpreter.interpret(SpellPrompt.sanitize_spell(spell), board, Content.offline_pack())
	return SpellSchema.validate(raw, board)


func _to_intent(r: Dictionary, board: BoardState) -> Dictionary:
	if not r.get("ok", false):
		return {}
	if r.get("blocked", false):
		var refusals: Array = Content.narration.get("refusal", [SpellSchema.DEFAULT_REFUSAL])
		return SpellSchema.validate({"understood": false, "refusal": str(RulesUtil.pick(refusals, str(Time.get_ticks_msec())))}, board)
	var raw = JsonExtract.parse(str(r.get("text", "")))
	return SpellSchema.validate(raw, board)


## Хроника забега от Мастера в финале: {"title", "text", "source"}. Один запрос; без сети — шаблон.
func epilogue(summary: String, fallback: Dictionary) -> Dictionary:
	if not force_offline and Config.cloud_enabled():
		var schema := {"type": "OBJECT", "properties": {"title": {"type": "STRING"}, "text": {"type": "STRING"}}, "required": ["title", "text"]}
		var system := Content.prompt("epilogue") + "\n" + Content.secret_lore()
		var r: Dictionary = await _gemini.request_spell(self, system, "СВОДКА ЗАБЕГА:\n" + summary, schema)
		if r.get("ok", false) and not r.get("blocked", false):
			var d = JsonExtract.parse(str(r.get("text", "")))
			if typeof(d) == TYPE_DICTIONARY and str(d.get("text", "")).strip_edges() != "":
				source_changed.emit("cloud", _gemini.display_name(), 0)
				return {"title": RulesUtil.clip(str(d.get("title", fallback.get("title", ""))), 60), "text": RulesUtil.clip(str(d["text"]), 700), "source": "cloud"}
	return {"title": str(fallback.get("title", "")), "text": str(fallback.get("text", "")), "source": "offline"}


## Проверка связи из окна F1: маленький запрос к облаку и к серверу.
func test_connection() -> String:
	var lines := PackedStringArray()
	var sys := "Ответь JSON-объектом {\"understood\": true, \"title\": \"Проверка\"}."
	if Config.cloud_enabled():
		var t0 := Time.get_ticks_msec()
		var r: Dictionary = await _gemini.request_spell(self, sys, "Проверка связи.", SpellSchema.response_schema())
		lines.append("Облако: %s за %d мс" % ["отвечает (" + _gemini.last_model + ")" if r.get("ok", false) else "ошибка — " + str(r.get("error", "")), Time.get_ticks_msec() - t0])
	else:
		lines.append("Облако: ключ не задан")
	if Config.server_enabled():
		var t1 := Time.get_ticks_msec()
		var r2: Dictionary = await _server.request_spell(self, sys, "Проверка связи.", SpellSchema.response_schema())
		lines.append("Сервер: %s за %d мс" % ["отвечает" if r2.get("ok", false) else "ошибка — " + str(r2.get("error", "")), Time.get_ticks_msec() - t1])
	else:
		lines.append("Сервер: выключен")
	lines.append("Офлайн: всегда готов")
	_fail_streak = 0
	_cloud_off_until = 0
	return "\n".join(lines)

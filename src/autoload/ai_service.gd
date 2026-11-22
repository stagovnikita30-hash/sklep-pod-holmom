extends Node
## Цепочка «облако → совместимый сервер → офлайн». Один запрос на ход.
## ИИ никогда не меняет состояние игры: отсюда выходит только проверенный словарь-намерение.

signal source_changed(source: String, detail: String, ms: int)

var _gemini := ProviderGemini.new()
## Запасные серверы по порядку: разделы [server], [server2], [server3] в настройках.
const SERVER_SECTIONS := ["server", "server2", "server3", "local"]
## Сколько максимум ждать Gemini, имея отказ от запасного сервера.
const SOFT_WAIT_MS := 5000
var _servers: Array = []  # [{"section", "provider"}]
var _fail_streak := 0
var _cloud_off_until := 0
## Кэш ответов ИИ: одинаковые слова в похожей сцене не тратят лимит (user://ai_cache.json, переживает перезапуск).
const CACHE_PATH := "user://ai_cache.json"
const CACHE_MAX := 400
var _cache := {}
var _cache_order: Array = []
var cache_hits := 0
var busy := false
## Только офлайн-словарь (служебный запуск, презентация без сети).
var force_offline := false
var last_source := "offline"
var last_error := ""


func _ready() -> void:
	_load_cache()
	Config.changed.connect(_apply_config)
	_apply_config()


func _apply_config() -> void:
	_gemini.api_key = Config.gemini_key()
	_gemini.models = Config.gemini_models()
	_gemini.endpoint = str(Config.value("gemini", "endpoint", _gemini.endpoint))
	_gemini.thinking_level = str(Config.value("gemini", "thinking_level", "minimal"))
	_gemini.temperature = float(Config.value("gemini", "temperature", 0.9))
	_gemini.timeout = float(Config.value("gemini", "timeout_sec", 9.0))
	_gemini.hedge = RulesUtil.to_bool(Config.value("gemini", "hedge", false), false)
	_servers.clear()
	for sec in SERVER_SECTIONS:
		var sp := ProviderOpenAI.new()
		sp.base_url = str(Config.value(sec, "base_url", sp.base_url))
		if sec == "local":
			sp.base_url = LocalAi.base_url()   # свой ИИ внутри игры (ai/ рядом с игрой)
			sp.model = LocalAi.MODEL
			sp.system_override = SpellPrompt.system_prompt(Content.prompt("system_local"), "", Content.summons)
		sp.model = str(Config.value(sec, "model", ""))
		sp.api_key = str(Config.value(sec, "api_key", ""))
		sp.timeout = float(Config.value(sec, "timeout_sec", 8.0))
		sp.reasoning_effort = str(Config.value(sec, "reasoning_effort", "low"))
		var extra_name := str(Config.value(sec, "extra_prompt", ""))
		sp.extra_system = Content.prompt(extra_name) if extra_name != "" else ""
		_servers.append({"section": sec, "provider": sp})
	_fail_streak = 0
	_cloud_off_until = 0


func cloud_state() -> String:
	if not Config.cloud_enabled():
		return "нет ключа"
	if Time.get_ticks_msec() < _cloud_off_until:
		return "пауза %d с" % ceili((_cloud_off_until - Time.get_ticks_msec()) / 1000.0)
	return "готово"


## Разобрать заклинание. Возвращает {"intent", "source": cloud/server/offline, "detail", "ms", "error"}.
## sel — выбор игрока кликом (Selection.context): блок «ВЫБРАНО» в запросе и значения по умолчанию при проверке.
func interpret(spell: String, board: BoardState, burn: WordBurn, sel: Dictionary = {}) -> Dictionary:
	busy = true
	var t0 := Time.get_ticks_msec()
	# в запрос идут только нужные этим словам части правил и короткий мир (секретные слова джема — всегда)
	var found: Array = []
	for e in Array(offline(spell, board, sel).get("effects", [])):
		found.append(str(Dictionary(e).get("type", "")))
	var tags := SpellPrompt.prompt_tags(spell, board, Content.prompt_tags(), found)
	var system := SpellPrompt.system_prompt(Content.prompt("system"), Content.prompt("world_brief") + "\n" + Content.secret_lore(), Content.summons, tags)
	var scene := SpellPrompt.board_description(board, burn, tags)
	# те же слова в той же сцене (те же существа рядом, тот же выбор) — ответ из кэша, без запроса
	var ckey := cache_key(spell, board, sel)
	if _cache.has(ckey) and not force_offline:
		var cached := _to_intent({"ok": true, "text": _cache[ckey]}, board, sel)
		if not cached.is_empty():
			cache_hits += 1
			busy = false
			var cms := Time.get_ticks_msec() - t0
			source_changed.emit("cloud", "кэш", cms)
			print("[ИИ] кэш · запросов к Gemini за сессию: %d" % ProviderGemini.calls)
			_finalize_epic(cached, spell)
			cached = SpellSchema.spread_targets(cached, board, SpellSchema.target_count(spell))
			return {"intent": cached, "source": "cloud", "detail": "кэш", "ms": cms, "error": ""}
	var picked := Selection.prompt_line(board, sel)
	if picked != "":
		scene += "\n" + picked
	var user := SpellPrompt.user_message(Content.prompt("scene"), scene, spell)
	var schema := SpellSchema.response_schema()
	var intent := {}
	var source := "offline"
	var detail := "офлайн-словарь"
	last_error = ""

	# Gemini — основной канал. Если за hedge_after с нет ответа (или он упал), параллельно
	# спрашивается запасной сервер (Groq и т. п.): побеждает первый осмысленный ответ.
	var race := AiProvider.Race.new()
	var state := {"server_started": false}
	# служебно: --local-ai — только свой ИИ на этом компьютере (Ollama), без облака
	var local_only := OS.get_cmdline_user_args().has("--local-ai")
	var gem_on := not force_offline and not local_only and Config.cloud_enabled() and Time.get_ticks_msec() >= _cloud_off_until
	var srv_on := false
	var active: Array = []
	if not force_offline:
		for sv in _servers:
			var sp: ProviderOpenAI = sv["provider"]
			var sec := str(sv["section"])
			var is_local := sec == "local"
			if is_local and not (LocalAi.is_ready() and RulesUtil.to_bool(Config.value("local", "enabled", true), true)):
				continue   # свой ИИ ещё грузится или его нет в сборке
			if (is_local or Config.server_enabled(sec)) and (is_local or not local_only):
				active.append(sp)
	srv_on = not active.is_empty()
	state["started"] = []
	for i in active.size():
		(state["started"] as Array).append(false)
	var ctx := {"system": system, "user": user, "schema": schema, "board": board, "race": race, "state": state, "srv_on": srv_on, "servers": active, "t0": t0, "sel": sel, "cache_key": ckey}
	if gem_on:
		race.pending += 1
		state["gem_pending"] = true
		_try_gemini(ctx)
		if srv_on:
			# запасные серверы подключаются по очереди: через hedge_after, 2×hedge_after, ...
			for k in active.size():
				get_tree().create_timer(_gemini.hedge_after * (k + 1)).timeout.connect(func(): _start_server(ctx))
	elif srv_on:
		_start_server(ctx)
	if race.pending > 0:
		# общий срок ответа: никакой запасной сервер не держит игру дольше (иначе — офлайн-словарь)
		get_tree().create_timer(float(Config.value("fallback", "total_sec", 10.0))).timeout.connect(race.expire)
		var won: Dictionary = await race.done
		if won.get("ok", false):
			intent = won["intent"]
			source = str(won["source"])
			detail = str(won["detail"])
		else:
			last_error = str(won.get("error", "невалидный JSON"))

	if intent.is_empty():
		intent = offline(spell, board, sel)
	elif not bool(intent.get("understood", false)):
		var saved := rescue_refusal(intent, spell, board, sel)
		if not saved.is_empty():
			intent = saved
			source = "offline"
			detail = "офлайн: ИИ отказал, цель выбрана"
	elif (intent.get("visual", {}) as Dictionary).is_empty() and bool(intent.get("understood", false)):
		# ИИ не описал вид — берём его из слов игрока («рой фиолетовых игл»)
		intent["visual"] = SpellSchema.visual(OfflineInterpreter.visual_words(spell))
	_finalize_epic(intent, spell)
	intent = SpellSchema.spread_targets(intent, board, SpellSchema.target_count(spell))   # «в двух клякс» — по двум
	var ms := Time.get_ticks_msec() - t0
	last_source = source
	busy = false
	source_changed.emit(source, detail, ms)
	print("[ИИ-замер] %s · %d мс · токены %s · запросов к Gemini за сессию: %d" % [detail, ms, str(_gemini.last_usage), ProviderGemini.calls])
	return {"intent": intent, "source": source, "detail": detail, "ms": ms, "error": last_error}


func _try_gemini(ctx: Dictionary) -> void:
	var board: BoardState = ctx["board"]
	var race: AiProvider.Race = ctx["race"]
	var r: Dictionary = await _gemini.request_spell(self, ctx["system"], ctx["user"], ctx["schema"])
	ctx["state"]["gem_pending"] = false
	var intent := _to_intent(r, board, ctx["sel"])
	if not intent.is_empty():
		_remember(ctx, r)
		_fail_streak = 0
		race.submit({"ok": true, "intent": intent, "source": "cloud", "detail": _gemini.display_name()})
		return
	_fail_streak += 1
	Trace.line("gemini fail: %s" % RulesUtil.clip(str(r.get("error", "")), 120))
	if str(r.get("error", "")).contains("player_limit"):
		# лимит посредника на игрока (в минуту) — короткая пауза, а не получасовой отдых
		_cloud_off_until = Time.get_ticks_msec() + 60000
		_fail_streak = 0
	elif str(r.get("error", "")).contains("429"):
		# дневной лимит кончился: облако отдыхает долго, игра молча идёт на запасных и офлайн-шаблонах
		_cloud_off_until = Time.get_ticks_msec() + int(float(Config.value("fallback", "quota_cooldown_sec", 1800.0)) * 1000.0)
		_fail_streak = 0
	elif _fail_streak >= int(Config.value("fallback", "fail_streak_limit", 2)):
		_cloud_off_until = Time.get_ticks_msec() + int(float(Config.value("fallback", "cooldown_sec", 60.0)) * 1000.0)
		_fail_streak = 0
	# Gemini не вышел — запасной сервер подключается сразу, не дожидаясь таймера
	_start_server(ctx)
	race.submit({"ok": false, "error": str(r.get("error", "невалидный JSON"))})


## Запускает первый ещё не опрошенный запасной сервер.
func _start_server(ctx: Dictionary) -> void:
	var race: AiProvider.Race = ctx["race"]
	var started: Array = ctx["state"]["started"]
	if race.fin or not ctx["srv_on"]:
		return
	var idx := started.find(false)
	if idx < 0:
		return
	started[idx] = true
	race.pending += 1
	var sp: ProviderOpenAI = ctx["servers"][idx]
	var r: Dictionary = await sp.request_spell(self, ctx["system"], ctx["user"], ctx["schema"])
	if OS.get_cmdline_user_args().has("--dump-raw"):
		print("[RAW] ", str(r.get("text", r.get("error", "")))) 
	var intent := _to_intent(r, ctx["board"], ctx["sel"])
	if not intent.is_empty() and intent.get("understood", false):
		_remember(ctx, r)
	# Запасные модели строже и чаще отказывают творческим фразам: их отказ не перебивает
	# Gemini, пока тот ещё думает (если Gemini сам не ответит — игра разберёт фразу офлайн).
	var soft_refusal: bool = not intent.is_empty() and not intent.get("understood", false) and bool(ctx["state"].get("gem_pending", false))
	if soft_refusal:
		# ждём Gemini не дольше SOFT_WAIT_MS от начала запроса, потом принимаем отказ
		var wait_ms := maxi(0, SOFT_WAIT_MS - (Time.get_ticks_msec() - int(ctx["t0"])))
		await get_tree().create_timer(wait_ms / 1000.0).timeout
		race.submit({"ok": true, "intent": intent, "source": "server", "detail": sp.display_name()})
	elif not intent.is_empty():
		race.submit({"ok": true, "intent": intent, "source": "server", "detail": sp.display_name()})
	else:
		_start_server(ctx)  # этот не вышел — следующий в очереди
		race.submit({"ok": false, "error": str(r.get("error", "невалидный JSON"))})


## Легендарным заклинание становится только если слов достаточно и замысел выдуман.
static func _finalize_epic(intent: Dictionary, spell: String) -> void:
	var words := RulesUtil.tokenize(spell).size()
	var ok_epic: bool = bool(intent.get("epic_requested", false)) and words >= Balance.EPIC_MIN_WORDS \
		and int(intent.get("creativity", 0)) >= Balance.EPIC_MIN_CREATIVITY and not (intent.get("effects_epic", []) as Array).is_empty()
	intent["epic"] = ok_epic
	if not ok_epic:
		intent["effects_epic"] = []


func offline(spell: String, board: BoardState, sel: Dictionary = {}) -> Dictionary:
	var raw := OfflineInterpreter.interpret(SpellPrompt.sanitize_spell(spell), board, Content.offline_pack(), sel)
	return SpellSchema.validate(raw, board, sel)


func _to_intent(r: Dictionary, board: BoardState, sel: Dictionary = {}) -> Dictionary:
	if not r.get("ok", false):
		return {}
	if r.get("blocked", false):
		var refusals: Array = Content.narration.get("refusal", [SpellSchema.DEFAULT_REFUSAL])
		return SpellSchema.validate({"understood": false, "refusal": str(RulesUtil.pick(refusals, str(Time.get_ticks_msec())))}, board)
	var raw = JsonExtract.parse(str(r.get("text", "")))
	return SpellSchema.validate(raw, board, sel)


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
	var any_server := false
	for sv in _servers:
		if Config.server_enabled(str(sv["section"])):
			any_server = true
			var t1 := Time.get_ticks_msec()
			var r2: Dictionary = await (sv["provider"] as ProviderOpenAI).request_spell(self, sys, "Проверка связи.", SpellSchema.response_schema())
			lines.append("Сервер %s: %s за %d мс" % [sv["section"], "отвечает" if r2.get("ok", false) else "ошибка — " + str(r2.get("error", "")), Time.get_ticks_msec() - t1])
	if not any_server:
		lines.append("Сервер: выключен")
	lines.append("Офлайн: всегда готов")
	_fail_streak = 0
	_cloud_off_until = 0
	return "\n".join(lines)


# ---------------------------------------------------------------- кэш ответов

## Ключ кэша: слова без регистра и знаков + комната + существа и предметы в пределах дальности + выбор кликом.
## Здоровье и статусы в ключ не входят: ответ всё равно заново проверяется по текущей доске (SpellSchema.validate).
static func cache_key(spell: String, board: BoardState, sel: Dictionary = {}) -> String:
	var t := spell.to_lower().strip_edges()
	var re := RegEx.new()
	re.compile("[^\\p{L}\\p{N} ]")
	t = re.sub(t, " ", true)
	t = " ".join(t.split(" ", false))
	var near: Array = []
	for e in board.entities.values():
		if e.is_active() and e.kind != "player" and RulesUtil.dist(board.player().cell, e.cell) <= Balance.SPELL_RANGE:
			near.append(e.id)
	near.sort()
	return ("%s|%s|%s|%s" % [t, ",".join(PackedStringArray(near)), str(sel), prompt_version()]).md5_text()


## Версия промпта: поменялся промпт (новые поля ответа) — старые ответы из кэша на диске больше не подходят.
static var _prompt_ver := ""


static func prompt_version() -> String:
	if _prompt_ver == "":
		_prompt_ver = FileAccess.get_file_as_string("res://data/prompts/system.txt").md5_text().substr(0, 8)
	return _prompt_ver


## Ответ ИИ — отказ (understood=false)?
static func is_refusal_text(text: String) -> bool:
	var raw = JsonExtract.parse(text)
	return typeof(raw) == TYPE_DICTIONARY and not RulesUtil.to_bool(raw.get("understood", true), true)


## ИИ отказал, но игрок выбрал цель кликом (или отказ про дальность/стену): пробуем свой разбор слов.
## «Каменная пуля» в выбранную ведьму — понятное заклинание, отказ ИИ тут — его ошибка.
func rescue_refusal(intent: Dictionary, spell: String, board: BoardState, sel: Dictionary) -> Dictionary:
	if bool(intent.get("understood", false)):
		return {}
	var why := str(intent.get("refusal", "")).to_lower()
	var about_reach := why.contains("далек") or why.contains("далёк") or why.contains("стен") or why.contains("не достать")
	if sel.is_empty() and not about_reach:
		return {}
	var off := offline(spell, board, sel)
	return off if bool(off.get("understood", false)) else {}


func _remember(ctx: Dictionary, r: Dictionary) -> void:
	var key := str(ctx.get("cache_key", ""))
	if key == "" or str(r.get("text", "")) == "" or r.get("blocked", false) or is_refusal_text(str(r["text"])):
		return   # отказы не запоминаем: один неверный «слишком далеко» иначе повторялся бы на те же слова
	if not _cache.has(key):
		_cache_order.append(key)
	_cache[key] = str(r["text"])
	while _cache_order.size() > CACHE_MAX:
		_cache.erase(_cache_order.pop_front())
	var f := FileAccess.open(CACHE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"order": _cache_order, "items": _cache}))


func _load_cache() -> void:
	if not FileAccess.file_exists(CACHE_PATH):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(CACHE_PATH))
	if typeof(d) == TYPE_DICTIONARY:
		_cache = Dictionary(d.get("items", {}))
		_cache_order = Array(d.get("order", _cache.keys()))
		for k in _cache.keys():
			if is_refusal_text(str(_cache[k])):
				_cache.erase(k)   # старый кэш мог запомнить отказ
				_cache_order.erase(k)


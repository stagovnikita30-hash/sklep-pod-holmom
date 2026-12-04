class_name StoryRules
extends RefCounted
## Правила сюжетных триггеров: когда срабатывает, что выбрать, какой голос у реплики. Чистая логика без сцены —
## узел StoryDirector только собирает события и выполняет действия. Данные — data/story/triggers.json,
## реплики — data/dialogue/lines.json, голоса — data/voices.json.
##
## Триггер: {"id", "level", "on", …поля повода…, "if", "once", "cooldown", "chance", "delay", "do": [действия]}
##   on = "area"        — герой вошёл в круг: "at": [x, z], "radius" (метры мира)
##        "room"        — герой вошёл в комнату подземелья: "room": "X" (буква из crypt.json / caves.json)
##        "enter_level" — уровень загрузился
##        "enemy_died"  — "kind" (тип из combat.json) и/или "name" (имя врага на уровне)
##        "quest"       — задание "quest" дошло до этапа "stage" (или выше, если "or_more": true)
##        "flag"        — флаг "flag" стал true
##        "combat"      — исход защиты или действие героя: "what": "parry" | "block" | "hit" | "cast_fire" …
##        "boss_phase"  — "name" босса и "phase"
##        "boss_defeated" — босс побеждён: "kind" и/или "name" (как enemy_died, но только боссы; этап 7)
##        "combat" от врагов (этап 7): "cast_broken" — сорван каст вампиризма, "boss_opened" — окно уязвимости босса
##        "signal"      — сигнал разговора [signal arg="…"]: "arg"
##   if — условие в формате разговоров: «{quest.bell} == 1 and {flag.shard}»
##   once (по умолчанию true) — один раз за игру (флаг story_<id> в Game, сохраняется);
##   cooldown — секунд между повторами (для once = false); chance — 0..1; delay — секунд до действий.
## Действия: {"say": id | [id…]} — по очереди; {"say_one": [id…]} — одна случайная (без повтора подряд);
##   {"quest": [id, этап]} — только вперёд; {"flag": id | [id, bool]}; {"tip": id}; {"notice": текст}; {"talk": путь .dtl}.

const EVENTS := ["area", "room", "enter_level", "enemy_died", "boss_defeated", "quest", "flag", "combat", "boss_phase", "signal"]
const ACTIONS := ["say", "say_one", "quest", "flag", "tip", "notice", "talk"]


## Повод совпал с событием ev = {"on": …, поля}. Для "area" событие несёт "pos": Vector2(x, z).
static func matches(trig: Dictionary, ev: Dictionary) -> bool:
	var on := str(trig.get("on", ""))
	if on != str(ev.get("on", "")):
		return false
	match on:
		"area":
			var at: Array = trig.get("at", [0, 0])
			var p: Vector2 = ev.get("pos", Vector2.INF)
			return p.distance_to(Vector2(float(at[0]), float(at[1]))) <= float(trig.get("radius", 6.0))
		"room":
			return str(trig.get("room", "")) == str(ev.get("room", ""))
		"enter_level":
			return true
		"enemy_died", "boss_defeated":
			if trig.has("kind") and str(trig["kind"]) != str(ev.get("kind", "")):
				return false
			if trig.has("name") and str(trig["name"]) != str(ev.get("name", "")):
				return false
			return true
		"quest":
			if str(trig.get("quest", "")) != str(ev.get("quest", "")):
				return false
			var st := int(ev.get("stage", 0))
			var want := int(trig.get("stage", 1))
			return st >= want if bool(trig.get("or_more", false)) else st == want
		"flag":
			return str(trig.get("flag", "")) == str(ev.get("flag", ""))
		"combat":
			return str(trig.get("what", "")) == str(ev.get("what", ""))
		"boss_phase":
			if trig.has("name") and str(trig["name"]) != str(ev.get("name", "")):
				return false
			return int(trig.get("phase", 2)) == int(ev.get("phase", 0))
		"signal":
			return str(trig.get("arg", "")) == str(ev.get("arg", ""))
	return false


## Можно ли сработать сейчас: уровень, однократность, пауза между повторами, шанс, условие.
## fired(id) → bool (уже срабатывал за игру); last — {id: время последнего срабатывания}; roll — случайное 0..1.
static func can_fire(trig: Dictionary, level_id: String, now: float, fired: Callable, last: Dictionary, roll: float, get_var: Callable) -> bool:
	var lv := str(trig.get("level", ""))
	if lv != "" and lv != level_id:
		return false
	var id := str(trig.get("id", ""))
	if bool(trig.get("once", true)):
		if fired.call(id):
			return false
	elif last.has(id) and now - float(last[id]) < float(trig.get("cooldown", 30.0)):
		return false
	if roll > float(trig.get("chance", 1.0)):
		return false
	return Dtl.check(str(trig.get("if", "")), get_var)


## Одна реплика из вариантов: случайная, но не та же, что в прошлый раз (если есть выбор).
static func pick(ids: Array, last_id: String, roll: float) -> String:
	if ids.is_empty():
		return ""
	var pool := ids.duplicate()
	if pool.size() > 1:
		pool.erase(last_id)
	return str(pool[clampi(int(roll * pool.size()), 0, pool.size() - 1)])


## Реплика из таблицы для показа: говорящий, текст, эмоция, важность и путь к голосу.
## Голос — поле voice или формула записанных голосов (VoiceLines.line_path): правка текста = новая запись.
static func line(lines: Dictionary, id: String, lang: String = "ru") -> Dictionary:
	var l: Dictionary = lines.get(id, {})
	if l.is_empty():
		return {}
	var who := str(l.get("speaker", ""))
	var text := Dialogue.localized(l.get("text", ""), lang)
	var voice := str(l.get("voice", ""))
	if voice == "":
		voice = VoiceLines.line_path(who, Dialogue.localized(l.get("text", ""), "ru"))
	return {"id": id, "speaker": who, "text": text, "voice": voice,
		"emotion": str(l.get("emotion", "calm")), "priority": str(l.get("priority", "normal"))}


## Сколько держать строку на экране: по тексту, но не меньше записи голоса.
static func hold_sec(text_len: int, voice_sec: float) -> float:
	var by_text := clampf(text_len * Dialogue.SEC_PER_CHAR, Dialogue.MIN_SEC, Dialogue.MAX_SEC) + Dialogue.TAIL_SEC
	return maxf(by_text, voice_sec + 0.45)


## Все id реплик, которые упоминает действие.
static func action_lines(a: Dictionary) -> Array:
	var out: Array = []
	for k in ["say", "say_one"]:
		var v = a.get(k)
		if v is String:
			out.append(v)
		elif v is Array:
			out.append_array(v)
	return out


## Проверка данных: список ошибок (тест test_story_data и отладка).
## speakers — data/voices.json → speakers; quests — data/quests.json; tips — data/tips.json; rooms — {уровень: "буквы"}.
static func validate(trigs: Array, lines: Dictionary, speakers: Dictionary, quests: Dictionary, tips: Dictionary, rooms: Dictionary) -> Array:
	var errs: Array = []
	var ids := {}
	for t in trigs:
		var tr: Dictionary = t
		var id := str(tr.get("id", ""))
		if id == "":
			errs.append("триггер без id")
			continue
		if ids.has(id):
			errs.append("%s: id повторяется" % id)
		ids[id] = true
		var on := str(tr.get("on", ""))
		if not EVENTS.has(on):
			errs.append("%s: неизвестный повод «%s»" % [id, on])
		if on == "room":
			var lv := str(tr.get("level", ""))
			if not rooms.has(lv) or str(rooms[lv]).find(str(tr.get("room", "?"))) < 0:
				errs.append("%s: нет комнаты %s на уровне %s" % [id, str(tr.get("room", "")), lv])
		if on == "quest" and not quests.has(str(tr.get("quest", ""))):
			errs.append("%s: нет задания %s" % [id, str(tr.get("quest", ""))])
		if (tr.get("do", []) as Array).is_empty():
			errs.append("%s: нет действий" % id)
		for a in tr.get("do", []):
			if not a is Dictionary or (a as Dictionary).size() != 1 or not ACTIONS.has(str((a as Dictionary).keys()[0])):
				errs.append("%s: непонятное действие %s" % [id, str(a)])
				continue
			for lid in action_lines(a):
				if not lines.has(str(lid)):
					errs.append("%s: нет реплики %s" % [id, str(lid)])
			if (a as Dictionary).has("quest"):
				var q: Array = a["quest"]
				if q.size() != 2 or not quests.has(str(q[0])):
					errs.append("%s: задание в действии %s" % [id, str(q)])
				elif not (quests[str(q[0])].get("stages", {}) as Dictionary).has(str(int(q[1]))):
					errs.append("%s: у задания %s нет этапа %d" % [id, str(q[0]), int(q[1])])
			if (a as Dictionary).has("tip") and not tips.has(str(a["tip"])):
				errs.append("%s: нет подсказки %s" % [id, str(a["tip"])])
	for lid in lines.keys():
		if str(lid).begins_with("_"):
			continue
		var l: Dictionary = lines[lid]
		var who := str(l.get("speaker", ""))
		if not speakers.has(who):
			errs.append("реплика %s: у «%s» нет голоса в voices.json" % [lid, who])
		if Dialogue.localized(l.get("text", "")) == "":
			errs.append("реплика %s: нет текста" % lid)
		if not Dialogue.PRIORITY.has(str(l.get("priority", "normal"))):
			errs.append("реплика %s: неизвестная важность" % lid)
	return errs

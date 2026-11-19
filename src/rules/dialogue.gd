class_name Dialogue
extends RefCounted
## Правила окна говорящего: эмоции, текст по языку, длительность реплики, поиск портрета.
## Чистая логика: без сцены и звука (рисует SpeakerPortrait, играет Voice). Данные — data/characters.json
## и data/dialogue/lines.json; код знает только форматы.

const DEFAULT_EMOTIONS := ["calm", "angry", "scared", "sad", "surprised", "happy", "hurt"]
const PRIORITY := {"ambient": 0, "normal": 1, "story": 2}
const SEC_PER_CHAR := 0.06
const MIN_SEC := 1.8
const MAX_SEC := 14.0
const TAIL_SEC := 0.5
const LANGS := ["ru", "kz", "en"]


static func emotions(chars: Dictionary) -> Array:
	var e = chars.get("emotions", DEFAULT_EMOTIONS)
	return e if e is Array and not (e as Array).is_empty() else DEFAULT_EMOTIONS


static func rank(priority: String) -> int:
	return int(PRIORITY.get(priority, 1))


## Строка или словарь {ru,kz,en} → текст на нужном языке (нет перевода — русский, потом любой).
static func localized(v, lang: String = "ru") -> String:
	if v is Dictionary:
		var d: Dictionary = v
		for k in [lang, "ru", "en"]:
			if str(d.get(k, "")) != "":
				return str(d[k])
		for k in d.keys():
			if str(d[k]) != "":
				return str(d[k])
		return ""
	return str(v)


## Длительность: явная (duration > 0) или по длине текста.
static func duration(line: Dictionary, lang: String = "ru") -> float:
	var d := float(line.get("duration", 0.0))
	if d > 0.0:
		return d
	var n := localized(line.get("text", ""), lang).length()
	return clampf(n * SEC_PER_CHAR, MIN_SEC, MAX_SEC) + TAIL_SEC


## Эмоция на момент t секунд от начала реплики (последняя сработавшая смена). Неизвестные эмоции игнорируются.
static func emotion_at(line: Dictionary, t: float, allowed: Array = DEFAULT_EMOTIONS) -> String:
	var cur := str(line.get("emotion", "calm"))
	var best := -1.0
	for raw in line.get("emotions", []):
		if not raw is Dictionary:
			continue
		var ch: Dictionary = raw
		var at := float(ch.get("t", 0.0))
		if at <= t and at >= best and allowed.has(str(ch.get("emotion", ""))):
			best = at
			cur = str(ch["emotion"])
	return cur


## Описание персонажа: запись из characters.json поверх данных врага; нет ни того ни другого — просто id.
static func character(chars: Dictionary, enemies: Dictionary, id: String, lang: String = "ru") -> Dictionary:
	var own: Dictionary = chars.get("characters", {}).get(id, {})
	var en: Dictionary = enemies.get(id, {})
	var color := str(own.get("color", en.get("color", "#b8a070")))
	var nm := localized(own.get("name", en.get("name", id)), lang)
	return {"id": id, "name": nm, "color": color, "portraits": own.get("portraits", {}), "fallback": str(own.get("fallback", ""))}


## Пути портрета по порядку предпочтения. Виджет берёт первый существующий.
static func portrait_candidates(ch: Dictionary, emotion: String) -> Array:
	var id := str(ch.get("id", ""))
	var out: Array = []
	var p: Dictionary = ch.get("portraits", {})
	if str(p.get(emotion, "")) != "":
		out.append(str(p[emotion]))
	out.append("res://art/portraits/%s/%s.png" % [id, emotion])
	if str(ch.get("fallback", "")) != "":
		out.append(str(ch["fallback"]))
	out.append("res://art/portraits/%s/default.png" % id)
	return out


## Реплика из события say (враг сказал слово): эмоция и важность берутся из «kinds» в characters.json.
static func from_say(chars: Dictionary, speaker: String, text: String, kind: String) -> Dictionary:
	var k: Dictionary = chars.get("kinds", {}).get(kind, {})
	var line := {
		"speaker": speaker, "text": text,
		"emotion": str(k.get("emotion", "calm")),
		"priority": str(k.get("priority", "ambient")),
	}
	# эмоция конкретной реплики персонажа: characters.<id>.line_emotions["текст"] = "angry" или {emotion, emotions:[{t, emotion}]}
	var over = chars.get("characters", {}).get(speaker, {}).get("line_emotions", {}).get(text)
	if over is String:
		line["emotion"] = over
	elif over is Dictionary:
		for key in (over as Dictionary).keys():
			line[key] = over[key]
	return line


## Проверка таблицы реплик: список ошибок для теста и отладки.
static func validate(chars: Dictionary, lines: Dictionary, enemies: Dictionary) -> Array:
	var errs: Array = []
	var allowed := emotions(chars)
	for id in lines.keys():
		var l: Dictionary = lines[id]
		var who := str(l.get("speaker", ""))
		if who == "" or (not chars.get("characters", {}).has(who) and not enemies.has(who)):
			errs.append("%s: неизвестный говорящий «%s»" % [id, who])
		if localized(l.get("text", "")) == "":
			errs.append("%s: нет текста" % id)
		if not allowed.has(str(l.get("emotion", "calm"))):
			errs.append("%s: неизвестная эмоция" % id)
		if not PRIORITY.has(str(l.get("priority", "normal"))):
			errs.append("%s: неизвестная важность" % id)
		for ch in l.get("emotions", []):
			if not allowed.has(str((ch as Dictionary).get("emotion", ""))):
				errs.append("%s: неизвестная эмоция в смене по времени" % id)
	return errs

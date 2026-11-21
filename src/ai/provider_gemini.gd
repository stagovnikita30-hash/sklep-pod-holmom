class_name ProviderGemini
extends AiProvider
## Уровень A: Gemini API, generateContent со структурированным ответом по JSON-схеме.
## Если сервер отклоняет формат (HTTP 400), клиент упрощает запрос:
## 0 — схема + настройки мышления, 1 — только схема, 2 — только JSON-режим.

var api_key := ""
var endpoint := "https://generativelanguage.googleapis.com/v1beta"
var models: Array = []
var thinking_level := "minimal"
var temperature := 0.9
var timeout := 9.0
## Через сколько секунд без ответа уходит второй параллельный запрос.
var hedge_after := 3.2
## Второй параллельный запрос к Gemini (подстраховка от медленного ответа) тратит лимит вдвое — по умолчанию выключен.
## Медленный ответ и так подстрахован запасными серверами (Groq и т. п.) в AiService.
var hedge := false
## Сколько запросов к Gemini ушло за эту сессию (для замеров расхода лимита).
static var calls := 0
var _format_level := {}  # модель -> уровень упрощения
var last_model := ""
## Токены последнего ответа: вход / выход / «мысли» (для замеров скорости).
var last_usage := {}


func display_name() -> String:
	return last_model


func request_spell(owner: Node, system: String, user: String, schema: Dictionary) -> Dictionary:
	if api_key == "":
		return {"ok": false, "error": "нет ключа"}
	var last_error := "нет моделей"
	for idx in models.size():
		var model := str(models[idx])
		# запасная модель для «подстраховки» — следующая в списке
		var alt_model := str(models[idx + 1]) if idx + 1 < models.size() else ""
		while true:
			var level := int(_format_level.get(model, 0))
			var main := {"url": "%s/models/%s:generateContent" % [endpoint, model], "body": _body(system, user, schema, level)}
			var alt := {}
			if alt_model != "" and hedge:
				alt = {"url": "%s/models/%s:generateContent" % [endpoint, alt_model], "body": _body(system, user, schema, int(_format_level.get(alt_model, 0)))}
			calls += 1
			var r: Dictionary = await AiProvider.post_json_hedged(owner, main, alt,
				PackedStringArray(["x-goog-api-key: " + api_key]), hedge_after if hedge else timeout + 1.0, timeout)
			if hedge and r.get("tag", "main") == "alt":
				calls += 1
			if r["ok"]:
				last_model = alt_model if r.get("tag", "main") == "alt" else model
				return _extract(r["body"])
			last_error = "%s: %s %s" % [model, r["error"], _api_message(r.get("body", ""))]
			var code := int(r.get("code", 0))
			if code == 400 and level < 2 and not _is_key_error(r.get("body", "")):
				_format_level[model] = level + 1
				continue
			if code == 503 and last_error.contains("proxy_off"):
				return {"ok": false, "error": last_error}   # посредник выключен — другие модели тоже не ответят
			# а 503 от самого Google («high demand») — обычная перегрузка: пробуем следующую модель
			if code == 0:
				# тайм-аут или нет сети — следующий уровень, а не следующая модель
				return {"ok": false, "error": last_error}
			if code == 400 or code == 401 or code == 403:
				return {"ok": false, "error": last_error}
			break  # 404 модели нет, 429 квота, 5xx — пробуем следующую модель
	return {"ok": false, "error": last_error}


func _body(system: String, user: String, schema: Dictionary, level: int) -> Dictionary:
	var gen := {"temperature": temperature, "maxOutputTokens": 1200, "responseMimeType": "application/json"}
	if level <= 1:
		gen["responseSchema"] = schema
	if level == 0 and thinking_level != "":
		gen["thinkingConfig"] = {"thinkingLevel": thinking_level}
	var safety: Array = []
	for cat in ["HARM_CATEGORY_HARASSMENT", "HARM_CATEGORY_HATE_SPEECH", "HARM_CATEGORY_SEXUALLY_EXPLICIT", "HARM_CATEGORY_DANGEROUS_CONTENT"]:
		var th := "BLOCK_ONLY_HIGH" if cat == "HARM_CATEGORY_DANGEROUS_CONTENT" else "BLOCK_MEDIUM_AND_ABOVE"
		safety.append({"category": cat, "threshold": th})
	return {
		"systemInstruction": {"parts": [{"text": system}]},
		"contents": [{"role": "user", "parts": [{"text": user}]}],
		"generationConfig": gen,
		"safetySettings": safety,
	}


## Текст ответа без «мыслей». Блокировка фильтром — отказ в мире игры.
func _extract(body: String) -> Dictionary:
	var data = AiProvider.parse_json(body)
	if typeof(data) != TYPE_DICTIONARY:
		return {"ok": false, "error": "битый ответ"}
	var um = data.get("usageMetadata", {})
	if typeof(um) == TYPE_DICTIONARY:
		last_usage = {"in": int(um.get("promptTokenCount", 0)), "out": int(um.get("candidatesTokenCount", 0)), "think": int(um.get("thoughtsTokenCount", 0))}
	var pf = data.get("promptFeedback", {})
	if typeof(pf) == TYPE_DICTIONARY and pf.has("blockReason"):
		return {"ok": true, "blocked": true, "text": ""}
	var cands = data.get("candidates", [])
	if typeof(cands) != TYPE_ARRAY or cands.is_empty():
		return {"ok": false, "error": "пустой ответ"}
	var cand: Dictionary = cands[0]
	if str(cand.get("finishReason", "")) in ["SAFETY", "PROHIBITED_CONTENT", "BLOCKLIST", "SPII"]:
		return {"ok": true, "blocked": true, "text": ""}
	var text := ""
	var content = cand.get("content", {})
	if typeof(content) == TYPE_DICTIONARY:
		for p in content.get("parts", []):
			if typeof(p) == TYPE_DICTIONARY and not RulesUtil.to_bool(p.get("thought", false), false):
				text += str(p.get("text", ""))
	if text == "":
		return {"ok": false, "error": "пустой текст"}
	return {"ok": true, "text": text}


static func _api_message(body) -> String:
	var data = AiProvider.parse_json(str(body))
	if typeof(data) == TYPE_DICTIONARY and typeof(data.get("error")) == TYPE_DICTIONARY:
		return RulesUtil.clip(str(data["error"].get("message", "")), 160)
	return ""


static func _is_key_error(body) -> bool:
	var s := str(body)
	return s.contains("API_KEY_INVALID") or s.contains("API key not valid")

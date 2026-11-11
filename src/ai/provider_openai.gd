class_name ProviderOpenAI
extends AiProvider
## Уровень B: любой OpenAI-совместимый сервер (llama.cpp, Ollama, облачный сервис).

var base_url := "http://127.0.0.1:11434/v1"
var model := ""
var api_key := ""
var timeout := 8.0
var temperature := 0.9
var _plain := false  # сервер не понимает response_format


func display_name() -> String:
	return "Сервер " + model


func request_spell(owner: Node, system: String, user: String, _schema: Dictionary) -> Dictionary:
	var headers := PackedStringArray()
	if api_key != "":
		headers.append("Authorization: Bearer " + api_key)
	var url := base_url.trim_suffix("/") + "/chat/completions"
	for attempt in 2:
		var body := {
			"model": model,
			"temperature": temperature,
			"messages": [
				{"role": "system", "content": system},
				{"role": "user", "content": user + "\n\nОтветь одним JSON-объектом."},
			],
		}
		if not _plain:
			body["response_format"] = {"type": "json_object"}
		var r: Dictionary = await AiProvider.post_json(owner, url, headers, body, timeout)
		if r["ok"]:
			var data = AiProvider.parse_json(str(r["body"]))
			if typeof(data) != TYPE_DICTIONARY:
				return {"ok": false, "error": "битый ответ"}
			var ch = data.get("choices", [])
			if typeof(ch) != TYPE_ARRAY or ch.is_empty():
				return {"ok": false, "error": "пустой ответ"}
			var msg = ch[0].get("message", {})
			return {"ok": true, "text": str(msg.get("content", ""))}
		if int(r.get("code", 0)) == 400 and not _plain:
			_plain = true
			continue
		return {"ok": false, "error": "%s: %s" % [base_url, r["error"]]}
	return {"ok": false, "error": "сервер отклонил запрос"}

class_name ProviderOpenAI
extends AiProvider
## Уровень B: любой OpenAI-совместимый сервер (llama.cpp, Ollama, облачный сервис).

var base_url := "http://127.0.0.1:11434/v1"
var model := ""
## Один ключ или несколько через запятую: берутся по очереди, при 401/429 пробуется следующий.
var api_key := ""
var _key_index := 0
## Для моделей-«рассуждалок» (gpt-oss): low / medium / high.
var reasoning_effort := "low"
## Добавка к системному промпту для этой модели (напоминания о том, на чём она ошибается).
var extra_system := ""
## Свой короткий системный промпт (малой модели внутри игры длинные правила читать долго).
var system_override := ""
var timeout := 8.0
var temperature := 0.9
var _plain := false  # сервер не понимает response_format


func display_name() -> String:
	return "Сервер " + model


func request_spell(owner: Node, system: String, user: String, _schema: Dictionary) -> Dictionary:
	var keys: PackedStringArray = []
	for k in api_key.split(",", false):
		keys.append(k.strip_edges())
	var url := base_url.trim_suffix("/") + "/chat/completions"
	var key_tries := 0
	var attempt := 0
	while attempt < 2:
		var headers := PackedStringArray()
		if not keys.is_empty():
			headers.append("Authorization: Bearer " + keys[_key_index % keys.size()])
		var body := {
			"model": model,
			"temperature": temperature,
			"messages": [
				{"role": "system", "content": (system_override if system_override != "" else system) + ("

" + extra_system if extra_system != "" else "")},
				{"role": "user", "content": user + "\n\nОтветь одним JSON-объектом."},
			],
		}
		if not _plain:
			body["response_format"] = {"type": "json_object"}
		if model.contains("gpt-oss") or reasoning_effort == "none":
			body["reasoning_effort"] = reasoning_effort   # "none" — свой ИИ отвечает сразу, без «размышлений»
		var r: Dictionary = await AiProvider.post_json(owner, url, headers, body, timeout)
		if r["ok"]:
			var data = AiProvider.parse_json(str(r["body"]))
			if typeof(data) != TYPE_DICTIONARY:
				return {"ok": false, "error": "битый ответ"}
			var ch = data.get("choices", [])
			if typeof(ch) != TYPE_ARRAY or ch.is_empty():
				return {"ok": false, "error": "пустой ответ"}
			var msg = ch[0].get("message", {})
			if OS.get_cmdline_user_args().has("--dump-raw"):
				print("[USAGE] ", data.get("usage", {}))
			_key_index += 1  # ключи чередуются, чтобы делить лимит
			return {"ok": true, "text": str(msg.get("content", ""))}
		var code := int(r.get("code", 0))
		if (code == 401 or code == 429) and keys.size() > 1 and key_tries < keys.size() - 1:
			key_tries += 1
			_key_index += 1
			continue
		if code == 400 and not _plain:
			_plain = true
			attempt += 1
			continue
		return {"ok": false, "error": "%s: %s" % [base_url, r["error"]]}
	return {"ok": false, "error": "сервер отклонил запрос"}

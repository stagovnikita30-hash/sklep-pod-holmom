class_name AiProvider
extends RefCounted
## Общая часть облачных провайдеров: POST JSON с жёстким сроком.
## Ответ: {"ok": bool, "text": String, "error": String, "code": int, "blocked": bool}


func request_spell(_owner: Node, _system: String, _user: String, _schema: Dictionary) -> Dictionary:
	return {"ok": false, "error": "не реализовано"}


func display_name() -> String:
	return "?"


## Ждёт первого из двух: ответа сервера или истечения срока.
class Waiter:
	extends RefCounted
	signal finished(res: Array)
	var done := false

	func finish(result: int, code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
		if done:
			return
		done = true
		finished.emit([result, code, headers, body])


## JSON без сообщений об ошибке в консоль: пустой или битый текст → null.
static func parse_json(text: String) -> Variant:
	var j := JSON.new()
	if text.strip_edges() == "" or j.parse(text) != OK:
		return null
	return j.data


## Посредник (Cloudflare Worker): запросы на адреса, начинающиеся с proxy_prefix, получают proxy_headers
## (метка игры и анонимный id игрока для лимита). Ключей посредник от игры не ждёт — свои держит сам.
static var proxy_prefix := ""
static var proxy_headers := PackedStringArray()


static func _with_proxy(url: String, headers: PackedStringArray) -> PackedStringArray:
	if proxy_prefix == "" or not url.begins_with(proxy_prefix):
		return headers
	var h := PackedStringArray()
	for x in headers:
		var low := x.to_lower()
		if low.begins_with("authorization:") or low.begins_with("x-goog-api-key:"):
			continue   # заглушки ключей посреднику не нужны
		h.append(x)
	h.append_array(proxy_headers)
	return h


## Каждый запрос — свой HTTPRequest. По сроку запрос бросается, а не отменяется:
## cancel_request() ждёт сетевой поток и может подвесить игру на десятки секунд.
static func post_json(owner: Node, url: String, headers: PackedStringArray, body: Dictionary, timeout: float) -> Dictionary:
	var http := HTTPRequest.new()
	http.use_threads = true
	# Встроенный тайм-аут выключен: по нему Godot зовёт cancel_request(), а тот ждёт
	# зависший сетевой поток и останавливает игру. Срок держит Waiter ниже.
	http.timeout = 0.0
	owner.add_child(http)
	var h := _with_proxy(url, headers)
	h.append("Content-Type: application/json")
	var t0 := Time.get_ticks_msec()
	var err := http.request(url, h, HTTPClient.METHOD_POST, JSON.stringify(body))
	var t_req := Time.get_ticks_msec() - t0
	if t_req > 500:
		push_warning("HTTPRequest.request() блокировал главный поток %d мс" % t_req)
	if err != OK:
		http.queue_free()
		return {"ok": false, "code": 0, "error": "запрос не ушёл (%s)" % error_string(err), "body": ""}
	var w := Waiter.new()
	http.request_completed.connect(w.finish)
	http.request_completed.connect(func(_a, _b, _c, _d): http.queue_free(), CONNECT_ONE_SHOT)
	owner.get_tree().create_timer(timeout).timeout.connect(
		func(): w.finish(HTTPRequest.RESULT_TIMEOUT, 0, PackedStringArray(), PackedByteArray()))
	var res: Array = await w.finished
	var total := Time.get_ticks_msec() - t0
	if total > int(timeout * 1000.0) + 1000:
		push_warning("Запрос занял %d мс при сроке %d мс (главный поток стоял)" % [total, int(timeout * 1000.0)])
	var result: int = res[0]
	var code: int = res[1]
	var text := (res[3] as PackedByteArray).get_string_from_utf8()
	if result != HTTPRequest.RESULT_SUCCESS:
		var why := "тайм-аут" if result == HTTPRequest.RESULT_TIMEOUT else "сеть недоступна (%d)" % result
		return {"ok": false, "code": 0, "error": why, "body": text}
	return {"ok": code >= 200 and code < 300, "code": code, "error": "" if code < 300 else "HTTP %d" % code, "body": text}


## То же, что post_json, но тело — готовые байты (multipart для распознавания речи). Заголовки задаёт вызывающий.
static func post_raw(owner: Node, url: String, headers: PackedStringArray, body: PackedByteArray, timeout: float) -> Dictionary:
	var http := HTTPRequest.new()
	http.use_threads = true
	http.timeout = 0.0
	owner.add_child(http)
	var err := http.request_raw(url, _with_proxy(url, headers), HTTPClient.METHOD_POST, body)
	if err != OK:
		http.queue_free()
		return {"ok": false, "code": 0, "error": "запрос не ушёл (%s)" % error_string(err), "body": ""}
	var w := Waiter.new()
	http.request_completed.connect(w.finish)
	http.request_completed.connect(func(_a, _b, _c, _d): http.queue_free(), CONNECT_ONE_SHOT)
	owner.get_tree().create_timer(timeout).timeout.connect(
		func(): w.finish(HTTPRequest.RESULT_TIMEOUT, 0, PackedStringArray(), PackedByteArray()))
	var res: Array = await w.finished
	var result: int = res[0]
	var code: int = res[1]
	var text := (res[3] as PackedByteArray).get_string_from_utf8()
	if result != HTTPRequest.RESULT_SUCCESS:
		var why := "тайм-аут" if result == HTTPRequest.RESULT_TIMEOUT else "сеть недоступна (%d)" % result
		return {"ok": false, "code": 0, "error": why, "body": text}
	return {"ok": code >= 200 and code < 300, "code": code, "error": "" if code < 300 else "HTTP %d" % code, "body": text}


## Состязание запросов: кто первым вернул успех — тот и победил.
class Race:
	extends RefCounted
	signal done(res: Dictionary)
	var fin := false
	var pending := 0

	func submit(r: Dictionary) -> void:
		pending -= 1
		if fin:
			return
		if r.get("ok", false) or pending <= 0:
			fin = true
			done.emit(r)

	func expire() -> void:
		if not fin:
			fin = true
			done.emit({"ok": false, "code": 0, "error": "тайм-аут", "body": ""})


static func _attempt(owner: Node, tag: String, url: String, headers: PackedStringArray, body: Dictionary, timeout: float, race: Race) -> void:
	var r: Dictionary = await post_json(owner, url, headers, body, timeout)
	r["tag"] = tag
	race.submit(r)


## Запрос с «подстраховкой»: если ответа нет за hedge_after секунд, параллельно уходит второй —
## к запасной модели (задержки Google случайны и у разных моделей не совпадают).
## Первый успешный ответ побеждает. Общий срок — timeout. В ответе поле "tag" — кто выиграл:
## "main" или "alt". Если alt пуст ({}), второй запрос уходит на тот же адрес.
static func post_json_hedged(owner: Node, main: Dictionary, alt: Dictionary, headers: PackedStringArray, hedge_after: float, timeout: float) -> Dictionary:
	var race := Race.new()
	race.pending = 1
	_attempt(owner, "main", str(main["url"]), headers, main["body"], timeout, race)
	owner.get_tree().create_timer(hedge_after).timeout.connect(func():
		if not race.fin:
			race.pending += 1
			var a: Dictionary = main if alt.is_empty() else alt
			_attempt(owner, "main" if alt.is_empty() else "alt", str(a["url"]), headers, a["body"], timeout - hedge_after, race))
	owner.get_tree().create_timer(timeout).timeout.connect(race.expire)
	return await race.done

extends Node
## Свой ИИ внутри игры: llama.cpp (llama-server) и модель Qwen3.5-4B лежат в папке ai/ рядом с игрой
## (в редакторе — res://ai). Игра сама запускает сервер на 127.0.0.1:PORT, ждёт, пока модель загрузится,
## и гасит его при выходе. Без интернета заклинания толкует он; с интернетом он — запасной после облака.
## Папки ai/ нет — игра работает как раньше (облако или офлайн-словарь).

signal state_changed(status: String)

const PORT := 8689
const READY_TIMEOUT_SEC := 180.0
var status := "нет"   # нет · запуск · готово · ошибка
var pid := -1
var model_name := ""
var _http: HTTPRequest
var _t := 0.0
var _poll_t := 0.0


func base_url() -> String:
	return "http://127.0.0.1:%d/v1" % PORT


func is_ready() -> bool:
	return status == "готово"


func ai_dir() -> String:
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path("res://ai")
	return OS.get_executable_path().get_base_dir().path_join("ai")


func _ready() -> void:
	# тесты и служебные запуски без окна свой ИИ не поднимают
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().has("--no-local-ai"):
		return
	start()


func start() -> void:
	var dir := ai_dir()
	var exe := dir.path_join("llama/llama-server.exe")
	var model := _find_model(dir.path_join("models"))
	if not FileAccess.file_exists(exe) or model == "":
		_set_status("нет")
		return
	model_name = model.get_file().get_basename()
	_http = HTTPRequest.new()
	_http.timeout = 3.0
	add_child(_http)
	_http.request_completed.connect(_on_health)
	# сервер уже запущен (вторая копия игры или прошлый запуск) — просто подключаемся
	_set_status("запуск")
	var args := PackedStringArray([
		"-m", model, "--host", "127.0.0.1", "--port", str(PORT),
		"-c", "16384", "-ngl", "99", "-np", "1", "--alias", "local",
		"--reasoning-budget", "0",   # без «размышлений»: сразу JSON заклинания
		"--no-webui",
	])
	pid = OS.create_process(exe, args, false)
	if pid <= 0:
		_set_status("ошибка")
		push_warning("Свой ИИ не запустился: %s" % exe)
		return
	_t = 0.0
	set_process(true)


func _find_model(models_dir: String) -> String:
	var d := DirAccess.open(models_dir)
	if d == null:
		return ""
	for f in d.get_files():
		if f.to_lower().ends_with(".gguf"):
			return models_dir.path_join(f)
	return ""


## Пока модель грузится — раз в секунду спрашиваем /health.
func _process(delta: float) -> void:
	if status != "запуск":
		set_process(false)
		return
	_t += delta
	_poll_t -= delta
	if _t > READY_TIMEOUT_SEC:
		_set_status("ошибка")
		return
	if _poll_t <= 0.0 and _http.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
		_poll_t = 1.0
		_http.request("http://127.0.0.1:%d/health" % PORT)


func _on_health(_result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if code == 200 and status == "запуск":
		_set_status("готово")
		print("[свой ИИ] готов: %s (%.0f с)" % [model_name, _t])


func _set_status(s: String) -> void:
	status = s
	state_changed.emit(s)


func stop() -> void:
	if pid > 0:
		OS.kill(pid)
		pid = -1
	_set_status("нет")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE or what == NOTIFICATION_EXIT_TREE:
		if pid > 0:
			OS.kill(pid)
			pid = -1

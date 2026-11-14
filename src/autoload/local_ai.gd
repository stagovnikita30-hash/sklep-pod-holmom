extends Node
## Свой ИИ внутри игры: переносной Ollama (подписанная программа — её не блокирует Smart App Control) и модель
## Qwen3.5-4B лежат в папке ai/ рядом с игрой (в редакторе — res://ai). Игра сама запускает сервер на
## 127.0.0.1:PORT, загружает модель в видеокарту (Vulkan: NVIDIA, AMD, Intel; без неё — процессор) и гасит
## сервер при выходе. Без интернета заклинания толкует он; с интернетом он — запасной после облака.
## Папки ai/ нет — игра работает как раньше (облако или офлайн-словарь).

signal state_changed(status: String)

const PORT := 8689
const MODEL := "slovoplet"
const READY_TIMEOUT_SEC := 240.0
var status := "нет"   # нет · запуск · готово · ошибка
var pid := -1
var _http: HTTPRequest
var _t := 0.0
var _poll_t := 0.0
var _phase := ""   # health → warm


func base_url() -> String:
	return "http://127.0.0.1:%d/v1" % PORT


func is_ready() -> bool:
	return status == "готово"


func ai_dir() -> String:
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path("res://ai")
	return OS.get_executable_path().get_base_dir().path_join("ai")


func _ready() -> void:
	set_process(false)
	# тесты и служебные запуски без окна свой ИИ не поднимают
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().has("--no-local-ai"):
		return
	start()


func start() -> void:
	var dir := ai_dir()
	var exe := dir.path_join("ollama/ollama.exe")
	var models := dir.path_join("models/ollama")
	if not FileAccess.file_exists(exe) or not DirAccess.dir_exists_absolute(models.path_join("manifests")):
		_set_status("нет")
		return
	_http = HTTPRequest.new()
	_http.timeout = 3.0
	add_child(_http)
	_http.request_completed.connect(_on_reply)
	_set_status("запуск")
	# настройки сервера передаются через окружение: дочерний процесс их наследует
	OS.set_environment("OLLAMA_HOST", "127.0.0.1:%d" % PORT)
	OS.set_environment("OLLAMA_MODELS", models)
	OS.set_environment("OLLAMA_VULKAN", "1")
	OS.set_environment("OLLAMA_KEEP_ALIVE", "-1")   # модель остаётся в памяти всю игру
	pid = OS.create_process(exe, PackedStringArray(["serve"]), false)
	if pid <= 0:
		_set_status("ошибка")
		push_warning("Свой ИИ не запустился: %s" % exe)
		return
	_t = 0.0
	_phase = "health"
	set_process(true)


## Пока сервер стартует — раз в секунду спрашиваем версию; потом один пустой запрос грузит модель в память.
func _process(delta: float) -> void:
	if status != "запуск":
		set_process(false)
		return
	_t += delta
	_poll_t -= delta
	if _t > READY_TIMEOUT_SEC:
		_set_status("ошибка")
		return
	if _poll_t > 0.0 or _http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	_poll_t = 1.0
	if _phase == "health":
		_http.timeout = 3.0
		_http.request("http://127.0.0.1:%d/api/version" % PORT)
	elif _phase == "warm":
		_http.timeout = 200.0
		var body := JSON.stringify({"model": MODEL, "prompt": "", "keep_alive": -1})
		_http.request("http://127.0.0.1:%d/api/generate" % PORT, PackedStringArray(["Content-Type: application/json"]), HTTPClient.METHOD_POST, body)
		_phase = "warming"


func _on_reply(_result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if status != "запуск":
		return
	if _phase == "health" and code == 200:
		_phase = "warm"
		_poll_t = 0.0
	elif _phase == "warming":
		if code == 200:
			_set_status("готово")
			print("[свой ИИ] готов: %s (%.0f с)" % [MODEL, _t])
		else:
			_phase = "warm"


func _set_status(s: String) -> void:
	status = s
	state_changed.emit(s)


func stop() -> void:
	_kill_tree()
	_set_status("нет")


## Гасим сервер вместе с дочерним «раннером» модели (иначе он держит видеопамять после выхода из игры).
func _kill_tree() -> void:
	if pid <= 0:
		return
	if OS.get_name() == "Windows":
		OS.execute("taskkill", PackedStringArray(["/PID", str(pid), "/T", "/F"]))
	else:
		OS.kill(pid)
	pid = -1


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE or what == NOTIFICATION_EXIT_TREE:
		_kill_tree()

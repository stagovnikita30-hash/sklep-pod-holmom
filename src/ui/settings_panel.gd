class_name SettingsPanel
extends PanelContainer
## Окно F1: ключ Gemini, модели, совместимый сервер, проверка связи.
## Сохраняется в user://ai_settings.cfg — в папку игрока, не в репозиторий.

signal closed

var _key: LineEdit
var _models: LineEdit
var _cloud_on: CheckBox
var _voice_on: CheckBox
var _autocast: CheckBox
var _srv_on: CheckBox
var _srv_url: LineEdit
var _srv_model: LineEdit
var _srv_key: LineEdit
var _result: Label
var _test_btn: Button


func _ready() -> void:
	custom_minimum_size = Vector2(760, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	add_child(v)
	v.add_child(UiKit.label("Настройки ИИ", 32, UiKit.ACCENT))
	v.add_child(UiKit.label("Уровни: облако Gemini → совместимый сервер → офлайн-словарь. Без сети игра проходится офлайн.", 17, UiKit.DIM))
	_cloud_on = CheckBox.new()
	_cloud_on.text = "Облако Gemini включено"
	v.add_child(_cloud_on)
	_key = _field(v, "Ключ Gemini API (Google AI Studio)")
	_key.secret = true
	_models = _field(v, "Модели через запятую (первая — основная)")
	v.add_child(HSeparator.new())
	_srv_on = CheckBox.new()
	_srv_on.text = "Совместимый сервер (OpenAI API: llama.cpp, Ollama…)"
	v.add_child(_srv_on)
	_srv_url = _field(v, "Адрес, например http://127.0.0.1:11434/v1")
	_srv_model = _field(v, "Модель сервера")
	_srv_key = _field(v, "Ключ сервера (если нужен)")
	_srv_key.secret = true
	v.add_child(HSeparator.new())
	_voice_on = CheckBox.new()
	_voice_on.text = "Озвучка: Ученик выкрикивает заклинания, враги кричат и стонут"
	v.add_child(_voice_on)
	_autocast = CheckBox.new()
	_autocast.text = "Голосовой ввод (F4): колдовать сразу после распознавания"
	v.add_child(_autocast)
	_result = UiKit.label("", 18, UiKit.INK)
	_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_result)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	_test_btn = Button.new()
	_test_btn.text = "Проверить связь"
	_test_btn.pressed.connect(_on_test)
	row.add_child(_test_btn)
	var save := Button.new()
	save.text = "Сохранить"
	save.pressed.connect(_on_save)
	row.add_child(save)
	var close := Button.new()
	close.text = "Закрыть (Esc)"
	close.pressed.connect(close_panel)
	row.add_child(close)
	v.add_child(UiKit.label("Ключ хранится в папке игрока: " + ProjectSettings.globalize_path("user://"), 15, UiKit.DIM))
	visible = false


func _field(parent: Control, placeholder: String) -> LineEdit:
	var l := LineEdit.new()
	l.placeholder_text = placeholder
	l.custom_minimum_size = Vector2(0, 40)
	parent.add_child(l)
	return l


func open_panel() -> void:
	_cloud_on.button_pressed = RulesUtil.to_bool(Config.value("gemini", "enabled", true), true)
	_key.text = Config.gemini_key()
	_models.text = ", ".join(PackedStringArray(Config.gemini_models()))
	_srv_on.button_pressed = RulesUtil.to_bool(Config.value("server", "enabled", false), false)
	_srv_url.text = str(Config.value("server", "base_url", ""))
	_srv_model.text = str(Config.value("server", "model", ""))
	_srv_key.text = str(Config.value("server", "api_key", ""))
	_voice_on.button_pressed = RulesUtil.to_bool(Config.value("voice", "enabled", true), true)
	_autocast.button_pressed = RulesUtil.to_bool(Config.value("voice", "autocast", true), true)
	_result.text = "Облако: " + AiService.cloud_state()
	visible = true
	_key.grab_focus()


func close_panel() -> void:
	visible = false
	closed.emit()


func _on_save() -> void:
	var models: Array = []
	for m in _models.text.split(",", false):
		if m.strip_edges() != "":
			models.append(m.strip_edges())
	Config.save_user({
		"gemini": {"enabled": _cloud_on.button_pressed, "api_key": _key.text.strip_edges(), "models": models},
		"voice": {"enabled": _voice_on.button_pressed, "autocast": _autocast.button_pressed},
		"server": {"enabled": _srv_on.button_pressed, "base_url": _srv_url.text.strip_edges(), "model": _srv_model.text.strip_edges(), "api_key": _srv_key.text.strip_edges()},
	})
	_result.text = "Сохранено. Облако: " + AiService.cloud_state()


func _on_test() -> void:
	_on_save()
	_test_btn.disabled = true
	_result.text = "Проверяю…"
	_result.text = await AiService.test_connection()
	_test_btn.disabled = false

class_name StorySubtitles
extends Control
## Субтитры сюжетных реплик (StoryDirector): «Имя: текст» внизу экрана и голос, если запись есть.
## Игру не останавливает и ввод не забирает — бой и бот идут дальше. Очередь и важность — DialogueQueue
## (сюжетная реплика прерывает фоновую). Справа вверху — короткие отметки заданий («Задание обновлено…»).

const NOTICE_SEC := 3.2

var queue := DialogueQueue.new()
var _panel: PanelContainer
var _name: Label
var _text: Label
var _voice: AudioStreamPlayer
var _notice: Label
var _notice_tw: Tween
var _fade: Tween
var _shown := false
var shown_lines: Array = []      # id показанных реплик — для тестов и сценариев


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.05, 0.04, 0.035, 0.78), Color(0, 0, 0, 0), 8))
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_panel.offset_left = -520
	_panel.offset_right = 520
	_panel.offset_top = -300
	_panel.offset_bottom = -205
	_panel.modulate.a = 0.0
	_panel.visible = false
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(v)
	_name = UiKit.label("", 19, UiKit.ACCENT)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_name)
	_text = UiKit.label("", 22, UiKit.INK)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_text)
	_notice = UiKit.label("", 18, Color(1.0, 0.86, 0.55))
	_notice.anchor_left = 1.0
	_notice.anchor_right = 1.0
	_notice.offset_left = -600
	_notice.offset_right = -24
	_notice.offset_top = 40
	_notice.offset_bottom = 66
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_notice.add_theme_constant_override("outline_size", 6)
	_notice.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_notice.visible = false
	add_child(_notice)
	_voice = AudioStreamPlayer.new()
	_voice.bus = "Dialogue" if AudioServer.get_bus_index("Dialogue") >= 0 else "Master"
	add_child(_voice)


## Показать реплику: {id, speaker, text, voice, emotion, priority}. Длительность — по тексту или по записи голоса.
func say(line: Dictionary) -> bool:
	var l := line.duplicate()
	var s := VoiceLines.stream(str(l.get("voice", "")))
	l["_stream"] = s
	l["duration"] = StoryRules.hold_sec(str(l.get("text", "")).length(), s.get_length() if s != null else 0.0)
	return queue.push(l)


func is_idle() -> bool:
	return queue.is_idle()


func skip() -> void:
	queue.skip()


func clear() -> void:
	queue.clear()
	_voice.stop()


## Отметка задания справа вверху на несколько секунд.
func notice(text: String) -> void:
	_notice.text = text
	_notice.visible = true
	_notice.modulate.a = 1.0
	if _notice_tw != null and _notice_tw.is_valid():
		_notice_tw.kill()
	_notice_tw = create_tween()
	_notice_tw.tween_interval(NOTICE_SEC)
	_notice_tw.tween_property(_notice, "modulate:a", 0.0, 0.5)
	_notice_tw.tween_callback(func(): _notice.visible = false)


func notice_text() -> String:
	return _notice.text if _notice.visible else ""


func current_text() -> String:
	return str(queue.current.get("text", "")) if not queue.is_idle() else ""


func _process(dt: float) -> void:
	for ev in queue.tick(dt):
		match str(ev["type"]):
			"start":
				_begin(ev["line"])
			"idle":
				_hide()


func _begin(l: Dictionary) -> void:
	shown_lines.append(str(l.get("id", "")))
	_name.text = str(l.get("speaker", ""))
	_name.visible = _name.text != ""
	_text.text = str(l.get("text", ""))
	_voice.stop()
	var s: AudioStream = l.get("_stream")
	if s != null:
		_voice.stream = s
		_voice.play()
		Audio.duck_for(_voice)
	if not _shown:
		_shown = true
		_panel.visible = true
		if _fade != null and _fade.is_valid():
			_fade.kill()
		_fade = create_tween()
		_fade.tween_property(_panel, "modulate:a", 1.0, 0.25)


func _hide() -> void:
	_shown = false
	_voice.stop()
	if _fade != null and _fade.is_valid():
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(_panel, "modulate:a", 0.0, 0.35)
	_fade.tween_callback(func(): _panel.visible = _shown)

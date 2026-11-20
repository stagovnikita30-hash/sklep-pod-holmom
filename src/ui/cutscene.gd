class_name Cutscene
extends CanvasLayer
## Катсцена из кадров (data/cutscenes.json). Виды кадров:
##   text     — тёмный экран и строка (говорит speaker, обычно Мастер);
##   portrait — портрет говорящего (speaker + emotion) и его реплика;
##   note     — записка на бумаге (текст рукой, без голоса);
##   scene    — виден 3D-уровень (полосы кино сверху и снизу), камера едет по клеткам из camera.
## Голос кадра — audio/voice/cs_<сцена>_<номер>.wav (делает tools/gen_voices.py); нет файла — только текст.
## Enter, пробел или щелчок — следующий кадр; Esc или кнопка «Пропустить» — вся сцена. Кадр без нажатия
## сам идёт дальше, когда дочитан голос (или по длине текста).

signal finished
signal frame_started(scene_id: String, index: int, frame: Dictionary)

const CPS := 32.0          # скорость печати текста, букв в секунду
const READ_CPS := 14.0     # сколько букв в секунду успевает прочитать человек (длительность кадра без голоса)
const BAR_H := 120.0

var playing := false
var _id := ""
var _frames: Array = []
var _i := -1
var _t := 0.0
var _dur := 3.0
var _typed := 0.0
var _skip_all := false

var _root: Control
var _bg: ColorRect
var _bar_top: ColorRect
var _bar_bottom: ColorRect
var _portrait: TextureRect
var _name: Label
var _text: RichTextLabel
var _note: PanelContainer
var _note_text: Label
var _hint: Label
var _voice: AudioStreamPlayer


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.gui_input.connect(_on_gui_input)
	add_child(_root)
	_bg = ColorRect.new()
	_bg.color = Color(0.02, 0.015, 0.02, 1.0)
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_bg)
	_bar_top = _bar(true)
	_bar_bottom = _bar(false)
	_portrait = TextureRect.new()
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_portrait.offset_left = 140
	_portrait.offset_right = 560
	_portrait.offset_top = -300
	_portrait.offset_bottom = 120
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_portrait)
	_name = UiKit.label("", 30, UiKit.ACCENT)
	_name.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_name.offset_left = -640
	_name.offset_right = 640
	_name.offset_top = -250
	_name.offset_bottom = -205
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_name)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.scroll_active = false
	_text.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_text.offset_left = -640
	_text.offset_right = 640
	_text.offset_top = -200
	_text.offset_bottom = -60
	for fs in ["normal_font_size", "italics_font_size", "bold_font_size"]:
		_text.add_theme_font_size_override(fs, 34)
	_text.add_theme_color_override("default_color", UiKit.INK)
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_text)
	_note = PanelContainer.new()
	_note.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.86, 0.8, 0.66), Color(0.55, 0.45, 0.3), 2))
	_note.set_anchors_preset(Control.PRESET_CENTER)
	_note.offset_left = -360
	_note.offset_right = 360
	_note.offset_top = -170
	_note.offset_bottom = 110
	_note.rotation = -0.03
	_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_note_text = UiKit.label("", 40, Color(0.2, 0.13, 0.08))
	_note_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_note_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.add_child(_note_text)
	_root.add_child(_note)
	_hint = UiKit.label("Enter — дальше · Esc — пропустить", 18, UiKit.DIM)
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_hint.offset_left = -420
	_hint.offset_right = -30
	_hint.offset_top = -40
	_hint.offset_bottom = -12
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_hint)
	var skip := Button.new()
	skip.text = "Пропустить"
	skip.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	skip.offset_left = -220
	skip.offset_right = -30
	skip.offset_top = 24
	skip.offset_bottom = 70
	skip.pressed.connect(skip_all)
	_root.add_child(skip)
	_voice = AudioStreamPlayer.new()
	_voice.bus = "Voice" if AudioServer.get_bus_index("Voice") >= 0 else "Master"
	add_child(_voice)
	visible = false


func _bar(top: bool) -> ColorRect:
	var b := ColorRect.new()
	b.color = Color(0, 0, 0, 1)
	b.set_anchors_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
	if top:
		b.offset_bottom = BAR_H
	else:
		b.offset_top = -BAR_H
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(b)
	return b


## Есть ли такая сцена в данных.
static func has_scene(id: String) -> bool:
	return Array(Dictionary(Content.cutscenes.get(id, {})).get("frames", [])).size() > 0


## Проиграть сцену и дождаться конца (или пропуска). Нет сцены — сразу выходит.
func play(id: String) -> void:
	if not has_scene(id):
		return
	Trace.line("cutscene %s" % id)
	_id = id
	_frames = Array(Content.cutscenes[id]["frames"])
	_i = -1
	_skip_all = false
	playing = true
	visible = true
	_next()
	await finished


func skip_all() -> void:
	if playing:
		_skip_all = true
		_finish()


func _finish() -> void:
	if not playing:
		return
	playing = false
	visible = false
	_voice.stop()
	finished.emit()


func _next() -> void:
	_i += 1
	if _i >= _frames.size() or _skip_all:
		_finish()
		return
	var f: Dictionary = _frames[_i]
	var kind := str(f.get("kind", "text"))
	var speaker := str(f.get("speaker", "master"))
	var txt := Dialogue.localized(f.get("text", ""), "ru")
	_bg.visible = kind != "scene"
	_bar_top.visible = kind == "scene"
	_bar_bottom.visible = kind == "scene"
	_note.visible = kind == "note"
	_portrait.visible = kind == "portrait"
	_text.visible = kind != "note"
	_name.visible = kind == "portrait" or (kind == "scene" and speaker != "master")
	# в кадре «scene» текст живёт в нижней кинополосе, иначе — над низом экрана
	_text.offset_top = -BAR_H + 14.0 if kind == "scene" else -200.0
	_text.offset_bottom = -12.0 if kind == "scene" else -60.0
	var defs: Dictionary = Content.enemies.merged(Content.summons)
	var ch := Dialogue.character(Content.characters, defs, speaker, "ru")
	_name.text = str(ch["name"])
	_name.add_theme_color_override("font_color", Color.from_string(str(ch["color"]), UiKit.ACCENT))
	if kind == "portrait":
		_portrait.texture = null
		for p in Dialogue.portrait_candidates(ch, str(f.get("emotion", "calm"))):
			if ResourceLoader.exists(p):
				_portrait.texture = load(p)
				break
		_portrait.modulate.a = 0.0
		create_tween().tween_property(_portrait, "modulate:a", 1.0, 0.35)
	if kind == "note":
		_note_text.text = txt
		_note.modulate.a = 0.0
		create_tween().tween_property(_note, "modulate:a", 1.0, 0.4)
	else:
		_text.text = ("[i]%s[/i]" % UiKit.esc(txt)) if speaker == "master" else UiKit.esc(txt)
		_text.visible_characters = 0
	_typed = 0.0
	_t = 0.0
	_dur = maxf(float(f.get("min_sec", 2.2)), 1.2 + txt.length() / READ_CPS)
	var vp := "res://audio/voice/cs_%s_%d.wav" % [_id, _i]
	_voice.stop()
	if kind != "note" and ResourceLoader.exists(vp):
		var st: AudioStream = load(vp)
		_voice.stream = st
		_voice.play()
		_dur = maxf(_dur, st.get_length() + 0.7)
	frame_started.emit(_id, _i, f)


func _process(delta: float) -> void:
	if not playing:
		return
	_t += delta
	_typed += delta * CPS
	_text.visible_characters = int(_typed)
	if _t >= _dur:
		_next()


func _advance() -> void:
	# первое нажатие дописывает текст, второе — следующий кадр
	if _text.visible and _text.visible_characters >= 0 and _typed < _text.get_total_character_count():
		_typed = 9999.0
		return
	_next()


func _input(event: InputEvent) -> void:
	if not playing:
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		if key.keycode == KEY_ESCAPE:
			skip_all()
		elif key.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			_advance()
		get_viewport().set_input_as_handled()


func _on_gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if playing and mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		_advance()

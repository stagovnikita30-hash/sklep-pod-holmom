class_name SpeakerPortrait
extends Control
## Круглое окно говорящего: лицо в кольце, имя, субтитры, плавная смена эмоции.
## Очередь и правила — Dialogue / DialogueQueue (чистая логика), здесь только картинка и время.
## Звук реплики из таблицы (поле voice) играет Voice на шине голосов; голоса врагов играет table_view как раньше.
## Положение: слева от правого столбца HUD (журнал и карточка заклинания остаются открытыми), ниже журнала.

signal skipped

const BASE_D := 170.0
const TEXT_W := 380.0
const RIGHT_GAP := 424.0
const TOP := 470.0
const FADE_IN := 0.3
const FADE_OUT := 0.45
const CROSS := 0.25
const CPS := 30.0   # символов в секунду при скорости текста 1.0

const CIRCLE_SHADER := """
shader_type canvas_item;
void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	COLOR.a *= 1.0 - smoothstep(0.97, 1.0, d);
}
"""

var queue := DialogueQueue.new()
var lang := "ru"

var _box: Control   # всё содержимое: его двигаем при появлении, сам узел стоит якорями
var _face: Control
var _ring: Control
var _front: TextureRect
var _back: TextureRect
var _initial: Label
var _name: Label
var _text: RichTextLabel
var _panel: PanelContainer
var _skip: Button
var _ch := {}
var _emotion := ""
var _shown := false
var _typed := 0.0
var _pulse := 0.0
var _fade: Tween
var _cross: Tween
var _cache := {}   # путь → текстура; чистится, когда окно гаснет (картинки грузятся по необходимости)
var _placeholder: ImageTexture
var _voice: AudioStreamPlayer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 1
	anchor_right = 1
	visible = false
	modulate.a = 0.0
	var shader := Shader.new()
	shader.code = CIRCLE_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	_box = Control.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	_face = Control.new()
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.draw.connect(func():
		var r := _face.size.x * 0.5
		_face.draw_circle(Vector2(r, r), r, Color(0.03, 0.02, 0.02, 0.92)))
	_box.add_child(_face)
	for i in 2:
		var t := TextureRect.new()
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		t.material = mat
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.set_anchors_preset(Control.PRESET_FULL_RECT)
		t.modulate.a = 0.0
		_face.add_child(t)
		if i == 0:
			_front = t
		else:
			_back = t
	_initial = UiKit.label("", 72, Color(1, 1, 1, 0.85))
	_initial.set_anchors_preset(Control.PRESET_FULL_RECT)
	_initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_initial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.add_child(_initial)
	_ring = Control.new()
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ring.draw.connect(_draw_ring)
	_face.add_child(_ring)

	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	_panel.add_child(v)
	_name = UiKit.label("", 24, UiKit.ACCENT)
	v.add_child(_name)
	_text = UiKit.rich(19)
	_text.fit_content = false
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_text)
	_skip = Button.new()
	_skip.text = "Пропустить »"
	_skip.focus_mode = Control.FOCUS_NONE
	_skip.add_theme_font_size_override("font_size", 15)
	_skip.size_flags_horizontal = Control.SIZE_SHRINK_END
	_skip.pressed.connect(skip)
	v.add_child(_skip)
	_box.add_child(_panel)

	_voice = AudioStreamPlayer.new()
	_voice.bus = "Dialogue" if AudioServer.get_bus_index("Dialogue") >= 0 else "Master"
	add_child(_voice)
	Prefs.changed.connect(_layout)
	_layout()


func _enabled() -> bool:
	return RulesUtil.to_bool(Prefs.get_value("portraits"), true)


## Размеры и положение по настройке «размер окна».
func _layout() -> void:
	var d := roundf(BASE_D * clampf(float(Prefs.get_value("portrait_size")), 0.6, 1.6))
	offset_right = -RIGHT_GAP
	offset_left = -RIGHT_GAP - d - 12.0 - TEXT_W
	offset_top = TOP
	offset_bottom = TOP + d
	_face.size = Vector2(d, d)
	_face.position = Vector2(TEXT_W + 12.0, 0)
	_face.pivot_offset = Vector2(d, d) * 0.5
	_panel.position = Vector2.ZERO
	_panel.size = Vector2(TEXT_W, d)
	_panel.custom_minimum_size = Vector2(TEXT_W, d)
	_initial.add_theme_font_size_override("font_size", int(d * 0.42))
	_face.queue_redraw()
	_ring.queue_redraw()


func _draw_ring() -> void:
	var r := _face.size.x * 0.5
	var col := Color.from_string(str(_ch.get("color", "#ffb259")), UiKit.ACCENT)
	var w := 6.0 + 2.0 * _pulse
	_ring.draw_arc(Vector2(r, r), r - w * 0.5, 0.0, TAU, 72, col, w, true)


# ---------------------------------------------------------------- API

## Показать реплику из таблицы (data/dialogue/lines.json) по ID.
func say_id(id: String) -> void:
	var l: Dictionary = Content.dialogue_lines.get(id, {})
	if l.is_empty():
		push_warning("Нет реплики: " + id)
		return
	var line := l.duplicate()
	line["id"] = id
	say(line)


func say(line: Dictionary) -> void:
	if not _enabled():
		return
	queue.lang = lang
	queue.allowed = Dialogue.emotions(Content.characters)
	queue.push(line)


func skip() -> void:
	queue.skip()
	skipped.emit()


func clear() -> void:
	queue.clear()


# ---------------------------------------------------------------- время

func _process(delta: float) -> void:
	for ev in queue.tick(delta):
		match str(ev["type"]):
			"start":
				_begin(ev["line"])
			"emotion":
				_set_portrait(str(ev["emotion"]), false)
			"idle":
				_hide()
	if not _shown:
		return
	var speed := clampf(float(Prefs.get_value("text_speed")), 0.3, 3.0)
	_typed += delta * CPS * speed
	_text.visible_characters = int(_typed)
	# «говорит»: ритмичная пульсация кольца и лёгкое покачивание лица, пока идёт реплика
	_pulse = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.011)
	_face.scale = Vector2.ONE * (1.0 + 0.018 * _pulse)
	_face.rotation = sin(Time.get_ticks_msec() * 0.004) * 0.012
	_ring.queue_redraw()


func _begin(line: Dictionary) -> void:
	var defs: Dictionary = Content.enemies.merged(Content.summons)
	var prev_id := str(_ch.get("id", ""))
	_ch = Dialogue.character(Content.characters, defs, str(line.get("speaker", "")), lang)
	_name.text = str(_ch["name"])
	_name.add_theme_color_override("font_color", Color.from_string(str(_ch["color"]), UiKit.ACCENT))
	_text.text = Dialogue.localized(line.get("text", ""), lang)
	_text.visible_characters = 0
	_typed = 0.0
	var emo := Dialogue.emotion_at(line, 0.0, queue.allowed)
	_set_portrait(emo, not _shown or prev_id != str(_ch["id"]))
	_play_voice(str(line.get("voice", "")))
	if not _shown:
		_show()


func _show() -> void:
	_shown = true
	visible = true
	if _fade != null and _fade.is_valid():
		_fade.kill()
	_layout()
	_box.position.x = 40.0
	_fade = create_tween().set_parallel(true)
	_fade.tween_property(self, "modulate:a", 1.0, FADE_IN)
	_fade.tween_property(_box, "position:x", 0.0, FADE_IN).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_face.scale = Vector2(0.9, 0.9)


func _hide() -> void:
	_shown = false
	if _fade != null and _fade.is_valid():
		_fade.kill()
	_fade = create_tween().set_parallel(true)
	_fade.tween_property(self, "modulate:a", 0.0, FADE_OUT)
	_fade.tween_property(_box, "position:x", 30.0, FADE_OUT)
	_fade.chain().tween_callback(func():
		# окно снова не нужно: прячем и выгружаем картинки лиц
		if not _shown:
			visible = false
			_cache.clear()
			_front.texture = null
			_back.texture = null)


# ---------------------------------------------------------------- портрет

func _texture_for(emotion: String) -> Texture2D:
	for p in Dialogue.portrait_candidates(_ch, emotion):
		var path := str(p)
		if _cache.has(path):
			return _cache[path]
		if ResourceLoader.exists(path):
			var t := load(path) as Texture2D
			_cache[path] = t
			return t
	return null


func _set_portrait(emotion: String, instant: bool) -> void:
	if emotion == _emotion and not instant:
		return
	_emotion = emotion
	var tex := _texture_for(emotion)
	var col := Color.from_string(str(_ch.get("color", "#888888")), Color(0.5, 0.5, 0.5))
	var tint := Color.WHITE
	if tex == null:
		# картинки нет: кружок цвета персонажа с первой буквой имени
		if _placeholder == null:
			var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
			img.fill(Color.WHITE)
			_placeholder = ImageTexture.create_from_image(img)
		tex = _placeholder
		tint = col.darkened(0.45)
	_initial.text = str(_ch.get("name", "?")).substr(0, 1).to_upper() if tint != Color.WHITE else ""
	if _cross != null and _cross.is_valid():
		_cross.kill()
	_back.texture = tex
	_back.self_modulate = tint
	if instant:
		_front.texture = tex
		_front.self_modulate = tint
		_front.modulate.a = 1.0
		_back.modulate.a = 0.0
	else:
		# короткий кроссфейд: новое лицо проявляется поверх старого
		_back.modulate.a = 0.0
		_cross = create_tween()
		_cross.tween_property(_back, "modulate:a", 1.0, CROSS)
		_cross.tween_callback(func():
			_front.texture = _back.texture
			_front.self_modulate = _back.self_modulate
			_front.modulate.a = 1.0
			_back.modulate.a = 0.0)
	_ring.queue_redraw()


func _play_voice(path: String) -> void:
	_voice.stop()
	if path == "" or not ResourceLoader.exists(path):
		return
	_voice.stream = load(path)
	_voice.play()
	Audio.duck_for(_voice)   # музыка и эффекты тише на время реплики

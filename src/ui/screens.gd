class_name Screens
extends Control
## Экраны поверх игры: главное меню, «Как играть», «Кодекс слов», пауза, переход между комнатами,
## поражение и финал. Один общий лист: заголовок, текст, кнопки.

signal action(id: String)

var current := ""
var _dim: ColorRect
var _logo: Label
var _tagline: Label
var _panel: PanelContainer
var _title: Label
var _body: RichTextLabel
var _scroll: ScrollContainer
var _buttons: BoxContainer
var _footer: Label
var _back := ""  # куда вернуться из «Как играть» и «Кодекса»
## Киношный фон главного меню: обложка (art/menu/keyart.jpg) с медленным наездом камеры, туман, искры, тьма по краям.
var _menu_bg: Control
var _art: TextureRect
var _menu_tw: Tween


func _ready() -> void:
	theme = UiKit.make_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_menu_bg()
	_dim = ColorRect.new()
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color(0, 0, 0, 0.6)
	add_child(_dim)

	_logo = UiKit.label("СЛОВОПЛЁТ", 132, Color(1.0, 0.8, 0.42))
	_logo.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_logo.offset_top = 90
	_logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_logo.add_theme_color_override("font_outline_color", Color(0.15, 0.06, 0.02))
	_logo.add_theme_constant_override("outline_size", 16)
	_logo.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	_logo.add_theme_constant_override("shadow_offset_y", 6)
	add_child(_logo)
	_tagline = UiKit.label("Заклинание пишешь ты. Толкует ИИ-Мастер. Решает d20.", 30, UiKit.INK)
	_tagline.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_tagline.offset_top = 262
	_tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tagline.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_tagline.add_theme_constant_override("outline_size", 8)
	add_child(_tagline)

	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.08, 0.06, 0.05, 0.95), UiKit.ACCENT, 10))
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	_panel.add_child(v)
	_title = UiKit.label("", 46, UiKit.ACCENT)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_title)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(_scroll)
	_body = UiKit.rich(24)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_body)
	_buttons = HBoxContainer.new()
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.add_theme_constant_override("separation", 14)
	v.add_child(_buttons)

	_footer = UiKit.label("Dungeon GameJam SU 2026 · тема «Магия ИИ в фэнтези мире» · музыка меню: William Hector — «Ashbringer» (CC-BY 4.0)", 17, UiKit.DIM)
	_footer.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_footer.offset_top = -44
	_footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_footer)
	hide_all()


func hide_all() -> void:
	current = ""
	visible = false


func is_open() -> bool:
	return visible


## Общий лист. buttons: [[текст, id], ...] — первая кнопка получает фокус (Enter).
func _open(id: String, title: String, bb: String, buttons: Array, size_px: Vector2, dim: float = 0.62, vertical: bool = false) -> void:
	current = id
	visible = true
	_dim.color = Color(0, 0, 0, dim)
	_logo.visible = id == "menu"
	_tagline.visible = id == "menu"
	_footer.visible = id == "menu"
	_menu_bg.visible = id == "menu"
	if id == "menu":
		_start_menu_motion()
	elif _menu_tw != null:
		_menu_tw.kill()
	# в меню лист с кнопками — тёмная полоса слева, без рамки; на остальных экранах — прежняя рамка по центру
	_panel.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.02, 0.015, 0.02, 0.0), Color(0, 0, 0, 0), 0) if id == "menu" else UiKit.panel_style(Color(0.08, 0.06, 0.05, 0.95), UiKit.ACCENT, 10))
	_title.text = title
	_title.visible = title != ""
	_body.text = bb
	_scroll.visible = bb != ""
	_scroll.scroll_vertical = 0
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	var top := 110.0 if id == "menu" else 0.0
	_panel.offset_left = -size_px.x / 2.0
	_panel.offset_right = size_px.x / 2.0
	_panel.offset_top = -size_px.y / 2.0 + top
	_panel.offset_bottom = size_px.y / 2.0 + top
	if id == "menu":
		# кнопки — слева внизу, над тьмой
		_panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
		_panel.offset_left = 90
		_panel.offset_right = 90 + size_px.x
		_panel.offset_top = -size_px.y / 2.0 + 120
		_panel.offset_bottom = size_px.y / 2.0 + 120
	var parent := _buttons.get_parent()
	var index := _buttons.get_index()
	_buttons.queue_free()
	_buttons = VBoxContainer.new() if vertical else HBoxContainer.new()
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.add_theme_constant_override("separation", 12)
	parent.add_child(_buttons)
	parent.move_child(_buttons, index)
	var first: Button = null
	for b in buttons:
		var btn := Button.new()
		btn.text = str(b[0])
		btn.custom_minimum_size = Vector2(300 if vertical else 220, 54)
		btn.add_theme_font_size_override("font_size", 26)
		if id == "menu":
			_menu_button_style(btn)
		var aid := str(b[1])
		btn.pressed.connect(func():
			Audio.play("ui_click", -6.0)
			_pressed(aid))
		_buttons.add_child(btn)
		if first == null:
			first = btn
	if first != null:
		first.grab_focus.call_deferred()
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.2)


func _pressed(id: String) -> void:
	match id:
		"howto":
			show_howto(current)
		"codex":
			show_codex(current)
		"back":
			back()
		_:
			action.emit(id)


## Esc на экране: назад или закрыть. Возвращает true, если экран обработал клавишу.
func back() -> bool:
	if current in ["howto", "codex"]:
		match _back:
			"menu":
				show_menu()
			"pause":
				show_pause()
			_:
				hide_all()
				action.emit("resume")
		return true
	if current == "pause":
		action.emit("resume")
		return true
	return false


func show_menu() -> void:
	var btns: Array = []
	if not SaveGame.latest().is_empty():
		btns.append(["Продолжить", "continue"])
	btns.append_array([["Новый забег", "start_run"], ["Сохранения", "saves"], ["Песочница Мастера", "sandbox"],
		["Как играть", "howto"], ["Кодекс слов", "codex"], ["Настройки", "settings"], ["Выход", "quit"]])
	_open("menu", "", "", btns, Vector2(380, 560), 0.0, true)


# ---------------------------------------------------------------- киношный фон меню

func _build_menu_bg() -> void:
	_menu_bg = Control.new()
	_menu_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_bg.clip_contents = true
	add_child(_menu_bg)
	var black := ColorRect.new()
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.color = Color(0.01, 0.008, 0.012)
	_menu_bg.add_child(black)
	_art = TextureRect.new()
	_art.set_anchors_preset(Control.PRESET_FULL_RECT)
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if ResourceLoader.exists("res://art/menu/keyart.jpg"):
		_art.texture = load("res://art/menu/keyart.jpg")
	_menu_bg.add_child(_art)
	# туман: два слоя шума плывут навстречу друг другу
	for i in 2:
		var mist := TextureRect.new()
		var nt := NoiseTexture2D.new()
		var fn := FastNoiseLite.new()
		fn.frequency = 0.004 + 0.002 * i
		fn.fractal_octaves = 4
		nt.noise = fn
		nt.width = 1024
		nt.height = 512
		nt.seamless = true
		var g := Gradient.new()
		g.set_color(0, Color(0.35, 0.3, 0.45, 0.0))
		g.set_color(1, Color(0.55, 0.5, 0.7, 0.22 - 0.07 * i))
		nt.color_ramp = g
		mist.texture = nt
		mist.stretch_mode = TextureRect.STRETCH_TILE
		mist.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mist.anchor_right = 2.0
		mist.anchor_bottom = 1.0
		mist.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mist.set_meta("dir", -1.0 if i == 0 else 1.0)
		_menu_bg.add_child(mist)
	# искры от факелов поднимаются снизу
	var em := CPUParticles2D.new()
	em.amount = 70
	em.lifetime = 7.0
	em.preprocess = 7.0
	em.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	em.emission_rect_extents = Vector2(1000, 20)
	em.position = Vector2(960, 1100)
	em.direction = Vector2(0.15, -1)
	em.spread = 25.0
	em.gravity = Vector2(0, -12)
	em.initial_velocity_min = 40.0
	em.initial_velocity_max = 110.0
	em.scale_amount_min = 1.5
	em.scale_amount_max = 4.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.75, 0.35, 0.0))
	ramp.add_point(0.15, Color(1.0, 0.7, 0.3, 0.9))
	ramp.set_color(ramp.get_point_count() - 1, Color(1.0, 0.35, 0.1, 0.0))
	em.color_ramp = ramp
	_menu_bg.add_child(em)
	# тьма слева (под кнопками) и по краям
	var shade := TextureRect.new()
	var gt := GradientTexture2D.new()
	var gg := Gradient.new()
	gg.set_color(0, Color(0, 0, 0, 0.88))
	gg.add_point(0.32, Color(0, 0, 0, 0.55))
	gg.set_color(gg.get_point_count() - 1, Color(0, 0, 0, 0.0))
	gt.gradient = gg
	gt.fill_to = Vector2(1, 0)
	gt.width = 512
	gt.height = 8
	shade.texture = gt
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.anchor_right = 0.62
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_bg.add_child(shade)
	var vig := ColorRect.new()
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.5, 1.0);
	float v = smoothstep(0.35, 0.95, length(p));
	float top = smoothstep(0.35, 0.0, UV.y) * 0.25;
	COLOR = vec4(0.0, 0.0, 0.0, clamp(v * 0.85 + top, 0.0, 0.92));
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	vig.material = m
	_menu_bg.add_child(vig)
	_menu_bg.visible = false


## Медленный наезд камеры на обложку (Ken Burns), туман плывёт, название «дышит» светом.
func _start_menu_motion() -> void:
	if _menu_tw != null:
		_menu_tw.kill()
	_art.pivot_offset = get_viewport_rect().size * 0.5
	_art.scale = Vector2.ONE * 1.04
	_art.position = Vector2.ZERO
	_menu_tw = create_tween().set_loops()
	_menu_tw.tween_property(_art, "scale", Vector2.ONE * 1.13, 38.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_menu_tw.parallel().tween_property(_art, "position", Vector2(-40, -18), 38.0).set_trans(Tween.TRANS_SINE)
	_menu_tw.tween_property(_art, "scale", Vector2.ONE * 1.04, 38.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_menu_tw.parallel().tween_property(_art, "position", Vector2.ZERO, 38.0).set_trans(Tween.TRANS_SINE)
	for c in _menu_bg.get_children():
		if c.has_meta("dir"):
			var mist: TextureRect = c
			var w := get_viewport_rect().size.x
			mist.position.x = 0.0 if float(mist.get_meta("dir")) < 0.0 else -w
			var mt := mist.create_tween().set_loops()
			mt.tween_property(mist, "position:x", -w if float(mist.get_meta("dir")) < 0.0 else 0.0, 70.0)
			mt.tween_property(mist, "position:x", 0.0 if float(mist.get_meta("dir")) < 0.0 else -w, 0.0)
	var lt := _logo.create_tween().set_loops()
	lt.tween_property(_logo, "modulate", Color(1.15, 1.05, 0.9), 2.6).set_trans(Tween.TRANS_SINE)
	lt.tween_property(_logo, "modulate", Color(0.92, 0.88, 0.85), 2.6).set_trans(Tween.TRANS_SINE)


## Кнопки меню: текст без рамки, слева; при наведении — золото и тонкая черта.
func _menu_button_style(btn: Button) -> void:
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.add_theme_font_size_override("font_size", 30)
	var empty := StyleBoxFlat.new()
	empty.bg_color = Color(0, 0, 0, 0)
	empty.content_margin_left = 18
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(0.0, 0.0, 0.0, 0.35)
	hover.border_width_left = 4
	hover.border_color = Color(1.0, 0.78, 0.4)
	hover.content_margin_left = 26
	for st in ["normal", "disabled"]:
		btn.add_theme_stylebox_override(st, empty)
	for st in ["hover", "focus", "pressed"]:
		btn.add_theme_stylebox_override(st, hover)
	btn.add_theme_color_override("font_color", Color(0.9, 0.85, 0.78))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.82, 0.45))
	btn.add_theme_color_override("font_focus_color", Color(1.0, 0.82, 0.45))
	btn.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	btn.add_theme_constant_override("outline_size", 8)
	btn.mouse_entered.connect(func(): Audio.play("ui_click", -18.0, 1.6))


func show_pause() -> void:
	_open("pause", "Пауза", "", [
		["Продолжить", "resume"], ["Сохранения", "saves"], ["Настройки", "settings"], ["Как играть", "howto"],
		["Кодекс слов", "codex"], ["В главное меню", "menu"],
	], Vector2(400, 540), 0.62, true)


func show_howto(from: String) -> void:
	if from != "howto" and from != "codex":
		_back = from
	_open("howto", "Как играть", HOWTO, [["Понятно", "back"]], Vector2(1180, 860))


func show_codex(from: String) -> void:
	if from != "howto" and from != "codex":
		_back = from
	_open("codex", "Кодекс слов", codex_text(), [["Назад", "back"]], Vector2(1100, 760))


func show_interlude(title: String, bb: String, button: String = "Дальше") -> void:
	_open("interlude", title, bb, [[button, "next_room"]], Vector2(980, 480))


## Между комнатами с сундуком: три кнопки-улучшения (действие «upgrade:<номер>»).
func show_chest(title: String, bb: String, choices: Array) -> void:
	var btns: Array = []
	for i in choices.size():
		btns.append([str(choices[i].get("name", "?")), "upgrade:%d" % i])
	_open("interlude", title, bb, btns, Vector2(1100, 620))


func show_lose(bb: String) -> void:
	var btns: Array = []
	if not SaveGame.latest().is_empty():
		btns.append(["К сохранению", "load_last"])
	btns.append_array([["Ещё раз (R)", "retry"], ["Сохранения", "saves"], ["В главное меню", "menu"]])
	_open("lose", "Ученик пал", bb, btns, Vector2(1100, 440))


func show_ending(title: String, bb: String) -> void:
	_open("ending", title, bb, [["В главное меню", "menu"]], Vector2(1100, 760), 0.72)


func set_body(bb: String) -> void:
	_body.text = bb


const HOWTO := """[font_size=27][color=#ffb85a]1. Пиши заклинание своими словами[/color][/font_size]
Кнопок «атака» и «лечение» нет. Напиши, что должно случиться, и нажми [b]Enter[/b]: [color=#ffd27a]«подожги гоблина»[/color], [color=#ffd27a]«урони люстру на огра»[/color], [color=#ffd27a]«туман вокруг меня»[/color]. Можно по-русски, по-казахски, по-английски. ИИ-Мастер — Слушающий — толкует слова [b]буквально[/b].

[font_size=27][color=#ffb85a]2. Карточка и кубик[/color][/font_size]
Мастер показывает карточку: [color=#8fb8ff]цена в мане[/color] и [b]сложность[/b]. Чем сильнее и шире заклинание, тем оно дороже и труднее. Затем бросок: [b]d20 + 2[/b] должно быть не меньше сложности. Выпало [color=#ffd84a]20[/color] — критический успех. Выпала [color=#ff5a5a]1[/color] — дикая магия: желание исполнится наизнанку и ударит по тебе. Не хватает маны — доплатишь здоровьем.

[font_size=27][color=#ffb85a]3. Слова тлеют[/color][/font_size]
Главное слово заклинания три хода [color=#ff7050]тлеет[/color]: повторишь — сложность вырастет на 2. Слово, которого ещё не было, наоборот, делает заклинание легче. А за [color=#ffd27a]выдумку ✦[/color] Мастер снижает сложность: побеждает словарный запас, а не одна удачная фраза.

[font_size=27][color=#ffb85a]4. Мир реагирует[/color][/font_size]
[color=#3f8cff]Вода[/color] проводит [color=#f4e04d]молнию[/color] — разряд бьёт всех в луже. [color=#b08850]Масло[/color] [color=#ff7a33]горит[/color] — пожар идёт по всему пятну. Мокрого [color=#8fd8ff]холод[/color] замораживает, а замороженного удар раскалывает. Толчок в стену ранит. Бочки, люстры, жаровни и шкафы можно ронять, опрокидывать и поджигать. В тумане стрелки по тебе мажут.

[font_size=27][color=#ffb85a]5. Можно почти всё[/color][/font_size]
[color=#7be07b]Позови помощника[/color]: «призови каменного голема», «клонируй меня», «грозовая туча над гоблином», «подними убитого» — он дерётся сам, а враги бьют его, а не тебя. [color=#b8c8d8]Построй стену[/color] между двумя клетками: «ледяная стена от D1 до D5». [color=#ffd27a]Достань предмет из воздуха[/color]: «брось в огра взрывные кексы». Или [color=#c9a8ff]подними[/color] шкаф, ящик, статую и [b]швырни во врага[/b]. Лечение, щит и перенос — без урона. Пиши любыми синонимами и сочетай стихии: огонь + ветер — смерч, вода + земля — грязь.

[font_size=27][color=#ffb85a]6. Легендарное заклинание[/color][/font_size]
Длинный ритуал из десяти слов и больше с несколькими замыслами может стать [color=#ffd84a]легендарным[/color]: он выпьет почти всю ману и сработает на полную силу, [b]только если выпадет 20[/b]. Без двадцатки — обычное заклинание. Так убивают боссов.

[font_size=27][color=#ffb85a]Дальность и пещера[/color][/font_size]
Слова слышны на [b]8 клеток[/b] от ученика. До дальней цели не достать — Мастер скажет «Слишком далеко», мана останется. Пещеры больше экрана: ходи [b]правой кнопкой мыши[/b] (1 клетка за ход, после шага можно колдовать), двигай камеру стрелками.

[font_size=27][color=#ffb85a]Враги и боссы[/color][/font_size]
Враги сначала тебя [b]не замечают[/b]: увидят в восьми клетках по прямой, услышат заклинание или почуют удар — тогда «!». Обойди их за стенами или ударь первым. [b]Босс выходит последним[/b], когда побеждены остальные. Связующий архиепископ делит урон со своими — сначала бей их. Нежить поднимается только из павших: «подними гоблина» или щёлкни по месту, где он пал.

[font_size=27][color=#ffb85a]Цель кликом и камера[/color][/font_size]
[b]Щелчок[/b] по врагу, предмету или клетке выбирает цель (кольцо и плашка «Выбрано»). Потом скажи просто: «призови голема», «телепортируй меня», «подожги его». Два щелчка — предмет, потом враг — и «брось». Слова важнее щелчка. Снять выбор — повторный щелчок, [b]Esc[/b] или «✕»; [b]Shift+щелчок[/b] вписывает имя клетки. Камера: [b]стрелки[/b] и средняя кнопка двигают, [b]колесо[/b] приближает, [b]Пробел[/b] возвращает к ученику.

[font_size=27][color=#ffb85a]7. Голос[/color][/font_size]
Кнопка [b]«Голос»[/b] (или [b]F4[/b]): нажми, прокричи заклинание, нажми ещё раз — Слушающий услышит и сплетёт его. Сработавшее заклинание выкрикивает сам Ученик; у врагов свои голоса, а скелеты, слизь и звери только хрустят, булькают и рычат.

[font_size=27][color=#ffb85a]8. Подсказки[/color][/font_size]
Наведи курсор на фишку — увидишь здоровье, слабости и что она сделает в свой ход. Щёлкни по клетке — её имя (например, E4) попадёт в заклинание. Под строкой ввода лежат примеры: щёлкни — и правь по-своему.

[color=#a99]Enter — сплести · F1 — настройки ИИ · F4 — голос · F2 — эта страница · F11 — полный экран · Esc — пауза[/color]"""


## Текст «Кодекса слов» из data/secret_words.json: где в игре встречается каждое секретное слово джема.
static func codex_text() -> String:
	var out := PackedStringArray()
	out.append("[color=#a99]Секретные слова фестиваля и то, где они живут в игре: в правилах, на столе и в речи Мастера.[/color]\n")
	var n := 0
	for w in Content.secret_list():
		n += 1
		out.append("[font_size=32][color=#ffb85a]%d. %s[/color][/font_size]" % [n, UiKit.esc(str(w.get("word", "")))])
		for pair in [["Механика", "mechanic"], ["На столе", "visual"], ["В мире", "lore"]]:
			var t := str(w.get(pair[1], ""))
			if t != "":
				out.append("[color=#ffd27a]%s:[/color] %s" % [pair[0], UiKit.esc(t)])
		var where: Array = w.get("where", [])
		if not where.is_empty():
			out.append("[color=#ffd27a]Где искать:[/color] %s" % UiKit.esc(", ".join(PackedStringArray(where))))
		out.append("")
	if n == 0:
		out.append("[color=#d8ccb4]Страницы кодекса пока пусты: слова назовут на открытии фестиваля.\nКак только их впишут в data/secret_words.json, они появятся здесь, а Мастер начнёт упоминать их в рассказах.[/color]")
	return "\n".join(out)

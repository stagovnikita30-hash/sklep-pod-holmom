class_name OptionsPanel
extends PanelContainer
## Настройки игрока: «Изображение» (экран, качество, яркость, контраст, насыщенность, масштаб картинки, кадры)
## и «Звук» (общая громкость, музыка, звуки пещеры, эффекты, голоса, пещерное эхо). Всё сразу применяется
## и сохраняется (Prefs). Кнопка «ИИ…» открывает прежнее окно настроек ИИ.

signal closed
signal ai_requested

var _rows := {}   # ключ → элемент управления


func _ready() -> void:
	add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.06, 0.045, 0.04, 0.97), UiKit.ACCENT, 10))
	custom_minimum_size = Vector2(820, 640)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	add_child(v)
	var title := UiKit.label("Настройки", 40, UiKit.ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_theme_font_size_override("font_size", 22)
	v.add_child(tabs)

	var img := _page(tabs, "Изображение")
	_check(img, "fullscreen", "Во весь экран")
	_check(img, "vsync", "Вертикальная синхронизация (без разрывов кадра)")
	_choice(img, "quality", "Качество", [["low", "Низкое — тени и дымка выключены"], ["medium", "Среднее — без объёмной дымки"], ["high", "Высокое — всё включено"]])
	_slider(img, "render_scale", "Чёткость картинки", 0.5, 1.0, 0.05, true)
	_choice(img, "max_fps", "Кадров в секунду", [[0, "Без ограничения"], [30, "30"], [60, "60"], [120, "120"]])
	_slider(img, "brightness", "Яркость", 0.6, 1.6, 0.05, true)
	_slider(img, "contrast", "Контраст", 0.7, 1.4, 0.05, true)
	_slider(img, "saturation", "Насыщенность цвета", 0.4, 1.6, 0.05, true)

	var snd := _page(tabs, "Звук")
	_slider(snd, "vol_master", "Общая громкость", 0.0, 1.0, 0.05, true)
	_slider(snd, "vol_music", "Музыка", 0.0, 1.0, 0.05, true)
	_slider(snd, "vol_ambience", "Звуки пещеры (фон, гул, звуки в тишине)", 0.0, 1.0, 0.05, true)
	_slider(snd, "vol_sfx", "Эффекты (магия, удары, шаги)", 0.0, 1.0, 0.05, true)
	_slider(snd, "vol_voices", "Диалоги (Ученик, голоса врагов и помощников, окно говорящего)", 0.0, 1.0, 0.05, true)
	_slider(snd, "vol_creatures", "Существа (крики и стоны)", 0.0, 1.0, 0.05, true)
	_check(snd, "cave_echo", "Пещерное эхо на звуках мира")
	_check(snd, "duck", "Приглушать музыку и эффекты во время реплик")

	var dlg := _page(tabs, "Диалоги")
	_check(dlg, "portraits", "Круглое окно говорящего (портрет, имя, субтитры)")
	_slider(dlg, "portrait_size", "Размер окна", 0.6, 1.6, 0.05, true)
	_slider(dlg, "text_speed", "Скорость текста", 0.5, 2.0, 0.1, true)

	var ctl := _page(tabs, "Управление")
	_check(ctl, "camera_follow", "Камера следует за учеником")
	var keys := UiKit.label("Enter — сплести заклинание\nЛевая кнопка мыши — выбрать цель (Shift — вписать клетку)\nПравая кнопка мыши — шаг; зажать и вести — повернуть камеру\nКолесо, стрелки, WASD — камера\nПробел — к ученику\nEsc — снять выбор, меню", 17, UiKit.DIM)
	ctl.add_child(keys)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	v.add_child(row)
	for b in [["ИИ и озвучка…", "ai"], ["По умолчанию", "reset"], ["Готово (Esc)", "close"]]:
		var btn := Button.new()
		btn.text = str(b[0])
		btn.custom_minimum_size = Vector2(220, 50)
		btn.add_theme_font_size_override("font_size", 22)
		var id := str(b[1])
		btn.pressed.connect(_on_button.bind(id))
		row.add_child(btn)
	visible = false


func _on_button(id: String) -> void:
	Audio.play("ui_click", -6.0)
	match id:
		"ai":
			ai_requested.emit()
		"reset":
			Prefs.reset()
			_refresh()
		_:
			close_panel()


func _page(tabs: TabContainer, name_: String) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.name = name_
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 12)
	sc.add_child(v)
	return v


func _label(parent: Control, text: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	parent.add_child(h)
	var l := UiKit.label(text, 21, UiKit.INK)
	l.custom_minimum_size = Vector2(330, 0)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h.add_child(l)
	return h


func _slider(parent: Control, key: String, text: String, lo: float, hi: float, step: float, percent: bool) -> void:
	var h := _label(parent, text)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size = Vector2(300, 30)
	h.add_child(s)
	var val := UiKit.label("", 20, UiKit.DIM)
	val.custom_minimum_size = Vector2(70, 0)
	h.add_child(val)
	s.value_changed.connect(func(x: float):
		val.text = "%d%%" % roundi(x * 100.0) if percent else str(x)
		if float(Prefs.get_value(key)) != x:
			Prefs.set_value(key, x))
	_rows[key] = [s, val, percent]


func _check(parent: Control, key: String, text: String) -> void:
	var c := CheckBox.new()
	c.text = text
	c.add_theme_font_size_override("font_size", 21)
	parent.add_child(c)
	c.toggled.connect(func(on: bool):
		if bool(Prefs.get_value(key)) != on:
			Prefs.set_value(key, on))
	_rows[key] = [c]


func _choice(parent: Control, key: String, text: String, items: Array) -> void:
	var h := _label(parent, text)
	var o := OptionButton.new()
	o.add_theme_font_size_override("font_size", 20)
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in items.size():
		o.add_item(str(items[i][1]), i)
		o.set_item_metadata(i, items[i][0])
	h.add_child(o)
	o.item_selected.connect(func(i: int): Prefs.set_value(key, o.get_item_metadata(i)))
	_rows[key] = [o]


func _refresh() -> void:
	for key in _rows.keys():
		var r: Array = _rows[key]
		var val = Prefs.get_value(key)
		if r[0] is HSlider:
			(r[0] as HSlider).set_value_no_signal(float(val))
			(r[1] as Label).text = "%d%%" % roundi(float(val) * 100.0) if r[2] else str(val)
		elif r[0] is CheckBox:
			(r[0] as CheckBox).set_pressed_no_signal(bool(val))
		elif r[0] is OptionButton:
			var o: OptionButton = r[0]
			for i in o.item_count:
				if str(o.get_item_metadata(i)) == str(val):
					o.select(i)


func open_panel() -> void:
	_refresh()
	visible = true
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.15)


func close_panel() -> void:
	visible = false
	closed.emit()

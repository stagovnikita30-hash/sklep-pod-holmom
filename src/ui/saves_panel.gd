class_name SavesPanel
extends PanelContainer
## История сохранений: снимок экрана, комната и этаж, здоровье, дата; «Загрузить» и «Удалить».

signal load_requested(data: Dictionary)
signal closed

var _list: VBoxContainer
var _empty: Label


func _ready() -> void:
	add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.06, 0.045, 0.04, 0.97), UiKit.ACCENT, 10))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	add_child(v)
	var t := UiKit.label("Сохранения", 40, UiKit.ACCENT)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var hint := UiKit.label("F5 — сохранить в игре · F9 — загрузить последнее · при входе на этаж — автосохранение", 17, UiKit.DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(hint)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 10)
	sc.add_child(_list)
	_empty = UiKit.label("Сохранений пока нет. В игре нажми F5.", 22, UiKit.DIM)
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_empty)
	var close := Button.new()
	close.text = "Закрыть (Esc)"
	close.custom_minimum_size = Vector2(240, 50)
	close.add_theme_font_size_override("font_size", 22)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(close_panel)
	v.add_child(close)
	visible = false


func open_panel() -> void:
	for c in _list.get_children():
		c.queue_free()
	var saves := SaveGame.list()
	_empty.visible = saves.is_empty()
	for s in saves:
		_list.add_child(_row(s))
	visible = true
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.15)


func close_panel() -> void:
	visible = false
	closed.emit()


func _row(s: Dictionary) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.1, 0.075, 0.06, 0.95), UiKit.EDGE, 6))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	p.add_child(h)
	var tr := TextureRect.new()
	tr.custom_minimum_size = Vector2(240, 135)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var thumb := str(s.get("thumb", ""))
	if thumb != "":
		var img := Image.load_from_file(thumb)
		if img != null:
			tr.texture = ImageTexture.create_from_image(img)
	h.add_child(tr)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(info)
	var floor_txt := ""
	if bool(s.get("in_run", false)):
		floor_txt = "Этаж %d · " % int(s.get("floor", 1))
	info.add_child(UiKit.label("%s%s" % [floor_txt, str(s.get("room_name", ""))], 26, UiKit.ACCENT))
	var st: Dictionary = s.get("state", {})
	info.add_child(UiKit.label("Здоровье %d · мана %d · ход %d" % [int(st.get("hp", 0)), int(st.get("mana", 0)), int(st.get("turn", 1))], 19, UiKit.INK))
	info.add_child(UiKit.label("%s%s" % [str(s.get("date", "")).replace("T", "  "), "  · автосохранение" if bool(s.get("auto", false)) else ""], 17, UiKit.DIM))
	var btns := VBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(btns)
	var load_btn := Button.new()
	load_btn.text = "Загрузить"
	load_btn.custom_minimum_size = Vector2(170, 46)
	load_btn.add_theme_font_size_override("font_size", 21)
	load_btn.pressed.connect(func():
		Audio.play("ui_click", -6.0)
		close_panel()
		load_requested.emit(s))
	btns.add_child(load_btn)
	var del := Button.new()
	del.text = "Удалить"
	del.custom_minimum_size = Vector2(170, 38)
	del.add_theme_font_size_override("font_size", 17)
	del.pressed.connect(func():
		SaveGame.remove(str(s.get("id", "")))
		p.queue_free())
	btns.add_child(del)
	return p

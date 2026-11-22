class_name Hud
extends CanvasLayer
## Интерфейс поверх стола. На экране всегда три вещи: доска, строка ввода и слова Мастера.

signal cast_requested(text: String)
## Игрок нажал на предмет в сумке.
signal item_requested(id: String)
signal mic_requested
signal pass_requested
## Игрок снял выбор цели кнопкой «✕» на плашке.
signal selection_cleared
## Галочка «камера за учеником».
signal follow_toggled(on: bool)

const RUNES := "ᚠᚢᚦᚨᚱᚲᚷᚹᚺᚾᛁᛃᛇᛈᛉᛊᛏᛒᛖᛗᛚᛜᛞᛟ"

var root := Control.new()
var input: LineEdit
var cast_btn: Button
## Сколько маны вложить сверх цены в следующее заклинание (кнопки − и +).
var mana_boost := 0
var boost_lbl: Label
var mic_btn: Button
var pass_btn: Button
var echo: RichTextLabel
var sel_box: PanelContainer
var sel_label: RichTextLabel
var follow_check: CheckBox
var master_text: RichTextLabel
var log_text: RichTextLabel
var hp_bar: ProgressBar
var hp_label: Label
var mana_bar: ProgressBar
var mana_label: Label
var status_label: RichTextLabel
var burn_text: RichTextLabel
var ai_label: RichTextLabel
var card: SpellCard
## Круглое окно говорящего (портрет, имя, субтитры).
var portrait: SpeakerPortrait
var settings: SettingsPanel
var options: OptionsPanel
var saves: SavesPanel
var weave: Label
var splash_title: Label
var splash_sub: Label
var end_overlay: Control
var end_title: Label
var end_text: Label
var hint: Label
var room_label: Label
var chips: HFlowContainer
var guide: Label
var tip: PanelContainer
var tip_text: RichTextLabel
var _weaving := false
var _master_tw: Tween


func _ready() -> void:
	layer = 1
	root.theme = UiKit.make_theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build_vignette()
	_build_player_panel()
	_build_burn_panel()
	_build_log_panel()
	_build_bottom()
	_build_overlays()


# ---------------------------------------------------------------- построение

## Тёмная виньетка по краям кадра: чем глубже этаж, тем плотнее тьма подступает; в тишине медленно «дышит».
var _vignette: ColorRect


func _build_vignette() -> void:
	_vignette = ColorRect.new()
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform float strength = 0.4;
void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.6, 1.0);
	float breathe = 0.04 * sin(TIME * 0.7);
	float v = smoothstep(0.42 - breathe, 1.0, length(p) * 1.05);
	COLOR = vec4(0.0, 0.0, 0.01, v * strength);
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	_vignette.material = m
	root.add_child(_vignette)


func set_dread(depth: float) -> void:
	if _vignette != null:
		(_vignette.material as ShaderMaterial).set_shader_parameter("strength", 0.0 if depth < 0.0 else 0.35 + 0.35 * depth)


func _anchored_panel(left: float, top: float, right: float, bottom: float, offsets: Array) -> PanelContainer:
	var p := PanelContainer.new()
	p.anchor_left = left
	p.anchor_top = top
	p.anchor_right = right
	p.anchor_bottom = bottom
	p.offset_left = offsets[0]
	p.offset_top = offsets[1]
	p.offset_right = offsets[2]
	p.offset_bottom = offsets[3]
	root.add_child(p)
	return p


func _build_player_panel() -> void:
	var p := _anchored_panel(1, 1, 1, 1, [-344, -20, -20, -20])
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	v.add_child(UiKit.caption("Ученик"))
	hp_bar = UiKit.bar(UiKit.DANGER.darkened(0.15), Balance.PLAYER_HP)
	hp_label = _bar_label(hp_bar)
	v.add_child(hp_bar)
	mana_bar = UiKit.bar(UiKit.MANA.darkened(0.2), Balance.PLAYER_MANA)
	mana_label = _bar_label(mana_bar)
	v.add_child(mana_bar)
	status_label = UiKit.rich(15)
	v.add_child(status_label)


func _bar_label(b: ProgressBar) -> Label:
	var l := UiKit.label("", 13, Color(1, 1, 1))
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 3)
	b.add_child(l)
	return l


func _build_burn_panel() -> void:
	var p := _anchored_panel(0, 1, 0, 1, [24, -20, 284, -20])
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var v := VBoxContainer.new()
	p.add_child(v)
	v.add_theme_constant_override("separation", 6)
	p.tooltip_text = "Тлеющие слова: повтор — сложнее, новое слово — легче"
	v.add_child(UiKit.caption("Тлеющие слова"))
	burn_text = UiKit.rich(17)
	burn_text.custom_minimum_size = Vector2(220, 0)
	v.add_child(burn_text)
	var bp := _anchored_panel(1, 0, 1, 0, [-284, 52, -20, 52])
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 6)
	bp.add_child(bv)
	bv.add_child(UiKit.caption("Сумка"))
	bag_box = VBoxContainer.new()
	bv.add_child(bag_box)


var bag_box: VBoxContainer


## Сумка: кнопка на каждый предмет («Зелье лечения ×2»); нажать — выпить. Пусто — подсказка.
func set_items(bag: Dictionary, defs: Dictionary) -> void:
	if bag_box == null:
		return
	for c in bag_box.get_children():
		c.queue_free()
	var any := false
	for id in defs.keys():
		var n := int(bag.get(id, 0))
		if n <= 0:
			continue
		any = true
		var d: Dictionary = defs[id]
		var b := Button.new()
		b.text = "%s ×%d" % [str(d.get("name", id)), n]
		b.icon = UiKit.key_icon() if str(id) == "key" else UiKit.potion_icon(Color(str(d.get("color", "#ffffff"))))
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", 34)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.tooltip_text = "%s. Нажми — выпить (или напиши «выпей %s»)." % [str(d.get("desc", "")), str(d.get("name", id)).to_lower()]
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 16)
		b.add_theme_color_override("font_color", Color(str(d.get("color", "#ffffff"))).lightened(0.15))
		var item_id := str(id)
		b.pressed.connect(func(): item_requested.emit(item_id))
		bag_box.add_child(b)
	if not any:
		bag_box.add_child(UiKit.label("пусто", 15, UiKit.DIM))


func _build_log_panel() -> void:
	ai_label = UiKit.rich(14)
	ai_label.anchor_left = 1
	ai_label.anchor_right = 1
	ai_label.offset_left = -560
	ai_label.offset_right = -20
	ai_label.offset_top = 22
	ai_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(ai_label)
	var p := _anchored_panel(0, 0, 0, 0, [24, 24, 384, 330])
	var v := VBoxContainer.new()
	p.add_child(v)
	v.add_child(UiKit.caption("Журнал"))
	log_text = RichTextLabel.new()
	log_text.bbcode_enabled = true
	log_text.scroll_following = true
	log_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_text.add_theme_font_size_override("normal_font_size", 15)
	log_text.add_theme_font_size_override("bold_font_size", 15)
	v.add_child(log_text)


func _build_bottom() -> void:
	var box := VBoxContainer.new()
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.anchor_top = 1
	box.anchor_bottom = 1
	box.offset_left = -440
	box.offset_right = 440
	box.offset_top = -340
	box.offset_bottom = -18
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.alignment = BoxContainer.ALIGNMENT_END
	box.add_theme_constant_override("separation", 8)
	root.add_child(box)
	var mp := PanelContainer.new()
	var mst := UiKit.panel_style(Color(0.05, 0.05, 0.06, 0.88), UiKit.EDGE, 12)
	mp.add_theme_stylebox_override("panel", mst)
	box.add_child(mp)
	var mv := VBoxContainer.new()
	mp.add_child(mv)
	mv.add_child(UiKit.caption("Мастер"))
	master_text = UiKit.rich(19)
	master_text.custom_minimum_size = Vector2(0, 62)
	mv.add_child(master_text)
	echo = UiKit.rich(24)
	echo.custom_minimum_size = Vector2(0, 0)
	echo.visible = false
	echo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(echo)
	guide = UiKit.label("", 16, Color("#D9C9A8"))
	guide.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	guide.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	guide.add_theme_constant_override("outline_size", 4)
	guide.visible = false
	box.add_child(guide)
	# плашка выбора: «Выбрано: Гоблин (F4)» и кнопка снять
	sel_box = PanelContainer.new()
	sel_box.add_theme_stylebox_override("panel", UiKit.panel_style(Color(UiKit.ACCENT, 0.12), Color(UiKit.ACCENT, 0.6), 10))
	sel_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sel_box.visible = false
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 10)
	sel_box.add_child(sh)
	sel_label = UiKit.rich(17)
	sel_label.fit_content = true
	sel_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	sel_label.custom_minimum_size = Vector2(0, 0)
	sel_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sh.add_child(sel_label)
	var x_btn := Button.new()
	x_btn.text = "✕"
	x_btn.tooltip_text = "Снять выбор (Esc)"
	x_btn.custom_minimum_size = Vector2(34, 30)
	x_btn.pressed.connect(func(): selection_cleared.emit())
	sh.add_child(x_btn)
	box.add_child(sel_box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	chips = HFlowContainer.new()
	chips.alignment = FlowContainer.ALIGNMENT_CENTER
	chips.add_theme_constant_override("h_separation", 8)
	chips.add_theme_constant_override("v_separation", 6)
	box.add_child(chips)
	input = LineEdit.new()
	input.placeholder_text = ""
	input.custom_minimum_size = Vector2(0, 56)
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.add_theme_font_size_override("font_size", 20)
	input.max_length = SpellPrompt.MAX_SPELL_LEN
	input.text_submitted.connect(_on_submit)
	input.text_changed.connect(_on_text_changed)
	row.add_child(input)
	mic_btn = Button.new()
	mic_btn.text = "Голос"
	mic_btn.custom_minimum_size = Vector2(120, 56)
	mic_btn.add_theme_font_size_override("font_size", 17)
	mic_btn.tooltip_text = "Нажми, скажи заклинание, нажми ещё раз — заклинание сплетётся само"
	mic_btn.pressed.connect(func(): mic_requested.emit())
	row.add_child(mic_btn)
	pass_btn = Button.new()
	pass_btn.text = "Конец хода"
	pass_btn.custom_minimum_size = Vector2(140, 56)
	pass_btn.add_theme_font_size_override("font_size", 17)
	pass_btn.tooltip_text = "Пропустить заклинание: враги и помощники ходят сразу"
	pass_btn.pressed.connect(func(): pass_requested.emit())
	row.add_child(pass_btn)
	var bbox := VBoxContainer.new()
	bbox.add_theme_constant_override("separation", 0)
	boost_lbl = UiKit.label("", 13, UiKit.MANA)
	boost_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bbox.add_child(boost_lbl)
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 4)
	for d in [-1, 1]:
		var b := Button.new()
		b.text = "−" if d < 0 else "+"
		b.custom_minimum_size = Vector2(38, 34)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 22)
		b.tooltip_text = "Вложить больше маны: каждая сверх цены — +1 к силе (урон, лечение, щит) или +1 ход (статус, поверхность). Предел растёт по мере забега." if d > 0 else "Вложить меньше маны"
		b.pressed.connect(func(): set_boost(mana_boost + d))
		brow.add_child(b)
	bbox.add_child(brow)   # вложение маны не показываем: мана тратится сама по сложности (капитан 23.11)
	set_boost(0)
	cast_btn = Button.new()
	cast_btn.text = "Колдовать"
	cast_btn.custom_minimum_size = Vector2(160, 56)
	cast_btn.add_theme_font_size_override("font_size", 19)
	UiKit.primary(cast_btn)
	cast_btn.pressed.connect(func(): _on_submit(input.text))   # на экране нет: колдуют Enter или голосом
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 12)
	box.add_child(hrow)
	hint = UiKit.label("Enter — колдовать · ЛКМ — цель · ПКМ — шаг · колесо и стрелки — камера · Пробел — к ученику · Esc — меню", 13, UiKit.DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.visible = false   # управление — в настройках, вкладка «Управление»
	hrow.add_child(hint)
	follow_check = CheckBox.new()
	follow_check.text = "камера за учеником"
	follow_check.button_pressed = true
	follow_check.focus_mode = Control.FOCUS_NONE
	follow_check.add_theme_font_size_override("font_size", 13)
	for st_name in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		follow_check.add_theme_stylebox_override(st_name, StyleBoxEmpty.new())
	follow_check.tooltip_text = "Камера следует за учеником. Стрелками можно увести её; Пробел или Home вернут."
	follow_check.toggled.connect(func(on: bool): follow_toggled.emit(on))
	follow_check.visible = false   # «камера за учеником» — в настройках


func _build_overlays() -> void:
	room_label = UiKit.title("", 28, UiKit.INK)
	room_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	room_label.offset_top = 64
	room_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	room_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	room_label.add_theme_constant_override("outline_size", 8)
	root.add_child(room_label)
	card = SpellCard.new()
	card.anchor_left = 1
	card.anchor_right = 1
	card.offset_left = -404
	card.offset_right = -20
	card.offset_top = 200
	root.add_child(card)
	portrait = SpeakerPortrait.new()
	root.add_child(portrait)

	splash_title = UiKit.title("", 56, UiKit.ACCENT)
	splash_title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	splash_title.offset_left = -500
	splash_title.offset_right = 500
	splash_title.offset_top = 130
	splash_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	splash_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	splash_title.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	splash_title.add_theme_constant_override("outline_size", 12)
	splash_title.visible = false
	root.add_child(splash_title)
	splash_sub = UiKit.label("", 20, UiKit.INK)
	splash_sub.set_anchors_preset(Control.PRESET_CENTER_TOP)
	splash_sub.offset_left = -500
	splash_sub.offset_right = 500
	splash_sub.offset_top = 205
	splash_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	splash_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	splash_sub.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	splash_sub.add_theme_constant_override("outline_size", 8)
	splash_sub.visible = false
	root.add_child(splash_sub)

	weave = UiKit.title("", 46, UiKit.ACCENT)
	weave.set_anchors_preset(Control.PRESET_CENTER_TOP)
	weave.offset_left = -400
	weave.offset_right = 400
	weave.offset_top = 120
	weave.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	weave.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	weave.add_theme_constant_override("outline_size", 8)
	weave.visible = false
	root.add_child(weave)

	end_overlay = ColorRect.new()
	(end_overlay as ColorRect).color = Color(0, 0, 0, 0.6)
	end_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	end_overlay.visible = false
	root.add_child(end_overlay)
	var ev := VBoxContainer.new()
	ev.set_anchors_preset(Control.PRESET_CENTER)
	ev.offset_left = -500
	ev.offset_right = 500
	ev.offset_top = -120
	ev.offset_bottom = 120
	ev.alignment = BoxContainer.ALIGNMENT_CENTER
	end_overlay.add_child(ev)
	end_title = UiKit.title("", 72, UiKit.INK)
	end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(end_title)
	end_text = UiKit.label("", 22)
	end_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ev.add_child(end_text)
	ev.add_child(UiKit.label("R — заново", 24, UiKit.DIM))
	(ev.get_child(2) as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	settings = SettingsPanel.new()
	settings.set_anchors_preset(Control.PRESET_CENTER)
	settings.offset_left = -380
	settings.offset_right = 380
	settings.offset_top = -300
	settings.offset_bottom = 300
	root.add_child(settings)
	settings.closed.connect(func(): input.grab_focus())
	options = OptionsPanel.new()
	options.set_anchors_preset(Control.PRESET_CENTER)
	options.offset_left = -410
	options.offset_right = 410
	options.offset_top = -330
	options.offset_bottom = 330
	root.add_child(options)
	options.ai_requested.connect(func():
		options.close_panel()
		settings.open_panel())
	saves = SavesPanel.new()
	saves.set_anchors_preset(Control.PRESET_CENTER)
	saves.offset_left = -520
	saves.offset_right = 520
	saves.offset_top = -400
	saves.offset_bottom = 400
	root.add_child(saves)

	tip = PanelContainer.new()
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ts := UiKit.panel_style(Color(0.05, 0.04, 0.035, 0.96), UiKit.EDGE, 6)
	ts.content_margin_top = 8
	ts.content_margin_bottom = 8
	tip.add_theme_stylebox_override("panel", ts)
	tip_text = UiKit.rich(18)
	tip_text.custom_minimum_size = Vector2(330, 0)
	tip_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip.add_child(tip_text)
	tip.visible = false
	root.add_child(tip)


# ---------------------------------------------------------------- обновление

func update_player(board: BoardState) -> void:
	var pl := board.player()
	hp_bar.max_value = pl.max_hp
	hp_bar.value = pl.hp
	hp_label.text = "Здоровье %d / %d%s" % [pl.hp, pl.max_hp, ("  ·  щит %d" % pl.ward) if pl.ward > 0 else ""]
	mana_bar.max_value = board.max_mana
	mana_bar.value = board.mana
	mana_label.text = "Мана %d / %d  ·  +%d за ход" % [board.mana, board.max_mana, Balance.MANA_REGEN + board.mod("mana_regen")]
	boost_cap = board.boost_cap()
	Hud.spell_range = board.spell_range()
	var parts := PackedStringArray()
	for s in pl.status_list():
		var pen := int(Balance.PLAYER_STATUS_DC.get(s, 0))
		parts.append("%s %d%s" % [Balance.status_name(s), int(pl.statuses[s]), (" (+%d к сложности)" % pen) if pen > 0 else ""])
	status_label.text = ("[color=#9cc8ff]" + ", ".join(parts) + "[/color]  ·  " if parts.size() > 0 else "") + "[color=#8E8A84]шаги: %d[/color]" % board.moves_left


func update_burn(burn: WordBurn) -> void:
	var lines := PackedStringArray()
	for b in burn.list():
		var t := int(b["turns"])
		lines.append("[color=#ff7050]%s[/color]  %s" % [UiKit.esc(str(b["word"])), "•".repeat(t)])
	burn_text.text = "\n".join(lines) if lines.size() > 0 else "[color=#8E8A84]—[/color]"


func set_ai_indicator(source: String, detail: String, ms: int, error: String = "") -> void:
	var col: String = {"cloud": "#7be07b", "server": "#8fb8ff", "offline": "#e0c070"}.get(source, "#cccccc")
	var name: String = {"cloud": "облако", "server": "сервер", "offline": "офлайн"}.get(source, source)
	if source == "server" and detail.ends_with(LocalAi.MODEL):
		name = "свой ИИ"
		col = "#c8a0ff"
	var t := "[color=#8E8A84]ИИ[/color] [color=%s]●[/color] [color=#8E8A84]%s · %.1f с[/color]" % [col, name, ms / 1000.0]
	if error != "":
		t += "\n[color=#a77][font_size=14]%s[/font_size][/color]" % UiKit.esc(RulesUtil.clip(error, 90))
	ai_label.text = t


func set_ai_idle() -> void:
	var state := AiService.cloud_state()
	var col := "#7be07b" if state == "готово" else "#e0c070"
	var local := ""
	if LocalAi.status != "нет":
		var lc := "#7be07b" if LocalAi.is_ready() else ("#e0c070" if LocalAi.status == "запуск" else "#ff7060")
		local = " · свой ИИ [color=%s]%s[/color]" % [lc, "готов" if LocalAi.is_ready() else LocalAi.status]
	ai_label.text = "[color=#8E8A84]ИИ[/color] [color=%s]●[/color] [color=#8E8A84]облако %s%s[/color]" % [col, state, local]


## Слова Мастера с эффектом печати. speaker_line — реплика существа.
func master_say(text: String, speaker_line: String = "") -> void:
	var t := UiKit.esc(text)
	if speaker_line != "":
		t += "\n[i][color=#d8b070]%s[/color][/i]" % UiKit.esc(speaker_line)
	master_text.text = t
	master_text.visible_ratio = 0.0
	if _master_tw != null and _master_tw.is_valid():
		_master_tw.kill()
	_master_tw = create_tween()
	_master_tw.tween_property(master_text, "visible_ratio", 1.0, clampf(t.length() * 0.018, 0.4, 2.5))


const SURFACE_HINTS := {
	"fire": "поджигает всех, кто стоит здесь; гаснет от воды",
	"water": "стоящие здесь мокнут: молния бьёт всех в луже, холод замораживает",
	"ice": "замедляет; тает от огня",
	"oil": "стоящие здесь в масле: огонь подожжёт всё пятно",
	"fog": "прячет ученика от стрелков; ветер разгоняет",
	"mud": "липкая грязь: стоящие здесь замедлены; огонь запекает, холод смораживает",
	"bog": "трясина: вошедший увязает на 2 хода, каждый шаг по ней — снова вязнет; огонь подсушивает в грязь, холод смораживает",
	"lava": "жжёт всех, кто встал; вода и холод её гасят",
	"vines": "лианы опутывают тех, кто в них встал; огонь выжигает всё пятно разом",
	"poison": "ядовитый газ: травит стоящих; огонь взрывает его, ветер и вода разгоняют",
	"slime": "чёрная слизь — след кляксы: замедляет; горит, как чернила",
}


func set_game_visible(on: bool) -> void:
	root.visible = on


func set_room_title(text: String) -> void:
	room_label.text = text


## Совет Мастера над строкой ввода (обучение). Пустая строка — скрыть.
func set_guide(_text: String) -> void:
	guide.visible = false   # «Совет Мастера» под окном убран (капитан 23.11)


## Примеры заклинаний под строкой ввода: щелчок вставляет текст, его можно править.
func set_hints(list: Array) -> void:
	chips.visible = false   # примеры заклинаний под строкой убраны (капитан 23.11)
	return
	for c in chips.get_children():
		c.queue_free()
	for h in list:
		var b := Button.new()
		b.text = str(h)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 14)
		b.add_theme_color_override("font_color", Color(UiKit.INK, 0.8))
		var st := UiKit.panel_style(Color(0, 0, 0, 0.45), Color(1, 1, 1, 0.10), 14)
		st.content_margin_top = 4
		st.content_margin_bottom = 4
		st.content_margin_left = 12
		st.content_margin_right = 12
		st.shadow_size = 0
		b.add_theme_stylebox_override("normal", st)
		var text := str(h)
		b.pressed.connect(func():
			if input.editable:
				input.text = text
				input.caret_column = text.length()
				_on_text_changed(text)
				input.grab_focus())
		chips.add_child(b)


## Вставить имя клетки в заклинание (щелчок по полю).
## Плашка выбора над строкой ввода; пустой текст прячет её.
func set_selection_text(t: String) -> void:
	sel_box.visible = t != ""
	sel_label.text = "[color=#F2B54A]%s[/color]" % UiKit.esc(t) if t != "" else ""


func set_follow(on: bool) -> void:
	follow_check.set_pressed_no_signal(on)


func insert_cell(cell_name: String) -> void:
	if not input.editable:
		return
	var t := input.text
	var pos := input.caret_column
	var before := t.substr(0, pos)
	var add := ("" if before == "" or before.ends_with(" ") else " ") + cell_name + " "
	input.text = before + add + t.substr(pos)
	input.caret_column = pos + add.length()
	_on_text_changed(input.text)
	input.grab_focus()


func show_tip(bb: String, at: Vector2) -> void:
	tip_text.text = bb
	tip.visible = true
	tip.reset_size()
	var view := root.get_viewport_rect().size
	var p := at + Vector2(22, 18)
	p.x = minf(p.x, view.x - tip.size.x - 8)
	p.y = minf(p.y, view.y - tip.size.y - 8)
	tip.position = p


func hide_tip() -> void:
	tip.visible = false


static func _names(arr: Array, names: Dictionary) -> String:
	var out := PackedStringArray()
	for a in arr:
		out.append(str(names.get(a, a)))
	return ", ".join(out)


## Подсказка о фишке под курсором.
## dist — расстояние от ученика (−1 — не показывать дальность).
static func entity_tip(e: EntityState, intent: String, dist: int = -1) -> String:
	var lines := PackedStringArray()
	if e.def_id == "terrain_wall":
		return "[b][color=#b8b8c8]Каменная стена[/color][/b]\nвысокая: не пройти и не прострелить"
	if e.def_id == "terrain_low":
		return "[b][color=#c8b8a0]Низкая кладка[/color][/b]\nне пройти, но можно прострелить"
	if e.kind == "enemy" and e.traits.has("key"):
		lines.append("[color=#E0B040]несёт ключ от двери[/color]")
	if e.kind == "prop" and e.wall:
		lines.append("[b][color=#b8c8d8]%s[/color][/b]   прочность %d" % [UiKit.esc(e.name), e.hp])
		lines.append("[color=#d8ccb4]преграждает путь и стрельбу; враги ломают её; ещё ходов: %d[/color]" % e.lifetime)
		return "\n".join(lines)
	if e.kind == "prop":
		lines.append("[b][color=#e0b070]%s[/color][/b]" % UiKit.esc(e.name))
		if e.tall:
			lines.append("[color=#b8b8c8]высокий: закрывает выстрел[/color]")
		elif e.blocks and not e.hanging:
			lines.append("[color=#c8b8a0]низкий: не пройти, но можно прострелить[/color]")
		if e.mass > 0 and not e.hanging:
			lines.append("[color=#c9a8ff]вес %d — можно поднять и швырнуть во врага[/color]" % e.mass)
		var act: Dictionary = e.actions.get("use", {})
		if act.has("hint"):
			lines.append(UiKit.esc(str(act["hint"])))
		if not e.on_hit.is_empty():
			lines.append("[color=#a99]срабатывает и от удара: %s[/color]" % _names(e.on_hit, Balance.SCHOOL_NAMES))
		if e.hanging:
			lines.append("[color=#a99]висит над клеткой и не мешает пройти[/color]")
		return "\n".join(lines)
	var head := "[b][color=#ffb85a]%s[/color][/b]   ♥ %d / %d" % [UiKit.esc(e.name), e.hp, e.max_hp]
	if e.ward > 0:
		head += "   [color=#8fb8ff]щит %d[/color]" % e.ward
	lines.append(head)
	if e.kind == "ally":
		lines.append("[color=#7be07b]помощник — дерётся на твоей стороне, ещё ходов: %s[/color]" % (str(e.lifetime) if e.lifetime > 0 else "∞"))
	if not e.link_ids.is_empty():
		lines.append("[color=#c9a8ff]связан душами: весь урон по нему делится между %d существами — убей их, и он станет уязвим[/color]" % e.link_ids.size())
	if e.linked_by != "":
		lines.append("[color=#c9a8ff]принимает на себя урон архиепископа[/color]")
	if e.kind != "player" and dist > spell_range:
			lines.append("[color=#ff9a6a]далеко: %d клеток — заклинание не достанет (дальность %d). Подойди ближе[/color]" % [dist, spell_range])
	if e.kind == "enemy" and not e.alerted:
		lines.append("[color=#9cc8ff]ещё не заметил тебя: стоит на месте. Заметит, если увидит (до %d клеток по прямой) или услышит заклинание[/color]" % Balance.SIGHT_RANGE)
	if e.kind == "enemy" or e.kind == "ally":
		var how := ("стрелок, дальность %d" % e.attack_range) if e.behavior == "ranged" else "ближний бой"
		lines.append("[color=#d8ccb4]удар %d · %s · шагов за ход: %d[/color]" % [e.damage, how, e.speed])
		if not e.weak.is_empty():
			lines.append("[color=#7be07b]слабости: %s[/color]" % _names(e.weak, Balance.SCHOOL_NAMES))
		if not e.resist.is_empty():
			lines.append("[color=#ff8a7a]устойчив: %s[/color]" % _names(e.resist, Balance.SCHOOL_NAMES))
		if not e.immune.is_empty():
			lines.append("[color=#bbbbbb]не действует: %s[/color]" % _names(e.immune, Balance.STATUS_NAMES))
		if e.traits.has("word_eater"):
			lines.append("[color=#ff7050]пожирает тлеющие слова: повтор слова его лечит[/color]")
		if not e.tags.is_empty():
			lines.append("[color=#a99]%s[/color]" % UiKit.esc(", ".join(PackedStringArray(e.tags))))
		if intent != "":
			lines.append("[color=#ffa04d]в свой ход: %s[/color]" % UiKit.esc(intent.to_lower()))
	var st := PackedStringArray()
	for s in e.status_list():
		st.append("%s (%d)" % [Balance.status_name(s), int(e.statuses[s])])
	if st.size() > 0:
		lines.append("[color=#9cc8ff]%s[/color]" % ", ".join(st))
	return "\n".join(lines)


static func surface_tip(type: String, turns: int) -> String:
	return "[color=%s][b]%s[/b][/color]  [color=#888]ещё %d х.[/color]\n[color=#d8ccb4]%s[/color]" % [
		{"oil": "#c9a05a", "slime": "#b48ad8"}.get(type, Balance.SURFACE_COLORS.get(type, "#ffffff")), Balance.surface_name(type).capitalize(), turns, SURFACE_HINTS.get(type, "")]


func add_log(bb: String) -> void:
	if bb == "":
		return
	log_text.append_text(bb + "\n")


## Кнопка голоса: idle / rec (идёт запись) / busy (распознаётся).
func set_mic_state(st: String) -> void:
	match st:
		"rec":
			mic_btn.text = "Стоп"
			mic_btn.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4))
		"busy":
			mic_btn.text = "Слушаю…"
			mic_btn.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
		_:
			mic_btn.text = "Голос"
			mic_btn.remove_theme_color_override("font_color")


func set_input_enabled(on: bool) -> void:
	input.editable = on
	cast_btn.disabled = not on
	pass_btn.disabled = not on
	if on:
		input.grab_focus()


## Анимация плетения рун, пока ИИ думает.
func start_weaving() -> void:
	_weaving = true
	weave.visible = true
	while _weaving:
		var s := ""
		for i in 9:
			s += RUNES[randi() % RUNES.length()] + " "
		weave.text = s.strip_edges()
		weave.modulate.a = 0.6 + 0.4 * randf()
		await get_tree().create_timer(0.09).timeout
	weave.visible = false


## Крупное имя заклинания, которое придумал ИИ; редкие находки получают пометку.
func show_splash(title: String, school: String, creativity: int, legend: bool = false) -> void:
	var col := Color(Balance.SCHOOL_COLORS.get(school, "#ffb85a"))
	if legend:
		creativity = 3
		Audio.play("legend", -2.0)
	if creativity >= 2:
		Audio.play("splash_%d" % mini(creativity, 3), -4.0)
	splash_title.text = "«%s»" % title
	splash_title.add_theme_color_override("font_color", col.lerp(Color(1, 1, 1), 0.35))
	splash_sub.text = ["", "", "Мастер доволен: образ живой", "Редкая находка: кубик с преимуществом"][clampi(creativity, 0, 3)]
	if legend:
		splash_sub.text = "Легендарное заклинание — только на двадцати"
	for l in [splash_title, splash_sub]:
		(l as Label).visible = (l == splash_title) or splash_sub.text != ""
		(l as Label).modulate.a = 0.0
	splash_title.pivot_offset = Vector2(500, 36)
	splash_title.scale = Vector2(1.35, 1.35)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(splash_title, "modulate:a", 1.0, 0.25)
	tw.tween_property(splash_title, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(splash_sub, "modulate:a", 1.0, 0.4).set_delay(0.25)
	var out := create_tween()
	out.tween_interval(2.4)
	out.tween_property(splash_title, "modulate:a", 0.0, 0.5)
	out.parallel().tween_property(splash_sub, "modulate:a", 0.0, 0.5)
	out.tween_callback(func(): splash_title.visible = false; splash_sub.visible = false)


func stop_weaving() -> void:
	_weaving = false


func show_end(win: bool, text: String) -> void:
	end_title.text = "Комната пройдена" if win else "Ученик пал"
	end_title.add_theme_color_override("font_color", Color(1, 0.84, 0.4) if win else Color(1, 0.4, 0.35))
	end_text.text = text
	end_overlay.visible = true
	end_overlay.modulate.a = 0
	create_tween().tween_property(end_overlay, "modulate:a", 1.0, 0.5)


func hide_end() -> void:
	end_overlay.visible = false


# ---------------------------------------------------------------- ввод

func _on_submit(text: String) -> void:
	var t := text.strip_edges()
	if t == "" or not input.editable:
		return
	Audio.play("ui_cast")
	cast_requested.emit(t)


## Эхо рун: распознанная стихия цветом, тлеющее слово красным.
func _on_text_changed(text: String) -> void:
	Audio.play("ui_quill", -12.0, randf_range(0.9, 1.15))
	echo.text = echo_bbcode(text, _burn_ref)
	echo.visible = text.strip_edges() != ""


var _burn_ref: WordBurn = null


func set_burn_ref(b: WordBurn) -> void:
	_burn_ref = b


static func echo_bbcode(text: String, burn: WordBurn) -> String:
	var schools: Dictionary = Content.lexicon.get("schools", {})
	var out := PackedStringArray()
	for raw in text.split(" ", false):
		var w := RulesUtil.norm_word(raw)
		var core := ""
		for t in RulesUtil.tokenize(w):
			core = t
			break
		var col := ""
		if core != "" and burn != null and burn.is_burning(core):
			col = "#ff4a3a"
		elif core != "":
			for sk in schools.keys():
				for r in schools[sk].get("roots", []):
					if core.begins_with(RulesUtil.norm_word(str(r))):
						col = Balance.SCHOOL_COLORS.get(sk, "")
						break
				if col != "":
					break
		var esc := UiKit.esc(raw)
		out.append("[color=%s]%s[/color]" % [col, esc] if col != "" else "[color=#d8ccb4]%s[/color]" % esc)
	return " ".join(out)


# ---------------------------------------------------------------- журнал событий

static func event_text(ev: Dictionary, board: BoardState) -> String:
	var n := func(id) -> String:
		var e := board.get_entity(str(id))
		return e.name if e != null else str(id)
	match str(ev.get("type", "")):
		"melee":
			var how: String = {"kick": "пинает", "punch": "бьёт кулаком", "staff": "бьёт посохом", "combo": "бьёт двоечкой"}.get(str(ev.get("mode", "")), "бьёт")
			if str(ev.get("school", "")) != "":
				how += " (" + Balance.school_name(str(ev["school"])) + ")"
			return "%s %s %s" % [UiKit.esc(n.call(ev.get("source", ""))), how, UiKit.esc(n.call(ev.get("target", "")))]
		"clone_cast":
			return "[color=#c8a0ff]%s колдует вместе с учеником → %s[/color]" % [UiKit.esc(n.call(ev.get("source", ""))), UiKit.esc(n.call(ev.get("target", "")))]
		"order":
			var mv: String = {"attack": "атаковать %s" % n.call(ev.get("at", "")), "guard": "прикрывать ученика", "move": "идти на %s" % str(ev.get("at", ""))}.get(str(ev.get("mode", "")), "")
			return "[color=#9be59b]%s: приказ — %s[/color]" % [UiKit.esc(n.call(ev.get("target", ""))), UiKit.esc(mv)]
		"roll":
			var oc := str(ev["outcome"])
			var rolls: Array = ev.get("rolls", [])
			var rtxt := "d20: %d" % int(ev["natural"])
			if rolls.size() > 1:
				rtxt = "d20 ×2: %d и %d" % [int(rolls[0]), int(rolls[1])]
			return "[color=%s]%s + %d = %d против %d — %s[/color]" % [Balance.OUTCOME_COLORS[oc], rtxt, Balance.ROLL_BONUS, int(ev["total"]), int(ev["dc"]), Balance.OUTCOME_NAMES[oc]]
		"pay":
			var why: String = {"fail": "Провал, сгорела половина цены: ", "fumble": "Дикая магия, цена: "}.get(str(ev.get("outcome", "")), "")
			var s := "[color=#8fb8ff]%s−%d маны[/color]" % [why, int(ev["mana"])]
			if int(ev["hp"]) > 0:
				s += " [color=#ff6060]и %d здоровья кровью (маны не хватило)[/color]" % int(ev["hp"])
			return s
		"wild":
			var w := "[color=#ff6060]Дикая магия: −%d здоровья[/color]" % int(ev.get("hp", 0))
			var sts: Array = ev.get("statuses", [])
			for st in sts:
				w += "[color=#ff9a8a], %s[/color]" % Balance.status_name(str(st))
			return w
		"cry":
			return ""
		"mana":
			return "[color=#8fb8ff]+%d маны[/color]" % int(ev["amount"])
		"damage":
			var notes: Array = ev.get("notes", [])
			var extra := (" [color=#aaa](%s)[/color]" % ", ".join(PackedStringArray(notes))) if notes.size() > 0 else ""
			var ab := (" [color=#8fb8ff]щит −%d[/color]" % int(ev["absorbed"])) if int(ev.get("absorbed", 0)) > 0 else ""
			if int(ev["amount"]) == 0 and ab != "":
				return "%s: [color=#8fb8ff]щит поглотил %d[/color]%s" % [n.call(ev["target"]), int(ev["absorbed"]), extra]
			return "%s: [color=#ff7060]−%d[/color]%s%s" % [n.call(ev["target"]), int(ev["amount"]), ab, extra]
		"death":
			return "[color=#ff5050]%s повержен[/color]" % n.call(ev["target"])
		"remove":
			return "[color=#888]%s убран со стола[/color]" % n.call(ev["target"])
		"heal":
			return "%s: [color=#7be07b]+%d здоровья[/color]" % [n.call(ev["target"]), int(ev["amount"])]
		"ward":
			return "%s: [color=#8fb8ff]щит +%d[/color]" % [n.call(ev["target"]), int(ev["amount"])]
		"status_add":
			return "%s: %s (%d)" % [n.call(ev["target"]), Balance.status_name(str(ev["status"])), int(ev["turns"])]
		"status_remove":
			var why: String = {"expired": "прошло", "freeze": "замёрз", "shatter": "лёд раскололся", "ignite": "вспыхнуло",
				"thaw": "оттаял", "doused": "потушен", "steam": "высох паром", "wake": "проснулся"}.get(str(ev.get("reason", "")), "снято")
			return "[color=#888]%s: %s — %s[/color]" % [n.call(ev["target"]), Balance.status_name(str(ev["status"])), why]
		"move":
			var path: Array = ev.get("path", [])
			if path.is_empty():
				return ""
			var k: String = {"push": "отброшен на", "teleport": "перенесён на"}.get(str(ev.get("kind", "")), "идёт на")
			return "[color=#aaa]%s %s %s[/color]" % [n.call(ev["target"]), k, RulesUtil.cell_to_str(path[path.size() - 1])]
		"surface_add":
			var scol: String = "#b48ad8" if str(ev["surface"]) == "slime" else Balance.SURFACE_COLORS.get(str(ev["surface"]), "#fff")  # чёрная слизь на тёмном журнале — светлее
			return "[color=%s]%s: %s[/color]" % [scol, RulesUtil.cell_to_str(ev["cell"]), Balance.surface_name(str(ev["surface"]))]
		"surface_remove":
			return "[color=#888]%s: %s исчез[/color]" % [RulesUtil.cell_to_str(ev["cell"]), Balance.surface_name(str(ev["surface"]))]
		"reaction":
			return "[color=#ffd27a]%s[/color]" % UiKit.esc(str(ev["text"]))
		"prop_use":
			return "[color=#e0b070]%s[/color]" % UiKit.esc(str(ev["text"]))
		"attack":
			return "%s бьёт %s" % [n.call(ev["source"]), n.call(ev["target"])]
		"shoot":
			return "%s стреляет в %s" % [n.call(ev["source"]), n.call(ev["target"])]
		"immune":
			return "[color=#bbb]%s: «%s» не действует[/color]" % [n.call(ev["target"]), Balance.status_name(str(ev.get("status", "")))]
		"miss":
			return "[color=#aaa]%s промахивается[/color]" % n.call(ev["source"])
		"skip":
			return "[color=#9cc8ff]%s пропускает ход (%s)[/color]" % [n.call(ev["target"]), Balance.status_name(str(ev.get("status", "")))]
		"flee":
			return "[color=#ffd27a]%s сбегает со стола![/color]" % n.call(ev["target"])
		"spawn":
			var kinds: Dictionary = {"ally": "приходит на помощь", "wall": "вырастает из пола", "object": "появляется из воздуха"}
			return "[color=#7be07b]%s %s[/color]" % [UiKit.esc(str(ev.get("name", "?"))), kinds.get(str(ev.get("kind", "ally")), "появляется")]
		"link":
			return "[color=#c9a8ff]%s связывает души: урон по нему теперь делится[/color]" % n.call(ev["source"])
		"link_break":
			return "[color=#c9a8ff]связь оборвана: %s уязвим[/color]" % n.call(ev["target"])
		"link_absorb":
			var cnt := (ev.get("targets", []) as Array).size()
			if cnt > 0:
				return "[color=#c9a8ff]%s: урон %d ушёл по связи — по %d каждому из %d связанных[/color]" % [n.call(ev["target"]), int(ev.get("amount", 0)), int(ev.get("share", 0)), cnt]
			return "[color=#c9a8ff]%s: урон ушёл по связи[/color]" % n.call(ev["target"])
		"alert":
			return "[color=#ff9a5a]! %s замечает тебя[/color]" % n.call(ev["target"])
		"boss_intro":
			return "[color=#ffb85a]Появляется %s![/color]" % UiKit.esc(str(ev.get("name", "босс")))
		"tpose":
			return ""
		"hand":
			return "[color=#8fb8ff]Невидимая рука хватает %s[/color]" % n.call(ev["target"])
		"storm":
			return "[color=#9cc8ff]над клеткой %s собирается туча[/color]" % RulesUtil.cell_to_str(ev.get("cell", Vector2i.ZERO)) if str(ev.get("phase", "")) == "arrive" else ""
		"conjure":
			return "[color=#ffd27a]из воздуха: %s ×%d летит в %s[/color]" % [UiKit.esc(str(ev.get("name", "?"))), int(ev.get("count", 1)), RulesUtil.cell_to_str(ev.get("cell", Vector2i.ZERO))]
		"hurl":
			return "[color=#c9a8ff]%s летит на %s[/color]" % [UiKit.esc(str(ev.get("name", "?"))), RulesUtil.cell_to_str(ev.get("to", Vector2i.ZERO))]
		"say":
			if not board.seen_by_player(board.get_entity(str(ev["target"]))):
				return ""   # невидимые враги молчат и в журнале
			return "[color=#e6d9b0]%s: «%s»[/color]" % [n.call(ev["target"]), UiKit.esc(str(ev.get("text", "")))]
	return ""


## Предел вложенной маны (BoardState.boost_cap) и дальность заклинаний — обновляются вместе с полосой маны.
var boost_cap := Balance.MANA_BOOST_MAX
static var spell_range := Balance.SPELL_RANGE


## Вложенная мана: 0..boost_cap; надпись над кнопками.
func set_boost(v: int) -> void:
	mana_boost = clampi(v, 0, boost_cap)
	if boost_lbl != null:
		boost_lbl.text = "мана +%d" % mana_boost if mana_boost > 0 else "мана +0"

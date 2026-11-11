class_name Hud
extends CanvasLayer
## Интерфейс поверх стола. На экране всегда три вещи: доска, строка ввода и слова Мастера.

signal cast_requested(text: String)

const RUNES := "ᚠᚢᚦᚨᚱᚲᚷᚹᚺᚾᛁᛃᛇᛈᛉᛊᛏᛒᛖᛗᛚᛜᛞᛟ"

var root := Control.new()
var input: LineEdit
var cast_btn: Button
var echo: RichTextLabel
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
var settings: SettingsPanel
var weave: Label
var end_overlay: Control
var end_title: Label
var end_text: Label
var hint: Label
var _weaving := false
var _master_tw: Tween


func _ready() -> void:
	layer = 1
	root.theme = UiKit.make_theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build_player_panel()
	_build_burn_panel()
	_build_log_panel()
	_build_bottom()
	_build_overlays()


# ---------------------------------------------------------------- построение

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
	var p := _anchored_panel(0, 0, 0, 0, [24, 24, 404, 24])
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	v.add_child(UiKit.label("Ученик словоплёта", 24, UiKit.ACCENT))
	hp_bar = UiKit.bar(Color(0.72, 0.16, 0.14), Balance.PLAYER_HP)
	hp_label = _bar_label(hp_bar)
	v.add_child(hp_bar)
	mana_bar = UiKit.bar(Color(0.22, 0.38, 0.85), Balance.PLAYER_MANA)
	mana_label = _bar_label(mana_bar)
	v.add_child(mana_bar)
	status_label = UiKit.rich(18)
	v.add_child(status_label)


func _bar_label(b: ProgressBar) -> Label:
	var l := UiKit.label("", 16, Color(1, 1, 1))
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 4)
	b.add_child(l)
	return l


func _build_burn_panel() -> void:
	var p := _anchored_panel(0, 0, 0, 0, [24, 210, 324, 210])
	var v := VBoxContainer.new()
	p.add_child(v)
	v.add_child(UiKit.label("Тлеющие слова", 22, Color(1.0, 0.55, 0.35)))
	v.add_child(UiKit.label("повтор — сложнее, новое слово — легче", 15, UiKit.DIM))
	burn_text = UiKit.rich(20)
	burn_text.custom_minimum_size = Vector2(260, 0)
	v.add_child(burn_text)


func _build_log_panel() -> void:
	ai_label = UiKit.rich(18)
	ai_label.anchor_left = 1
	ai_label.anchor_right = 1
	ai_label.offset_left = -460
	ai_label.offset_right = -24
	ai_label.offset_top = 22
	ai_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(ai_label)
	var p := _anchored_panel(1, 0, 1, 0, [-460, 62, -24, 470])
	var v := VBoxContainer.new()
	p.add_child(v)
	v.add_child(UiKit.label("Журнал", 22, UiKit.ACCENT))
	log_text = RichTextLabel.new()
	log_text.bbcode_enabled = true
	log_text.scroll_following = true
	log_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_text.add_theme_font_size_override("normal_font_size", 17)
	log_text.add_theme_font_size_override("bold_font_size", 17)
	v.add_child(log_text)


func _build_bottom() -> void:
	var box := VBoxContainer.new()
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.anchor_top = 1
	box.anchor_bottom = 1
	box.offset_left = -520
	box.offset_right = 520
	box.offset_top = -300
	box.offset_bottom = -18
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.alignment = BoxContainer.ALIGNMENT_END
	box.add_theme_constant_override("separation", 8)
	root.add_child(box)
	var mp := PanelContainer.new()
	var mst := UiKit.panel_style(Color(0.06, 0.045, 0.04, 0.9), UiKit.EDGE, 8)
	mp.add_theme_stylebox_override("panel", mst)
	box.add_child(mp)
	var mv := VBoxContainer.new()
	mp.add_child(mv)
	mv.add_child(UiKit.label("Мастер", 18, UiKit.DIM))
	master_text = UiKit.rich(23)
	master_text.custom_minimum_size = Vector2(0, 84)
	mv.add_child(master_text)
	echo = UiKit.rich(24)
	echo.custom_minimum_size = Vector2(0, 34)
	echo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(echo)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	input = LineEdit.new()
	input.placeholder_text = "Сплети заклинание своими словами: «заморозь лужу под огром»…"
	input.custom_minimum_size = Vector2(0, 56)
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.add_theme_font_size_override("font_size", 24)
	input.max_length = SpellPrompt.MAX_SPELL_LEN
	input.text_submitted.connect(_on_submit)
	input.text_changed.connect(_on_text_changed)
	row.add_child(input)
	cast_btn = Button.new()
	cast_btn.text = "Сплести"
	cast_btn.custom_minimum_size = Vector2(160, 56)
	cast_btn.add_theme_font_size_override("font_size", 24)
	cast_btn.pressed.connect(func(): _on_submit(input.text))
	row.add_child(cast_btn)
	hint = UiKit.label("Enter — сплести · клетки A1–G5 · F1 — настройки ИИ · F11 — полный экран", 16, UiKit.DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)


func _build_overlays() -> void:
	card = SpellCard.new()
	card.anchor_left = 1
	card.anchor_right = 1
	card.offset_left = -460
	card.offset_right = -24
	card.offset_top = 490
	root.add_child(card)

	weave = UiKit.label("", 46, UiKit.ACCENT)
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
	end_title = UiKit.label("", 72, UiKit.ACCENT)
	end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(end_title)
	end_text = UiKit.label("", 26)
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


# ---------------------------------------------------------------- обновление

func update_player(board: BoardState) -> void:
	var pl := board.player()
	hp_bar.max_value = pl.max_hp
	hp_bar.value = pl.hp
	hp_label.text = "Здоровье %d / %d%s" % [pl.hp, pl.max_hp, ("   щит %d" % pl.ward) if pl.ward > 0 else ""]
	mana_bar.max_value = board.max_mana
	mana_bar.value = board.mana
	mana_label.text = "Мана %d / %d   (+%d в начале хода)" % [board.mana, board.max_mana, Balance.MANA_REGEN]
	var parts := PackedStringArray()
	for s in pl.status_list():
		var pen := int(Balance.PLAYER_STATUS_DC.get(s, 0))
		parts.append("%s %d%s" % [Balance.status_name(s), int(pl.statuses[s]), (" (+%d к сложности)" % pen) if pen > 0 else ""])
	status_label.text = "[color=#9cc8ff]" + (", ".join(parts) if parts.size() > 0 else "[color=#777]без статусов[/color]") + "[/color]"


func update_burn(burn: WordBurn) -> void:
	var lines := PackedStringArray()
	for b in burn.list():
		var t := int(b["turns"])
		lines.append("[color=#ff7050]%s[/color]  %s" % [UiKit.esc(str(b["word"])), "•".repeat(t)])
	burn_text.text = "\n".join(lines) if lines.size() > 0 else "[color=#777]пока ни одного[/color]"


func set_ai_indicator(source: String, detail: String, ms: int, error: String = "") -> void:
	var col: String = {"cloud": "#7be07b", "server": "#8fb8ff", "offline": "#e0c070"}.get(source, "#cccccc")
	var name: String = {"cloud": "облако", "server": "сервер", "offline": "офлайн"}.get(source, source)
	var t := "ИИ: [color=%s]● %s[/color] · %s · %d мс" % [col, name, UiKit.esc(detail), ms]
	if error != "":
		t += "\n[color=#a77][font_size=14]%s[/font_size][/color]" % UiKit.esc(RulesUtil.clip(error, 90))
	ai_label.text = t


func set_ai_idle() -> void:
	var state := AiService.cloud_state()
	var col := "#7be07b" if state == "готово" else "#e0c070"
	ai_label.text = "ИИ: облако [color=%s]%s[/color] · офлайн готов" % [col, state]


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


func add_log(bb: String) -> void:
	if bb == "":
		return
	log_text.append_text(bb + "\n")


func set_input_enabled(on: bool) -> void:
	input.editable = on
	cast_btn.disabled = not on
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
		"roll":
			var oc := str(ev["outcome"])
			var rolls: Array = ev.get("rolls", [])
			var rtxt := "d20: %d" % int(ev["natural"])
			if rolls.size() > 1:
				rtxt = "d20 ×2: %d и %d" % [int(rolls[0]), int(rolls[1])]
			return "[color=%s]%s + %d = %d против %d — %s[/color]" % [Balance.OUTCOME_COLORS[oc], rtxt, Balance.ROLL_BONUS, int(ev["total"]), int(ev["dc"]), Balance.OUTCOME_NAMES[oc]]
		"pay":
			var s := "[color=#8fb8ff]−%d маны[/color]" % int(ev["mana"])
			if int(ev["hp"]) > 0:
				s += " [color=#ff6060]и %d здоровья кровью[/color]" % int(ev["hp"])
			return s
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
			return "[color=%s]%s: %s[/color]" % [Balance.SURFACE_COLORS.get(str(ev["surface"]), "#fff"), RulesUtil.cell_to_str(ev["cell"]), Balance.surface_name(str(ev["surface"]))]
		"surface_remove":
			return "[color=#888]%s: %s исчез[/color]" % [RulesUtil.cell_to_str(ev["cell"]), Balance.surface_name(str(ev["surface"]))]
		"reaction":
			return "[color=#ffd27a]✦ %s[/color]" % UiKit.esc(str(ev["text"]))
		"prop_use":
			return "[color=#e0b070]%s[/color]" % UiKit.esc(str(ev["text"]))
		"attack":
			return "%s бьёт %s" % [n.call(ev["source"]), n.call(ev["target"])]
		"shoot":
			return "%s стреляет в %s" % [n.call(ev["source"]), n.call(ev["target"])]
		"miss":
			return "[color=#aaa]%s промахивается[/color]" % n.call(ev["source"])
		"skip":
			return "[color=#9cc8ff]%s пропускает ход (%s)[/color]" % [n.call(ev["target"]), Balance.status_name(str(ev.get("status", "")))]
		"flee":
			return "[color=#ffd27a]%s сбегает со стола![/color]" % n.call(ev["target"])
	return ""

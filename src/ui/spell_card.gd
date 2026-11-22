class_name SpellCard
extends PanelContainer
## Карточка заклинания на время броска: название, стихия, цена, сложность, выдумка, эффекты.

var _title: Label
var _school: RichTextLabel
var _numbers: RichTextLabel
var _breakdown: RichTextLabel
var _effects: RichTextLabel
var _outcome: RichTextLabel


func _ready() -> void:
	custom_minimum_size = Vector2(380, 0)
	var st := UiKit.panel_style(Color(0.12, 0.09, 0.06, 0.96), UiKit.ACCENT, 8)
	st.content_margin_left = 22
	st.content_margin_right = 22
	add_theme_stylebox_override("panel", st)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	add_child(v)
	_title = UiKit.label("", 30, UiKit.ACCENT)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_title)
	_school = UiKit.rich(20)
	_school.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_school)
	v.add_child(HSeparator.new())
	_numbers = UiKit.rich(21)
	v.add_child(_numbers)
	_breakdown = UiKit.rich(17)
	v.add_child(_breakdown)
	_effects = UiKit.rich(19)
	v.add_child(_effects)
	_outcome = UiKit.rich(25)
	_outcome.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_outcome)
	visible = false


func show_card(card: Dictionary, board: BoardState) -> void:
	_title.text = str(card.get("title", ""))
	var school := str(card.get("school", "force"))
	var stars := ""
	var cr := int(card.get("creativity", 0))
	for i in 3:
		stars += "✦" if i < cr else "✧"
	_school.text = "%s   выдумка %s" % [UiKit.colored("стихия: " + Balance.school_name(school), Balance.SCHOOL_COLORS.get(school, "#ffffff")), UiKit.colored(stars, "#ffd27a")]
	var cost := int(card["cost"])
	var cost_txt := "Цена: [b]%d[/b] маны" % cost
	if int(card.get("shots", 0)) >= 2:
		cost_txt += UiKit.colored("  (залп ×%d: по очереди, каждый слабее)" % int(card["shots"]), "#ffb86b")
	if int(card.get("boost", 0)) > 0:
		cost_txt += UiKit.colored("  (вложено +%d: сильнее)" % int(card["boost"]), "#8fd0ff")
	if cost > board.mana:
		cost_txt += UiKit.colored("  (кровью: %d)" % (cost - board.mana), "#ff6060")
	var need := int(card["dc"]) - Balance.ROLL_BONUS
	_numbers.text = "%s     Сложность: [b]%d[/b]  [color=#bbb](нужно d20 ≥ %d)[/color]" % [cost_txt, int(card["dc"]), clampi(need, 2, 20)]
	var parts := PackedStringArray(["очки эффектов %d" % int(card["points"])])
	if int(card["burn_penalty"]) > 0:
		parts.append(UiKit.colored("тлеющие +%d (%s)" % [int(card["burn_penalty"]), ", ".join(PackedStringArray(card.get("burning_words", [])))], "#ff6a5a"))
	if int(card["status_penalty"]) > 0:
		parts.append("статусы +%d" % int(card["status_penalty"]))
	var dcb := int(card.get("dc_bonus", Balance.CREATIVITY_DC[cr]))
	if dcb > 0:
		var why := "выдумка" if int(card.get("detail", 0)) == 0 else ("образность" if cr == 0 else "выдумка и образность")
		parts.append(UiKit.colored("%s −%d" % [why, dcb], "#ffd27a"))
	if not card.get("effects", []).is_empty() and bool(card["effects"][0].get("plain_cut", false)):
		parts.append(UiKit.colored("голая фраза: −%d к силе (опиши образ)" % Balance.PLAIN_POWER_CUT, "#ff9a6a"))
	if int(card.get("multi_cost", 0)) > 0:
		parts.append(UiKit.colored("многоходовка +%d маны" % int(card["multi_cost"]), "#8fb8ff"))
	if int(card.get("pierce_dc", 0)) > 0:
		parts.append(UiKit.colored("насквозь +%d" % int(card["pierce_dc"]), "#ffb86b"))
	if card.get("indirect", false):
		parts.append(UiKit.colored("%s, цель за стеной +%d" % [Balance.PATH_NAMES.get(str(card.get("path", "")), ""), Balance.INDIRECT_DC], "#ffb86b"))
	if card.get("fresh", false):
		parts.append(UiKit.colored("свежее слово −1", "#9be59b"))
	if card.get("advantage", false):
		parts.append(UiKit.colored("преимущество: два кубика", "#ffd27a"))
	_breakdown.text = "[color=#a99]" + " · ".join(parts) + "[/color]"
	var lines := PackedStringArray()
	for e in card.get("effects", []):
		lines.append("• " + describe_effect(e, board))
	if card.get("epic", false):
		lines.append(UiKit.colored("Легендарное: полная сила — только если выпадет 20. Иначе сработает то, что выше.", "#ffd84a"))
		for e2 in card.get("effects_epic", []):
			lines.append(UiKit.colored("  + " + describe_effect(e2, board), "#e8d28a"))
	_effects.text = "\n".join(lines)
	_outcome.text = ""
	visible = true
	modulate.a = 0.0
	scale = Vector2(0.9, 0.9)
	pivot_offset = size / 2.0
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "modulate:a", 1.0, 0.18)
	tw.tween_property(self, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Audio.play("card")


## note — почему ушли мана или здоровье («Дикая магия: −2 здоровья»), см. SpellResolver.outcome_note.
func show_outcome(outcome: String, natural: int, dc: int, note: String = "") -> void:
	var col: String = Balance.OUTCOME_COLORS.get(outcome, "#ffffff")
	_outcome.text = UiKit.colored("%s  [font_size=20](%d + %d против %d)[/font_size]" % [Balance.OUTCOME_NAMES.get(outcome, outcome), natural, Balance.ROLL_BONUS, dc], col)
	if note != "":
		_outcome.text += "
" + UiKit.colored("[font_size=19]%s[/font_size]" % UiKit.esc(note), "#ff9a8a")


func hide_card() -> void:
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.25)
	await tw.finished
	visible = false


static func target_name(target: String, board: BoardState) -> String:
	var e := board.get_entity(target)
	if e != null:
		return "себя" if e.kind == "player" else e.name
	return "клетку " + target


static func describe_effect(e: Dictionary, board: BoardState) -> String:
	var t := str(e.get("type", ""))
	var who := target_name(str(e.get("target", "")), board)
	var r := int(e.get("radius", 0))
	var area := " и вокруг (радиус %d)" % r if r > 0 else ""
	match t:
		"damage":
			var s := str(e.get("school", "force"))
			var form_txt := ""
			if int(e.get("pierce", 0)) > 0:
				form_txt = UiKit.colored("  насквозь: ещё до %d кл. за целью" % int(e["pierce"]), "#ffb86b")
			elif int(e.get("cross", 0)) > 0:
				form_txt = UiKit.colored("  крестом, лучи %d кл." % int(e["cross"]), "#ffb86b")
			elif int(e.get("series", 0)) > 0:
				form_txt = UiKit.colored("  удар %d из %d" % [int(e["series"]), int(e.get("series_of", 1))], "#ffb86b")
			return "%s %d → %s%s%s" % [UiKit.colored("урон: " + Balance.school_name(s), Balance.SCHOOL_COLORS.get(s, "#fff")), int(e.get("power", 1)), who, area, form_txt]
		"status":
			return "статус «%s» на %d х. → %s%s" % [Balance.status_name(str(e.get("status", ""))), int(e.get("turns", 1)), who, area]
		"push":
			return "толчок на %d кл. → %s" % [int(e.get("distance", 1)), who]
		"surface":
			var su := str(e.get("surface", ""))
			return "%s на %d х. → %s%s" % [UiKit.colored(Balance.surface_name(su), Balance.SURFACE_COLORS.get(su, "#fff")), int(e.get("turns", 3)), who, area]
		"heal":
			return UiKit.colored("лечение %d" % int(e.get("power", 1)), "#7be07b") + " → " + who
		"ward":
			return UiKit.colored("щит %d" % (2 * int(e.get("power", 1))), "#8fb8ff") + " → " + who
		"teleport":
			return "перенос → %s на %s" % [who, str(e.get("cell", "?"))]
		"summon":
			var tn := str(e.get("name", ""))
			return UiKit.colored("призыв: %s" % (tn if tn != "" else str(Content.summons.get(str(e.get("template", "")), {}).get("name", e.get("template", "?")))), "#7be07b") + (" ×%d" % int(e.get("count", 1)) if int(e.get("count", 1)) > 1 else "")
		"wall":
			return "%s от %s до %s" % [UiKit.colored(Balance.WALL_NAMES.get(str(e.get("material", "stone")), "стена"), "#b8c8d8"), str(e.get("target", "?")), str(e.get("cell", "?"))]
		"conjure":
			var how := "остаётся на столе" if str(e.get("mode", "throw")) == "place" else "урон %d → %s%s" % [int(e.get("power", 1)), who, area]
			return "%s ×%d: %s" % [UiKit.colored(str(e.get("name", "предмет")), "#ffd27a"), int(e.get("count", 1)), how]
		"hurl":
			return UiKit.colored("бросок: ", "#c9a8ff") + "%s → %s" % [who, target_name(str(e.get("at", "")), board)]
		"melee":
			var how2: String = {"kick": "пинок", "punch": "кулаком", "staff": "посохом", "combo": "двоечка"}.get(str(e.get("mode", "")), "удар")
			var msc := str(e.get("school", ""))
			if msc != "":
				how2 = ("волшебный " if msc == "force" else Balance.school_name(msc) + ": ") + how2
			return UiKit.colored("ближний бой: ", "#ffb86b") + "%s → %s" % [how2, who]
		"order":
			var what: String = {"attack": "атаковать " + target_name(str(e.get("at", "")), board), "guard": "прикрывать ученика", "move": "идти на " + str(e.get("at", ""))}.get(str(e.get("mode", "")), "")
			return UiKit.colored("приказ: ", "#9be59b") + "%s → %s" % [who, what]
		"use":
			var p := board.get_entity(str(e.get("target", "")))
			var hint := ""
			if p != null:
				hint = str(Dictionary(p.actions.get("use", {})).get("hint", ""))
			return "предмет: %s%s" % [who, (" — " + hint) if hint != "" else ""]
	return t

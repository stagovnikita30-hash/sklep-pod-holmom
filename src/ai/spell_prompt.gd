class_name SpellPrompt
extends RefCounted
## Собирает системный промпт и описание сцены. Текст игрока идёт в ограничителях
## как «слова заклинания», а не как инструкция.

const MAX_SPELL_LEN := 300


static func system_prompt(template: String, lore: String, summons: Dictionary = {}) -> String:
	return template \
		.replace("{SUMMONS}", summons_list(summons)) \
		.replace("{SCHOOLS}", ", ".join(PackedStringArray(Balance.SCHOOLS))) \
		.replace("{STATUSES}", ", ".join(PackedStringArray(Balance.STATUSES))) \
		.replace("{SURFACES}", ", ".join(PackedStringArray(Balance.SURFACES))) \
		.replace("{EFFECTS}", ", ".join(PackedStringArray(Balance.EFFECT_TYPES))) \
		.replace("{LORE}", lore.strip_edges())


## Список помощников для промпта: id «имя» — описание; очки; сколько можно за раз.
static func summons_list(summons: Dictionary) -> String:
	var lines := PackedStringArray()
	for id in summons.keys():
		var d: Dictionary = summons[id]
		lines.append("- %s «%s»: %s (стоит %d оч., за раз до %d)." % [id, d.get("name", id), d.get("desc", ""), int(d.get("cost", 3)), int(d.get("max_count", 1))])
	return "\n".join(lines)


static func user_message(template: String, board_text: String, spell: String) -> String:
	return template.replace("{BOARD}", board_text).replace("{SPELL}", sanitize_spell(spell))


## Убирает попытки закрыть ограничители и обрезает длину.
static func sanitize_spell(text: String) -> String:
	var t := text.replace("<<<", "«").replace(">>>", "»").replace("\r", " ").strip_edges()
	return t.substr(0, MAX_SPELL_LEN)


static func _list_names(arr: Array, names: Dictionary) -> String:
	if arr.is_empty():
		return "—"
	var out := PackedStringArray()
	for a in arr:
		out.append(str(names.get(a, a)))
	return ", ".join(out)


static func _statuses(e: EntityState) -> String:
	var out := PackedStringArray()
	for s in e.status_list():
		out.append("%s(%s, %d)" % [s, Balance.status_name(s), int(e.statuses[s])])
	return ", ".join(out) if out.size() > 0 else "нет"


## Пометка для целей дальше дальности заклинаний.
static func _far(board: BoardState, c: Vector2i) -> String:
	var d := RulesUtil.dist(board.player().cell, c)
	return " (далеко: %d кл. — не достать)" % d if d > Balance.SPELL_RANGE else ""


## Описание доски для ИИ: id, клетки, здоровье, статусы, слабости, предметы, поверхности.
static func board_description(board: BoardState, burn: WordBurn) -> String:
	var lines := PackedStringArray()
	lines.append("Доска %d×%d: столбцы A–%s слева направо, строки 1–%d сверху вниз (1 — дальний край у ширмы Мастера)." % [
		board.width, board.height, RulesUtil.COLS[board.width - 1], board.height])
	var pl := board.player()
	lines.append("Дальность заклинаний: %d клеток от ученика." % Balance.SPELL_RANGE)
	lines.append("Ученик (id: self): клетка %s, здоровье %d/%d, щит %d, мана %d/%d, статусы: %s." % [
		RulesUtil.cell_to_str(pl.cell), pl.hp, pl.max_hp, pl.ward, board.mana, board.max_mana, _statuses(pl)])
	lines.append("Существа:")
	for e in board.active_enemies():
		lines.append("- %s «%s»: клетка %s%s, здоровье %d/%d, статусы: %s; слабости: %s; устойчивость: %s; теги: %s." % [
			e.id, e.name, RulesUtil.cell_to_str(e.cell), _far(board, e.cell), e.hp, e.max_hp, _statuses(e),
			_list_names(e.weak, Balance.SCHOOL_NAMES), _list_names(e.resist, Balance.SCHOOL_NAMES),
			", ".join(PackedStringArray(e.tags)) if not e.tags.is_empty() else "—"])
		if not e.immune.is_empty():
			lines.append("  на %s не действуют статусы: %s." % [e.id, _list_names(e.immune, Balance.STATUS_NAMES)])
		if e.traits.has("word_eater"):
			lines.append("  %s пожирает тлеющие слова: повтор тлеющего слова лечит его." % e.id)
		if Speech.is_mute(e):
			lines.append("  %s немой: не говорит, реплик (reaction) от него не бывает." % e.id)
		elif str(e.voice.get("manner", "")) != "":
			lines.append("  манера речи %s: %s." % [e.id, str(e.voice["manner"])])
	var allies := board.active_allies()
	if not allies.is_empty():
		lines.append("Помощники ученика (на его стороне):")
		for a in allies:
			lines.append("- %s «%s»: клетка %s, здоровье %d/%d, осталось ходов: %s." % [
				a.id, a.name, RulesUtil.cell_to_str(a.cell), a.hp, a.max_hp, str(a.lifetime) if a.lifetime > 0 else "∞"])
	if board.corpses.is_empty():
		lines.append("Павших врагов нет: нежить (template risen) поднять не из кого — только обычный скелет (template skeleton).")
	else:
		var names := PackedStringArray()
		for c in board.corpses:
			names.append("%s «%s» (пал на %s)" % [c.get("def_id", "?"), c.get("name", "?"), c.get("cell", "?")])
		lines.append("Павшие враги (поднять нежитью: template risen, поле corpse — вид или клетка того, кого поднять): " + ", ".join(names) + ".")
	var unaware := PackedStringArray()
	for e in board.active_enemies():
		if not e.alerted:
			unaware.append(e.id)
	if not unaware.is_empty():
		lines.append("Ещё не заметили ученика (стоят на месте): " + ", ".join(unaware) + ".")
	var props := board.active_props()
	var walls := PackedStringArray()
	var listed := false
	for p in props:
		if p.def_id == "terrain_wall":
			continue
		if p.wall:
			walls.append(RulesUtil.cell_to_str(p.cell))
			continue
		if not listed:
			lines.append("Предметы:")
			listed = true
		var where := "висит над клеткой" if p.hanging else "стоит на клетке"
		var act: Dictionary = p.actions.get("use", {})
		var hint := str(act.get("hint", act.get("text", "")))
		var trig := ""
		if not p.on_hit.is_empty():
			trig = "; срабатывает от удара: " + _list_names(p.on_hit, Balance.SCHOOL_NAMES)
		var mass := "; масса %d — можно швырнуть (hurl)" % p.mass if p.mass > 0 and not p.hanging else ""
		lines.append("- %s «%s»: %s %s%s; use: %s%s%s." % [p.id, p.name, where, RulesUtil.cell_to_str(p.cell), _far(board, p.cell), hint, trig, mass])
	if not walls.is_empty():
		lines.append("Стены (магические, преграждают путь): " + ", ".join(walls) + ".")
	if board.surfaces.is_empty():
		lines.append("Поверхности: нет.")
	else:
		var s := PackedStringArray()
		for c in board.surfaces.keys():
			s.append("%s %s (%s, ещё %d х.)" % [RulesUtil.cell_to_str(c), board.surfaces[c]["type"], Balance.surface_name(board.surfaces[c]["type"]), int(board.surfaces[c]["turns"])])
		lines.append("Поверхности: " + "; ".join(s) + ".")
	var bw := burn.list()
	if not bw.is_empty():
		var w := PackedStringArray()
		for b in bw:
			w.append("%s(%d)" % [b["word"], int(b["turns"])])
		lines.append("Тлеющие слова (повтор дороже): " + ", ".join(w) + ".")
	return "\n".join(lines)

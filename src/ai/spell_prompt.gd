class_name SpellPrompt
extends RefCounted
## Собирает системный промпт и описание сцены. Текст игрока идёт в ограничителях
## как «слова заклинания», а не как инструкция.

const MAX_SPELL_LEN := 300


static func system_prompt(template: String, lore: String) -> String:
	return template \
		.replace("{SCHOOLS}", ", ".join(PackedStringArray(Balance.SCHOOLS))) \
		.replace("{STATUSES}", ", ".join(PackedStringArray(Balance.STATUSES))) \
		.replace("{SURFACES}", ", ".join(PackedStringArray(Balance.SURFACES))) \
		.replace("{EFFECTS}", ", ".join(PackedStringArray(Balance.EFFECT_TYPES))) \
		.replace("{LORE}", lore.strip_edges())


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


## Описание доски для ИИ: id, клетки, здоровье, статусы, слабости, предметы, поверхности.
static func board_description(board: BoardState, burn: WordBurn) -> String:
	var lines := PackedStringArray()
	lines.append("Доска %d×%d: столбцы A–%s слева направо, строки 1–%d сверху вниз (1 — дальний край у ширмы Мастера)." % [
		board.width, board.height, RulesUtil.COLS[board.width - 1], board.height])
	var pl := board.player()
	lines.append("Ученик (id: self): клетка %s, здоровье %d/%d, щит %d, мана %d/%d, статусы: %s." % [
		RulesUtil.cell_to_str(pl.cell), pl.hp, pl.max_hp, pl.ward, board.mana, board.max_mana, _statuses(pl)])
	lines.append("Существа:")
	for e in board.active_enemies():
		lines.append("- %s «%s»: клетка %s, здоровье %d/%d, статусы: %s; слабости: %s; устойчивость: %s; теги: %s." % [
			e.id, e.name, RulesUtil.cell_to_str(e.cell), e.hp, e.max_hp, _statuses(e),
			_list_names(e.weak, Balance.SCHOOL_NAMES), _list_names(e.resist, Balance.SCHOOL_NAMES),
			", ".join(PackedStringArray(e.tags)) if not e.tags.is_empty() else "—"])
		if not e.immune.is_empty():
			lines.append("  на %s не действуют статусы: %s." % [e.id, _list_names(e.immune, Balance.STATUS_NAMES)])
		if e.traits.has("word_eater"):
			lines.append("  %s пожирает тлеющие слова: повтор тлеющего слова лечит его." % e.id)
	var props := board.active_props()
	if not props.is_empty():
		lines.append("Предметы:")
		for p in props:
			var where := "висит над клеткой" if p.hanging else "стоит на клетке"
			var act: Dictionary = p.actions.get("use", {})
			var hint := str(act.get("hint", act.get("text", "")))
			var trig := ""
			if not p.on_hit.is_empty():
				trig = "; срабатывает от удара: " + _list_names(p.on_hit, Balance.SCHOOL_NAMES)
			lines.append("- %s «%s»: %s %s; use: %s%s." % [p.id, p.name, where, RulesUtil.cell_to_str(p.cell), hint, trig])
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

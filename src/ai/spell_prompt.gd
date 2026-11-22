class_name SpellPrompt
extends RefCounted
## Собирает системный промпт и описание сцены. Текст игрока идёт в ограничителях
## как «слова заклинания», а не как инструкция.

const MAX_SPELL_LEN := 300


## tags — какие необязательные части промпта нужны (строки с префиксом «@метка »); null — все (старое поведение).
static func system_prompt(template: String, lore: String, summons: Dictionary = {}, tags = null) -> String:
	return filter_tags(template, tags) \
		.replace("{SUMMONS}", summons_list(summons)) \
		.replace("{SCHOOLS}", ", ".join(PackedStringArray(Balance.SCHOOLS))) \
		.replace("{STATUSES}", ", ".join(PackedStringArray(Balance.STATUSES))) \
		.replace("{SURFACES}", ", ".join(PackedStringArray(Balance.SURFACES))) \
		.replace("{EFFECTS}", ", ".join(PackedStringArray(Balance.EFFECT_TYPES))) \
		.replace("{LORE}", lore.strip_edges())


## Оставляет строки «@метка текст», только если метка нужна; префикс убирается. tags == null — все строки.
static func filter_tags(template: String, tags) -> String:
	var out := PackedStringArray()
	for line in template.split("\n"):
		if line.begins_with("@"):
			var sp := line.find(" ")
			var tag := line.substr(1, sp - 1)
			if tags != null and not (tags as Array).has(tag):
				continue
			line = line.substr(sp + 1)
		out.append(line)
	return "\n".join(out)


## Какие части промпта нужны для этих слов и этой сцены: корни слов (data/prompts/tags.json), эффекты,
## которые нашёл офлайн-разбор (found_types), помощники на столе (приказы), предметы рядом (телекинез), длина (легенда).
static func prompt_tags(spell: String, board: BoardState, roots: Dictionary, found_types: Array = []) -> Array:
	var t := spell.to_lower()
	var out: Array = []
	for tag in roots.keys():
		if str(tag).begins_with("_"):
			continue
		for r in roots[tag]:
			if t.contains(str(r)):
				out.append(tag)
				break
	for ty in found_types:
		if ty in ["teleport", "summon", "wall", "conjure", "order", "melee", "hurl"] and not out.has(ty):
			out.append(ty)
	if not board.active_allies().is_empty() and not out.has("order"):
		out.append("order")
	if t.split(" ", false).size() >= 10:
		out.append("epic")
	return out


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
	return first_sentences(t, Balance.SPELL_MAX_SENTENCES).substr(0, MAX_SPELL_LEN)


## Первые n предложений: эссе вместо заклинания не проходит (решение капитана 23.11 — «около трёх предложений»).
static func first_sentences(t: String, n: int) -> String:
	var count := 0
	for i in t.length():
		if t[i] in [".", "!", "?", "…"] and (i + 1 >= t.length() or t[i + 1] == " " or t[i + 1] == "\n"):
			count += 1
			if count >= n:
				return t.substr(0, i + 1)
	return t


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
	if d > board.spell_range():
		return " (далеко: %d кл. — не достать)" % d
	return " (за стеной: прямо не попасть)" if not board.line_clear(board.player().cell, c) else ""


## Описание доски для ИИ: id, клетки, здоровье, статусы, слабости, предметы, поверхности.
## Подробно — только то, что в пределах NEAR клеток от ученика; дальние враги — одной строкой (экономия токенов).
const NEAR := 10


static func _near(board: BoardState, c: Vector2i) -> bool:
	return RulesUtil.dist(board.player().cell, c) <= NEAR


static func board_description(board: BoardState, burn: WordBurn, tags = null) -> String:
	var lines := PackedStringArray()
	lines.append("Доска %d×%d: столбцы A–%s слева направо, строки 1–%d сверху вниз (1 — дальний край у ширмы Мастера)." % [
		board.width, board.height, RulesUtil.COLS[board.width - 1], board.height])
	var pl := board.player()
	lines.append("Дальность заклинаний: %d клеток от ученика." % board.spell_range())
	lines.append("Ученик (id: self): клетка %s, здоровье %d/%d, щит %d, мана %d/%d, статусы: %s." % [
		RulesUtil.cell_to_str(pl.cell), pl.hp, pl.max_hp, pl.ward, board.mana, board.max_mana, _statuses(pl)])
	lines.append("Существа:")
	var far := PackedStringArray()
	for e in board.active_enemies():
		if not _near(board, e.cell):
			far.append("%s «%s» %s" % [e.id, e.name, RulesUtil.cell_to_str(e.cell)])
			continue
		lines.append("- %s «%s»: клетка %s%s, здоровье %d/%d, статусы: %s; слабости: %s; устойчивость: %s; теги: %s." % [
			e.id, e.name, RulesUtil.cell_to_str(e.cell), _far(board, e.cell), e.hp, e.max_hp, _statuses(e),
			_list_names(e.weak, Balance.SCHOOL_NAMES), _list_names(e.resist, Balance.SCHOOL_NAMES),
			", ".join(PackedStringArray(e.tags)) if not e.tags.is_empty() else "—"])
		if not e.immune.is_empty():
			lines.append("  на %s не действуют статусы: %s." % [e.id, _list_names(e.immune, Balance.STATUS_NAMES)])
		if e.traits.has("word_eater"):
			lines.append("  %s пожирает тлеющие слова: повтор тлеющего слова лечит его." % e.id)
	if not far.is_empty():
		lines.append("Далеко (больше %d клеток, не достать): %s." % [NEAR, ", ".join(far)])
	var allies := board.active_allies()
	if not allies.is_empty():
		lines.append("Помощники ученика (на его стороне):")
		for a in allies:
			lines.append("- %s «%s»: клетка %s, здоровье %d/%d, осталось ходов: %s." % [
				a.id, a.name, RulesUtil.cell_to_str(a.cell), a.hp, a.max_hp, str(a.lifetime) if a.lifetime > 0 else "∞"])
	var need_summon: bool = tags == null or (tags as Array).has("summon")
	if not need_summon:
		pass
	elif board.corpses.is_empty():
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
		if p.is_terrain():
			continue
		if not _near(board, p.cell):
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
			if not _near(board, c):
				continue
			s.append("%s %s (%s, ещё %d х.)" % [RulesUtil.cell_to_str(c), board.surfaces[c]["type"], Balance.surface_name(board.surfaces[c]["type"]), int(board.surfaces[c]["turns"])])
		lines.append("Поверхности: " + "; ".join(s) + ".")
	var bw := burn.list()
	if not bw.is_empty():
		var w := PackedStringArray()
		for b in bw:
			w.append("%s(%d)" % [b["word"], int(b["turns"])])
		lines.append("Тлеющие слова (повтор дороже): " + ", ".join(w) + ".")
	return "\n".join(lines)

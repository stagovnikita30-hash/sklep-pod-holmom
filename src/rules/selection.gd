class_name Selection
extends RefCounted
## Выбор цели кликом ДО заклинания. Игрок щёлкает по клеткам (до двух), правила понимают щелчки так:
##  - один щелчок — цель (существо, предмет или пустая клетка): «призови голема» встанет туда, «телепортируй меня» — туда же;
##  - два щелчка, первый — тяжёлый предмет: предмет — источник, второй — цель («брось» → предмет летит во второе);
##  - два щелчка иначе: первый — цель, второй — место назначения («перенеси его туда»).
## Если слова прямо называют другую цель — побеждают слова (это решают ИИ и офлайн-разбор).
## Чистая логика: на вход доска и клетки, на выход словарь контекста.

const MAX_PICKS := 2


## Щелчок по клетке: добавить; повторный щелчок по выбранной — снять; третий щелчок заменяет второй.
static func toggle(picks: Array, c: Vector2i) -> Array:
	var out := picks.duplicate()
	var i := out.find(c)
	if i >= 0:
		out.remove_at(i)
		return out
	if out.size() >= MAX_PICKS:
		out[MAX_PICKS - 1] = c
	else:
		out.append(c)
	return out


## Что стоит на клетке: существо важнее предмета; пустая клетка — сама клетка.
static func pick_at(board: BoardState, c: Vector2i) -> Dictionary:
	var cs := RulesUtil.cell_to_str(c)
	var best: EntityState = null
	for e in board.entities_at(c):
		if e.def_id == "terrain_wall":
			continue
		if best == null or (e.is_creature() and not best.is_creature()):
			best = e
	if best == null:
		return {"id": "", "cell": cs, "name": "клетка " + cs, "kind": "cell"}
	var nm := "ты сам" if best.kind == "player" else best.name
	return {"id": best.id, "cell": cs, "name": nm, "kind": best.kind}


static func _ref(p: Dictionary) -> String:
	return str(p["id"]) if str(p["id"]) != "" else str(p["cell"])


static func _hurlable(board: BoardState, id: String) -> bool:
	var e := board.get_entity(id)
	return e != null and e.kind == "prop" and e.mass > 0 and not e.hanging and not e.wall


## Смысл выбора: {"target": id|клетка, "target_cell": "F4", "source": id предмета, "dest": клетка}. Пусто — ничего не выбрано.
static func context(board: BoardState, picks: Array) -> Dictionary:
	var valid: Array = []
	for c in picks:
		if board.inside(c):
			valid.append(c)
	if valid.is_empty():
		return {}
	var a := pick_at(board, valid[0])
	var sel := {}
	if valid.size() >= 2:
		var b := pick_at(board, valid[1])
		if _hurlable(board, str(a["id"])):
			sel["source"] = a["id"]
			sel["target"] = _ref(b)
			sel["target_cell"] = b["cell"]
		else:
			sel["target"] = _ref(a)
			sel["target_cell"] = a["cell"]
			sel["dest"] = b["cell"]
	else:
		sel["target"] = _ref(a)
		sel["target_cell"] = a["cell"]
		if _hurlable(board, str(a["id"])):
			sel["source"] = a["id"]
	return sel


## Подпись над строкой ввода: «Выбрано: Шкаф (D3) → Гоблин (F4)».
static func label(board: BoardState, picks: Array) -> String:
	var parts := PackedStringArray()
	for c in picks:
		if not board.inside(c):
			continue
		var p := pick_at(board, c)
		parts.append("%s (%s)" % [p["name"], p["cell"]] if p["kind"] != "cell" else str(p["name"]))
	if parts.is_empty():
		return ""
	return "Выбрано: " + " → ".join(parts)


## Строка для запроса ИИ: что игрок выделил кликом.
static func prompt_line(board: BoardState, sel: Dictionary) -> String:
	if sel.is_empty():
		return ""
	var bits := PackedStringArray()
	var tgt := str(sel.get("target", ""))
	var te := board.get_entity(tgt)
	var tname := ("ученик (self)" if te.kind == "player" else "%s «%s»" % [te.id, te.name]) if te != null else "пустая клетка"
	bits.append("цель = %s, клетка %s" % [tname, sel.get("target_cell", "")])
	if sel.has("source") and str(sel["source"]) != tgt:
		var se := board.get_entity(str(sel["source"]))
		if se != null:
			bits.append("источник (предмет для броска) = %s «%s», клетка %s" % [se.id, se.name, RulesUtil.cell_to_str(se.cell)])
	elif sel.has("source"):
		bits.append("это тяжёлый предмет: его можно швырнуть (hurl)")
	if sel.has("dest"):
		bits.append("второе место = клетка %s" % sel["dest"])
	return "ВЫБРАНО ИГРОКОМ КЛИКОМ: " + "; ".join(bits) + ".\n" + \
		"Если слова не называют цель или место («его», «туда», «сюда», «это», «призови голема», «телепортируй меня», «брось») — используй выбранное: " + \
		"цель для удара и броска (hurl.at), клетку для призыва (summon.cell), переноса (teleport.cell) и стены, источник для hurl.target. " + \
		"Если слова прямо называют другое существо или клетку — побеждают слова."

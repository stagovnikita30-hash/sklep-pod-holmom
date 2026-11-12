class_name OfflineInterpreter
extends RefCounted
## Уровень C: разбор заклинания без сети. Словарь корней (стихии, действия, цели)
## и шаблоны рассказа. Отдаёт сырое намерение того же формата, что и облако.
##
## content: {"lexicon": {...}, "narration": {...}, "enemies": {...}, "props": {...}}

const ELEMENTAL_STATUSES := ["burning", "wet", "frozen", "oiled"]


static func interpret(text: String, board: BoardState, content: Dictionary) -> Dictionary:
	var lex: Dictionary = content.get("lexicon", {})
	var tokens := RulesUtil.tokenize(text)
	var matched_words: Array = []  # слова игрока, которые что-то значили

	# --- стихия: больше совпадений побеждает, при равенстве — что раньше в тексте
	var school := ""
	var best := 0
	var best_pos := 999
	var schools: Dictionary = lex.get("schools", {})
	for sk in schools.keys():
		var roots: Array = schools[sk].get("roots", [])
		var cnt := 0
		var pos := 999
		for i in tokens.size():
			if _match(tokens[i], roots):
				cnt += 1
				pos = mini(pos, i)
				_remember(matched_words, tokens[i])
		if cnt > best or (cnt == best and cnt > 0 and pos < best_pos):
			best = cnt
			best_pos = pos
			school = sk

	var actions: Dictionary = lex.get("actions", {})
	var has := {}
	for ak in actions.keys():
		for t in tokens:
			if _match(t, actions[ak]):
				has[ak] = true
				_remember(matched_words, t)

	var statuses: Array = []
	var st_lex: Dictionary = lex.get("statuses", {})
	for sk in st_lex.keys():
		for t in tokens:
			if _match(t, st_lex[sk]) and not statuses.has(sk):
				statuses.append(sk)
				_remember(matched_words, t)

	var surface := ""
	var su_lex: Dictionary = lex.get("surfaces", {})
	for sk in su_lex.keys():
		for t in tokens:
			if surface == "" and _match(t, su_lex[sk]):
				surface = sk
				_remember(matched_words, t)

	var self_words: Array = lex.get("self", [])
	var area := _any(tokens, lex.get("area", []))
	var strong := _any(tokens, lex.get("power", []))
	var weak := _any(tokens, lex.get("weak_words", []))
	var floor_words := _any(tokens, lex.get("floor", []))
	var mentions_self := _any(tokens, self_words)

	# --- цели: клетка в тексте, враг по корням, предмет по корням
	var cell_target := ""
	for t in tokens:
		var c := RulesUtil.str_to_cell(t)
		if c != RulesUtil.INVALID:
			cell_target = RulesUtil.cell_to_str(c)
			break
	var enemy_target := _find_entity(board, tokens, content.get("enemies", {}), "enemy")
	var prop_target := _find_entity(board, tokens, content.get("props", {}), "prop")
	# имена врагов и предметов — не ключевые слова: тлеть должны слова магии, а не цели

	var pl := board.player()
	var default_enemy := ""
	if enemy_target != "":
		default_enemy = enemy_target
	elif cell_target != "":
		default_enemy = cell_target
	else:
		var near := board.nearest_enemy_to(pl.cell)
		if near != null:
			default_enemy = near.id

	var power := 2
	if strong:
		power += 1
	if weak:
		power -= 1
	var radius := 1 if area else 0

	if frost_on_floor(school, floor_words, surface):
		surface = "ice"

	var effects: Array = []
	if has.has("teleport"):
		var dest := cell_target if cell_target != "" else _safe_cell(board)
		effects.append({"type": "teleport", "target": "self", "cell": dest})
	if has.has("heal"):
		effects.append({"type": "heal", "target": "self", "power": power + 1})
	if has.has("ward"):
		effects.append({"type": "ward", "target": "self", "power": power})
	var used_prop := false
	if prop_target != "":
		var prop := board.get_entity(prop_target)
		var fits := prop != null and prop.on_hit.has(school)
		if fits and not has.has("use"):
			effects.append({"type": "damage", "target": prop_target, "power": power, "radius": 0, "school": school})
		else:
			effects.append({"type": "use", "target": prop_target})
		used_prop = true
	if has.has("push") and default_enemy != "" and board.get_entity(default_enemy) != null:
		effects.append({"type": "push", "target": default_enemy, "distance": clampi(power - 1, 1, 3)})
	if surface != "":
		var st := default_enemy
		if cell_target != "":
			st = cell_target
		elif mentions_self:
			st = "self"
		if st != "":
			effects.append({"type": "surface", "target": st, "surface": surface, "radius": radius, "turns": 3})
	var harmful := default_enemy
	if mentions_self and not has.has("heal") and not has.has("ward") and not has.has("teleport") and enemy_target == "":
		harmful = "self"
	# Стихийные статусы (горит, мокрый, заморожен) идут вместе с уроном; контроль (страх, сон…) — без урона.
	var control_only := false
	for s in statuses:
		if not s in ELEMENTAL_STATUSES:
			control_only = true
	var wants_damage := has.has("damage") or (school != "" and not used_prop and surface == "" and not control_only \
		and not has.has("heal") and not has.has("ward") and not has.has("teleport") and not has.has("push"))
	if wants_damage and harmful != "":
		effects.insert(0, {"type": "damage", "target": harmful, "power": power, "radius": radius, "school": school if school != "" else "force"})
	# «подожги бочку» — статус не перекидывается на случайного врага
	var status_target := harmful
	if used_prop and enemy_target == "" and cell_target == "":
		status_target = ""
	for s in statuses:
		if status_target == "":
			break
		effects.append({"type": "status", "target": status_target, "status": s, "turns": 2, "radius": radius})
	if effects.size() > Balance.MAX_EFFECTS:
		effects = effects.slice(0, Balance.MAX_EFFECTS)

	var narr: Dictionary = content.get("narration", {})
	if effects.is_empty():
		return {"understood": false, "refusal": str(RulesUtil.pick(narr.get("not_understood", [SpellSchema.EMPTY_REFUSAL]), text))}

	if school == "":
		school = "force"
	var kinds := {}
	for e in effects:
		kinds[e["type"]] = true
	var creativity := 0
	if kinds.size() >= 2:
		creativity += 1
	if used_prop or surface != "":
		creativity += 1
	creativity = mini(creativity, 2)

	var keywords: Array = matched_words.slice(0, 3)
	var titles: Dictionary = narr.get("titles", {})
	var title := str(RulesUtil.pick(titles.get(school, ["Плетение"]), text))
	if has.has("heal") and not has.has("damage"):
		title = str(RulesUtil.pick(["Исцеляющее слово", "Тёплое слово", "Слово-заплатка"], text))
	elif has.has("ward") and not has.has("damage"):
		title = str(RulesUtil.pick(["Щит из слов", "Слово-оберег", "Невидимая стена"], text))
	elif has.has("teleport") and not has.has("damage"):
		title = str(RulesUtil.pick(["Прыжок слова", "Шаг сквозь строчку"], text))
	var target_name := _target_name(board, str(effects[0].get("target", "")))
	var fill := func(list_key: String, salt: int) -> String:
		var line := str(RulesUtil.pick(narr.get(list_key, ["{title}."]), text, salt))
		return line.replace("{title}", title).replace("{target}", target_name).replace("{school}", Balance.school_name(school))
	var reaction := {"speaker": "", "line": ""}
	var tgt := board.get_entity(str(effects[0].get("target", "")))
	if tgt != null and tgt.kind == "enemy":
		var lines: Dictionary = narr.get("enemy_lines", {})
		var l: Array = lines.get(tgt.def_id, [])
		if not l.is_empty():
			reaction = {"speaker": tgt.id, "line": str(RulesUtil.pick(l, text, 3))}
	return {
		"understood": true,
		"refusal": "",
		"title": title,
		"school": school,
		"keywords": keywords,
		"creativity": creativity,
		"effects": effects,
		"fumble": [{"type": "damage", "target": "self", "power": mini(power, 3), "radius": 0, "school": school}],
		"narration": {"crit": fill.call("crit", 1), "success": fill.call("success", 2), "fail": fill.call("fail", 3), "fumble": fill.call("fumble", 4)},
		"reaction": reaction,
	}


static func frost_on_floor(school: String, floor_words: bool, surface: String) -> bool:
	return school == "frost" and (floor_words or surface == "water")


static func _match(token: String, roots) -> bool:
	if typeof(roots) != TYPE_ARRAY:
		return false
	for r in roots:
		var rs := RulesUtil.norm_word(str(r))
		if rs != "" and token.begins_with(rs):
			return true
	return false


static func _any(tokens: PackedStringArray, roots) -> bool:
	for t in tokens:
		if _match(t, roots):
			return true
	return false


static func _remember(list: Array, word: String) -> void:
	if word != "" and not list.has(word):
		list.append(word)


## Находит фишку нужного вида по корням из data: при нескольких — ближайшую к ученику.
static func _find_entity(board: BoardState, tokens: PackedStringArray, defs: Dictionary, kind: String) -> String:
	var pl := board.player()
	var best := ""
	var best_d := 999
	for e in board.entities.values():
		if not e.is_active() or e.kind != kind:
			continue
		var def: Dictionary = defs.get(e.def_id, {})
		var roots: Array = def.get("roots", [])
		var hit := false
		for t in tokens:
			if _match(t, roots) or t == str(e.id).to_lower():
				hit = true
				break
		if hit:
			var d := RulesUtil.dist(pl.cell, e.cell)
			if d < best_d:
				best_d = d
				best = e.id
	return best


static func _name_token(board: BoardState, tokens: PackedStringArray, id: String, content: Dictionary) -> String:
	var e := board.get_entity(id)
	if e == null:
		return ""
	var defs: Dictionary = content.get("enemies" if e.kind == "enemy" else "props", {})
	var roots: Array = Dictionary(defs.get(e.def_id, {})).get("roots", [])
	for t in tokens:
		if _match(t, roots):
			return t
	return ""


static func _target_name(board: BoardState, target: String) -> String:
	var e := board.get_entity(target)
	if e != null:
		return "ученик" if e.kind == "player" else e.name
	if target == "self":
		return "ученик"
	return "клетка " + target


## Клетка подальше от врагов — для «перенеси меня» без указания клетки.
static func _safe_cell(board: BoardState) -> String:
	var best := board.player().cell
	var best_score := -1
	for y in board.height:
		for x in board.width:
			var c := Vector2i(x, y)
			if not board.is_free(c) or board.surface_at(c) == "fire":
				continue
			var score := 99
			for e in board.active_enemies():
				score = mini(score, RulesUtil.dist(c, e.cell))
			if score > best_score:
				best_score = score
				best = c
	return RulesUtil.cell_to_str(best)

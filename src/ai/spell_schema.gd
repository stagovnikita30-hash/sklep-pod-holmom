class_name SpellSchema
extends RefCounted
## Контракт «одно заклинание — один JSON». Проверка, обрезка чисел, схема для Gemini.
## ИИ предлагает, движок решает: всё, что не из списков, отбрасывается.

const DEFAULT_REFUSAL := "Слушающий молчит. Эти слова не имеют силы."
const EMPTY_REFUSAL := "Слушающий не нашёл, к чему приложить эти слова. Назови цель и действие."
const TOO_FAR := "Слишком далеко: слова слышны только на %d клеток. Подойди ближе — правая кнопка мыши, шаг по пещере."
const TOO_FAR_MELEE := "Не дотянуться: враг не вплотную. Подойди к нему (правая кнопка мыши — шаг) или ударь магией."
const WALL_BLOCKS := "Стена мешает: прямо не долетит. Опиши, как заклинание обойдёт преграду, — или подойди так, чтобы цель была видна."
const NO_CORPSES := "Некого поднимать: в этой комнате ещё никто не пал. Сначала победи врага — или призови обычного скелета."
## Эффекты, у которых цель по умолчанию — сам ученик (или не нужна вовсе).
const TARGETLESS := ["heal", "ward", "teleport", "summon", "wall"]


## Возвращает проверенное намерение или {} если разбирать нечего.
## sel — выбор игрока кликом (Selection.context): значения по умолчанию, если ИИ цель или место не назвал.
static func validate(raw, board: BoardState, sel: Dictionary = {}) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = raw
	var out := {}
	out["understood"] = RulesUtil.to_bool(d.get("understood", true), true)
	out["refusal"] = RulesUtil.clip(str(d.get("refusal", "")), 200)
	var school := str(d.get("school", "")).to_lower()
	if not Balance.SCHOOLS.has(school):
		school = _school_from_effects(d.get("effects", []))
	out["school"] = school
	var title := RulesUtil.clip(str(d.get("title", "")), 40)
	out["title"] = title if title != "" else "Безымянное плетение"
	out["keywords"] = _keywords(d.get("keywords", []), board)
	out["creativity"] = clampi(RulesUtil.to_int(d.get("creativity", 0), 0), 0, 3)
	out["detail"] = clampi(RulesUtil.to_int(d.get("detail", 0), 0), 0, 3)
	var path := str(d.get("path", "direct")).to_lower()
	out["path"] = path if Balance.PATHS.has(path) else "direct"
	var form := str(d.get("form", "single")).to_lower()
	out["form"] = form if Balance.FORMS.has(form) else "single"
	out["hits"] = clampi(RulesUtil.to_int(d.get("hits", 3), 3), Balance.SERIES_MIN, Balance.SERIES_MAX)
	out["effects"] = _post(_effects(d.get("effects", []), board, school, false, false, sel), board)
	out["fumble"] = _effects(d.get("fumble", []), board, school, true, false)
	# Легендарная версия (только на 20): те же эффекты с широкими пределами. Нужна ли она — решает AiService.
	out["epic_requested"] = RulesUtil.to_bool(d.get("epic", false), false)
	out["effects_epic"] = _post(_effects(d.get("effects", []), board, school, false, true, sel), board) if out["epic_requested"] else []
	out["narration"] = _narration(d.get("narration", {}))
	out["reaction"] = _reaction(d.get("reaction", {}), board)
	# формула, которую произносит колдун: без кодов клеток, не длиннее десяти слов
	out["incantation"] = RulesUtil.clip(Speech.spoken(str(d.get("incantation", ""))), 90)
	out["visual"] = visual(d.get("visual", {}))
	# дальность: эффекты дальше 8 клеток отбрасываются; если не осталось ничего — понятный отказ
	var before := (out["effects"] as Array).size()
	out["effects"] = SpellResolver.reachable_effects(board, out["effects"])
	out["effects_epic"] = SpellResolver.reachable_effects(board, out["effects_epic"])
	var too_far := before > 0 and (out["effects"] as Array).is_empty()
	# прямая видимость: снаряд по прямой не пролетит сквозь высокую стену
	var before_los := (out["effects"] as Array).size()
	out["effects"] = SpellResolver.visible_effects(board, out["effects"], out["path"])
	out["effects_epic"] = SpellResolver.visible_effects(board, out["effects_epic"], out["path"])
	var walled := before_los > 0 and (out["effects"] as Array).is_empty()
	if out["understood"] and (out["effects"] as Array).is_empty():
		out["understood"] = false
		if too_far:
			out["refusal"] = TOO_FAR % board.spell_range()
		elif walled:
			out["refusal"] = WALL_BLOCKS
		elif _wants_type(d.get("effects", []), "melee"):
			out["refusal"] = TOO_FAR_MELEE
		elif _wants_risen(d.get("effects", [])) and board.corpses.is_empty():
			out["refusal"] = NO_CORPSES
		elif out["refusal"] == "":
			out["refusal"] = EMPTY_REFUSAL
	if not out["understood"] and out["refusal"] == "":
		out["refusal"] = DEFAULT_REFUSAL
	return out


static func _wants_type(effects, t: String) -> bool:
	if typeof(effects) != TYPE_ARRAY:
		return false
	for it in effects:
		if typeof(it) == TYPE_DICTIONARY and str(it.get("type", "")) == t:
			return true
	return false


static func _wants_risen(effects) -> bool:
	if typeof(effects) != TYPE_ARRAY:
		return false
	for it in effects:
		if typeof(it) == TYPE_DICTIONARY and str(it.get("type", "")) == "summon" and str(it.get("template", it.get("summon", ""))).to_lower() == "risen":
			return true
	return false


## Правила здравого смысла поверх ответа ИИ: телепорт не стреляет туда, куда переносит.
static func _post(effects: Array, board: BoardState) -> Array:
	var dests: Array = []
	for e in effects:
		if e.get("type", "") == "teleport" and e.get("target", "") == board.player_id:
			dests.append(str(e.get("cell", "")))
	if dests.is_empty():
		return effects
	var out: Array = []
	for e in effects:
		var t := str(e.get("type", ""))
		if (t == "damage" or t == "status" or t == "surface" or t == "conjure") and dests.has(str(e.get("target", ""))):
			continue
		out.append(e)
	return out


## Запасные модели иногда не пишут стихию на верхнем уровне — берём её из первого эффекта со стихией.
static func _school_from_effects(effects) -> String:
	if typeof(effects) == TYPE_ARRAY:
		for e in effects:
			if typeof(e) == TYPE_DICTIONARY:
				var es := str(e.get("school", "")).to_lower()
				if Balance.SCHOOLS.has(es) and es != "force":
					return es
	return "force"


## Какие слова могут тлеть (по data/lexicon.json).
static func burn_words() -> BurnWords:
	return BurnWords.shared()


## Ключевые слова — только смысловые слова магии (BurnWords); имена существ и предметов не тлеют.
static func _keywords(v, board: BoardState) -> Array:
	var out: Array = []
	if typeof(v) != TYPE_ARRAY:
		return out
	var names := {}
	for e in board.entities.values():
		for t in RulesUtil.tokenize(e.name + " " + str(e.def_id).replace("_", " ")):
			names[RulesUtil.stem(t)] = true
	for k in v:
		var w := RulesUtil.norm_word(str(k))
		if w != "" and w.length() <= 24 and not out.has(w) and not names.has(RulesUtil.stem(w)) and burn_words().can_burn(w):
			out.append(w)
		if out.size() >= 3:
			break
	return out


static func _narration(v) -> Dictionary:
	var out := {"crit": "", "success": "", "fail": "", "fumble": ""}
	if typeof(v) == TYPE_DICTIONARY:
		for k in out.keys():
			out[k] = Speech.polite(RulesUtil.clip(str(v.get(k, "")), 300))
	return out


static func _reaction(v, board: BoardState) -> Dictionary:
	var out := {"speaker": "", "line": ""}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	var sp := board.resolve_target(v.get("speaker", ""))
	var e := board.get_entity(sp)
	# говорить может только живой враг со словами: скелеты, слизь, звери и мёртвые молчат
	if e != null and e.kind == "enemy" and Speech.can_speak(e):
		out["speaker"] = sp
		out["line"] = Speech.polite(Speech.strip_cells(RulesUtil.clip(str(v.get("line", "")), 120)))
	return out


static func _effects(v, board: BoardState, school: String, is_fumble: bool, epic: bool, sel: Dictionary = {}) -> Array:
	var out: Array = []
	if typeof(v) != TYPE_ARRAY:
		return out
	var limit := Balance.EPIC_MAX_EFFECTS if epic else Balance.MAX_EFFECTS
	for item in v:
		if out.size() >= limit:
			break
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var e := _effect(item, board, school, is_fumble, epic, sel)
		if not e.is_empty():
			out.append(e)
	return out


## Игрок выбрал цель кликом, а ИИ назвал существо вне дальности (часто — другое того же вида: «Чёрная ведьма» — их две):
## бьём выбранную. Иначе ответ «Слишком далеко» на врага в трёх клетках (две ведьмы в библиотеке, 22.11).
static func _prefer_selected(board: BoardState, target: String, sel_target: String) -> String:
	if sel_target == "" or sel_target == target or sel_target == board.player_id:
		return target
	var t := board.get_entity(target)
	var s := board.get_entity(sel_target)
	if t == null or s == null or not s.is_active() or t.kind != "enemy" or s.kind != "enemy":
		return target
	var pl := board.player()
	var far := RulesUtil.dist(pl.cell, t.cell) > board.spell_range()
	if far and RulesUtil.dist(pl.cell, s.cell) <= board.spell_range():
		return sel_target
	return target


## Сколько целей просит игрок: «в двух клякс», «обоих» — 2, «трёх» — 3, «всех», «каждого» — все видимые; 0 — не сказано.
static func target_count(text: String) -> int:
	var t := " " + RulesUtil.norm_word(text).replace(",", " ").replace(".", " ") + " "
	for w in [" всех ", " каждого ", " каждую ", " всем ", " всю толпу "]:
		if t.contains(w):
			return 99
	for w in [" трех ", " троих ", " три ", " трем "]:
		if t.contains(w):
			return 3
	for w in [" двух ", " двоих ", " обоих ", " обеих ", " оба ", " обе ", " два ", " две ", " двум ", " обоим ", " обеим "]:
		if t.contains(w):
			return 2
	return 0


## Игрок сказал «в двух», а удар один — добавить такие же удары по ближайшим видимым врагам (сначала того же вида), до n.
static func spread_targets(intent: Dictionary, board: BoardState, n: int) -> Dictionary:
	if n < 2 or not bool(intent.get("understood", false)):
		return intent
	var dmg: Array = (intent.get("effects", []) as Array).filter(func(e): return str(e.get("type", "")) == "damage")
	if dmg.size() != 1:
		return intent
	var first: Dictionary = dmg[0]
	var t0 := board.get_entity(str(first.get("target", "")))
	if t0 == null or t0.kind != "enemy":
		return intent
	var pl := board.player()
	var cand: Array = board.active_enemies().filter(func(e): return e != t0 and RulesUtil.dist(pl.cell, e.cell) <= board.spell_range() and board.seen_by_player(e))
	cand.sort_custom(func(a, b):
		var sa := 0 if a.def_id == t0.def_id else 1
		var sb := 0 if b.def_id == t0.def_id else 1
		if sa != sb:
			return sa < sb
		return RulesUtil.dist(pl.cell, a.cell) < RulesUtil.dist(pl.cell, b.cell))
	var out := intent.duplicate(true)
	var effs: Array = out["effects"]
	for e in cand.slice(0, mini(n, 1 + cand.size()) - 1):
		var copy: Dictionary = first.duplicate(true)
		copy["target"] = e.id
		effs.append(copy)
	out["effects"] = effs.slice(0, Balance.MAX_EFFECTS)
	return out


## Клетка, на которую указывает значение: id/имя существа → его клетка, «C3» → «C3», иначе "".
static func _cell_of(board: BoardState, v) -> String:
	var t := board.resolve_target(v)
	if t == "":
		return ""
	var c := board.target_cell(t)
	return RulesUtil.cell_to_str(c) if board.inside(c) else ""


static func _effect(item: Dictionary, board: BoardState, school: String, is_fumble: bool, epic: bool, sel: Dictionary = {}) -> Dictionary:
	var t := str(item.get("type", "")).to_lower()
	if not Balance.EFFECT_TYPES.has(t):
		return {}
	if is_fumble and t in ["summon", "wall", "conjure", "hurl", "order", "melee"]:
		return {}
	var sel_target := board.resolve_target(sel.get("target", "")) if not is_fumble else ""
	var sel_cell := str(sel.get("target_cell", "")) if not is_fumble else ""
	var pmax := Balance.EPIC_POWER_MAX if epic else Balance.POWER_MAX
	var rmax := Balance.EPIC_RADIUS_MAX if epic else Balance.RADIUS_MAX
	var raw_target := str(item.get("target", "")).strip_edges()
	var target := board.resolve_target(raw_target, sel_target)
	if is_fumble:
		target = board.player_id
	elif raw_target != "" and target == "":
		if t in ["summon", "wall"]:
			raw_target = ""  # место названо неверно — возьмём подходящее само
		else:
			return {}  # цель названа, но такой на доске нет
	if target == "" and t == "hurl" and str(sel.get("source", "")) != "" and not is_fumble:
		target = board.resolve_target(sel["source"])  # бросают выбранный предмет
	if target == "":
		if t in TARGETLESS:
			target = board.player_id
		elif sel_target != "" and sel_target != board.player_id:
			target = sel_target  # цель не названа — берём выбранную кликом
		else:
			var near := board.nearest_enemy_to(board.player().cell)
			if near == null:
				return {}
			target = near.id
	target = _prefer_selected(board, target, sel_target)
	var ent := board.get_entity(target)
	var e := {"type": t, "target": target}
	var radius := clampi(RulesUtil.to_int(item.get("radius", 0), 0), 0, rmax)
	match t:
		"damage":
			e["power"] = clampi(RulesUtil.to_int(item.get("power", 2), 2), Balance.POWER_MIN, pmax)
			e["radius"] = radius
			var es := str(item.get("school", school)).to_lower()
			e["school"] = es if Balance.SCHOOLS.has(es) else school
			if is_fumble:
				e["power"] = mini(int(e["power"]), Balance.FUMBLE_SELF_DAMAGE_MAX)
				e["radius"] = 0
		"status":
			var st := str(item.get("status", "")).to_lower()
			if not Balance.STATUSES.has(st):
				return {}
			e["status"] = st
			e["turns"] = clampi(RulesUtil.to_int(item.get("turns", 2), 2), 1, Balance.STATUS_MAX_TURNS)
			e["radius"] = 0 if is_fumble else radius
		"push":
			if ent == null or ent.kind != "enemy":
				return {}
			e["distance"] = clampi(RulesUtil.to_int(item.get("distance", 1), 1), 1, Balance.PUSH_MAX)
		"surface":
			var su := str(item.get("surface", "")).to_lower()
			if not Balance.SURFACES.has(su):
				return {}
			e["surface"] = su
			e["radius"] = 0 if is_fumble else radius
			if su == "bog" and not is_fumble:
				e["radius"] = maxi(radius, Balance.BOG_MIN_RADIUS)   # трясина — всегда пятно, а не одна клетка
			e["turns"] = clampi(RulesUtil.to_int(item.get("turns", Balance.SURFACE_BASE_TURNS), Balance.SURFACE_BASE_TURNS), 1, Balance.SURFACE_MAX_TURNS)
		"heal", "ward":
			if ent == null or not ent.is_creature():
				return {}
			e["power"] = clampi(RulesUtil.to_int(item.get("power", 2), 2), Balance.POWER_MIN, pmax)
		"teleport":
			if ent == null or not ent.is_creature():
				return {}
			var c := RulesUtil.str_to_cell(str(item.get("cell", item.get("destination", ""))))
			if c == RulesUtil.INVALID or not board.inside(c):
				# место не названо — выбранная кликом клетка (вторая, если первой выбрали того, кого переносят)
				var alt := str(sel.get("dest", "")) if sel_target == target else sel_cell
				c = RulesUtil.str_to_cell(alt)
				if c == RulesUtil.INVALID or not board.inside(c):
					return {}
			e["cell"] = RulesUtil.cell_to_str(c)
		"use":
			if ent == null or ent.kind != "prop" or not ent.actions.has("use"):
				return {}
		"summon":
			var defs: Dictionary = board.defs.get("summons", {})
			var tid := str(item.get("template", item.get("summon", ""))).to_lower().strip_edges()
			if not defs.has(tid):
				return {}
			if tid == "risen" and board.corpses.is_empty():
				return {}  # нежить — только из реально павших в этой комнате (см. NO_CORPSES)
			var base: Dictionary = defs[tid]
			var count := clampi(RulesUtil.to_int(item.get("count", 1), 1), 1, RulesUtil.to_int(base.get("max_count", 1), 1))
			e["target"] = board.player_id
			e["template"] = tid
			e["count"] = count
			if tid == "risen":
				# кого поднять: поле corpse (вид, имя, клетка), иначе павший на выбранной кликом клетке, иначе последний
				var ck := str(item.get("corpse", ""))
				if ck == "" and sel_cell != "":
					for c in board.corpses:
						if str(c.get("cell", "")) == sel_cell:
							ck = sel_cell
				e["corpse"] = str(board.corpses[EffectsExt.corpse_index(board, ck)].get("cell", ""))
				e["count"] = 1
			var nm := RulesUtil.clip(str(item.get("name", "")), 24)
			if nm != "":
				e["name"] = nm
			var ss := str(item.get("school", "")).to_lower()
			if Balance.SCHOOLS.has(ss):
				e["school"] = ss
			# место: враг, на которого указал игрок, или клетка (для туч); иначе рядом с учеником
			var where := ""
			if raw_target != "" and (ent == null or ent.kind != "player"):
				where = _cell_of(board, raw_target)
			if where == "":
				where = _cell_of(board, item.get("cell", ""))
			if where == "" and sel_cell != "" and sel_target != board.player_id:
				where = sel_cell  # «призови голема» после щелчка по клетке — голем встаёт туда
			if where != "" and where != RulesUtil.cell_to_str(board.player().cell):
				e["cell"] = where
			e["pts"] = RulesUtil.to_int(base.get("cost", 3), 3) * count
		"wall":
			var mat := str(item.get("material", "stone")).to_lower()
			if not Balance.WALL_MATERIALS.has(mat):
				mat = "stone"
			e["material"] = mat
			var a := _cell_of(board, raw_target) if raw_target != "" else ""
			var b := _cell_of(board, item.get("cell", item.get("to", item.get("end", ""))))
			if a == "" and b == "" and sel_cell != "":
				a = sel_cell
				b = str(sel.get("dest", ""))
				if b == "":
					var seg0 := wall_through(board, RulesUtil.str_to_cell(sel_cell))
					a = seg0[0]
					b = seg0[1]
			if a == "" and b == "":
				var seg := default_wall(board)
				a = seg[0]
				b = seg[1]
			elif a == "":
				a = b
			elif b == "":
				b = a
			var ca := RulesUtil.str_to_cell(a)
			var cb := RulesUtil.str_to_cell(b)
			var cells := RulesUtil.line_cells(ca, cb)
			if cells.size() > Balance.WALL_MAX_LEN:
				cells = cells.slice(0, Balance.WALL_MAX_LEN)
				b = RulesUtil.cell_to_str(cells[cells.size() - 1])
			e["target"] = a
			e["cell"] = b
			e["pts"] = cells.size() + (1 if mat == "fire" else 2)
		"melee":
			# только враг вплотную к ученику (воздушный пинок — в прыжке с 2–3 клеток)
			var mm := str(item.get("mode", "punch")).to_lower()
			e["mode"] = mm if Balance.MELEE_MODES.has(mm) else "punch"
			var ms := str(item.get("school", "")).to_lower()
			e["school"] = ms if Balance.SCHOOLS.has(ms) and ms != "physical" else ""
			var reach := Balance.MELEE_LEAP if e["mode"] == "kick" and e["school"] == "wind" else 1
			if ent == null or ent.kind != "enemy" or RulesUtil.dist(board.player().cell, ent.cell) > reach:
				return {}
			e["power"] = clampi(RulesUtil.to_int(item.get("power", Balance.MELEE_POWER[e["mode"]]), 2), 1, 3)
		"order":
			# кому приказ — помощнику; если ИИ перепутал местами (target — враг, at — помощник), меняем
			var at_id := board.resolve_target(item.get("at", ""))
			var who := ent
			if (who == null or who.kind != "ally") and at_id != "" and board.get_entity(at_id) != null and board.get_entity(at_id).kind == "ally":
				var tmp := target
				target = at_id
				at_id = tmp
				who = board.get_entity(target)
			if who == null or who.kind != "ally":
				var allies := board.active_allies()
				if allies.size() != 1:
					return {}
				who = allies[0]   # помощник один — приказ ему
				target = who.id
			e["target"] = target
			var md := str(item.get("mode", "attack")).to_lower()
			e["mode"] = md if Balance.ORDER_MODES.has(md) else "attack"
			if e["mode"] == "attack" and (at_id == "" or board.get_entity(at_id) == null):
				at_id = sel_target if sel_target != "" and sel_target != board.player_id and sel_target != target else ""
				if at_id == "":
					var near := board.nearest_enemy_to(who.cell)
					if near == null:
						return {}
					at_id = near.id
			if e["mode"] == "move" and at_id == "":
				at_id = str(item.get("cell", sel_cell))
			e["at"] = at_id if e["mode"] != "guard" else board.player_id
		"conjure":
			var nm2 := RulesUtil.clip(str(item.get("name", item.get("object", ""))), 28)
			e["name"] = nm2 if nm2 != "" else "предмет"
			var sh := str(item.get("shape", "box")).to_lower()
			e["shape"] = sh if Balance.OBJECT_SHAPES.has(sh) else "box"
			e["icon"] = _icon(str(item.get("icon", "")))
			var mode := str(item.get("mode", "throw")).to_lower()
			e["mode"] = mode if Balance.CONJURE_MODES.has(mode) else "throw"
			e["count"] = clampi(RulesUtil.to_int(item.get("count", 1), 1), 1, Balance.CONJURE_MAX)
			e["power"] = clampi(RulesUtil.to_int(item.get("power", 2), 2), Balance.POWER_MIN, pmax)
			e["radius"] = radius
			var cs := str(item.get("school", school)).to_lower()
			e["school"] = cs if Balance.SCHOOLS.has(cs) else school
			if e["mode"] == "place":
				e["pts"] = 2
			else:
				e["pts"] = int(e["power"]) + int(e["count"]) - 1 + 2 * radius
		"hurl":
			if ent == null or ent.kind != "prop" or ent.hanging or ent.wall or ent.mass <= 0:
				return {}
			var at_raw = item.get("at", item.get("destination", item.get("to", item.get("cell", ""))))
			var at := board.resolve_target(at_raw)
			if (at == "" or at == target) and sel_target != "" and sel_target != target:
				at = sel_target  # куда бросать — выбранная кликом цель
			if at == "" or at == target:
				var near2 := board.nearest_enemy_to(board.player().cell)
				if near2 == null:
					return {}
				at = near2.id
			var at_cell := board.target_cell(at)
			if not board.inside(at_cell):
				return {}
			e["at"] = at
			e["pts"] = 1 + ent.mass
	return e


## Значок предмета: один-два символа-эмодзи; всё, что похоже на текст, отбрасывается (подставится картинка формы).
static func _icon(v: String) -> String:
	var t := v.strip_edges()
	if t == "" or t.length() > 6:
		return ""
	for i in t.length():
		if t.unicode_at(i) < 0x2190:
			return ""
	return t


## Стена через выбранную клетку: три клетки поперёк линии «ученик — клетка».
static func wall_through(board: BoardState, mid: Vector2i) -> Array:
	var dir := RulesUtil.sign_dir(board.player().cell, mid)
	var side := Vector2i(-dir.y, dir.x)
	if side == Vector2i.ZERO:
		side = Vector2i(0, 1)
	var a: Vector2i = mid - side
	var b: Vector2i = mid + side
	if not board.inside(a):
		a = mid
	if not board.inside(b):
		b = mid
	return [RulesUtil.cell_to_str(a), RulesUtil.cell_to_str(b)]


## Стена по умолчанию: поперёк линии «ученик — ближайший враг», на шаг от ученика.
static func default_wall(board: BoardState) -> Array:
	var pl := board.player()
	var foe := board.nearest_enemy_to(pl.cell)
	var dir := Vector2i(1, 0) if foe == null else RulesUtil.sign_dir(pl.cell, foe.cell)
	var mid: Vector2i = pl.cell + dir * 2
	if not board.inside(mid):
		mid = pl.cell + dir
	var side := Vector2i(-dir.y, dir.x)
	if side == Vector2i.ZERO:
		side = Vector2i(0, 1)
	var a: Vector2i = mid - side
	var b: Vector2i = mid + side
	if not board.inside(a):
		a = mid
	if not board.inside(b):
		b = mid
	return [RulesUtil.cell_to_str(a), RulesUtil.cell_to_str(b)]


## Схема структурированного ответа для Gemini (generationConfig.responseSchema).
## Вид заклинания от ИИ: только известные детали и числа в пределах; всё остальное — по умолчанию стихии.
static func visual(v) -> Dictionary:
	if typeof(v) != TYPE_DICTIONARY:
		return {}
	var out := {}
	var shape := str(v.get("shape", "")).to_lower()
	if Balance.VIS_SHAPES.has(shape):
		out["shape"] = shape
	for k in ["color", "color2"]:
		var c := str(v.get(k, "")).strip_edges()
		if c.begins_with("#") and (c.length() == 7 or c.length() == 4) and Color.html_is_valid(c):
			out[k] = c
	if v.has("size"):
		out["size"] = clampf(float(v.get("size", 1.0)), 0.5, 2.5)
	if v.has("count"):
		out["count"] = clampi(RulesUtil.to_int(v.get("count", 1), 1), 1, 6)
	var tr := str(v.get("trail", "")).to_lower()
	if Balance.VIS_TRAILS.has(tr):
		out["trail"] = tr
	var im := str(v.get("impact", "")).to_lower()
	if Balance.VIS_IMPACTS.has(im):
		out["impact"] = im
	if v.has("spin"):
		out["spin"] = RulesUtil.to_bool(v.get("spin", false), false)
	var sp := str(v.get("speed", "")).to_lower()
	if sp in ["slow", "normal", "fast"]:
		out["speed"] = sp
	return out


static func response_schema() -> Dictionary:
	var s := {"type": "STRING"}
	var i := {"type": "INTEGER"}
	var effect := {
		"type": "OBJECT",
		"properties": {
			"type": {"type": "STRING", "enum": Balance.EFFECT_TYPES},
			"target": s,
			"power": i,
			"radius": i,
			"turns": i,
			"distance": i,
			"status": {"type": "STRING", "enum": Balance.STATUSES},
			"surface": {"type": "STRING", "enum": Balance.SURFACES},
			"school": {"type": "STRING", "enum": Balance.SCHOOLS},
			"cell": s,
			"template": s,
			"name": s,
			"count": i,
			"material": {"type": "STRING", "enum": Balance.WALL_MATERIALS},
			"shape": {"type": "STRING", "enum": Balance.OBJECT_SHAPES},
			"mode": {"type": "STRING", "enum": Balance.CONJURE_MODES + Balance.ORDER_MODES + Balance.MELEE_MODES},
			"at": s,
			"icon": s,
			"corpse": s,
		},
		"required": ["type", "target"],
	}
	return {
		"type": "OBJECT",
		"properties": {
			"understood": {"type": "BOOLEAN"},
			"refusal": s,
			"title": s,
			"school": {"type": "STRING", "enum": Balance.SCHOOLS},
			"keywords": {"type": "ARRAY", "items": s},
			"creativity": i,
			"detail": i,
			"path": {"type": "STRING", "enum": Balance.PATHS},
			"form": {"type": "STRING", "enum": Balance.FORMS},
			"hits": i,
			"epic": {"type": "BOOLEAN"},
			"effects": {"type": "ARRAY", "items": effect},
			"fumble": {"type": "ARRAY", "items": effect},
			"narration": {
				"type": "OBJECT",
				"properties": {"crit": s, "success": s, "fail": s, "fumble": s},
				"required": ["crit", "success", "fail", "fumble"],
			},
			"reaction": {"type": "OBJECT", "properties": {"speaker": s, "line": s}},
			"incantation": s,
			"visual": {
				"type": "OBJECT",
				"properties": {
					"shape": {"type": "STRING", "enum": Balance.VIS_SHAPES},
					"color": s,
					"color2": s,
					"size": {"type": "NUMBER"},
					"count": i,
					"trail": {"type": "STRING", "enum": Balance.VIS_TRAILS},
					"impact": {"type": "STRING", "enum": Balance.VIS_IMPACTS},
					"spin": {"type": "BOOLEAN"},
					"speed": {"type": "STRING", "enum": ["slow", "normal", "fast"]},
				},
			},
		},
		"required": ["understood", "refusal", "title", "school", "keywords", "creativity", "effects", "fumble", "narration", "incantation"],
		"propertyOrdering": ["understood", "refusal", "title", "school", "keywords", "creativity", "detail", "path", "form", "hits", "epic", "effects", "fumble", "narration", "reaction", "incantation", "visual"],
	}

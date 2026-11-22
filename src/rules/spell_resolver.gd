class_name SpellResolver
extends RefCounted
## Цена и сложность заклинания, бросок, исполнение. Числа считает только движок.


## Достаёт ли эффект: цель, клетка назначения, место призыва и концы стены — не дальше SPELL_RANGE от ученика.
static func in_range(board: BoardState, eff: Dictionary) -> bool:
	var pl := board.player()
	if pl == null:
		return true
	var near := func(v) -> bool:
		var s := str(v)
		if s == "" or s == board.player_id or s == "self":
			return true
		var c := board.target_cell(board.resolve_target(s))
		if not board.inside(c):
			c = RulesUtil.str_to_cell(s)
		return not board.inside(c) or RulesUtil.dist(pl.cell, c) <= board.spell_range()
	match str(eff.get("type", "")):
		"teleport":
			return near.call(eff.get("target", "")) and near.call(eff.get("cell", ""))
		"summon":
			return near.call(eff.get("cell", "")) and (str(eff.get("template", "")) != "cloud" or near.call(eff.get("target", "")))
		"wall":
			return near.call(eff.get("target", "")) and near.call(eff.get("cell", ""))
		"hurl":
			return near.call(eff.get("target", "")) and near.call(eff.get("at", ""))
		"order":
			return true   # помощник слышит приказ на любом расстоянии
		"melee":
			return near.call(eff.get("target", ""))
	return near.call(eff.get("target", ""))


## Снаряд от ученика (группа A): урон, толчок, брошенный наколдованный предмет, швырок предмета.
## Остальное (статусы, поверхности, призыв, стены, лечение, приказы) — «магия по области», прямая линия не нужна.
static func needs_line(eff: Dictionary) -> bool:
	match str(eff.get("type", "")):
		"damage", "push", "hurl":
			return true
		"conjure":
			return str(eff.get("mode", "throw")) == "throw"
	return false


## Откуда и куда летит снаряд эффекта: [от, до] или [] (цель — сам ученик или неизвестна).
static func shot_line(board: BoardState, eff: Dictionary) -> Array:
	var pl := board.player()
	if pl == null:
		return []
	var from := pl.cell
	var to_raw = eff.get("target", "")
	if str(eff.get("type", "")) == "hurl":
		var prop := board.get_entity(board.resolve_target(eff.get("target", "")))
		if prop != null:
			from = prop.cell
		to_raw = eff.get("at", "")
	var s := str(to_raw)
	if s == "" or s == board.player_id or s == "self":
		return []
	var c := board.target_cell(board.resolve_target(s))
	if not board.inside(c):
		c = RulesUtil.str_to_cell(s)
	if not board.inside(c) or c == from:
		return []
	return [from, c]


## Прямой выстрел этого эффекта упирается в высокое препятствие.
static func line_blocked(board: BoardState, eff: Dictionary) -> bool:
	if not needs_line(eff):
		return false
	var ln := shot_line(board, eff)
	return not ln.is_empty() and not board.line_clear(ln[0], ln[1])


## Прямой полёт — только эффекты, до цели которых видна линия; непрямой (навесом, сверху...) — все.
static func visible_effects(board: BoardState, effects: Array, path: String) -> Array:
	if path != "direct":
		return effects
	var out: Array = []
	for e in effects:
		if not line_blocked(board, e):
			out.append(e)
	return out


## Непрямой полёт действительно нужен: хоть одна цель снаряда закрыта стеной.
static func indirect_used(board: BoardState, effects: Array, path: String) -> bool:
	if path == "direct":
		return false
	for e in effects:
		if line_blocked(board, e):
			return true
	return false


## Подробное описание: +1 к силе главного удара (лечения, щита) и, с тройки, статус стихии на цель на 1 ход.
static func detail_boost(board: BoardState, effects: Array, detail: int, school: String) -> Array:
	if detail == 0 and not effects.is_empty():
		return plain_cut(effects)
	if detail < Balance.DETAIL_POWER_AT or effects.is_empty():
		return effects
	var out: Array = []
	var done := false
	var side_target := ""
	for e in effects:
		var e2: Dictionary = (e as Dictionary).duplicate(true)
		if not done and str(e2.get("type", "")) in ["damage", "heal", "ward"] and e2.has("power"):
			e2["power"] = int(e2["power"]) + 1
			e2["detail_bonus"] = true
			done = true
			if str(e2["type"]) == "damage":
				side_target = str(e2.get("target", ""))
		out.append(e2)
	if detail >= Balance.DETAIL_SIDE_AT and side_target != "":
		var t := board.get_entity(board.resolve_target(side_target))
		var st := str(Balance.DETAIL_SIDE_STATUS.get(school, "marked"))
		if t != null and t.kind == "enemy" and not t.immune.has(st):
			out.append({"type": "status", "target": t.id, "status": st, "turns": 1, "radius": 0, "detail_side": true})
	return out


## Форма удара применяется к главному (первому) удару: насквозь, крестом или серией.
## Насквозь — только по прямой (непрямой полёт не пробивает); серия — если силы хватает хотя бы на два удара.
static func apply_form(effects: Array, form: String, hits: int, path: String, board: BoardState = null) -> Array:
	var series_more := board.mod("series_hits") if board != null else 0
	var pierce_more := 2 * board.mod("pierce_len") if board != null else 0
	if form == "single" or not Balance.FORMS.has(form):
		return effects
	var out: Array = []
	var done := false
	for e in effects:
		var d: Dictionary = Dictionary(e).duplicate(true)
		if done or str(d.get("type", "")) != "damage" or str(d.get("target", "")) in ["self", BoardState.PLAYER_ID]:
			out.append(d)
			continue
		done = true
		match form:
			"pierce":
				if path == "direct":
					d["pierce"] = Balance.PIERCE_LEN + pierce_more
				out.append(d)
			"cross":
				d["cross"] = Balance.CROSS_ARM + int(d.get("radius", 0))
				d["radius"] = 0
				out.append(d)
			"series":
				var total := roundi(int(d.get("power", 1)) * Balance.SERIES_TOTAL) + series_more
				var n := clampi(mini(hits + series_more, total), 1, Balance.SERIES_MAX + series_more)
				if n < Balance.SERIES_MIN:
					out.append(d)
					continue
				for i in n:
					var h := d.duplicate(true)
					h["power"] = total / n + (1 if i < total % n else 0)
					h["series"] = i + 1
					h["series_of"] = n
					out.append(h)
	return out


## Голая фраза без образа: главный удар (лечение, щит) слабее на PLAIN_POWER_CUT — игра на словах, а не на «огонь в него».
static func plain_cut(effects: Array) -> Array:
	var out: Array = []
	var done := false
	for e in effects:
		var d: Dictionary = Dictionary(e).duplicate(true)
		if not done and str(d.get("type", "")) in ["damage", "heal", "ward"] and d.has("power"):
			d["power"] = maxi(1, int(d["power"]) - Balance.PLAIN_POWER_CUT)
			d["plain_cut"] = true
			done = true
		out.append(d)
	return out


## Улучшения забега: +сила стихии («Сильнее: огонь»), +радиус взрывной магии. Бесплатно — это награда.
static func run_boost(board: BoardState, effects: Array) -> Array:
	if board.mods.is_empty():
		return effects
	var out: Array = []
	for e in effects:
		var d: Dictionary = Dictionary(e).duplicate(true)
		if str(d.get("type", "")) == "damage":
			var s := str(d.get("school", "force"))
			d["power"] = int(d.get("power", 1)) + board.mod("school_power:" + s)
			if s == "blast":
				d["radius"] = maxi(1, int(d.get("radius", 1))) + board.mod("blast_radius")
		out.append(d)
	return out


## Грозовая туча бьёт сквозь стены — в одном заклинании только одна.
static func one_storm(effects: Array) -> Array:
	var out: Array = []
	var storm := false
	for e in effects:
		if str(e.get("type", "")) == "summon" and str(e.get("template", "")) == "cloud":
			if storm:
				continue
			storm = true
		out.append(e)
	return out


## Доплата за многоходовку: каждое действие сверх двух и каждый лишний удар (залп, серия) — +MULTI_EFFECT_MANA.
static func multi_cost(effects: Array) -> int:
	var extra := maxi(0, effects.size() - 2) + maxi(0, shots(effects) - 1)
	return extra * Balance.MULTI_EFFECT_MANA


## Только эффекты в пределах дальности.
static func reachable_effects(board: BoardState, effects: Array) -> Array:
	var out: Array = []
	for e in effects:
		if in_range(board, e):
			out.append(e)
	return out


## Очки одного эффекта (таблица «Эффекты и их очки» из ТЗ).
static func effect_points(eff: Dictionary, player_id: String = BoardState.PLAYER_ID) -> int:
	var radius := int(eff.get("radius", 0))
	match str(eff.get("type", "")):
		"damage":
			return int(eff.get("power", 1)) + 2 * radius + (Balance.PIERCE_PTS if int(eff.get("pierce", 0)) > 0 else 0) \
				+ 2 * int(eff.get("cross", 0))
		"status":
			var sev := int(Balance.STATUS_SEVERITY.get(str(eff.get("status", "")), 1))
			return sev + int(eff.get("turns", 1)) - 1 + 2 * radius
		"push":
			return int(eff.get("distance", 1))
		"surface":
			var extra := maxi(0, int(eff.get("turns", Balance.SURFACE_BASE_TURNS)) - Balance.SURFACE_BASE_TURNS)
			return 1 + 2 * radius + extra / 2
		"heal":
			return int(eff.get("power", 1))
		"ward":
			return int(eff.get("power", 1))
		"teleport":
			return 2 if str(eff.get("target", "")) == player_id else 3
		"use", "order":
			return 1
		"melee":
			return 1 if str(eff.get("school", "")) != "" else 0   # зачарованный удар стоит немного маны
		"summon", "wall", "conjure", "hurl":
			return maxi(1, int(eff.get("pts", 3)))
	return 0


static func points(effects: Array, player_id: String = BoardState.PLAYER_ID) -> int:
	var p := 0
	for e in effects:
		p += effect_points(e, player_id)
	return p


static func cost_for(p: int) -> int:
	return clampi(ceili(p * Balance.COST_MULT), Balance.COST_MIN, Balance.COST_MAX)


static func status_penalty(board: BoardState) -> int:
	var pl := board.player()
	var p := 0
	if pl != null:
		for s in pl.status_list():
			p += int(Balance.PLAYER_STATUS_DC.get(s, 0))
	return mini(p, Balance.PLAYER_STATUS_DC_MAX)


## Карточка заклинания: цена, сложность и всё, из чего они сложились.
static func prepare(board: BoardState, intent: Dictionary, burn: WordBurn) -> Dictionary:
	# дальше SPELL_RANGE слова не долетают (защита для всех путей, не только для ответа ИИ)
	var path := str(intent.get("path", "direct"))
	if not Balance.PATHS.has(path):
		path = "direct"
	var in_reach: Array = reachable_effects(board, intent.get("effects", []))
	var indirect := indirect_used(board, in_reach, path)
	var form := str(intent.get("form", "single"))
	var effects: Array = apply_form(volley(one_storm(visible_effects(board, in_reach, path))), form, int(intent.get("hits", 3)), path, board)
	var pierce_dc := Balance.PIERCE_DC if effects.any(func(x): return int(x.get("pierce", 0)) > 0) else 0
	var keywords: Array = intent.get("keywords", [])
	var p := points(effects, board.player_id)
	var epic_effects: Array = visible_effects(board, reachable_effects(board, intent.get("effects_epic", [])), path) if bool(intent.get("epic", false)) else []
	var epic := not epic_effects.is_empty()
	var creativity := clampi(int(intent.get("creativity", 0)), 0, 3)
	# нет поля образности (тесты) — ни скидки, ни ослабления; ответ ИИ и офлайн-разбор всегда его дают
	var detail := clampi(int(intent.get("detail", -1)), -1, 3)
	var dc_bonus := mini(int(Balance.CREATIVITY_DC[creativity]) + int(Balance.DETAIL_DC[maxi(0, detail)]), Balance.DC_BONUS_MAX)
	var burn_pen := burn.penalty(keywords)
	var fresh := burn.has_fresh(keywords)
	var st_pen := status_penalty(board)
	var dc := Balance.DC_BASE + p + burn_pen + st_pen - dc_bonus - (Balance.FRESH_BONUS if fresh else 0) \
		+ (maxi(0, Balance.INDIRECT_DC - board.mod("indirect_cheap")) if indirect else 0) + pierce_dc
	dc = clampi(dc, Balance.DC_MIN, Balance.DC_MAX)
	var multi := multi_cost(effects)
	var cost := mini(maxi(Balance.COST_MIN, cost_for(p) - board.mod("school_cheap:" + str(intent.get("school", "force")))) + multi, Balance.COST_MAX)
	var all_melee := not effects.is_empty()
	for e in effects:
		if str(e.get("type", "")) != "melee" or str(e.get("school", "")) != "":
			all_melee = false
	if all_melee:
		cost = 0   # пинок и кулак — без маны
	if epic:
		# Легендарное плетение выпивает почти всю ману, даже если не выйдет на полную силу.
		cost = clampi(maxi(cost_for(points(epic_effects, board.player_id)), ceili(board.max_mana * Balance.EPIC_MANA_SHARE)), Balance.COST_MIN, board.max_mana)
	return {
		"title": intent.get("title", ""),
		"school": intent.get("school", "force"),
		"epic": epic,
		"effects_epic": epic_effects,
		"points": p,
		"cost": cost,
		"dc": dc,
		"creativity": creativity,
		"advantage": creativity >= Balance.CREATIVITY_ADVANTAGE,
		"burn_penalty": burn_pen,
		"burning_words": burn.burning_in(keywords),
		"fresh": fresh,
		"status_penalty": st_pen,
		"effects": run_boost(board, detail_boost(board, effects, detail, str(intent.get("school", "force")))),
		"keywords": keywords,
		"path": path,
		"indirect": indirect,
		"detail": maxi(0, detail),
		"dc_bonus": dc_bonus,
		"form": form if Balance.FORMS.has(form) else "single",
		"pierce_dc": pierce_dc,
		"multi_cost": multi,
		"shots": shots(effects),
		"visual": intent.get("visual", {}),
	}


## Сколько выстрелов (ударов уроном) в заклинании.
static func shots(effects: Array) -> int:
	var n := 0
	for e in effects:
		if str(e.get("type", "")) == "damage":
			n += 1
	return n


## Залп: при нескольких ударах каждый слабее (VOLLEY_CUT за каждый лишний), не больше VOLLEY_MAX ударов.
static func volley(effects: Array) -> Array:
	var n := shots(effects)
	if n < 2:
		return effects
	var k := 1.0 - Balance.VOLLEY_CUT * (mini(n, Balance.VOLLEY_MAX) - 1)
	var out: Array = []
	var kept := 0
	for e in effects:
		var d: Dictionary = Dictionary(e).duplicate()
		if str(d.get("type", "")) == "damage":
			kept += 1
			if kept > Balance.VOLLEY_MAX:
				continue
			d["power"] = maxi(1, int(floor(int(d.get("power", 1)) * k)))
			d["volley"] = true
		out.append(d)
	return out


## Вложить в заклинание лишнюю ману (0..MANA_BOOST_MAX, не больше, чем есть сверх цены):
## каждая единица — +1 к силе урона, лечения, щита и брошенного предмета, +1 ход статусу и поверхности.
static func boost(board: BoardState, card: Dictionary, extra: int) -> Dictionary:
	var room := maxi(0, board.mana - int(card.get("cost", 0)))
	var bcap := board.boost_cap()
	extra = clampi(extra, 0, mini(bcap, room))
	var out := card.duplicate(true)
	# залп: сила добавляется каждому выстрелу, поэтому и мана — за каждый (дороже, зато в полную силу)
	var per := maxi(1, int(card.get("shots", 0)))
	extra = clampi(extra, 0, mini(bcap, room / per))
	out["boost"] = extra
	if extra <= 0:
		return out
	out["cost"] = int(card.get("cost", 0)) + extra * per
	var cap := Balance.POWER_MAX + bcap
	for e in out["effects"]:
		var t := str(e.get("type", ""))
		if t in ["damage", "heal", "ward", "conjure"] and e.has("power"):
			e["power"] = mini(int(e["power"]) + extra, cap)
		elif t == "status":
			e["turns"] = mini(int(e.get("turns", 1)) + extra, Balance.STATUS_MAX_TURNS + bcap)
		elif t == "surface":
			e["turns"] = mini(int(e.get("turns", 1)) + extra, Balance.SURFACE_MAX_TURNS + bcap)
	return out


## Бросок и исполнение. forced_roll > 0 подменяет кубик (тесты).
static func execute(board: BoardState, intent: Dictionary, card: Dictionary, burn: WordBurn, forced_roll: int = 0) -> Dictionary:
	var roll := Dice.roll(board.rng, bool(card.get("advantage", false)), forced_roll)
	var natural := int(roll["natural"])
	var dc := int(card["dc"])
	var outcome := Dice.outcome(natural, dc)
	if natural == 19 and board.mod("crit19") > 0 and outcome != "fumble":
		outcome = "crit"   # «Счастливая кость»
	var legend: bool = bool(card.get("epic", false)) and natural >= 20
	var ev: Array = []
	ev.append({"type": "roll", "rolls": roll["rolls"], "natural": natural, "total": natural + Balance.ROLL_BONUS, "dc": dc, "outcome": outcome, "advantage": roll["advantage"], "legend": legend, "epic": bool(card.get("epic", false))})

	var cost := int(card["cost"])
	if outcome == "fail":
		cost = ceili(cost / 2.0)
	pay(board, cost, ev, outcome)

	var school := str(card.get("school", "force"))
	var ctx := {"caster": board.player_id, "mult": 1.0, "extra_turns": 0, "school": school}
	match outcome:
		"crit":
			ctx["mult"] = Balance.CRIT_MULT
			ctx["extra_turns"] = Balance.CRIT_EXTRA_TURNS
			_apply_all(board, card.get("effects_epic", []) if legend else card.get("effects", []), ctx, ev)
			clone_echo(board, card.get("effects", []), ctx, ev)
			var refund := mini(Balance.CRIT_MANA_REFUND, board.max_mana - board.mana)
			if refund > 0:
				board.mana += refund
				ev.append({"type": "mana", "amount": refund, "mana": board.mana, "reason": "crit"})
		"success":
			_apply_all(board, card.get("effects", []), ctx, ev)
			clone_echo(board, card.get("effects", []), ctx, ev)
		"fumble":
			var hp_before := board.player().hp
			var start := ev.size()
			_apply_all(board, fumble_effects(board, intent), ctx, ev)
			ev.append(wild_summary(ev.slice(start), board.player_id, hp_before - board.player().hp))

	burn.commit(intent.get("keywords", []))
	var narration: Dictionary = intent.get("narration", {})
	return {"roll": roll, "outcome": outcome, "legend": legend, "events": ev, "narration": str(narration.get(outcome, ""))}


## Двойник колдует вместе с учеником: те же удары стихией в те же цели, вполсилы, — если он рядом (слышит,
## не дальше CLONE_HEAR) и сам не в ближнем бою (враг вплотную). Далеко — «не слышит», в бою — «занят».
static func clone_echo(board: BoardState, effects: Array, ctx: Dictionary, ev: Array) -> void:
	var pl := board.player()
	for a in board.active_allies():
		if a.def_id != "clone" or not a.is_active() or not pl.is_active():
			continue
		var casts: Array = []
		for eff in effects:
			var t := str(eff.get("type", ""))
			if t != "damage" and t != "status":
				continue
			var tid := str(eff.get("target", ""))
			var te: EntityState = board.get_entity(tid)
			if te != null and (te.kind == "player" or te.kind == "ally" or not te.is_active()):
				continue
			casts.append(eff)
		if casts.is_empty():
			continue
		if RulesUtil.dist(a.cell, pl.cell) > Balance.CLONE_HEAR:
			ev.append({"type": "reaction", "text": "%s слишком далеко — не слышит" % a.name, "cell": a.cell})
			continue
		var engaged := false
		for e in board.active_enemies():
			if RulesUtil.dist(e.cell, a.cell) <= 1:
				engaged = true
		if engaged:
			ev.append({"type": "reaction", "text": "%s отбивается сам — не до того" % a.name, "cell": a.cell})
			continue
		var c2 := ctx.duplicate()
		c2["caster"] = a.id
		for eff in casts:
			var tid := str(eff.get("target", ""))
			var tc := board.target_cell(tid)
			var te2: EntityState = board.get_entity(tid)
			if not board.inside(tc) or RulesUtil.dist(a.cell, tc) > Balance.SPELL_RANGE or (te2 != null and not te2.is_active()):
				continue
			var copy: Dictionary = Dictionary(eff).duplicate()
			if str(copy.get("type", "")) == "damage":
				copy["power"] = maxi(1, int(ceil(int(copy.get("power", 1)) * Balance.CLONE_ECHO)))
			ev.append({"type": "clone_cast", "source": a.id, "target": tid, "cell": tc, "school": str(copy.get("school", ctx.get("school", "force")))})
			ev.append_array(Effects.apply(board, copy, c2))


static func _apply_all(board: BoardState, effects: Array, ctx: Dictionary, ev: Array) -> void:
	for i in effects.size():
		if not board.player().is_active():
			return
		var start := ev.size()
		ev.append_array(Effects.apply(board, effects[i], ctx))
		# номер эффекта: сцена перед его событиями пускает свой снаряд (каждой цели — свой выстрел)
		for k in range(start, ev.size()):
			ev[k]["eff_i"] = i


## Дикая магия: эффекты бьют по ученику, урон по себе не больше FUMBLE_SELF_DAMAGE_MAX.
static func fumble_effects(board: BoardState, intent: Dictionary) -> Array:
	var list: Array = intent.get("fumble", [])
	if list.is_empty():
		var power := 1
		for e in intent.get("effects", []):
			power = maxi(power, int(e.get("power", 1)))
		list = [{"type": "damage", "target": board.player_id, "power": mini(power, Balance.FUMBLE_SELF_DAMAGE_MAX), "radius": 0, "school": intent.get("school", "force")}]
	var out: Array = []
	for raw in list:
		var e: Dictionary = Dictionary(raw).duplicate()
		var t := str(e.get("type", ""))
		# Дикая магия только вредит: лечение и щит наизнанку не превращаются в пользу.
		if t in ["push", "use", "heal", "ward", "summon", "wall", "conjure", "hurl", "order", "melee"]:
			continue
		if t == "surface":
			e["target"] = RulesUtil.cell_to_str(board.player().cell)
		else:
			e["target"] = board.player_id
		e["radius"] = 0
		if t == "damage":
			e["power"] = mini(int(e.get("power", 1)), Balance.FUMBLE_SELF_DAMAGE_MAX)
		out.append(e)
	return out


## Итог дикой магии для журнала и карточки: сколько здоровья и какие статусы она стоила ученику.
static func wild_summary(events: Array, player_id: String, hp_lost: int) -> Dictionary:
	var st: Array = []
	for e in events:
		if str(e.get("type", "")) == "status_add" and str(e.get("target", "")) == player_id:
			st.append(str(e.get("status", "")))
	return {"type": "wild", "hp": maxi(0, hp_lost), "statuses": st}


## Пояснение под исходом на карточке: почему ученик потерял ману или здоровье.
static func outcome_note(outcome: String, events: Array) -> String:
	var mana := 0
	var blood := 0
	var wild := {}
	for e in events:
		match str(e.get("type", "")):
			"pay":
				mana += int(e.get("mana", 0))
				blood += int(e.get("hp", 0))
			"wild":
				wild = e
	var parts := PackedStringArray()
	match outcome:
		"fail":
			parts.append("Провал: сгорела половина цены (−%d маны)" % mana)
		"fumble":
			var w := "Дикая магия: −%d здоровья" % int(wild.get("hp", 0))
			var st: Array = wild.get("statuses", [])
			if not st.is_empty():
				var names := PackedStringArray()
				for s in st:
					names.append(Balance.status_name(str(s)))
				w += ", " + ", ".join(names)
			parts.append(w)
			parts.append("цена −%d маны" % mana)
	if blood > 0:
		parts.append("маны не хватило: −%d здоровья кровью" % blood)
	return "; ".join(parts)


## Оплата маной; нехватка оплачивается здоровьем 1 к 1.
static func pay(board: BoardState, cost: int, ev: Array, outcome: String = "") -> void:
	if cost <= 0:
		return
	var from_mana := mini(cost, board.mana)
	var from_hp := cost - from_mana
	board.mana -= from_mana
	var pl := board.player()
	if from_hp > 0:
		pl.hp -= from_hp
	ev.append({"type": "pay", "mana": from_mana, "hp": from_hp, "mana_left": board.mana, "hp_left": pl.hp, "outcome": outcome})
	if pl.hp <= 0:
		pl.hp = 0
		pl.alive = false
		ev.append({"type": "death", "target": pl.id, "cry": "groan"})

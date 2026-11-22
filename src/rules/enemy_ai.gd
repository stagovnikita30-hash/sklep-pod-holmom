class_name EnemyAI
extends RefCounted
## Ход врагов по правилам, без запросов к ИИ.

const DIRS := [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]


static func take_turn(board: BoardState, e: EntityState) -> Array:
	var ev: Array = []
	if not e.is_active():
		return ev
	ev.append_array(Effects.start_of_turn(board, e))
	if not e.is_active() or not board.player().is_active():
		return ev
	if e.is_controlled():
		var why := ""
		for s in Balance.CONTROL_STATUSES:
			if e.has_status(s):
				why = s
				break
		ev.append({"type": "skip", "target": e.id, "status": why})
	elif e.has_status("feared"):
		_flee(board, e, ev)
	elif e.has_status("charmed"):
		_fight_for_player(board, e, ev)
	elif not e.alerted and not notice(board, e, ev):
		pass  # не заметил ученика — стоит на месте и не поворачивается
	else:
		if not _ability(board, e, ev):
			_hunt(board, e, board.nearest_friend_to(e.cell), ev)
	if e.is_active():
		ev.append_array(Effects.end_of_turn(board, e))
	return ev


## Видит ли враг ученика или его помощника: дистанция SIGHT_RANGE и прямая видимость. Увидел — поднимает тревогу.
static func notice(board: BoardState, e: EntityState, ev: Array) -> bool:
	if e.alerted:
		return true
	if e.has_status("blinded") or e.is_controlled():
		return false
	var friends: Array = [board.player()]
	friends.append_array(board.active_allies())
	for f in friends:
		if f != null and f.is_active() and RulesUtil.dist(e.cell, f.cell) <= Balance.SIGHT_RANGE and board.line_clear_strict(e.cell, f.cell):
			Effects.alert(board, e, ev)
			return true
	return false


## Проверить всех незаметивших (после шага ученика).
static func notice_all(board: BoardState) -> Array:
	var ev: Array = []
	for e in board.active_enemies():
		if not e.alerted:
			notice(board, e, ev)
	return ev


## Заклинание шумит: его слышат враги в радиусе NOISE_RADIUS от ученика.
static func hear_noise(board: BoardState) -> Array:
	var ev: Array = []
	var pl := board.player()
	for e in board.active_enemies():
		if not e.alerted and RulesUtil.dist(e.cell, pl.cell) <= Balance.NOISE_RADIUS:
			Effects.alert(board, e, ev)
	return ev


static func _ready_ability(e: EntityState, name_: String) -> bool:
	return e.abilities.has(name_) and int(e.cooldowns.get(name_, 0)) <= 0


## Умения боссов. Возвращает true, если существо потратило ход на умение.
static func _ability(board: BoardState, e: EntityState, ev: Array) -> bool:
	if e.abilities.is_empty():
		return false
	for k in e.cooldowns.keys():
		e.cooldowns[k] = maxi(0, int(e.cooldowns[k]) - 1)
	var pl := board.player()
	if pl == null or not pl.is_active():
		return false
	var ctx := {"caster": e.id, "mult": 1.0, "extra_turns": 0, "school": "force"}
	if e.abilities.has("link") and not e.link_done:
		var cand: Array = []
		for o in board.active_enemies():
			if o != e and not o.abilities.has("link"):
				cand.append(o)
		cand.sort_custom(func(a, b): return RulesUtil.dist(e.cell, a.cell) < RulesUtil.dist(e.cell, b.cell))
		if not cand.is_empty():
			e.link_done = true
			var ids: Array = []
			for o2 in cand.slice(0, 3):
				ids.append(o2.id)
				o2.linked_by = e.id
			e.link_ids = ids
			ev.append({"type": "link", "source": e.id, "targets": ids})
			Effects.say(e, "taunt", ev)
			return true
	if _ready_ability(e, "telekinesis"):
		var best: EntityState = null
		var best_d := 999
		for p in board.active_props():
			if p.mass > 0 and not p.hanging and not p.wall:
				var d := RulesUtil.dist(p.cell, pl.cell)
				if d < best_d:
					best_d = d
					best = p
		if best != null:
			e.cooldowns["telekinesis"] = 4  # тяжёлые вещи летят реже: раз в четыре хода
			ev.append({"type": "reaction", "text": "%s поднимает «%s» силой мысли" % [e.name, best.name], "cell": best.cell})
			EffectsExt.hurl(board, {"type": "hurl", "target": best.id, "at": pl.id}, ctx, ev)
			return true
	if _ready_ability(e, "hand") and RulesUtil.dist(e.cell, pl.cell) <= 8:
		e.cooldowns["hand"] = 2
		# сначала предупреждение вслух («Моя рука длинная!»), потом удар — игрок успевает понять, что сейчас будет
		Effects.say(e, "warn", ev)
		ev.append({"type": "hand", "source": e.id, "target": pl.id, "cell": pl.cell})
		Effects.deal_damage(board, pl, Balance.HAND_DAMAGE, "force", ev)
		if pl.is_active() and Balance.HAND_PUSH > 0:
			var dir := RulesUtil.sign_dir(e.cell, pl.cell)
			if dir != Vector2i.ZERO:
				Effects.push(board, pl, dir, Balance.HAND_PUSH, ev)
		return true
	if _ready_ability(e, "rocks") and RulesUtil.dist(e.cell, pl.cell) <= 8:
		e.cooldowns["rocks"] = 2
		ev.append({"type": "conjure", "name": "камни", "shape": "rock", "icon": "🪨", "school": "earth", "cell": pl.cell, "count": 3, "from": e.cell})
		Effects.apply_damage(board, {"type": "damage", "target": pl.id, "power": 2, "radius": 1, "school": "earth"}, ctx, ev)
		return true
	return false


## Ход помощника: бьёт ближнего врага; тучи и тотемы действуют на зону.
static func take_ally_turn(board: BoardState, a: EntityState) -> Array:
	var ev: Array = []
	if not a.is_active():
		return ev
	ev.append_array(Effects.start_of_turn(board, a))
	if not a.is_active():
		return ev
	if a.behavior == "zone":
		EffectsExt.zone_tick(board, a, ev)
	elif a.is_controlled():
		var why := ""
		for s in Balance.CONTROL_STATUSES:
			if a.has_status(s):
				why = s
				break
		ev.append({"type": "skip", "target": a.id, "status": why})
	elif a.behavior == "follow":
		# блуждающий факел: держится рядом с учеником, не дерётся
		var pl := board.player()
		if RulesUtil.dist(a.cell, pl.cell) > 1:
			_move_towards(board, a, pl.cell, 1, maxi(1, a.speed), ev)
	elif not a.order.is_empty() and _follow_order(board, a, ev):
		pass
	else:
		var foe: EntityState = null
		var best := 999
		for o in board.active_enemies():
			if o.has_status("charmed"):
				continue
			var d := RulesUtil.dist(a.cell, o.cell)
			if d < best:
				best = d
				foe = o
		if foe != null:
			_hunt(board, a, foe, ev)
	if a.is_active():
		ev.append_array(Effects.end_of_turn(board, a))
	return ev


## Приказ ученика: true — ход занят приказом. Приказ живёт ORDER_TURNS ходов (атака — пока цель жива).
static func _follow_order(board: BoardState, a: EntityState, ev: Array) -> bool:
	var o: Dictionary = a.order
	o["turns"] = int(o.get("turns", 1)) - 1
	if int(o["turns"]) < 0:
		a.order = {}
		return false
	var pl := board.player()
	match str(o.get("mode", "attack")):
		"attack":
			var t: EntityState = board.get_entity(str(o.get("at", "")))
			if t == null or not t.is_active() or t.kind == "ally" or t.kind == "player":
				a.order = {}
				return false
			_hunt(board, a, t, ev)
			return true
		"guard":
			# держится у ученика; кто подошёл к ученику вплотную — того и бьёт
			var foe: EntityState = null
			for e in board.active_enemies():
				if RulesUtil.dist(e.cell, pl.cell) <= 2 and (foe == null or RulesUtil.dist(a.cell, e.cell) < RulesUtil.dist(a.cell, foe.cell)):
					foe = e
			if foe != null:
				_hunt(board, a, foe, ev)
			elif RulesUtil.dist(a.cell, pl.cell) > 1:
				_move_towards(board, a, pl.cell, 1, maxi(1, a.speed), ev)
			return true
		"move":
			var c := board.target_cell(str(o.get("at", "")))
			if not board.inside(c):
				c = RulesUtil.str_to_cell(str(o.get("at", "")))
			if not board.inside(c) or a.cell == c:
				a.order = {}
				return false
			_move_towards(board, a, c, 0, maxi(1, a.speed), ev)
			return true
	return false


## Что враг собирается сделать — для подсказки над фишкой.
static func intent(board: BoardState, e: EntityState) -> Dictionary:
	if not e.is_active():
		return {}
	if e.is_controlled():
		return {"kind": "skip", "text": "Пропуск"}
	if e.has_status("feared"):
		if e.coward:
			return {"kind": "flee", "text": "Бежит!"}
		return {"kind": "flee", "text": "Пятится"}
	if e.has_status("charmed"):
		return {"kind": "charmed", "text": "За тебя"}
	if not e.alerted:
		return {"kind": "idle", "text": "Не заметил"}
	if e.abilities.has("link") and not e.link_done:
		return {"kind": "ability", "text": "Связывает!"}
	for ab in ["telekinesis", "hand", "rocks"]:
		if _ready_ability(e, ab):
			if ab == "telekinesis":
				var has_prop := false
				for p in board.active_props():
					if p.mass > 0 and not p.hanging and not p.wall:
						has_prop = true
				if not has_prop:
					continue
			return {"kind": "ability", "text": {"telekinesis": "Швыряет вещь!", "hand": "Невидимая рука!", "rocks": "Град камней!"}[ab]}
	var pl := board.nearest_friend_to(e.cell)
	if pl == null or not pl.is_active():
		return {}
	var d := RulesUtil.dist(e.cell, pl.cell)
	var who := "" if pl.kind == "player" else " → " + pl.name
	if e.behavior == "ranged" and not e.has_status("blinded") and d <= e.attack_range and board.line_clear(e.cell, pl.cell):
		return {"kind": "shoot", "text": "Выстрел %d%s" % [e.damage, who]}
	if d <= 1:
		return {"kind": "attack", "text": "Удар %d%s" % [e.damage, who]}
	if _steps(e) <= 0:
		return {"kind": "wait", "text": "Ждёт"}
	return {"kind": "move", "text": "Идёт"}


static func _steps(e: EntityState) -> int:
	if e.has_status("rooted"):
		return 0
	if e.has_status("slowed"):
		return e.speed / 2
	return e.speed


## Подойти к цели и ударить; стрелок стреляет, если достаёт.
static func _hunt(board: BoardState, e: EntityState, target: EntityState, ev: Array) -> void:
	if target == null or not target.is_active():
		return
	var ranged := e.behavior == "ranged" and not e.has_status("blinded")
	if ranged and RulesUtil.dist(e.cell, target.cell) <= e.attack_range and board.line_clear(e.cell, target.cell):
		if RulesUtil.dist(e.cell, target.cell) <= 1:
			if e.traits.has("duelist"):
				_melee(board, e, target, ev)
				return
			_step_away(board, e, target.cell, 1, ev)
			if not e.is_active():
				return
		_shoot(board, e, target, ev)
		return
	if not board.melee_ok(e.cell, target.cell):
		var goal_range := e.attack_range if ranged else 1
		var found := _move_towards(board, e, target.cell, goal_range, _steps(e), ev, ranged)
		if not e.is_active():
			return
		if not found and _steps(e) > 0 and _breach(board, e, ev):
			return
	if ranged and RulesUtil.dist(e.cell, target.cell) <= e.attack_range and board.line_clear(e.cell, target.cell):
		_shoot(board, e, target, ev)
	elif board.melee_ok(e.cell, target.cell):   # через угол стены не бьёт
		_melee(board, e, target, ev)


static func _melee(board: BoardState, e: EntityState, target: EntityState, ev: Array) -> void:
	ev.append({"type": "attack", "source": e.id, "target": target.id})
	if e.has_status("blinded") and board.rng.randf() < 0.5:
		ev.append({"type": "miss", "source": e.id, "target": target.id})
		return
	Effects.deal_damage(board, target, e.damage, e.attack_school(), ev)


static func _shoot(board: BoardState, e: EntityState, target: EntityState, ev: Array) -> void:
	ev.append({"type": "shoot", "source": e.id, "target": target.id, "school": e.attack_school()})
	if board.surface_at(target.cell) == "fog" and board.rng.randf() < Balance.FOG_MISS_CHANCE:
		ev.append({"type": "miss", "source": e.id, "target": target.id})
		return
	Effects.deal_damage(board, target, e.damage, e.attack_school(), ev)
	_on_hit(board, e, target, ev)


## Удар колдуна может наложить статус: ледяная чародейка замедляет.
static func _on_hit(board: BoardState, e: EntityState, target: EntityState, ev: Array) -> void:
	if e.hit_status.is_empty() or not target.is_active():
		return
	if board.rng.randf() <= float(e.hit_status.get("chance", 1.0)):
		Effects.add_status(board, target, str(e.hit_status.get("status", "")), RulesUtil.to_int(e.hit_status.get("turns", 1), 1), ev)


## Очарованный враг бьёт ближайшего другого врага.
static func _fight_for_player(board: BoardState, e: EntityState, ev: Array) -> void:
	var best: EntityState = null
	var best_d := 999
	for o in board.active_enemies():
		if o == e or o.has_status("charmed"):
			continue
		var d := RulesUtil.dist(e.cell, o.cell)
		if d < best_d:
			best_d = d
			best = o
	if best == null:
		ev.append({"type": "skip", "target": e.id, "status": "charmed"})
		return
	_hunt(board, e, best, ev)


## Напуганный пятится от ученика; трусливый у края стола сбегает с доски.
static func _flee(board: BoardState, e: EntityState, ev: Array) -> void:
	var pl := board.player()
	if e.coward and RulesUtil.is_edge(e.cell, board.width, board.height):
		_run_off(e, ev)
		return
	_step_away(board, e, pl.cell, maxi(1, _steps(e)), ev)
	if e.is_active() and e.coward and RulesUtil.is_edge(e.cell, board.width, board.height):
		_run_off(e, ev)


static func _run_off(e: EntityState, ev: Array) -> void:
	e.fled = true
	ev.append({"type": "flee", "target": e.id})


static func _step_away(board: BoardState, e: EntityState, from: Vector2i, steps: int, ev: Array) -> void:
	var path: Array = [e.cell]
	for i in steps:
		var best := e.cell
		var best_d := RulesUtil.dist(e.cell, from)
		for d in DIRS:
			var n: Vector2i = e.cell + d
			if board.is_free(n) and board.surface_at(n) != "fire":
				var nd := RulesUtil.dist(n, from)
				if nd > best_d:
					best_d = nd
					best = n
		if best == e.cell:
			break
		e.cell = best
		path.append(best)
	if path.size() > 1:
		ev.append({"type": "move", "target": e.id, "path": path, "kind": "walk"})
		Effects.leave_trail(board, e, path, ev)
		Effects.enter_cell(board, e, ev)


## Поиск пути в ширину с обходом огня (если можно обойти).
static func _move_towards(board: BoardState, e: EntityState, goal: Vector2i, goal_range: int, steps: int, ev: Array, need_los: bool = false) -> bool:
	if steps <= 0:
		return true
	var path := find_path(board, e.cell, goal, goal_range, true, need_los)
	if path.is_empty():
		path = find_path(board, e.cell, goal, goal_range, false, need_los)
	if path.is_empty() and need_los:
		path = find_path(board, e.cell, goal, goal_range, false, false)
	if path.is_empty():
		# Прохода нет: идём к стене, которая мешает, и бьём её.
		var through := find_path(board, e.cell, goal, goal_range, false, false, true)
		if through.is_empty():
			return false
		var stop: Array = [e.cell]
		for c in through:
			if _wall_at(board, c):
				break
			stop.append(c)
			if stop.size() > steps:
				break
		if stop.size() > 1:
			e.cell = stop[stop.size() - 1]
			ev.append({"type": "move", "target": e.id, "path": stop, "kind": "walk"})
			Effects.leave_trail(board, e, stop, ev)
			Effects.enter_cell(board, e, ev)
		_breach(board, e, ev)
		return true
	var walk: Array = [e.cell]
	for i in mini(steps, path.size()):
		walk.append(path[i])
	e.cell = walk[walk.size() - 1]
	ev.append({"type": "move", "target": e.id, "path": walk, "kind": "walk"})
	Effects.leave_trail(board, e, walk, ev)
	Effects.enter_cell(board, e, ev)
	return true


## Прохода нет — враг бьёт стену, которая стоит рядом.
static func _breach(board: BoardState, e: EntityState, ev: Array) -> bool:
	for d in DIRS:
		for w in board.entities_at(e.cell + d):
			if w.kind == "prop" and w.wall and not w.is_terrain():
				ev.append({"type": "attack", "source": e.id, "target": w.id})
				Effects.deal_damage(board, w, maxi(1, e.damage), "physical", ev)
				return true
	return false


## Путь от start (без неё) до первой клетки на расстоянии goal_range от goal.
static func _wall_at(board: BoardState, c: Vector2i) -> bool:
	for w in board.entities_at(c):
		if w.kind == "prop" and w.wall and not w.is_terrain():
			return true
	return false


static func find_path(board: BoardState, start: Vector2i, goal: Vector2i, goal_range: int, avoid_fire: bool, need_los: bool = false, through_walls: bool = false) -> Array:
	var prev := {start: start}
	var queue: Array = [start]
	var found := RulesUtil.INVALID
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		if c != start and RulesUtil.dist(c, goal) <= goal_range and (not need_los or board.line_clear(c, goal)) 				and (goal_range != 1 or not board.corner_blocked(c, goal)):
			found = c
			break
		for d in DIRS:
			var n: Vector2i = c + d
			if prev.has(n) or not (board.is_free(n) or (through_walls and _wall_at(board, n))):
				continue
			if avoid_fire and board.surface_at(n) == "fire":
				continue
			prev[n] = c
			queue.append(n)
	if found == RulesUtil.INVALID:
		return []
	var path: Array = []
	var cur := found
	while cur != start:
		path.push_front(cur)
		cur = prev[cur]
	return path

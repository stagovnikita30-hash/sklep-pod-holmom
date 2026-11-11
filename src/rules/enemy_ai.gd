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
	else:
		_hunt(board, e, board.player(), ev)
	if e.is_active():
		ev.append_array(Effects.end_of_turn(board, e))
	return ev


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
	var pl := board.player()
	if pl == null or not pl.is_active():
		return {}
	var d := RulesUtil.dist(e.cell, pl.cell)
	if e.behavior == "ranged" and not e.has_status("blinded") and d <= e.attack_range:
		return {"kind": "shoot", "text": "Выстрел %d" % e.damage}
	if d <= 1:
		return {"kind": "attack", "text": "Удар %d" % e.damage}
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
	if ranged and RulesUtil.dist(e.cell, target.cell) <= e.attack_range:
		if RulesUtil.dist(e.cell, target.cell) <= 1:
			_step_away(board, e, target.cell, 1, ev)
			if not e.is_active():
				return
		_shoot(board, e, target, ev)
		return
	if RulesUtil.dist(e.cell, target.cell) > 1:
		var goal_range := e.attack_range if ranged else 1
		_move_towards(board, e, target.cell, goal_range, _steps(e), ev)
		if not e.is_active():
			return
	if ranged and RulesUtil.dist(e.cell, target.cell) <= e.attack_range:
		_shoot(board, e, target, ev)
	elif RulesUtil.dist(e.cell, target.cell) <= 1:
		_melee(board, e, target, ev)


static func _melee(board: BoardState, e: EntityState, target: EntityState, ev: Array) -> void:
	ev.append({"type": "attack", "source": e.id, "target": target.id})
	if e.has_status("blinded") and board.rng.randf() < 0.5:
		ev.append({"type": "miss", "source": e.id, "target": target.id})
		return
	Effects.deal_damage(board, target, e.damage, "physical", ev)


static func _shoot(board: BoardState, e: EntityState, target: EntityState, ev: Array) -> void:
	ev.append({"type": "shoot", "source": e.id, "target": target.id})
	if board.surface_at(target.cell) == "fog" and board.rng.randf() < Balance.FOG_MISS_CHANCE:
		ev.append({"type": "miss", "source": e.id, "target": target.id})
		return
	Effects.deal_damage(board, target, e.damage, "physical", ev)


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
		Effects.enter_cell(board, e, ev)


## Поиск пути в ширину с обходом огня (если можно обойти).
static func _move_towards(board: BoardState, e: EntityState, goal: Vector2i, goal_range: int, steps: int, ev: Array) -> void:
	if steps <= 0:
		return
	var path := find_path(board, e.cell, goal, goal_range, true)
	if path.is_empty():
		path = find_path(board, e.cell, goal, goal_range, false)
	if path.is_empty():
		return
	var walk: Array = [e.cell]
	for i in mini(steps, path.size()):
		walk.append(path[i])
	e.cell = walk[walk.size() - 1]
	ev.append({"type": "move", "target": e.id, "path": walk, "kind": "walk"})
	Effects.enter_cell(board, e, ev)


## Путь от start (без неё) до первой клетки на расстоянии goal_range от goal.
static func find_path(board: BoardState, start: Vector2i, goal: Vector2i, goal_range: int, avoid_fire: bool) -> Array:
	var prev := {start: start}
	var queue: Array = [start]
	var found := RulesUtil.INVALID
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		if c != start and RulesUtil.dist(c, goal) <= goal_range:
			found = c
			break
		for d in DIRS:
			var n: Vector2i = c + d
			if prev.has(n) or not board.is_free(n):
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

class_name DripPlateRules
extends RefCounted
## «Капельная плита» (GAME_BIBLE §7.2 «Звук и наблюдение»; DUNGEONS_AND_PUZZLES.md §5.5). Поле плит rows × lanes вдоль
## галереи; капли со свода падают только на плиты-ловушки (traps — [ряд, полоса]): под ними лужица, круги и свой «кап».
## Пройти с входной полосы (перед рядом 0) до выходной (за последним рядом), ни разу не наступив на ловушку, — заслонка
## в конце галереи поднимается. Наступил — шипы, попытка не в счёт, начинать снова со входа.
## Состояния: idle → ready (встал на входную полосу) → run (идёт по полю) → solved (дошёл чисто) или fail (ловушка;
## снова ready — только со входной полосы).


## Где герой: local — точка в осях поля (x — поперёк, 0 — середина; y — вдоль, 0 — край ряда 0).
## Итог {where: entry|field|exit|out, cell: Vector2i(ряд, полоса) или (-1, -1)}.
static func locate(local: Vector2, rows: int, lanes: int, plate: float, entry: float, exit_len: float, side: float = 0.4) -> Dictionary:
	var half := lanes * plate * 0.5
	if absf(local.x) > half + side:
		return {"where": "out", "cell": Vector2i(-1, -1)}
	var len_ := rows * plate
	if local.y < 0.0:
		return {"where": "entry" if local.y >= -entry else "out", "cell": Vector2i(-1, -1)}
	if local.y >= len_:
		return {"where": "exit" if local.y <= len_ + exit_len else "out", "cell": Vector2i(-1, -1)}
	var lane := clampi(int(floor((local.x + half) / plate)), 0, lanes - 1)
	var row := clampi(int(floor(local.y / plate)), 0, rows - 1)
	return {"where": "field", "cell": Vector2i(row, lane)}


static func is_trap(cell: Vector2i, traps: Array) -> bool:
	for t in traps:
		if int(t[0]) == cell.x and int(t[1]) == cell.y:
			return true
	return false


## Переход по новому месту (вызывать, когда место или клетка сменились). Итог {state, event: "" | arm | trap | solved}.
static func step(state: String, where: String, cell: Vector2i, traps: Array) -> Dictionary:
	if state == "solved":
		return {"state": "solved", "event": ""}
	if where == "entry":
		return {"state": "ready", "event": "arm" if state != "ready" else ""}
	if where == "field":
		if is_trap(cell, traps):
			return {"state": "fail", "event": "trap"}
		if state == "ready" or state == "run":
			return {"state": "run", "event": ""}
		return {"state": state, "event": ""}
	if where == "exit" and state == "run":
		return {"state": "solved", "event": "solved"}
	return {"state": state, "event": ""}


## Безопасный путь (по соседним плитам, без диагоналей) от любой плиты ряда 0 до любой плиты последнего ряда.
## [] — пути нет. Решатель для проверки данных и для подсказки F9.
static func safe_path(rows: int, lanes: int, traps: Array) -> Array:
	var prev := {}
	var q: Array = []
	for l in lanes:
		var c := Vector2i(0, l)
		if not is_trap(c, traps):
			q.append(c)
			prev[c] = c
	while not q.is_empty():
		var cur: Vector2i = q.pop_front()
		if cur.x == rows - 1:
			var path: Array = [cur]
			while prev[cur] != cur:
				cur = prev[cur]
				path.push_front(cur)
			return path
		for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(-1, 0)]:
			var n: Vector2i = cur + d
			if n.x < 0 or n.y < 0 or n.x >= rows or n.y >= lanes or prev.has(n) or is_trap(n, traps):
				continue
			prev[n] = cur
			q.append(n)
	return []


## Каждая прямая полоса перекрыта ловушкой (по прямой не пройти — надо смотреть, куда капает).
static func lanes_blocked(rows: int, lanes: int, traps: Array) -> bool:
	for l in lanes:
		var hit := false
		for r in rows:
			if is_trap(Vector2i(r, l), traps):
				hit = true
				break
		if not hit:
			return false
	return true

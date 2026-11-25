class_name DungeonRules
extends RefCounted
## Чистые правила подземелья: карта из букв, прямоугольники комнат, стены и проверка «можно пройти и нельзя застрять».
## Данные — data/crypt.json (формат — в docs/DUNGEON.md).

const DIRS := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]


static func cell(map: Array, c: int, r: int) -> String:
	if r < 0 or r >= map.size():
		return " "
	var row := str(map[r])
	return row[c] if c >= 0 and c < row.length() else " "


## Прямоугольник комнаты в клетках (по букве).
static func room_cells(map: Array, letter: String) -> Rect2i:
	var first := true
	var out := Rect2i()
	for r in map.size():
		for c in str(map[r]).length():
			if cell(map, c, r) == letter:
				out = Rect2i(c, r, 1, 1) if first else out.merge(Rect2i(c, r, 1, 1))
				first = false
	return out


static func edge_key(a: Vector2i, b: Vector2i) -> String:
	var p := a if (a.y < b.y or (a.y == b.y and a.x <= b.x)) else b
	var q := b if p == a else a
	return "%d,%d|%d,%d" % [p.x, p.y, q.x, q.y]


static func vec(v) -> Vector2i:
	return Vector2i(int(v[0]), int(v[1]))


## Проходы по краю клетки: ключ края → запись links.
static func link_map(data: Dictionary) -> Dictionary:
	var out := {}
	for l in data.get("links", []):
		out[edge_key(vec(l["a"]), vec(l["b"]))] = l
	return out


## Все края, где нужна стена: {"pos": Vector2 (в клетках), "horizontal": bool, "a": клетка, "room": буква}.
static func walls(data: Dictionary) -> Array:
	var map: Array = data.get("map", [])
	var links := link_map(data)
	var seen := {}
	var out: Array = []
	for r in map.size():
		for c in str(map[r]).length():
			var me := cell(map, c, r)
			if me == " ":
				continue
			for dir in DIRS:
				var n: Vector2i = Vector2i(c, r) + dir
				if cell(map, n.x, n.y) == me:
					continue
				var key := edge_key(Vector2i(c, r), n)
				if seen.has(key) or links.has(key):
					continue
				seen[key] = true
				out.append({"pos": Vector2(c + dir.x * 0.5, r + dir.y * 0.5), "horizontal": dir.y != 0, "room": me, "inward": -dir,
					"outer": cell(map, n.x, n.y) == " "})
	return out


# ---------------------------------------------------------------- решатель

## Полный обход: можно ли дойти до комнаты goal любым порядком трат ключей. Возвращает
## {"ok", "stuck" (есть порядок, в котором игрок застрянет), "rooms" (достижимые), "why"}.
static func solve(data: Dictionary) -> Dictionary:
	var start := {"rooms": {str(data.get("start", "E")): true}, "opened": {}, "spells": {}, "keys": {}, "got": {}}
	for s in data.get("start_spells", ["fire", "heal"]):
		start["spells"][s] = true
	var memo := {}
	var res := _walk(data, start, memo)
	res["why"] = "" if res["ok"] and not res["stuck"] else ("не дойти до " + str(data.get("goal", "R")) if not res["ok"] else "есть порядок, где игрок застрянет")
	return res


static func _walk(data: Dictionary, st: Dictionary, memo: Dictionary) -> Dictionary:
	_spread(data, st)
	var goal := str(data.get("goal", "R"))
	var key_links: Array = []
	for l in data.get("links", []):
		if str(l["kind"]) != "key" or st["opened"].has(str(l["id"])):
			continue
		var item := str(l.get("item", "key"))
		if int(st["keys"].get(item, 0)) > 0 and _touches(data, st, l):
			key_links.append(l)
	if key_links.is_empty():
		var ok: bool = st["rooms"].has(goal)
		return {"ok": ok, "stuck": not ok, "rooms": st["rooms"].keys()}
	var any_ok := false
	var any_stuck := false
	var rooms: Array = []
	for l in key_links:          # пробуем каждую дверь — все порядки
		var copy := {"rooms": st["rooms"].duplicate(), "opened": st["opened"].duplicate(), "spells": st["spells"].duplicate(),
			"keys": st["keys"].duplicate(), "got": st["got"].duplicate()}
		var item := str(l.get("item", "key"))
		copy["keys"][item] = int(copy["keys"][item]) - 1
		copy["opened"][str(l["id"])] = true
		var sub := _walk(data, copy, memo)
		any_ok = any_ok or sub["ok"]
		any_stuck = any_stuck or sub["stuck"]
		if sub["rooms"].size() > rooms.size():
			rooms = sub["rooms"]
	return {"ok": any_ok, "stuck": any_stuck, "rooms": rooms}


static func _rooms_of(data: Dictionary, l: Dictionary) -> Array:
	var map: Array = data.get("map", [])
	var a := vec(l["a"])
	var b := vec(l["b"])
	return [cell(map, a.x, a.y), cell(map, b.x, b.y)]


static func _touches(data: Dictionary, st: Dictionary, l: Dictionary) -> bool:
	for r in _rooms_of(data, l):
		if st["rooms"].has(r):
			return true
	return false


## Растекаемся по открытым проходам, собираем находки, срабатывают связи — пока что-то меняется.
static func _spread(data: Dictionary, st: Dictionary) -> void:
	var changed := true
	while changed:
		changed = false
		for l in data.get("links", []):
			var kind := str(l["kind"])
			var open: bool = kind == "open" or (kind == "gate" and bool(l.get("open", false))) or st["opened"].has(str(l["id"]))
			if not open:
				continue
			var rs := _rooms_of(data, l)
			for i in 2:
				if st["rooms"].has(rs[i]) and rs[1 - i] != " " and not st["rooms"].has(rs[1 - i]):
					st["rooms"][rs[1 - i]] = true
					changed = true
		for o in data.get("objects", []):
			if str(o.get("type", "")) != "chest" or st["got"].has(str(o["name"])):
				continue
			if not st["rooms"].has(str(o.get("room", ""))):
				continue
			if o.has("after") and not st["rooms"].has(str(o["after"])):
				continue
			st["got"][str(o["name"])] = true
			changed = true
			var item := str(o.get("item", ""))
			if item.begins_with("spell:"):
				st["spells"][item.trim_prefix("spell:")] = true
			else:
				st["keys"][item] = int(st["keys"].get(item, 0)) + 1
		for w in data.get("wires", []):
			if not _wire_ready(data, st, w):
				continue
			for g in w.get("open", []):
				if not st["opened"].has(str(g)):
					st["opened"][str(g)] = true
					changed = true


static func _wire_ready(data: Dictionary, st: Dictionary, w: Dictionary) -> bool:
	var when: Dictionary = w.get("when", {})
	if when.has("clear"):
		return st["rooms"].has(str(when["clear"]))
	if when.has("torches"):
		return bool(st["spells"].get("fire", false)) and _all_in(data, st, when["torches"])
	if when.has("plate"):
		var need := str(w.get("needs", ""))
		return _all_in(data, st, [when["plate"]]) and (need == "" or bool(st["spells"].get(need, false)))
	if when.has("lever"):
		return _all_in(data, st, [when["lever"]])
	return false


static func _all_in(data: Dictionary, st: Dictionary, names: Array) -> bool:
	for nm in names:
		var found := false
		for o in data.get("objects", []):
			if str(o.get("name", "")) == str(nm):
				found = st["rooms"].has(str(o.get("room", "")))
				break
		if not found:
			return false
	return true


## Ошибки в данных: объекты вне своих комнат, проходы не на краю комнат, неизвестные имена. Пусто — всё хорошо.
static func problems(data: Dictionary) -> Array:
	var out: Array = []
	var map: Array = data.get("map", [])
	var names := {}
	for o in data.get("objects", []):
		var nm := str(o.get("name", ""))
		if nm != "" and names.has(nm):
			out.append("повтор имени " + nm)
		names[nm] = true
		var at: Array = o.get("at", [0, 0])
		var here := cell(map, int(round(float(at[0]))), int(round(float(at[1]))))
		if here != str(o.get("room", "")):
			out.append("%s (%s) стоит в «%s», а записан в «%s»" % [nm, str(o.get("type", "")), here, str(o.get("room", ""))])
	var ids := {}
	for l in data.get("links", []):
		if ids.has(str(l["id"])):
			out.append("повтор прохода " + str(l["id"]))
		ids[str(l["id"])] = true
		var a := vec(l["a"])
		var b := vec(l["b"])
		if absi(a.x - b.x) + absi(a.y - b.y) != 1:
			out.append("проход %s не между соседними клетками" % str(l["id"]))
		if cell(map, a.x, a.y) == cell(map, b.x, b.y):
			out.append("проход %s внутри одной комнаты" % str(l["id"]))
	for w in data.get("wires", []):
		for g in w.get("open", []):
			if not ids.has(str(g)):
				out.append("связь открывает неизвестное: " + str(g))
		var when: Dictionary = w.get("when", {})
		for nm in (when.get("torches", []) + ([when["plate"]] if when.has("plate") else []) + ([when["lever"]] if when.has("lever") else [])):
			if not names.has(str(nm)):
				out.append("связь ждёт неизвестное: " + str(nm))
	for l in data.get("locks", []):
		for g in l.get("gates", []):
			if not ids.has(str(g)):
				out.append("замок комнаты закрывает неизвестное: " + str(g))
	return out

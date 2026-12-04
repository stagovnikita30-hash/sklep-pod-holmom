class_name DressRules
extends RefCounted
## Где ставить реквизит в подземельях из клеток (склеп, пещеры — data/crypt.json, data/caves.json → dress;
## DUNGEONS_AND_PUZZLES.md §10.3). Чистая логика: по карте комнат находит места у стен и в углах, вычёркивает
## проходы, предметы сюжета, точки появления и «точки маршрута» (телепорты сценариев, путь бота) и раскладывает
## набор комнаты по её размеру. Карта, проходы, предметы и враги не меняются — реквизит только у стен.
## Выход — список {id, x, z (м), y, yaw, room, kind: wall|corner|ceil}. Детерминированно по зерну.

const DIRS := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]


## Места у стен: {cell, out (направление к стене), room, corner: bool}. Стена — край клетки к чужой букве или пустоте
## без прохода. Угол — клетка, у которой две стены под прямым углом.
static func wall_slots(data: Dictionary) -> Array:
	var map: Array = data.get("map", [])
	var links := DungeonRules.link_map(data)
	var out: Array = []
	for r in map.size():
		for c in str(map[r]).length():
			var me := DungeonRules.cell(map, c, r)
			if me == " ":
				continue
			var sides: Array = []
			for d in DIRS:
				var n: Vector2i = Vector2i(c, r) + d
				if DungeonRules.cell(map, n.x, n.y) == me:
					continue
				if links.has(DungeonRules.edge_key(Vector2i(c, r), n)):
					continue
				sides.append(d)
			for d in sides:
				out.append({"cell": Vector2i(c, r), "out": d, "room": me, "corner": false})
			for i in sides.size():
				for j in range(i + 1, sides.size()):
					var a: Vector2i = sides[i]
					var b: Vector2i = sides[j]
					if a.x * b.x + a.y * b.y == 0:
						out.append({"cell": Vector2i(c, r), "out": a + b, "room": me, "corner": true})
	return out


## Точки, к которым реквизит не подходит (в клетках): проходы, предметы, точки появления, факелы.
static func blockers(data: Dictionary) -> Array:
	var pts: Array = []
	for l in data.get("links", []):
		var a := DungeonRules.vec(l["a"])
		var b := DungeonRules.vec(l["b"])
		pts.append({"at": (Vector2(a) + Vector2(b)) * 0.5, "kind": "link"})
	for o in data.get("objects", []):
		pts.append({"at": Vector2(float(o["at"][0]), float(o["at"][1])), "kind": "obj", "type": str(o.get("type", ""))})
	for k in data.get("spawns", {}).keys():
		var s: Dictionary = data["spawns"][k]
		pts.append({"at": Vector2(float(s["at"][0]), float(s["at"][1])), "kind": "spawn"})
	for t in data.get("torches", []):
		var d: Vector2i = {"n": Vector2i(0, -1), "s": Vector2i(0, 1), "e": Vector2i(1, 0), "w": Vector2i(-1, 0)}[str(t[2])]
		pts.append({"at": Vector2(float(t[0]) + d.x * 0.45, float(t[1]) + d.y * 0.45), "kind": "torch"})
	return pts


## Комнаты, где твёрдого реквизита быть не должно: толкаемые блоки, ящики под ветер, бои с боссом (простор).
static func open_rooms(data: Dictionary) -> Dictionary:
	var out := {}
	for o in data.get("objects", []):
		if str(o.get("type", "")) in ["block", "plate", "spikes", "barrier"]:
			out[str(o.get("room", ""))] = true
	for r in data.get("room_tips", {}).keys():
		if "wind" in data["room_tips"][r]:
			out[str(r)] = true
	for l in data.get("locks", []):
		if str(l.get("boss", "")) != "":
			out[str(l["room"])] = true
	return out


## Раскладка. cfg — data → dress: per_room (сколько чего на клетку зала; at — wall/corner/ceil/any, y — высота, offset_k —
## доля отступа от стены, pad — запас к проходам и предметам в м, turn — разброс поворота в градусах, cluster [от, до] и
## spread — кучка мелочи вокруг места, tall — высокий: держится дальше от факелов), clear (отступы в м),
## offset (от края клетки к центру, м), seed. keep — точки и отрезки маршрута в метрах (телепорты сценариев, путь бота): твёрдое туда не встаёт.
static func layout(data: Dictionary, cfg: Dictionary, keep: Array = []) -> Array:
	var cell := float(data.get("cell", 4.0))
	var origin := Vector2(float(data["origin"][0]), float(data["origin"][1]))
	var clr: Dictionary = cfg.get("clear", {})
	var r_link := float(clr.get("link", 2.8))
	var r_obj := float(clr.get("object", 2.0))
	var r_spawn := float(clr.get("spawn", 2.4))
	var r_torch := float(clr.get("torch", 1.2))
	var r_keep := float(clr.get("route", 1.3))
	var off_wall := float(cfg.get("offset", 0.95))
	var off_corner := float(cfg.get("corner_offset", 1.0))
	var seed_ := int(cfg.get("seed", 7))
	var per: Dictionary = cfg.get("per_room", {})
	var solid_ids: Array = cfg.get("solid", [])
	keep = keep.duplicate()
	for k in cfg.get("keep", []):           # данные: [x, z] — точка, [x1, z1, x2, z2] — отрезок (м)
		keep.append(Vector2(float(k[0]), float(k[1])) if k.size() < 4 else [Vector2(float(k[0]), float(k[1])), Vector2(float(k[2]), float(k[3]))])
	var no_solid := open_rooms(data)
	var bl := blockers(data)
	var slots := wall_slots(data)
	var by_room := {}
	for s in slots:
		var rm := str(s["room"])
		if not by_room.has(rm):
			by_room[rm] = []
		by_room[rm].append(s)
	var sizes := {}
	var map: Array = data.get("map", [])
	for r in map.size():
		for c in str(map[r]).length():
			var me := DungeonRules.cell(map, c, r)
			if me != " ":
				sizes[me] = int(sizes.get(me, 0)) + 1
	var out: Array = []
	var rooms: Array = by_room.keys()
	rooms.sort()
	for rm in rooms:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("%s:%d" % [rm, seed_])
		var cand: Array = by_room[rm].duplicate()
		# перемешать детерминированно
		for i in range(cand.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var t = cand[i]
			cand[i] = cand[j]
			cand[j] = t
		var used := {}
		var n_cells := int(sizes.get(rm, 1))
		var ids: Array = per.keys()
		ids.sort()
		for id in ids:
			var spec: Dictionary = per[id]
			var want := clampi(int(round(float(spec.get("per_cell", 0.0)) * n_cells)), int(spec.get("min", 0)), int(spec.get("max", 99)))
			var solid: bool = id in solid_ids
			if solid and no_solid.has(rm):
				continue
			var where := str(spec.get("at", "wall"))       # wall | corner | ceil
			var got := 0
			for s in cand:
				if got >= want:
					break
				var corner := bool(s["corner"])
				if (where == "corner" or where == "ceil") != corner and where != "any":
					continue
				var key := "%d,%d,%d,%d" % [s["cell"].x, s["cell"].y, s["out"].x, s["out"].y]
				var floor_key := "%d,%d" % [s["cell"].x, s["cell"].y]
				if used.has(key) or (where != "ceil" and used.has(floor_key)):
					continue
				var outv := Vector2(s["out"])
				var off := (off_corner if corner else off_wall) * float(spec.get("offset_k", 1.0))
				var cpos := Vector2(s["cell"]) + outv * (0.5 - off / cell)
				var pad := float(spec.get("pad", 0.0))
				# факел висит на 2 м: низкому реквизиту не мешает, только паутине, клеткам и высоким (tall)
				var tall := where == "ceil" or bool(spec.get("tall", false))
				if not _clear(cpos, bl, cell, r_link + pad, r_obj + pad, r_spawn, r_torch if tall else 0.0, solid or where != "ceil"):
					continue
				var m := Vector2((cpos.x - origin.x) * cell, (cpos.y - origin.y) * cell)
				if solid and not _off_route(m, keep, r_keep):
					continue
				used[key] = true
				if where != "ceil":
					used[floor_key] = true
				var yaw := atan2(-outv.x, -outv.y)          # «лицом» от стены в зал
				var turn := float(spec.get("turn", 0.0))
				if turn > 0.0:
					yaw += deg_to_rad(rng.randf_range(-turn, turn) * 0.5)
				out.append({"id": id, "x": m.x, "z": m.y, "y": float(spec.get("y", 0.0)), "yaw": yaw, "room": rm,
					"kind": where if where != "any" else ("corner" if corner else "wall"), "out": outv})
				# кучка (Ghost of a Tale: мелочь лежит группами по 1–4): ещё несколько таких же рядом, вдоль стены и чуть в зал
				var cl: Array = spec.get("cluster", [1, 1])
				if not solid and where != "ceil":
					var spr := float(spec.get("spread", 0.5))
					var tan := Vector2(-outv.y, outv.x).normalized()
					for _e in rng.randi_range(int(cl[0]), int(cl[1])) - 1:
						var dm := tan * rng.randf_range(-1.6, 1.6) * spr - outv.normalized() * rng.randf_range(0.0, spr)
						out.append({"id": id, "x": m.x + dm.x, "z": m.y + dm.y, "y": float(spec.get("y", 0.0)),
							"yaw": rng.randf() * TAU, "room": rm, "kind": "cluster", "out": outv})
				got += 1
	return out


static func _clear(c: Vector2, bl: Array, cell: float, r_link: float, r_obj: float, r_spawn: float, r_torch: float, strict: bool) -> bool:
	for b in bl:
		var d: float = (c - (b["at"] as Vector2)).length() * cell
		match str(b["kind"]):
			"link":
				if d < r_link:
					return false
			"obj":
				if strict and d < r_obj:
					return false
			"spawn":
				if strict and d < r_spawn:
					return false
			"torch":
				if d < r_torch:
					return false
	return true


## keep — точки (Vector2) или отрезки пути ([Vector2, Vector2]) в метрах.
static func _off_route(m: Vector2, keep: Array, r: float) -> bool:
	for k in keep:
		if seg_dist(m, k) < r:
			return false
	return true


static func seg_dist(m: Vector2, k) -> float:
	if k is Vector2:
		return m.distance_to(k)
	var a: Vector2 = k[0]
	var b: Vector2 = k[1]
	var ab := b - a
	var t := 0.0 if ab.length_squared() < 1e-6 else clampf((m - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return m.distance_to(a + ab * t)

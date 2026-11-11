class_name BoardState
extends RefCounted
## Доска 7×5: фишки, поверхности, мана ученика. Ничего не знает о сцене.

const PLAYER_ID := "player"

var width := Balance.BOARD_W
var height := Balance.BOARD_H
var entities := {}  # id -> EntityState, порядок добавления = порядок хода
var surfaces := {}  # Vector2i -> {"type": String, "turns": int}
var player_id := PLAYER_ID
var mana := Balance.PLAYER_MANA
var max_mana := Balance.PLAYER_MANA
var turn := 1
var rng := RandomNumberGenerator.new()


func player() -> EntityState:
	return entities.get(player_id)


func get_entity(id: String) -> EntityState:
	return entities.get(id)


func add_entity(e: EntityState) -> void:
	entities[e.id] = e


func inside(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < width and c.y < height


## Активная фишка, занимающая клетку (висящие предметы клетку не занимают).
func blocker_at(c: Vector2i) -> EntityState:
	for e in entities.values():
		if e.is_active() and e.blocks and e.cell == c:
			return e
	return null


## Любая активная фишка в клетке, включая висящие предметы.
func entities_at(c: Vector2i) -> Array:
	var out: Array = []
	for e in entities.values():
		if e.is_active() and e.cell == c:
			out.append(e)
	return out


func is_free(c: Vector2i) -> bool:
	return inside(c) and blocker_at(c) == null


## Существа и стоящие предметы в клетках (висящие предметы не задеваются).
func targets_in_cells(cells: Array) -> Array:
	var out: Array = []
	for e in entities.values():
		if e.is_active() and not e.hanging and cells.has(e.cell):
			out.append(e)
	return out


func active_enemies() -> Array:
	var out: Array = []
	for e in entities.values():
		if e.kind == "enemy" and e.is_active():
			out.append(e)
	return out


func active_props() -> Array:
	var out: Array = []
	for e in entities.values():
		if e.kind == "prop" and e.is_active():
			out.append(e)
	return out


## Враги, которые ещё мешают пройти комнату (очарованные тоже считаются — чары спадут).
func hostile_count() -> int:
	return active_enemies().size()


func surface_at(c: Vector2i) -> String:
	if surfaces.has(c):
		return str(surfaces[c]["type"])
	return ""


func set_surface(c: Vector2i, type: String, turns: int) -> void:
	if inside(c):
		surfaces[c] = {"type": type, "turns": turns}


func clear_surface(c: Vector2i) -> void:
	surfaces.erase(c)


## Связное пятно одной поверхности (соседи по сторонам).
func connected_surface(start: Vector2i, type: String) -> Array:
	var out: Array = []
	if surface_at(start) != type:
		return out
	var queue: Array = [start]
	var seen := {start: true}
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		out.append(c)
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if not seen.has(n) and surface_at(n) == type:
				seen[n] = true
				queue.append(n)
	return out


func nearest_enemy_to(c: Vector2i) -> EntityState:
	var best: EntityState = null
	var best_d := 999
	for e in active_enemies():
		var d := RulesUtil.dist(c, e.cell)
		if d < best_d:
			best_d = d
			best = e
	return best


## Свободная клетка, ближайшая к желаемой (для переноса).
func nearest_free(c: Vector2i) -> Vector2i:
	if is_free(c):
		return c
	for r in range(1, maxi(width, height)):
		for cc in RulesUtil.cells_in_radius(c, r, width, height):
			if RulesUtil.dist(cc, c) == r and is_free(cc):
				return cc
	return RulesUtil.INVALID


## Найти фишку по id, имени или клетке. Пустая строка, если не нашли.
func resolve_target(v) -> String:
	var s := str(v).strip_edges()
	if s == "":
		return ""
	var low := s.to_lower()
	if low in ["self", "player", "me", "caster", "ученик", "себя", "себе", "я", "меня"]:
		return player_id
	var e: EntityState = entities.get(s)
	if e != null and e.is_active():
		return s
	for id in entities.keys():
		var x: EntityState = entities[id]
		if x.is_active() and (str(id).to_lower() == low or x.name.to_lower() == low):
			return id
	var c := RulesUtil.str_to_cell(s)
	if c != RulesUtil.INVALID:
		return RulesUtil.cell_to_str(c)
	for id in entities.keys():
		var x: EntityState = entities[id]
		if x.is_active() and str(id).to_lower().begins_with(low):
			return id
	return ""


## Клетка цели: клетка фишки или разобранная строка «C3».
func target_cell(target: String) -> Vector2i:
	var e: EntityState = entities.get(target)
	if e != null:
		return e.cell
	return RulesUtil.str_to_cell(target)


func duplicate_state() -> BoardState:
	var b := BoardState.new()
	b.width = width
	b.height = height
	b.player_id = player_id
	b.mana = mana
	b.max_mana = max_mana
	b.turn = turn
	b.rng.seed = rng.seed
	b.rng.state = rng.state
	for id in entities.keys():
		b.entities[id] = (entities[id] as EntityState).duplicate_state()
	b.surfaces = surfaces.duplicate(true)
	return b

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
## Модификаторы забега (RunState.mods): пройденные комнаты, улучшения из сундуков.
var mods := {}


func mod(key: String) -> int:
	return int(mods.get(key, 0))


## Дальность заклинаний с улучшением «Громкий голос».
func spell_range() -> int:
	return Balance.SPELL_RANGE + 2 * mod("range")


## Сколько маны можно вложить сверх цены: растёт по мере забега и с «Щедрой рукой».
func boost_cap() -> int:
	return Balance.MANA_BOOST_MAX + mod("rooms") / Balance.BOOST_PER_ROOMS + mod("boost_more")
var turn := 1
## Шагов ученика, оставшихся в этом ходу.
var moves_left := Balance.MOVE_POINTS
var rng := RandomNumberGenerator.new()
## Павшие враги этой комнаты: из них можно поднять нежить. {def_id, name, model, color, max_hp, damage, behavior, range, speed}
var corpses: Array = []
## Что выпало из павших врагов за комнату и ещё не забрано в сумку забега (main забирает после каждого хода).
var loot: Array = []
## Ключ от двери этой комнаты выпал (с босса или с того, кто его нёс) — дверь открыта.
var key_dropped := false
## Таблицы из data/: summons, props, enemies. Заполняет Encounter.setup.
var defs := {}
var _next_id := 1
## Скалы карты (terrain_wall) — по клетке; они не двигаются и не гибнут, поэтому их не перебирают в каждом поиске.
var terrain := {}
## Уступы: клетки пола на ступень выше (только вид и высота фигурок; ходить можно).
var heights := {}
## Тупики и пещерки уровня: там лежат останки прежних искателей (только вид).
var nooks: Array = []
## Все остальные фишки по порядку добавления (порядок хода).
var _dyn: Array = []


func player() -> EntityState:
	return entities.get(player_id)


func get_entity(id: String) -> EntityState:
	return entities.get(id)


func add_entity(e: EntityState) -> void:
	entities[e.id] = e
	if e.is_terrain():
		terrain[e.cell] = e
	else:
		_dyn.append(e)


## Фишки без скал карты: существа, предметы, магические стены.
func movers() -> Array:
	return _dyn


func inside(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < width and c.y < height


## Активная фишка, занимающая клетку (висящие предметы клетку не занимают).
func blocker_at(c: Vector2i) -> EntityState:
	if terrain.has(c):
		return terrain[c]
	for e in _dyn:
		if e.is_active() and e.blocks and e.cell == c:
			return e
	return null


## Любая активная фишка в клетке, включая висящие предметы.
func entities_at(c: Vector2i) -> Array:
	var out: Array = []
	if terrain.has(c):
		out.append(terrain[c])
	for e in _dyn:
		if e.is_active() and e.cell == c:
			out.append(e)
	return out


func is_free(c: Vector2i) -> bool:
	return inside(c) and blocker_at(c) == null


## Существа и стоящие предметы в клетках (висящие предметы не задеваются).
func targets_in_cells(cells: Array) -> Array:
	var out: Array = []
	for c in cells:
		if terrain.has(c):
			out.append(terrain[c])
	for e in _dyn:
		if e.is_active() and not e.hanging and cells.has(e.cell):
			out.append(e)
	return out


func active_enemies() -> Array:
	var out: Array = []
	for e in _dyn:
		if e.kind == "enemy" and e.is_active():
			out.append(e)
	return out


func active_allies() -> Array:
	var out: Array = []
	for e in _dyn:
		if e.kind == "ally" and e.is_active():
			out.append(e)
	return out


## Новый уникальный id для призванного существа или предмета.
func new_id(prefix: String) -> String:
	while entities.has("%s_%d" % [prefix, _next_id]):
		_next_id += 1
	var id := "%s_%d" % [prefix, _next_id]
	_next_id += 1
	return id


## Прямая видимость: путь не перекрывает высокое препятствие — скала, колонна, наколдованная стена,
## высокий предмет (статуя, шкаф). Низкие (кладка, бочки, ящики) выстрел пропускают.
func line_clear(a: Vector2i, b: Vector2i) -> bool:
	# взгляд взаимный: «он меня видит — я его вижу». Линия по клеткам из A в B и из B в A идёт по разным клеткам,
	# поэтому видно, если свободна хотя бы одна из них.
	return _line_clear_dir(a, b) or _line_clear_dir(b, a)


## Строгая видимость — для «враг заметил»: свободны обе линии (A→B и B→A). Из-за угла стены не замечают
## (капитан 23.11: гоблин увидел ученика «из-под угла»).
func line_clear_strict(a: Vector2i, b: Vector2i) -> bool:
	return _line_clear_dir(a, b) and _line_clear_dir(b, a)


## Соседи по диагонали, а между ними угол высокой стены — ударить нельзя (стена мешает).
func corner_blocked(a: Vector2i, b: Vector2i) -> bool:
	if absi(a.x - b.x) != 1 or absi(a.y - b.y) != 1:
		return false
	for c in [Vector2i(b.x, a.y), Vector2i(a.x, b.y)]:
		var t: EntityState = terrain.get(c)
		if t != null and t.def_id == "terrain_wall":
			return true
	return false


## Достаёт ли ближним ударом: вплотную и не через угол стены.
func melee_ok(a: Vector2i, b: Vector2i) -> bool:
	return RulesUtil.dist(a, b) <= 1 and not corner_blocked(a, b)


func _line_clear_dir(a: Vector2i, b: Vector2i) -> bool:
	var cells := RulesUtil.line_cells(a, b)
	for i in range(1, cells.size() - 1):
		var t: EntityState = terrain.get(cells[i])
		if t != null and t.def_id == "terrain_wall":
			return false
		for e in entities_at(cells[i]):
			if e.kind == "prop" and not e.is_terrain() and (e.wall or e.tall):
				return false
	return true


## Клетки низкой кладки (рисуются отдельно от скал).
func low_walls() -> Array:
	var out: Array = []
	for c in terrain.keys():
		if terrain[c].def_id == "terrain_low":
			out.append(c)
	return out


## Клетки скал.
func high_walls() -> Array:
	var out: Array = []
	for c in terrain.keys():
		if terrain[c].def_id == "terrain_wall":
			out.append(c)
	return out


## Что видит ученик: круг радиуса SIGHT_RADIUS вокруг него — сквозь стены (как туман войны в стратегиях).
## Радиус обзора ученика: блуждающий факел рядом расширяет его.
func sight_radius() -> int:
	for e in active_allies():
		if e.def_id == "torch":
			return Balance.SIGHT_RADIUS + Balance.TORCH_SIGHT
	return Balance.SIGHT_RADIUS


## Видит ли ученик это существо: в круге обзора и не за стеной (как туман на столе). Невидимые враги молчат,
## от невидимых можно ходить свободно.
func seen_by_player(e: EntityState) -> bool:
	if e == null or e.kind != "enemy":
		return true
	var pl := player()
	return pl == null or (Vector2(e.cell - pl.cell).length() <= sight_radius() + 0.5 and line_clear(pl.cell, e.cell))


func visible_cells(from: Vector2i, radius: int = -1) -> Dictionary:
	if radius < 0:
		radius = sight_radius()
	var out := {}
	for y in range(from.y - radius, from.y + radius + 1):
		for x in range(from.x - radius, from.x + radius + 1):
			var c := Vector2i(x, y)
			if not inside(c) or Vector2(c - from).length() > radius + 0.5:
				continue
			if not line_clear(from, c):
				continue   # за стеной — темнота: видно только то, до чего прямая линия взгляда
			out[c] = true
	return out


func active_props() -> Array:
	var out: Array = []
	for e in _dyn:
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


## Ближайшая цель для врага: ученик или его помощник (при равенстве — помощник, он прикрывает).
func nearest_friend_to(c: Vector2i) -> EntityState:
	var best: EntityState = null
	var best_score := 999.0
	var pl := player()
	if pl != null and pl.is_active():
		best = pl
		best_score = float(RulesUtil.dist(c, pl.cell))
	for a in active_allies():
		var score := float(RulesUtil.dist(c, a.cell)) - 0.5
		if a.traits.has("taunt"):
			score -= 2.0
		if score < best_score:
			best_score = score
			best = a
	return best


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
## Цель по ссылке ИИ: id («witch_2»), имя («Чёрная ведьма»), вид («witch»), часть имени («ведьма») или клетка.
## Если под имя подходят несколько фишек (две ведьмы), берётся prefer (выбранная кликом), иначе ближайшая
## к ученику. Раньше бралась первая по списку — и заклинание улетало в дальнюю ведьму («Слишком далеко»).
func resolve_target(v, prefer: String = "") -> String:
	var s := str(v).strip_edges()
	if s == "":
		return ""
	var low := s.to_lower()
	if low in ["self", "player", "me", "caster", "ученик", "себя", "себе", "я", "меня"]:
		return player_id
	var e: EntityState = entities.get(s)
	if e != null and e.is_active():
		return s
	var exact: Array = []
	for id in entities.keys():
		var x: EntityState = entities[id]
		if x.is_active() and (str(id).to_lower() == low or x.name.to_lower() == low or x.def_id.to_lower() == low):
			exact.append(id)
	if not exact.is_empty():
		return _best_of(exact, prefer)
	var c := RulesUtil.str_to_cell(s)
	if c != RulesUtil.INVALID:
		return RulesUtil.cell_to_str(c)
	var loose: Array = []
	for id in entities.keys():
		var x: EntityState = entities[id]
		if x.is_active() and (str(id).to_lower().begins_with(low) or (low.length() >= 4 and x.name.to_lower().contains(low))):
			loose.append(id)
	return _best_of(loose, prefer) if not loose.is_empty() else ""


## Из нескольких подходящих: выбранная кликом, иначе ближайшая к ученику.
func _best_of(ids: Array, prefer: String) -> String:
	if prefer != "" and ids.has(prefer):
		return prefer
	var pl := player()
	var best := str(ids[0])
	if pl == null:
		return best
	var bd := 1 << 30
	for id in ids:
		var d := RulesUtil.dist(pl.cell, (entities[id] as EntityState).cell)
		if d < bd:
			bd = d
			best = str(id)
	return best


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
	b.moves_left = moves_left
	b.rng.seed = rng.seed
	b.rng.state = rng.state
	for id in entities.keys():
		b.add_entity((entities[id] as EntityState).duplicate_state())
	b.surfaces = surfaces.duplicate(true)
	b.heights = heights.duplicate()
	b.nooks = nooks.duplicate()
	b.corpses = corpses.duplicate(true)
	b.defs = defs
	b._next_id = _next_id
	return b

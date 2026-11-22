class_name Encounter
extends RefCounted
## Одна комната: доска, тлеющие слова, порядок хода. Чистая логика, без сцены и сети.
## Каждый шаг возвращает список событий, который сцена потом проигрывает.

var board: BoardState
var burn := WordBurn.new()
var room := {}
var result := ""  # "" / win / lose
## Босс комнаты ещё не вышел: {"def", "cell", "line", "retinue": [...]}. Выходит, когда побеждены все обычные враги.
var boss_pending := {}
## Проход в следующую комнату (клетка у края карты) и открыт ли он: комната зачищена — иди к проходу.
var exit_cell := RulesUtil.INVALID
var exit_open := false
var boss_id := ""


## room: data/rooms/*.json; enemy_defs и prop_defs: data/enemies.json и data/props.json.
## carry: {"hp": здоровье из прошлой комнаты, "burn": WordBurn забега} — оба необязательны.
## student_def — реплики и голос Ученика (data/narration.json → student); пусто — Ученик молчит.
func setup(room_data: Dictionary, enemy_defs: Dictionary, prop_defs: Dictionary, rng_seed: int = -1, carry: Dictionary = {}, summon_defs: Dictionary = {}, student_def: Dictionary = {}) -> void:
	room = room_data
	board = BoardState.new()
	board.defs = {"enemies": enemy_defs, "props": prop_defs, "summons": summon_defs}
	# карта символами: «#» — скала, «=» — низкая кладка (не пройти, можно стрелять), «.» — пол; размер берётся из неё
	var rows: Array = room_data.get("map", [])
	var map_w := 0
	for r in rows:
		map_w = maxi(map_w, str(r).length())
	board.width = clampi(map_w if map_w > 0 else RulesUtil.to_int(room_data.get("width", Balance.BOARD_W), Balance.BOARD_W), 3, RulesUtil.COLS.length())
	board.height = clampi(rows.size() if not rows.is_empty() else RulesUtil.to_int(room_data.get("height", Balance.BOARD_H), Balance.BOARD_H), 3, RulesUtil.MAX_ROWS)
	burn = carry.get("burn", WordBurn.new())
	result = ""
	if rng_seed >= 0:
		board.rng.seed = rng_seed
	else:
		board.rng.randomize()
	var pl := EntityState.new()
	pl.id = BoardState.PLAYER_ID
	pl.kind = "player"
	pl.def_id = "player"
	pl.name = str(room_data.get("player_name", "Ученик"))
	var mods: Dictionary = carry.get("mods", {})
	board.mods = mods.duplicate()
	pl.max_hp = RulesUtil.to_int(room_data.get("player_hp", Balance.PLAYER_HP), Balance.PLAYER_HP) + int(mods.get("max_hp", 0))
	pl.hp = pl.max_hp
	pl.cell = _cell(room_data.get("player", "A3"), Vector2i(0, 2))
	pl.color = "#5b7cfa"
	pl.model = "wizard"
	pl.mesh = Balance.PLAYER_MESH
	pl.weapon = "staff"   # посох в руке модели: стоит на земле, колдует свободная рука
	pl.walk_amp = 0.3
	pl.mesh_h = 1.0
	pl.lines = Dictionary(student_def.get("lines", {})).duplicate(true)
	pl.voice = Dictionary(student_def.get("voice", {"mute": true})).duplicate(true)
	if carry.has("hp"):
		pl.hp = clampi(int(carry["hp"]), 1, pl.max_hp)
	board.add_entity(pl)
	board.max_mana = RulesUtil.to_int(room_data.get("player_mana", Balance.PLAYER_MANA), Balance.PLAYER_MANA) + int(mods.get("max_mana", 0))
	burn.cut = int(mods.get("burn_short", 0))
	board.mana = board.max_mana
	var counters := {}
	_counters = counters
	boss_pending = Dictionary(room_data.get("boss", {})).duplicate(true)
	exit_cell = _cell(room_data.get("exit", ""), RulesUtil.INVALID)
	exit_open = false
	board.heights.clear()
	board.nooks.clear()
	for nc in room_data.get("nooks", []):
		var ncc := _cell(nc, RulesUtil.INVALID)
		if ncc != RulesUtil.INVALID:
			board.nooks.append(ncc)
	for hc in room_data.get("heights", []):
		var cc := _cell(hc, RulesUtil.INVALID)
		if cc != RulesUtil.INVALID:
			board.heights[cc] = 1
	boss_id = ""
	for item in room_data.get("enemies", []):
		_spawn(item, enemy_defs, "enemy", counters)
	for item in room_data.get("props", []):
		_spawn(item, prop_defs, "prop", counters)
	var tcount := 0
	for item in room_data.get("blocked", []):
		tcount = _block(str(item), prop_defs, tcount)
	for y in rows.size():
		var line := str(rows[y])
		for x in line.length():
			if line[x] == "#":
				tcount = _block(RulesUtil.cell_to_str(Vector2i(x, y)), prop_defs, tcount)
			elif line[x] == "=":
				tcount = _block(RulesUtil.cell_to_str(Vector2i(x, y)), prop_defs, tcount, "terrain_low")
	for item in room_data.get("allies", []):
		_spawn(item, summon_defs, "ally", counters)
	for s in room_data.get("surfaces", []):
		var c := _cell(s.get("cell", ""), RulesUtil.INVALID)
		var t := str(s.get("type", ""))
		if c != RulesUtil.INVALID and Balance.SURFACES.has(t):
			for cc in RulesUtil.cells_in_radius(c, RulesUtil.to_int(s.get("radius", 0), 0), board.width, board.height):
				board.set_surface(cc, t, RulesUtil.to_int(s.get("turns", 99), 99))
	_assign_key_holder()
	reset_moves()   # пока никто не заметил — разведка, шаги длинные


## Стены карты: «H1» или прямоугольник «H1-K4». Непроходимы; разрушить нельзя. Скала (terrain_wall) не пропускает
## выстрел, низкая кладка (terrain_low, «=» в карте) пропускает.
func _block(spec: String, prop_defs: Dictionary, n: int, def_id: String = "terrain_wall") -> int:
	if not prop_defs.has(def_id):
		return n
	var parts := spec.split("-")
	var a := _cell(parts[0], RulesUtil.INVALID)
	var b := _cell(parts[parts.size() - 1], RulesUtil.INVALID)
	if a == RulesUtil.INVALID or b == RulesUtil.INVALID:
		return n
	for y in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
		for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
			var c := Vector2i(x, y)
			if board.inside(c) and board.blocker_at(c) == null:
				n += 1
				board.add_entity(EntityState.from_def("terrain_%d" % n, def_id, prop_defs[def_id], "prop", c))
	return n


## Шаги ученика на этот ход: замедление режет (но шаг в одну клетку остаётся — иначе из грязи и со льда не выйти), путы и оглушение отнимают.
func reset_moves() -> void:
	var pl := board.player()
	var n := Balance.MOVE_POINTS
	if exploring():
		n = Balance.EXPLORE_STEPS
	if pl.has_status("slowed"):
		n = maxi(1, n / 2)
	if pl.has_status("rooted") or pl.is_controlled():
		n = 0
	board.moves_left = n


## Разведка: рядом (в круге обзора) нет врага, который заметил ученика, — ходить можно далеко, ход не кончается.
func exploring() -> bool:
	var pl := board.player()
	for e in board.active_enemies():
		# бой — только пока заметивший ученика враг виден (в обзоре и не за стеной); остальные не знают, где он, — гуляй
		if e.alerted and board.seen_by_player(e):
			return false
	return true


## Клетки, куда ученик может дойти в этом ходу.
func reachable() -> Array:
	var out: Array = []
	var start := board.player().cell
	var dist := {start: 0}
	var queue: Array = [start]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		if int(dist[c]) >= board.moves_left:
			continue
		for d in EnemyAI.DIRS:
			var n: Vector2i = c + d
			if dist.has(n) or not board.is_free(n) or board.surface_at(n) in ["fire", "lava"]:
				continue
			dist[n] = int(dist[c]) + 1
			out.append(n)
			queue.append(n)
	return out


## Шаг ученика по доске: события хода или пустой список, если дойти нельзя.
func move_player(dest: Vector2i) -> Array:
	var ev: Array = []
	if result != "" or not board.player().is_active() or board.moves_left <= 0:
		return ev
	var start := board.player().cell
	if dest == start or not board.is_free(dest):
		return ev
	var path := EnemyAI.find_path(board, start, dest, 0, true)
	if path.is_empty() or path.size() > board.moves_left or board.surface_at(dest) in ["fire", "lava"]:
		return ev
	var walk: Array = [start]
	walk.append_array(path)
	board.player().cell = dest
	var was_exploring := exploring()
	board.moves_left -= path.size()
	ev.append({"type": "move", "target": board.player_id, "path": walk, "kind": "walk"})
	Effects.enter_cell(board, board.player(), ev)
	ev.append_array(EnemyAI.notice_all(board))  # вышел из-за угла — враги видят
	if was_exploring:
		if exploring():
			reset_moves()   # разведка: шаги не кончаются, пока никто не заметил
		else:
			reset_moves()   # заметили — дальше по ходам, но этот ход полный: можно выйти из-за стены и драться
	if exit_open and dest == exit_cell:
		result = "win"
		ev.append({"type": "reaction", "text": "Ученик уходит в проход — глубже", "cell": dest})
	elif not exit_open and board.inside(exit_cell) and RulesUtil.dist(dest, exit_cell) <= 1:
		ev.append({"type": "reaction", "text": locked_text(), "cell": exit_cell})
	return add_replies(ev)


var _counters := {}


func _spawn(item: Dictionary, defs: Dictionary, kind: String, counters: Dictionary) -> EntityState:
	var def_id := str(item.get("def", ""))
	if not defs.has(def_id):
		push_warning("Нет записи '%s' в данных" % def_id)
		return null
	var c := _cell(item.get("cell", ""), RulesUtil.INVALID)
	if c == RulesUtil.INVALID:
		return null
	counters[def_id] = int(counters.get(def_id, 0)) + 1
	var id := str(item.get("id", "%s_%d" % [def_id, counters[def_id]]))
	var e := EntityState.from_def(id, def_id, defs[def_id], kind, c)
	# правка чисел под комнату: {"def": "goblin", "cell": "F4", "hp": 4, "damage": 1}
	if item.has("hp"):
		e.max_hp = RulesUtil.to_int(item["hp"], e.max_hp)
		e.hp = e.max_hp
	if item.has("damage"):
		e.damage = RulesUtil.to_int(item["damage"], e.damage)
	if item.has("speed"):
		e.speed = RulesUtil.to_int(item["speed"], e.speed)
	if item.has("range"):
		e.attack_range = RulesUtil.to_int(item["range"], e.attack_range)
	if item.has("behavior"):
		e.behavior = str(item["behavior"])   # «melee» — культисты Связующего сбегаются врукопашную
	if item.has("name"):
		e.name = str(item["name"])
	if item.has("lifetime"):
		e.lifetime = RulesUtil.to_int(item["lifetime"], e.lifetime)
	# враги сначала не знают об ученике; «alerted»: true у врага или комнаты — уже настороже
	e.alerted = RulesUtil.to_bool(item.get("alerted", room.get("alerted", false)), false)
	board.add_entity(e)
	return e


func _cell(v, d: Vector2i) -> Vector2i:
	var c := RulesUtil.str_to_cell(str(v))
	return d if c == RulesUtil.INVALID else c


## Шаг 3 хода: карточка заклинания (цена, сложность).
func prepare(intent: Dictionary, boost: int = 0) -> Dictionary:
	var card := SpellResolver.prepare(board, intent, burn)
	return SpellResolver.boost(board, card, boost) if boost > 0 else card


## Шаг 4: бросок, оплата, эффекты; затем статусы ученика тикают.
func cast(intent: Dictionary, card: Dictionary, forced_roll: int = 0) -> Dictionary:
	var eaten: Array = card.get("burning_words", [])
	var res := SpellResolver.execute(board, intent, card, burn, forced_roll)
	# Пожиратель слов кормится повторами: каждое тлеющее слово лечит его.
	if not eaten.is_empty():
		for e in board.active_enemies():
			if e.traits.has("word_eater"):
				res["events"].append({"type": "reaction", "text": "%s пожирает тлеющее слово" % e.name, "cell": e.cell})
				var amount := mini(Balance.WORD_EATER_HEAL * eaten.size(), e.max_hp - e.hp)
				if amount > 0:
					e.hp += amount
					res["events"].append({"type": "heal", "target": e.id, "amount": amount, "hp": e.hp})
	# шум заклинания и всё, что задело врагов, будит их
	res["events"].append_array(EnemyAI.hear_noise(board))
	var pl := board.player()
	# враг пал от заклинания — Ученик иногда радуется вслух (не каждый раз, чтобы не надоедало)
	for x in res["events"]:
		if str(x.get("type", "")) == "death" and board.get_entity(str(x.get("target", ""))) != null 				and board.get_entity(str(x.get("target", ""))).kind == "enemy":
			if pl.is_active() and board.rng.randf() < Balance.STUDENT_KILL_LINE_CHANCE:
				Effects.say(pl, "kill", res["events"])
			break
	if pl.is_active():
		res["events"].append_array(Effects.end_of_turn(board, pl))
	res["events"].append_array(_check())
	return res


## Шаг 5: ходят враги.
func enemy_phase() -> Array:
	var ev: Array = []
	if result != "":
		return ev
	for e in board.active_enemies():
		if not board.player().is_active():
			break
		ev.append_array(EnemyAI.take_turn(board, e))
	ev.append_array(_check())
	return add_replies(ev)


## Враг, которого ученик видит, окликнул или поддел его («О, гости! Поиграем?») — ученик коротко отвечает сразу
## после этой реплики (не чаще раза в REPLY_EVERY ходов): диалог, а не монолог.
func add_replies(ev: Array) -> Array:
	var pl := board.player()
	if pl == null or not pl.is_active():
		return ev
	var replies: Array = pl.lines.get("reply", [])
	if replies.is_empty() or board.turn - int(pl.cooldowns.get("reply_turn", -99)) < Balance.REPLY_EVERY:
		return ev
	for i in ev.size():
		var x: Dictionary = ev[i]
		if str(x.get("type", "")) != "say" or not str(x.get("kind", "")) in ["alert", "taunt", "spawn"]:
			continue
		var e := board.get_entity(str(x.get("target", "")))
		if e == null or e.kind != "enemy" or not board.seen_by_player(e):
			continue
		pl.cooldowns["reply_turn"] = board.turn
		var out := ev.duplicate()
		out.insert(i + 1, {"type": "say", "target": pl.id, "kind": "reply", "text": str(RulesUtil.pick(replies, e.id + str(board.turn)))})
		return out
	return ev


## Ход помощников ученика: дерутся с врагами, тучи бьют, тотемы лечат.
func ally_phase() -> Array:
	var ev: Array = []
	if result != "":
		return ev
	for a in board.active_allies():
		if not board.player().is_active():
			break
		ev.append_array(EnemyAI.take_ally_turn(board, a))
		if board.hostile_count() == 0:
			break
	ev.append_array(_check())
	return ev


## Конец раунда и начало нового хода ученика: поверхности тают, мана возвращается.
func next_turn() -> Array:
	var ev: Array = []
	if result != "":
		return ev
	ev.append_array(Effects.end_of_round(board))
	board.turn += 1
	var gain := mini(Balance.MANA_REGEN + board.mod("mana_regen"), board.max_mana - board.mana)
	if gain > 0:
		board.mana += gain
		ev.append({"type": "mana", "amount": gain, "mana": board.mana, "reason": "regen"})
	ev.append_array(Effects.start_of_turn(board, board.player()))
	reset_moves()
	ev.append_array(_check())
	return ev


func intents() -> Dictionary:
	var out := {}
	for e in board.active_enemies():
		out[e.id] = EnemyAI.intent(board, e)
	return out


## Итог комнаты. Когда обычные враги побеждены, а босс ещё не вышел — он выходит со свитой (события для сцены).
func _check() -> Array:
	var ev: Array = []
	if result != "":
		return ev
	if not board.player().is_active():
		result = "lose"
	elif board.hostile_count() == 0 and not boss_pending.is_empty():
		ev = boss_entrance()
	elif boss_pending.is_empty() and (board.key_dropped or board.hostile_count() == 0):
		if board.inside(exit_cell) and board.player().cell != exit_cell:
			# ключ найден (или комната зачищена): дверь открывается, к ней надо дойти
			if not exit_open:
				exit_open = true
				ev.append({"type": "exit_open", "cell": exit_cell})
				ev.append({"type": "reaction", "text": "Ключ найден — дверь открыта" if board.key_dropped else "Дверь открыта", "cell": exit_cell})
				reset_moves()
		elif board.hostile_count() == 0:
			result = "win"
	return ev


## Свободная клетка примерно в dist от ученика, со стороны toward (если можно) и с прямой видимостью до него.
func _cell_near_player(dist: int, toward: Vector2i) -> Vector2i:
	var pl := board.player().cell
	var best := RulesUtil.INVALID
	var best_score := 1e9
	for y in range(pl.y - dist - 1, pl.y + dist + 2):
		for x in range(pl.x - dist - 1, pl.x + dist + 2):
			var c := Vector2i(x, y)
			if not board.is_free(c) or not board.line_clear(c, pl):
				continue
			var score := absf(Vector2(c - pl).length() - dist) * 10.0 + Vector2(c - toward).length() * 0.1
			if score < best_score:
				best_score = score
				best = c
	return best if best != RulesUtil.INVALID else toward


## Шагов пути от ученика до каждой свободной клетки (до limit).
func _steps_from_player(limit: int) -> Dictionary:
	var start := board.player().cell
	var dist := {start: 0}
	var queue: Array = [start]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		if int(dist[c]) >= limit:
			continue
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if not dist.has(n) and board.is_free(n):
				dist[n] = int(dist[c]) + 1
				queue.append(n)
	return dist


## Приспешник сбегается к ученику: появляется вдали (RUN_FROM шагов пути, вне обзора) со своей стороны
## и бежит на кольцо RUN_TO шагов — k-й из n занимает свой сектор, вместе окружают.
func _run_in(item: Dictionary, k: int, n: int, defs: Dictionary) -> Array:
	var ev: Array = []
	var pl := board.player().cell
	var steps := _steps_from_player(Balance.RUN_FROM + 3)
	var ang := TAU * float(k) / float(maxi(1, n))
	var dir := Vector2(cos(ang), sin(ang))
	var pick := func(lo: int, hi: int) -> Vector2i:
		var best := RulesUtil.INVALID
		var best_s := -1e9
		for c in steps.keys():
			var st := int(steps[c])
			if st < lo or st > hi or not board.is_free(c):
				continue
			var v := Vector2(c - pl)
			var sc := v.normalized().dot(dir) if v.length() > 0.0 else -1.0
			if sc > best_s:
				best_s = sc
				best = c
		return best
	var to: Vector2i = pick.call(Balance.RUN_TO - 1, Balance.RUN_TO + 1)
	if to == RulesUtil.INVALID:
		to = board.nearest_free(pl + Vector2i(roundi(dir.x * Balance.RUN_TO), roundi(dir.y * Balance.RUN_TO)))
	var from: Vector2i = pick.call(Balance.RUN_FROM, Balance.RUN_FROM + 3)
	if from == RulesUtil.INVALID:
		from = to
	item["cell"] = RulesUtil.cell_to_str(from)
	item["alerted"] = true
	var m := _spawn(item, defs, "enemy", _counters)
	if m == null:
		return ev
	ev.append({"type": "spawn", "target": m.id, "cell": m.cell, "name": m.name, "kind": "enemy"})
	var path := EnemyAI.find_path(board, m.cell, to, 0, true)
	if not path.is_empty():
		var walk: Array = [m.cell]
		walk.append_array(path)
		m.cell = path[path.size() - 1]
		ev.append({"type": "move", "target": m.id, "path": walk, "kind": "walk"})
	return ev


## Кто несёт ключ от двери: в комнате с боссом — босс (получит при выходе), иначе самый крепкий враг,
## при равенстве — самый дальний от входа: его придётся найти.
func _assign_key_holder() -> void:
	if not boss_pending.is_empty():
		return
	var start := board.player().cell
	var best: EntityState = null
	for e in board.active_enemies():
		if best == null or e.max_hp > best.max_hp or (e.max_hp == best.max_hp and RulesUtil.dist(e.cell, start) > RulesUtil.dist(best.cell, start)):
			best = e
	if best != null and not best.traits.has("key"):
		best.traits.append("key")


## Дверь заперта: у кого ключ.
func locked_text() -> String:
	for e in board.active_enemies():
		if e.traits.has("key"):
			return "Заперто. Ключ — у %s" % e.name
	if not boss_pending.is_empty():
		return "Заперто. Ключ у хозяина этого места — он ещё не показался"
	return "Заперто"


## Выход босса: тряска и свет (boss_intro), босс и свита на столе, его реплика. Все сразу настороже.
func boss_entrance() -> Array:
	var ev: Array = []
	var b := boss_pending
	boss_pending = {}
	var defs: Dictionary = board.defs.get("enemies", {})
	var want := _cell(b.get("cell", ""), RulesUtil.INVALID)
	if want == RulesUtil.INVALID or not defs.has(str(b.get("def", ""))):
		result = "win" if board.hostile_count() == 0 else result
		return ev
	var item := b.duplicate(true)
	if RulesUtil.to_bool(b.get("near_player", false), false):
		want = _cell_near_player(3, want)   # выходит прямо к ученику, а не ждёт на дальнем троне
	item["cell"] = RulesUtil.cell_to_str(board.nearest_free(want))
	item["alerted"] = true
	var boss := _spawn(item, defs, "enemy", _counters)
	if boss == null:
		result = "win"
		return ev
	boss_id = boss.id
	if Balance.BOSS_TK_DELAY > 0 and boss.abilities.has("telekinesis"):
		boss.cooldowns["telekinesis"] = Balance.BOSS_TK_DELAY   # первый бросок не сразу: игрок успевает оглядеться
	if not boss.traits.has("boss"):
		boss.traits.append("boss")   # босс всегда роняет зелье лечения
	if not boss.traits.has("key"):
		boss.traits.append("key")    # и ключ от двери
	ev.append({"type": "boss_intro", "target": boss.id, "name": boss.name, "cell": boss.cell, "text": str(b.get("line", "")),
		"cutscene": str(b.get("cutscene", ""))})
	ev.append({"type": "spawn", "target": boss.id, "cell": boss.cell, "name": boss.name, "kind": "boss"})
	var surround: Array = b.get("surround", [])
	for k in surround.size():
		ev.append_array(_run_in(Dictionary(surround[k]).duplicate(), k, surround.size(), defs))
	for r in b.get("retinue", []):
		var ri: Dictionary = Dictionary(r).duplicate()
		var rc := _cell(ri.get("cell", ""), RulesUtil.INVALID)
		if rc == RulesUtil.INVALID:
			continue
		ri["cell"] = RulesUtil.cell_to_str(board.nearest_free(rc))
		ri["alerted"] = true
		var m := _spawn(ri, defs, "enemy", _counters)
		if m != null:
			ev.append({"type": "spawn", "target": m.id, "cell": m.cell, "name": m.name, "kind": "enemy"})
	var line := str(b.get("line", ""))
	if line == "":
		line = str(RulesUtil.pick(boss.lines.get("boss", []), boss.id))  # записанная реплика выхода из данных врага
	if line != "" and Speech.can_speak(boss):
		ev.append({"type": "say", "target": boss.id, "kind": "boss", "text": line})
	Effects.say(board.player(), "boss", ev)  # Ученик отвечает боссу
	reset_moves()   # босс рядом — бой, шаги по клетке
	return ev

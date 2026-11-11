class_name Encounter
extends RefCounted
## Одна комната: доска, тлеющие слова, порядок хода. Чистая логика, без сцены и сети.
## Каждый шаг возвращает список событий, который сцена потом проигрывает.

var board: BoardState
var burn := WordBurn.new()
var room := {}
var result := ""  # "" / win / lose


## room: data/rooms/*.json; enemy_defs и prop_defs: data/enemies.json и data/props.json.
func setup(room_data: Dictionary, enemy_defs: Dictionary, prop_defs: Dictionary, rng_seed: int = -1) -> void:
	room = room_data
	board = BoardState.new()
	burn = WordBurn.new()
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
	pl.max_hp = RulesUtil.to_int(room_data.get("player_hp", Balance.PLAYER_HP), Balance.PLAYER_HP)
	pl.hp = pl.max_hp
	pl.cell = _cell(room_data.get("player", "A3"), Vector2i(0, 2))
	pl.color = "#5b7cfa"
	board.add_entity(pl)
	board.max_mana = RulesUtil.to_int(room_data.get("player_mana", Balance.PLAYER_MANA), Balance.PLAYER_MANA)
	board.mana = board.max_mana
	var counters := {}
	for item in room_data.get("enemies", []):
		_spawn(item, enemy_defs, "enemy", counters)
	for item in room_data.get("props", []):
		_spawn(item, prop_defs, "prop", counters)
	for s in room_data.get("surfaces", []):
		var c := _cell(s.get("cell", ""), RulesUtil.INVALID)
		var t := str(s.get("type", ""))
		if c != RulesUtil.INVALID and Balance.SURFACES.has(t):
			for cc in RulesUtil.cells_in_radius(c, RulesUtil.to_int(s.get("radius", 0), 0), board.width, board.height):
				board.set_surface(cc, t, RulesUtil.to_int(s.get("turns", 99), 99))


func _spawn(item: Dictionary, defs: Dictionary, kind: String, counters: Dictionary) -> void:
	var def_id := str(item.get("def", ""))
	if not defs.has(def_id):
		push_warning("Нет записи '%s' в данных" % def_id)
		return
	var c := _cell(item.get("cell", ""), RulesUtil.INVALID)
	if c == RulesUtil.INVALID:
		return
	counters[def_id] = int(counters.get(def_id, 0)) + 1
	var id := str(item.get("id", "%s_%d" % [def_id, counters[def_id]]))
	board.add_entity(EntityState.from_def(id, def_id, defs[def_id], kind, c))


func _cell(v, d: Vector2i) -> Vector2i:
	var c := RulesUtil.str_to_cell(str(v))
	return d if c == RulesUtil.INVALID else c


## Шаг 3 хода: карточка заклинания (цена, сложность).
func prepare(intent: Dictionary) -> Dictionary:
	return SpellResolver.prepare(board, intent, burn)


## Шаг 4: бросок, оплата, эффекты; затем статусы ученика тикают.
func cast(intent: Dictionary, card: Dictionary, forced_roll: int = 0) -> Dictionary:
	var res := SpellResolver.execute(board, intent, card, burn, forced_roll)
	var pl := board.player()
	if pl.is_active():
		res["events"].append_array(Effects.end_of_turn(board, pl))
	_check()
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
	_check()
	return ev


## Конец раунда и начало нового хода ученика: поверхности тают, мана возвращается.
func next_turn() -> Array:
	var ev: Array = []
	if result != "":
		return ev
	ev.append_array(Effects.end_of_round(board))
	board.turn += 1
	var gain := mini(Balance.MANA_REGEN, board.max_mana - board.mana)
	if gain > 0:
		board.mana += gain
		ev.append({"type": "mana", "amount": gain, "mana": board.mana, "reason": "regen"})
	ev.append_array(Effects.start_of_turn(board, board.player()))
	_check()
	return ev


func intents() -> Dictionary:
	var out := {}
	for e in board.active_enemies():
		out[e.id] = EnemyAI.intent(board, e)
	return out


func _check() -> void:
	if result != "":
		return
	if not board.player().is_active():
		result = "lose"
	elif board.hostile_count() == 0:
		result = "win"

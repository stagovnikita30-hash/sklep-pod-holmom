class_name RunState
extends RefCounted
## Забег: сколько комнат пройдено (каждая даёт +ROOM_MANA_BONUS к запасу маны) и какие улучшения взяты из сундуков.
## Комната получает отсюда словарь mods (BoardState.mods); правила читают его через board.mod(ключ).

var rooms_done := 0
## Ключ улучшения («max_mana», «school_power:fire») → сколько раз взято.
var picks := {}
## Сумка забега: id предмета → количество (data/items.json). Забег начинается с Balance.START_ITEMS.
var items := Balance.START_ITEMS.duplicate()


func mods() -> Dictionary:
	var m := {"rooms": rooms_done, "max_mana": Balance.ROOM_MANA_BONUS * rooms_done, "max_hp": 0}
	for k in picks.keys():
		var n := int(picks[k])
		match str(k):
			"max_mana":
				m["max_mana"] = int(m["max_mana"]) + Balance.UPGRADE_MANA * n
			"max_hp":
				m["max_hp"] = int(m["max_hp"]) + Balance.UPGRADE_HP * n
			_:
				m[k] = int(m.get(k, 0)) + n
	return m


func count(key: String) -> int:
	return int(picks.get(key, 0))


## Три разных улучшения на выбор. defs — data/upgrades.json → list. Стихийные получают случайную стихию.
static func offer(defs: Array, rs: RunState, rng: RandomNumberGenerator, n: int = 3) -> Array:
	var pool: Array = []
	for d in defs:
		if typeof(d) != TYPE_DICTIONARY:
			continue
		var choice := {"id": str(d.get("id", "")), "name": str(d.get("name", "")), "desc": str(d.get("desc", ""))}
		var key := choice["id"] as String
		if bool(d.get("school", false)):
			var schools: Array = Balance.SCHOOLS.filter(func(s): return rs.count(choice["id"] + ":" + s) < int(d.get("max", 1)))
			if schools.is_empty():
				continue
			var s: String = schools[rng.randi_range(0, schools.size() - 1)]
			key = key + ":" + s
			choice["name"] = choice["name"].replace("{school}", Balance.school_name(s))
			choice["desc"] = choice["desc"].replace("{school}", Balance.school_name(s))
		if rs.count(key) >= int(d.get("max", 1)):
			continue
		choice["key"] = key
		pool.append(choice)
	var out: Array = []
	while out.size() < n and not pool.is_empty():
		out.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	return out


func take(choice: Dictionary) -> void:
	var key := str(choice.get("key", choice.get("id", "")))
	if key != "":
		picks[key] = count(key) + 1


func to_dict() -> Dictionary:
	return {"rooms_done": rooms_done, "picks": picks.duplicate(), "items": items.duplicate()}


## Старые сохранения без забега: комнат пройдено столько, на каком этаже стоим.
static func from_dict(d: Dictionary, fallback_rooms: int = 0) -> RunState:
	var rs := RunState.new()
	rs.rooms_done = int(d.get("rooms_done", fallback_rooms))
	rs.picks = Dictionary(d.get("picks", {})).duplicate()
	rs.items = Dictionary(d.get("items", Balance.START_ITEMS)).duplicate()
	return rs

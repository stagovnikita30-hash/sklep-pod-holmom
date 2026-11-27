class_name Contracts
extends RefCounted
## Заказы гильдии авантюристов и обмен кристаллов (data/guild.json, разговор dialogue/guild.dtl).
## Заказ взят (этап 1) — на его этаже подземелья в своей комнате стоит именной монстр (сильнее обычного, крупнее);
## убит — этап 2 («вернись в гильдию»); сдан — награда, этап 3, счётчик сданных (вещь contracts_done) — для грамоты в замок.

const DATA := "res://data/guild.json"


static func data() -> Dictionary:
	return Content.load_json(DATA)


## Поставить на этаж монстров по взятым заказам. Вызывает Crypt после своих врагов.
static func spawn_into(lvl: Level, level_key: String) -> void:
	var cs: Dictionary = data().get("contracts", {})
	for id in cs:
		var c: Dictionary = cs[id]
		if str(c.get("level", "")) != level_key or Game.quest(id) != 1:
			continue
		var pos := Vector3.ZERO
		var leash := Rect2()
		if lvl is Crypt:
			leash = (lvl as Crypt).room_rect(str(c["room"]))
			var ctr := leash.get_center()
			pos = Vector3(ctr.x, 0.1, ctr.y)
		elif c.has("at"):
			pos = Vector3(float(c["at"][0]), lvl.ground_y(float(c["at"][0]), float(c["at"][1])) + 0.1, float(c["at"][1]))
		var e := lvl.spawn_enemy(str(c["kind"]), str(c["name"]), pos, PI)
		make_elite(e, c)
		if leash.has_area():
			e.leash = leash
		var cid := str(id)
		e.died.connect(func(_e: Enemy) -> void: on_kill(cid))


## Усилить: больше здоровья, крупнее. Монеты за именного монстра платит гильдия, не он сам.
static func make_elite(e: Enemy, c: Dictionary) -> void:
	e.max_hp = int(round(e.max_hp * float(c.get("hp_mul", 1.5))))
	e.hp = e.max_hp
	e.d = e.d.duplicate()
	e.d["coins"] = 0
	e.d["crystals"] = 2
	if e.view != null:
		e.view.scale *= float(c.get("scale", 1.15))


static func on_kill(id: String) -> void:
	if Game.quest(id) != 1:
		return
	Game.set_quest(id, 2)
	Game.toast.emit("Заказ выполнен — вернись в гильдию за наградой")
	Audio.play("win", -4.0)


## Сдать заказ (сигнал разговора contract_pay:<id>): награда, этап 3, +1 к сданным.
static func pay(id: String) -> void:
	var c: Dictionary = data().get("contracts", {}).get(id, {})
	if c.is_empty() or Game.quest(id) != 2:
		return
	var parts: Array = []
	for item in c.get("reward", {}):
		var n := int(c["reward"][item])
		Game.add_item(str(item), n)
		parts.append(("+%d монет" if item == "coin" else "+%d кристаллов") % n)
	Game.set_quest(id, 3)
	Game.add_item("contracts_done")
	Game.toast.emit(", ".join(parts))
	Audio.play("win", -4.0)


## Сколько заказов сдано.
static func done_count() -> int:
	return Game.item_count("contracts_done")


## Обмен кристаллов (сигнал trade:<id>). Возвращает, получилось ли.
static func trade(id: String, p: Player) -> bool:
	var x: Dictionary = data().get("exchange", {}).get(id, {})
	if x.is_empty():
		return false
	var once := str(x.get("once", ""))
	if once != "" and Game.has_flag(once):
		return false
	var give: Dictionary = x.get("give", {})
	for item in give:
		if Game.item_count(str(item)) < int(give[item]):
			return false
	for item in give:
		Game.use_item(str(item), int(give[item]))
	var get_: Dictionary = x.get("get", {})
	for item in get_:
		if item == "heart":
			Game.add_hp_bonus(int(get_[item]), p)
		else:
			Game.add_item(str(item), int(get_[item]))
	if once != "":
		Game.set_flag(once)
	Audio.play("win", -6.0, 1.2)
	Game.toast.emit({"coins": "+%d монет" % int(get_.get("coin", 0)), "potion": "Зелье — пить на Q",
			"heart": "Камень жизни: +1 сердце"}.get(id, "Обмен"))
	return true

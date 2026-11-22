class_name Items
extends RefCounted
## Предметы забега: зелья. Чистые правила — выпить (что меняется на доске) и разобрать команду «выпей зелье маны»
## без ИИ. Сумка — словарь id → количество (RunState.items).

## Глаголы и слова, по которым фраза — это просьба выпить зелье, а не заклинание.
const DRINK := ["выпей", "выпить", "выпью", "пью", "попей", "глотн", "отпей", "хлебн", "зель", "эликсир", "potion", "drink"]


## Какое зелье просят выпить; "" — это не команда сумки. defs — data/items.json → items.
static func command(text: String, defs: Dictionary, bag: Dictionary) -> String:
	var t := RulesUtil.norm_word(text)
	if t.length() > 60:
		return ""   # длинная фраза — заклинание, а не просьба выпить
	var asks := false
	for w in DRINK:
		if t.contains(w):
			asks = true
			break
	if not asks or not (t.contains("зель") or t.contains("эликсир") or t.contains("potion")):
		return ""
	for id in defs.keys():
		for r in Array(defs[id].get("roots", [])):
			if t.contains(str(r)):
				return str(id)
	# «выпей зелье» без уточнения — то единственное, что есть в сумке
	var have: Array = bag.keys().filter(func(k): return int(bag[k]) > 0 and str(k) != "key")
	return str(have[0]) if have.size() == 1 else "?"


## Выпить зелье: тратит одно из сумки. События для стола (heal / mana / reaction).
static func use(board: BoardState, id: String, bag: Dictionary, defs: Dictionary) -> Array:
	var ev: Array = []
	var pl := board.player()
	var name := str(defs.get(id, {}).get("name", "зелье"))
	if int(bag.get(id, 0)) <= 0:
		ev.append({"type": "reaction", "text": "В сумке нет: " + name, "cell": pl.cell})
		return ev
	if id == "key":
		ev.append({"type": "reaction", "text": "Ключ откроет дверь — подойди к ней", "cell": pl.cell})
		return ev
	if (id == "potion_heal" and pl.hp >= pl.max_hp) or (id == "potion_mana" and board.mana >= board.max_mana):
		ev.append({"type": "reaction", "text": "И так полное — зелье побережём", "cell": pl.cell})
		return ev
	match id:
		"potion_heal":
			var amount := pl.max_hp - pl.hp
			pl.hp = pl.max_hp
			ev.append({"type": "heal", "target": pl.id, "amount": amount, "hp": pl.hp, "reason": "potion"})
		"potion_mana":
			var gain := board.max_mana - board.mana
			board.mana = board.max_mana
			ev.append({"type": "mana", "amount": gain, "mana": board.mana, "reason": "potion"})
		_:
			return ev
	bag[id] = int(bag[id]) - 1
	ev.insert(0, {"type": "reaction", "text": "Ученик выпивает: " + name, "cell": pl.cell})
	return ev


## Что выпадает из павшего врага: босс — всегда зелье лечения; остальные — с шансом LOOT_CHANCE.
static func loot_for(board: BoardState, e: EntityState) -> String:
	if e.traits.has("boss"):
		return "potion_heal"
	if board.rng.randf() < Balance.LOOT_CHANCE:
		return "potion_heal" if board.rng.randf() < 0.5 else "potion_mana"
	return ""

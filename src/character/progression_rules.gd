class_name ProgressionRules
extends RefCounted
## Ветки развития (data/progression.json) — чистая логика: опыт → уровень → очки, открытие узлов, итоговые числа героя.
## Состояние живёт в Game.progress: {"xp": int, "unlocked": [id, …]}. Тест — test_progression.

const PATH := "res://data/progression.json"
static var _data := {}


static func data() -> Dictionary:
	if _data.is_empty():
		var t := FileAccess.get_file_as_string(PATH)
		var parsed = JSON.parse_string(t) if t != "" else null
		_data = parsed if parsed is Dictionary else {}
	return _data


static func node(d: Dictionary, id: String) -> Dictionary:
	for br in d.get("branches", []):
		for n in (br as Dictionary).get("nodes", []):
			if str(n.get("id", "")) == id:
				return n
	return {}


## Итоговые числа: base + эффекты открытых узлов (add — сумма, mul — произведение, bool — включить).
static func stats(d: Dictionary, unlocked: Array) -> Dictionary:
	var out: Dictionary = (d.get("base", {}) as Dictionary).duplicate(true)
	for id in unlocked:
		var n := node(d, str(id))
		var eff: Dictionary = n.get("effects", {})
		for k in eff.keys():
			var e = eff[k]
			if e is Dictionary:
				if (e as Dictionary).has("add"):
					out[k] = float(out.get(k, 0.0)) + float(e["add"])
				if (e as Dictionary).has("mul"):
					out[k] = float(out.get(k, 1.0)) * float(e["mul"])
			else:
				out[k] = e
	return out


## Уровень по опыту: 1 + число пройденных порогов xp_levels (порог 0 — уровень 1).
static func level_for_xp(d: Dictionary, xp: int) -> int:
	var lv := 0
	for th in d.get("xp_levels", [0]):
		if xp >= int(th):
			lv += 1
	return maxi(1, lv)


static func points_total(d: Dictionary, xp: int) -> int:
	return (level_for_xp(d, xp) - 1) * int(d.get("points_per_level", 1))


static func free_points(d: Dictionary, progress: Dictionary) -> int:
	var spent := 0
	for id in progress.get("unlocked", []):
		spent += int(node(d, str(id)).get("cost", 1))
	return points_total(d, int(progress.get("xp", 0))) - spent


## Можно ли открыть узел: "" — да; иначе причина: unknown, have, locked (нет предыдущего), no_points.
static func can_unlock(d: Dictionary, progress: Dictionary, id: String) -> String:
	var n := node(d, id)
	if n.is_empty():
		return "unknown"
	var have: Array = progress.get("unlocked", [])
	if have.has(id):
		return "have"
	var req := str(n.get("requires", ""))
	if req != "" and not have.has(req):
		return "locked"
	if free_points(d, progress) < int(n.get("cost", 1)):
		return "no_points"
	return ""


## Открыть узел (меняет progress). true — открыт.
static func unlock(d: Dictionary, progress: Dictionary, id: String) -> bool:
	if can_unlock(d, progress, id) != "":
		return false
	var have: Array = progress.get("unlocked", [])
	have.append(id)
	progress["unlocked"] = have
	return true


## Опыт за врага: поле xp в combat.json или hp × xp_default_per_hp.
static func xp_for_enemy(d: Dictionary, enemy_def: Dictionary) -> int:
	if enemy_def.has("xp"):
		return int(enemy_def["xp"])
	return int(float(enemy_def.get("hp", 5)) * float(d.get("xp_default_per_hp", 6)))

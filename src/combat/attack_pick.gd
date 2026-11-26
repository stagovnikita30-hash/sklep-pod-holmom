class_name AttackPick
extends RefCounted
## Выбор удара у врага с несколькими ударами (воевода, громила). Чистая логика; числа — data/combat.json:
##   attacks.<id>.use     = {"near": вес, "mid": вес, "far": вес, "behind": вес}  — как часто с этой дистанции (0 — никогда)
##   attacks.<id>.phase   = 2            — удар появляется только во второй фазе
##   attacks.<id>.max_repeat = 1         — сколько раз подряд можно (по умолчанию 1: один и тот же удар не дважды)
##   attacks.<id>.chain   = [{"to": id, "p": 0.35, "phase": 1}] — связка: сразу следующий удар (замах короче, но не меньше chain_min)
##   bands                = {"near": 3.6, "mid": 7.5, "far": 12.0} — дистанции
## mood — «характер» этого боя: множитель веса каждого удара и связок. Каждая попытка — немного другой бой.

const DEFAULT_BANDS := {"near": 3.6, "mid": 7.5, "far": 12.0}


static func band(dist: float, bands: Dictionary) -> String:
	var b := DEFAULT_BANDS.merged(bands, true)
	if dist <= float(b["near"]):
		return "near"
	if dist <= float(b["mid"]):
		return "mid"
	if dist <= float(b["far"]):
		return "far"
	return ""


## Сколько раз подряд в конце истории стоит id.
static func tail_count(history: Array, id: String) -> int:
	var n := 0
	for i in range(history.size() - 1, -1, -1):
		if str(history[i]) != id:
			break
		n += 1
	return n


## Веса ударов на этой дистанции (id → вес), с учётом фазы, повторов, «со спины» и характера.
static func weights(attacks: Dictionary, dist: float, phase: int, history: Array, behind: bool, mood: Dictionary, bands: Dictionary) -> Dictionary:
	var out := {}
	var bd := band(dist, bands)
	if bd == "":
		return out
	for id in attacks.keys():
		var a: Dictionary = attacks[id]
		if str(a.get("type", "melee")) == "summon" or int(a.get("phase", 1)) > phase:
			continue
		if tail_count(history, str(id)) >= int(a.get("max_repeat", 1)):
			continue
		var use: Dictionary = a.get("use", {})
		var w := float(use.get("behind", 0.0)) if behind and use.has("behind") and bd == "near" else float(use.get(bd, 0.0))
		w *= float(mood.get(str(id), 1.0))
		if w > 0.0:
			out[str(id)] = w
	return out


## Удар по весам; roll — случайное 0..1. Пусто — бить нечем (подойти ближе).
static func choose(attacks: Dictionary, dist: float, phase: int, history: Array, behind: bool, roll: float, mood: Dictionary = {}, bands: Dictionary = {}) -> String:
	var w := weights(attacks, dist, phase, history, behind, mood, bands)
	var total := 0.0
	for k in w:
		total += float(w[k])
	if total <= 0.0:
		return ""
	var keys: Array = w.keys()
	keys.sort()                      # порядок не зависит от словаря — повторяемо при одном roll
	var x := clampf(roll, 0.0, 0.9999) * total
	for k in keys:
		x -= float(w[k])
		if x < 0.0:
			return str(k)
	return str(keys.back())


## Связка после удара last: следующий удар сразу или "" (обычная передышка).
static func chain(attacks: Dictionary, last: String, phase: int, roll: float, mood: Dictionary = {}) -> String:
	var a: Dictionary = attacks.get(last, {})
	var x := roll
	var k := float(mood.get("chain", 1.0))
	for c in a.get("chain", []):
		if int(c.get("phase", 1)) > phase or not attacks.has(str(c["to"])):
			continue
		var p := clampf(float(c.get("p", 0.0)) * k, 0.0, 0.95)
		if x < p:
			return str(c["to"])
		x -= p
	return ""


## Характер боя: веса ударов ×0,6…1,6, связки ×0,7…1,4, передышки ×0,8…1,2. rolls — случайные 0..1 (по одному на ключ).
static func make_mood(ids: Array, rolls: Array) -> Dictionary:
	var m := {}
	var i := 0
	var keys := ids.duplicate()
	keys.sort()
	for id in keys:
		m[str(id)] = lerpf(0.6, 1.6, float(rolls[i % rolls.size()]))
		i += 1
	m["chain"] = lerpf(0.7, 1.4, float(rolls[i % rolls.size()]))
	m["rest"] = lerpf(0.8, 1.2, float(rolls[(i + 1) % rolls.size()]))
	return m

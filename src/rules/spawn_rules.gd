class_name SpawnRules
extends RefCounted
## Умный спавн врагов (FOLIAGE_AND_AMBIENCE.md §12, data/living_world.json → spawn). Чистые функции под тесты.
## Зона безопасности — {c: Vector2, r: float, kind}: в ней враги не появляются и лагеря не ставятся.
## Лагерь — {id, c: Vector2, site, score, members: [{off: Vector2, brute: bool}], trigger: Vector2 или INF}.


static func in_zone(p: Vector2, zones: Array) -> String:
	for z in zones:
		if p.distance_to(z["c"]) < float(z["r"]):
			return str(z.get("kind", "safe"))
	return ""


static func is_safe(p: Vector2, zones: Array) -> bool:
	return in_zone(p, zones) == ""


## Точка врага p внутри зоны безопасности → на край зоны (по лучу от центра) с запасом pad; вне зон — как есть.
## Несколько зон — по очереди (до трёх проходов, если край одной попал в другую).
static func push_out(p: Vector2, zones: Array, pad: float = 1.0) -> Vector2:
	var q := p
	for _pass in 3:
		var moved := false
		for z in zones:
			var c: Vector2 = z["c"]
			var r := float(z["r"])
			var off := q - c
			if off.length() < r:
				var dir := off.normalized() if off.length() > 0.01 else Vector2(0, -1)
				q = c + dir * (r + pad)
				moved = true
		if not moved:
			break
	return q


## Выбрать лагеря из мест-кандидатов ({c, site, score}): по весу места и очкам, не в зонах (с запасом радиуса
## отряда), не ближе camp_spacing друг к другу, не больше camp_count. Случайность — только своё зерно.
static func pick_camps(cands: Array, zones: Array, cfg: Dictionary, seed_: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("camps:%d" % seed_)
	var weights: Dictionary = cfg.get("site_weights", {})
	var sr := float(cfg.get("squad_radius", 2.8))
	var scored: Array = []
	for c in cands:
		var p: Vector2 = c["c"]
		var hit := false
		for z in zones:
			if p.distance_to(z["c"]) < float(z["r"]) + sr + 1.0:
				hit = true
				break
		if hit:
			continue
		var s := float(weights.get(str(c["site"]), 0.5)) * (0.6 + 0.4 * float(c.get("score", 1.0))) + rng.randf() * 0.25
		scored.append({"c": p, "site": str(c["site"]), "score": s})
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["score"]) > float(b["score"]))
	var out: Array = []
	var spacing := float(cfg.get("camp_spacing", 90.0))
	var count := int(cfg.get("camp_count", 7))
	for c in scored:
		if out.size() >= count:
			break
		var ok := true
		for o in out:
			if (c["c"] as Vector2).distance_to(o["c"]) < spacing:
				ok = false
				break
		if not ok:
			continue
		var id := "camp%d" % out.size()
		out.append({"id": id, "c": c["c"], "site": c["site"], "score": c["score"],
			"members": squad(cfg, hash("%s:%d" % [id, seed_]))})
	return out


## Отряд: squad_min..squad_max бойцов по кругу squad_radius (первый — в центре, «вожак»), доля громил brute_chance.
static func squad(cfg: Dictionary, seed_: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var nmin := int(cfg.get("squad_min", 2))
	var nmax := maxi(nmin, int(cfg.get("squad_max", 4)))
	var count := rng.randi_range(nmin, nmax)
	var r := float(cfg.get("squad_radius", 2.8))
	var out: Array = []
	var a0 := rng.randf() * TAU
	for i in count:
		var off := Vector2.ZERO if i == 0 else Vector2(cos(a0 + TAU * i / maxf(1.0, count - 1)), sin(a0 + TAU * i / maxf(1.0, count - 1))) * r * rng.randf_range(0.7, 1.0)
		out.append({"off": off, "brute": rng.randf() < float(cfg.get("brute_chance", 0.3))})
	return out


## Проснуться ли лагерю: d — до героя (м), sight — лагерь виден, crossed — герой прошёл триггер на дороге.
## Всегда нельзя, если герой ближе min_player_dist (не появляться перед носом / из-за телепорта в лагерь).
static func should_wake(d: float, sight: bool, crossed: bool, cfg: Dictionary) -> bool:
	if d < float(cfg.get("min_player_dist", 13.0)):
		return false
	if d <= float(cfg.get("near_dist", 22.0)):
		return true
	if d > float(cfg.get("activate_dist", 55.0)):
		return crossed and d <= float(cfg.get("activate_dist", 55.0)) + float(cfg.get("trigger_ahead", 40.0))
	return sight or crossed or not bool(cfg.get("need_sight", true))


## Уснуть ли (вернуться в «спящий» лагерь): далеко и никто из отряда не в бою.
static func should_sleep(d: float, engaged: bool, cfg: Dictionary) -> bool:
	return d > float(cfg.get("deactivate_dist", 115.0)) and not engaged


## Вернуть ли убитых: respawn_sec > 0, прошло столько, и героя нет рядом.
static func should_respawn(cleared_for: float, d: float, cfg: Dictionary) -> bool:
	var rs := float(cfg.get("respawn_sec", 0.0))
	return rs > 0.0 and cleared_for >= rs and d > float(cfg.get("deactivate_dist", 115.0))


## Подземелье: точка врага p (в клетках) внутри зоны входа (центр zc, радиус r — в клетках) → ближайшая к p точка той же
## комнаты вне зоны; нет такой — самая дальняя от входа точка комнаты. room_pts — точки-кандидаты комнаты (клетки).
static func relocate(p: Vector2, zc: Vector2, r: float, room_pts: Array) -> Vector2:
	if p.distance_to(zc) >= r:
		return p
	var best := p
	var best_d := INF
	var far := p
	var far_d := -1.0
	for q in room_pts:
		var dz := (q as Vector2).distance_to(zc)
		if dz > far_d:
			far_d = dz
			far = q
		if dz >= r and (q as Vector2).distance_to(p) < best_d:
			best_d = (q as Vector2).distance_to(p)
			best = q
	return best if best_d < INF else far

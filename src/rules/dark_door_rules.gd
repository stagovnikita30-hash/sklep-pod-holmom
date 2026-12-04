class_name DarkDoorRules
extends RefCounted
## «Тёмная дверь» (GAME_BIBLE §7.2 «Ветер»; DUNGEONS_AND_PUZZLES.md §5.4). Пока у плиты горит хоть одна свеча, она стоит;
## погасли все разом — плита уходит вверх. Погасшая свеча сама вспыхивает через relight с: гасить по одной не успеть,
## нужен один порыв ветра. Порыв — конус SpellRules.in_cone (range, half_angle — data/spells.json → wind). Руками свечи
## не гаснут. Решатель ищет, откуда и куда дунуть, чтобы один порыв накрыл все свечи; доля таких мест — мера трудности
## (у двери не выходит — свечи шире конуса; надо отойти на верное расстояние).


static func is_dark(lit: Array) -> bool:
	for v in lit:
		if bool(v):
			return false
	return true


## Шаг времени. out_t[i] — сколько секунд свеча погашена (< 0 — горит); меняется на месте.
## Возвращает номера свечей, что вспыхнули сами.
static func tick(out_t: Array, dt: float, relight: float) -> Array:
	var back: Array = []
	for i in out_t.size():
		if float(out_t[i]) < 0.0:
			continue
		out_t[i] = float(out_t[i]) + dt
		if float(out_t[i]) >= relight:
			out_t[i] = -1.0
			back.append(i)
	return back


## Какие свечи (точки x/z) гасит порыв из from в направлении dir.
static func gust_hits(from: Vector2, dir: Vector2, pts: Array, reach: float, half_deg: float) -> Array:
	var out: Array = []
	for i in pts.size():
		if SpellRules.in_cone(Vector3(from.x, 0, from.y), Vector3(dir.x, 0, dir.y), Vector3(pts[i].x, 0, pts[i].y), reach, half_deg):
			out.append(i)
	return out


## Перебор мест в эллипсе (центр c, полуоси r) с шагом step и dirs направлений. Итог: {ok, from, dir, spots, total};
## from/dir — место, ближайшее к центру комнаты (его покажет подсказка F9 и сценарий).
static func solve(pts: Array, reach: float, half_deg: float, c: Vector2, r: Vector2, step: float = 0.25, dirs: int = 72) -> Dictionary:
	var spots := 0
	var total := 0
	var best_d := INF
	var best := {"ok": false, "from": Vector2.ZERO, "dir": Vector2.ZERO}
	var x := c.x - r.x
	while x <= c.x + r.x + 1e-4:
		var z := c.y - r.y
		while z <= c.y + r.y + 1e-4:
			var k := Vector2((x - c.x) / r.x, (z - c.y) / r.y)
			if k.length_squared() <= 1.0:
				total += 1
				var p := Vector2(x, z)
				for i in dirs:
					var a := TAU * i / dirs
					var d := Vector2(cos(a), sin(a))
					if gust_hits(p, d, pts, reach, half_deg).size() == pts.size():
						spots += 1
						if p.distance_to(c) < best_d:
							best_d = p.distance_to(c)
							best = {"ok": true, "from": p, "dir": d}
						break
			z += step
		x += step
	best["spots"] = spots
	best["total"] = total
	return best

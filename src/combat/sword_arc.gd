class_name SwordArc
extends RefCounted
## Дуга клинка (GAME_BIBLE §5.3, COMBAT_AND_AI.md §3.2): удар проверяется не одной сферой перед героем, а лезвием,
## которое за активные кадры проходит дугу. Каждый кадр физики проверяется кусок дуги от прошлого положения клинка
## до нынешнего с шагом ≤ step_deg — быстрый взмах не проскакивает сквозь цель между кадрами.
## Лезвие — отрезок от r0 до r1 от героя на высоте h (к концу дуги — h_to), толщина blade_r.
## Углы — градусы от взгляда героя, «+» — влево (против часовой, если смотреть сверху).
## Вне активных кадров дуга пустая: удар не задевает тележки и пропсы ни в замахе, ни в откате.
## Чистые функции под тесты; данные — data/combat.json → player.attacks.<id>.arc.


## Доля пройденной дуги (0..1) на момент t внутри удара; вне активных кадров — -1.
static func progress(t: float, atk: Dictionary) -> float:
	var s := float(atk.get("startup", 0.2))
	var a := maxf(0.001, float(atk.get("active", 0.1)))
	if t < s or t > s + a:
		return -1.0
	return clampf((t - s) / a, 0.0, 1.0)


## Отрезки лезвия в мире на куске дуги p0 → p1. origin — ноги героя, yaw — его взгляд.
## Ответ — массив пар [a, b] (Vector3).
static func blades(arc: Dictionary, p0: float, p1: float, origin: Vector3, yaw: float) -> Array:
	var out: Array = []
	if p0 < 0.0 or p1 < 0.0:
		return out
	var a0 := float(arc.get("from", -60.0))
	var a1 := float(arc.get("to", 60.0))
	var step := maxf(2.0, float(arc.get("step_deg", 12.0)))
	var ang0 := lerpf(a0, a1, p0)
	var ang1 := lerpf(a0, a1, p1)
	var n := maxi(1, ceili(absf(ang1 - ang0) / step))
	var r0 := float(arc.get("r0", 0.35))
	var r1 := float(arc.get("r1", 1.6))
	var h0 := float(arc.get("h", 1.0))
	var h1 := float(arc.get("h_to", h0))
	for i in n + 1:
		var k := float(i) / n
		var ang := deg_to_rad(lerpf(ang0, ang1, k))
		var pk := lerpf(p0, p1, k)
		var dir := Vector3(-sin(yaw + ang), 0.0, -cos(yaw + ang))
		var y := lerpf(h0, h1, pk)
		out.append([origin + dir * r0 + Vector3.UP * y, origin + dir * r1 + Vector3.UP * y])
	return out


## Задело ли лезвие [a, b] толщиной blade_r капсулу (основание base, высота height, радиус cap_r, ось вверх).
static func blade_hits_capsule(a: Vector3, b: Vector3, blade_r: float, base: Vector3, height: float, cap_r: float) -> bool:
	var c0 := base + Vector3.UP * cap_r
	var c1 := base + Vector3.UP * maxf(cap_r, height - cap_r)
	var pts := Geometry3D.get_closest_points_between_segments(a, b, c0, c1)
	return (pts[0] as Vector3).distance_to(pts[1]) <= blade_r + cap_r


## Есть ли у удара дуга (иначе — прежняя сфера перед героем).
static func has_arc(atk: Dictionary) -> bool:
	return atk.has("arc") and atk["arc"] is Dictionary

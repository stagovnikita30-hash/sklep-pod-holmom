class_name BuildingRules
extends RefCounted
## Чистые правила посадки построек на рельеф (WORLD_GEN_PLAN.md §4). Под тестами (test_building_seat).
##
## Дом не висит и не тонет: пол — выше самой высокой точки земли под домом на plinth_min, цоколь уходит в землю
## ниже самой низкой на plinth_sink. Если порог двери выше земли перед ней больше ступеньки героя (step_max = 0,38 м,
## CHARACTER_PIPELINE.md §12) — к двери ведут ступени высотой step_h.


## Точки под домом: углы, середины сторон, центр. Ось +z дома — перёд (дверь); yaw — поворот вокруг Y.
static func footprint_points(c: Vector2, w: float, d: float, yaw: float) -> Array:
	var ax := Vector2(cos(yaw), -sin(yaw))
	var az := Vector2(sin(yaw), cos(yaw))
	var out: Array = []
	for sx in [-0.5, 0.0, 0.5]:
		for sz in [-0.5, 0.0, 0.5]:
			out.append(c + ax * (w * sx) + az * (d * sz))
	return out


## Точка перед дверью (в метре от стены).
static func door_point(c: Vector2, d: float, yaw: float, out: float = 1.0) -> Vector2:
	return c + Vector2(sin(yaw), cos(yaw)) * (d * 0.5 + out)


## Посадка по высотам земли под домом: {floor_y, base_y, tilt}.
static func seat(samples: Array, cfg: Dictionary) -> Dictionary:
	var lo := INF
	var hi := -INF
	for y in samples:
		lo = minf(lo, float(y))
		hi = maxf(hi, float(y))
	var floor_y := hi + float(cfg.get("plinth_min", 0.3))
	return {"floor_y": floor_y, "base_y": lo - float(cfg.get("plinth_sink", 0.6)), "tilt": hi - lo}


## Сколько ступеней у двери: 0 — порог не выше ступеньки героя.
static func door_steps(floor_y: float, ground_y: float, cfg: Dictionary) -> int:
	var rise := floor_y - ground_y
	if rise <= float(cfg.get("step_max", 0.38)):
		return 0
	return int(ceil(rise / float(cfg.get("step_h", 0.18))))


## Пересекаются ли два повёрнутых прямоугольника {c: Vector2, w, d, yaw} (с запасом gap) — теорема о разделяющей оси.
static func overlap(a: Dictionary, b: Dictionary, gap: float = 0.0) -> bool:
	var axes := [Vector2(cos(float(a["yaw"])), -sin(float(a["yaw"]))), Vector2(sin(float(a["yaw"])), cos(float(a["yaw"]))),
		Vector2(cos(float(b["yaw"])), -sin(float(b["yaw"]))), Vector2(sin(float(b["yaw"])), cos(float(b["yaw"])))]
	for ax in axes:
		var ra := _proj_r(a, ax) + gap * 0.5
		var rb := _proj_r(b, ax) + gap * 0.5
		var dist := absf(((a["c"] as Vector2) - (b["c"] as Vector2)).dot(ax))
		if dist > ra + rb:
			return false
	return true


static func _proj_r(r: Dictionary, ax: Vector2) -> float:
	var y := float(r["yaw"])
	var ux := Vector2(cos(y), -sin(y))
	var uz := Vector2(sin(y), cos(y))
	return absf(ux.dot(ax)) * float(r["w"]) * 0.5 + absf(uz.dot(ax)) * float(r["d"]) * 0.5

class_name RicochetRules
extends RefCounted
## «Рикошет» (COMBAT_AND_AI.md §6): метательный кинжал и отбитые снаряды отскакивают от стен.
## Отскок — зеркально относительно нормали стены, без случайности (путь, показанный прицелом, совпадает с полётом).
## Пол и пологие склоны не отражают — кинжал втыкается. Каждый отскок теряет часть скорости.
## «В спину» — снаряд летит туда же, куда смотрит цель (подлетает сзади). Чистые функции под тесты.


## Скорость после отскока от поверхности с нормалью n.
static func reflect(v: Vector3, n: Vector3, keep: float) -> Vector3:
	var nn := n.normalized()
	return (v - 2.0 * v.dot(nn) * nn) * keep


## Отскочит ли: стена (не пол — нормаль не смотрит вверх круче wall_max_up), запас отскоков не кончился.
static func can_bounce(bounces: int, n: Vector3, cfg: Dictionary) -> bool:
	if bounces >= int(cfg.get("max_bounces", 3)):
		return false
	return n.normalized().y <= float(cfg.get("wall_max_up", 0.55))


## Попал ли снаряд в спину цели: направление полёта travel и взгляд цели fwd по земле; угол меньше back_deg.
static func from_behind(travel: Vector3, target_fwd: Vector3, back_deg: float) -> bool:
	var t := Vector3(travel.x, 0.0, travel.z)
	var f := Vector3(target_fwd.x, 0.0, target_fwd.z)
	if t.length() < 0.01 or f.length() < 0.01:
		return false
	return t.normalized().angle_to(f.normalized()) < deg_to_rad(back_deg)


## Урон снаряда после отскоков: каждый отскок добавляет bonus_per_bounce (рикошет — награда за точный бросок).
static func damage(base: int, bounces: int, cfg: Dictionary) -> int:
	return base + int(floor(float(bounces) * float(cfg.get("bonus_per_bounce", 0.0))))


## Путь по прямым кускам с отскоками: hit_fn(from, to) → {} или {position, normal, stop} (луч мира; в тесте — подмена;
## stop — попали во врага, дальше не летит).
## Ответ — точки ломаной (начало, точки отскоков, конец). Тяжесть — gravity м/с² вниз, шаг dt.
static func trace(from: Vector3, vel: Vector3, cfg: Dictionary, hit_fn: Callable, max_time: float = 1.2, dt: float = 1.0 / 60.0) -> Array:
	var pts: Array = [from]
	var p := from
	var v := vel
	var bounces := 0
	var t := 0.0
	var g := float(cfg.get("gravity", 0.0))
	var keep := float(cfg.get("keep", 0.85))
	while t < max_time:
		v.y -= g * dt
		var to := p + v * dt
		var hit: Dictionary = hit_fn.call(p, to)
		if not hit.is_empty():
			var hp: Vector3 = hit["position"]
			var n: Vector3 = hit["normal"]
			pts.append(hp)
			if bool(hit.get("stop", false)) or not can_bounce(bounces, n, cfg):
				return pts
			bounces += 1
			v = reflect(v, n, keep)
			p = hp + n.normalized() * 0.05
		else:
			p = to
		t += dt
	pts.append(p)
	return pts

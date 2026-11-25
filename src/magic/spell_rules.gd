class_name SpellRules
extends RefCounted
## Чистые правила магии: хватает ли маны, восстановление, конус ветра, оберег, лечение.
## Числа — data/spells.json.


static func can_cast(mana: float, cost: float) -> bool:
	return mana + 0.0001 >= cost


## Мана после dt: восстанавливается не сразу, а через regen_delay без трат; не выше max.
static func regen(mana: float, dt: float, since_cast: float, m: Dictionary) -> float:
	if since_cast < float(m.get("regen_delay", 1.5)):
		return mana
	return minf(float(m.get("max", 10)), mana + float(m.get("regen", 0.5)) * dt)


## Точка target внутри конуса из origin вдоль forward: в пределах range и не дальше half_angle градусов по горизонтали.
static func in_cone(origin: Vector3, forward: Vector3, target: Vector3, rng: float, half_angle_deg: float) -> bool:
	var to := Vector3(target.x - origin.x, 0.0, target.z - origin.z)
	var f := Vector3(forward.x, 0.0, forward.z)
	if to.length() > rng or f.length() < 0.001:
		return false
	if to.length() < 0.01:
		return true
	return f.normalized().angle_to(to.normalized()) <= deg_to_rad(half_angle_deg)


## Мягкое наведение: индекс точки, что ближе всех к прицелу (по углу), или -1, если в конусе никого.
static func best_aim(origin: Vector3, forward: Vector3, points: Array, rng: float, half_angle_deg: float) -> int:
	var best := -1
	var best_a := INF
	var f := Vector3(forward.x, 0.0, forward.z)
	for i in points.size():
		var p: Vector3 = points[i]
		if not in_cone(origin, forward, p, rng, half_angle_deg):
			continue
		var to := Vector3(p.x - origin.x, 0.0, p.z - origin.z)
		var a := f.angle_to(to) if to.length() > 0.01 else 0.0
		if a < best_a:
			best_a = a
			best = i
	return best


## Удар по оберегу: {"absorbed": bool, "left": зарядов осталось}.
static func absorb(charges: int) -> Dictionary:
	if charges <= 0:
		return {"absorbed": false, "left": 0}
	return {"absorbed": true, "left": charges - 1}


static func heal(hp: int, max_hp: int, amount: int) -> int:
	return mini(max_hp, hp + amount)


## Угол направления толчка по сетке: ближайшая ось (для толкаемых блоков).
static func snap_axis(dir: Vector3) -> Vector3:
	if absf(dir.x) >= absf(dir.z):
		return Vector3(signf(dir.x), 0.0, 0.0)
	return Vector3(0.0, 0.0, signf(dir.z))

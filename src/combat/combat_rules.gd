class_name CombatRules
extends RefCounted
## Чистые правила боя: фазы удара, окно связки, защита (парирование / блок / попадание), равновесие, отброс.
## Числа — data/combat.json.


static func total(atk: Dictionary) -> float:
	return float(atk.get("startup", 0.2)) + float(atk.get("active", 0.1)) + float(atk.get("recovery", 0.3))


## Фаза удара в момент t от начала: startup (замах), active (бьёт), recovery (восстановление), done.
static func phase(t: float, atk: Dictionary) -> String:
	var s := float(atk.get("startup", 0.2))
	var a := float(atk.get("active", 0.1))
	if t < s:
		return "startup"
	if t < s + a:
		return "active"
	if t < total(atk):
		return "recovery"
	return "done"


## Можно ли уже начать следующий удар связки (последняя часть восстановления).
static func can_chain(t: float, atk: Dictionary) -> bool:
	var s := float(atk.get("startup", 0.2)) + float(atk.get("active", 0.1))
	return t >= s + float(atk.get("recovery", 0.3)) * float(atk.get("chain_from", 0.35))


## Какой удар начинать: первый в связке (или сильный, если кнопку держали долго), следующий — из поля next.
static func next_attack(current: String, held: float, attacks: Dictionary, heavy_hold: float) -> String:
	if current == "":
		return "heavy" if held >= heavy_hold and attacks.has("heavy") else "light1"
	return str(attacks.get(current, {}).get("next", ""))


## Атакующий спереди защищающегося (в дуге щита guard_deg)?
static func in_guard_arc(def_pos: Vector3, def_fwd: Vector3, att_pos: Vector3, guard_deg: float) -> bool:
	var to := Vector3(att_pos.x - def_pos.x, 0.0, att_pos.z - def_pos.z)
	var f := Vector3(def_fwd.x, 0.0, def_fwd.z)
	if to.length() < 0.01 or f.length() < 0.01:
		return true
	return f.normalized().angle_to(to.normalized()) <= deg_to_rad(guard_deg) * 0.5


## Исход удара по защищающемуся: "parry" — щит поднят только что (окно парирования),
## "block" — щит поднят раньше, "hit" — щита нет или удар сбоку/сзади.
## pressed_at — когда подняли щит, prev_pressed_at — когда поднимали до этого (частое нажатие сужает окно).
## Сколько парирований подряд: +1, если прошлое было не дольше memory секунд назад, иначе счёт с единицы.
static func parry_count(was: int, since_last: float, memory: float) -> int:
	return was + 1 if was > 0 and since_last <= memory else 1


## Особые удары: unblockable — щит не держит совсем (ловушка, кольцо по полу), unparryable — только блок.
static func limit_defense(res: String, hit: Dictionary) -> String:
	if bool(hit.get("unblockable", false)):
		return "hit"
	if bool(hit.get("unparryable", false)) and res == "parry":
		return "block"
	return res


static func defend(now: float, guarding: bool, pressed_at: float, prev_pressed_at: float, in_arc: bool, block: Dictionary) -> String:
	if not guarding or not in_arc:
		return "hit"
	var window := float(block.get("parry_window", 0.22))
	if pressed_at - prev_pressed_at < float(block.get("spam_gap", 0.5)):
		window = float(block.get("parry_spam_window", 0.117))
	return "parry" if now - pressed_at <= window else "block"


## Удар по равновесию: {"left": остаток, "broken": сбит ли с ног (ошеломлён)}.
static func poise_hit(left: float, dmg: float, max_poise: float) -> Dictionary:
	var l := left - dmg
	if l <= 0.0:
		return {"left": max_poise, "broken": true}
	return {"left": l, "broken": false}


## Отброс по горизонтали от атакующего к цели.
static func knockback(from: Vector3, to: Vector3, speed: float) -> Vector3:
	var d := Vector3(to.x - from.x, 0.0, to.z - from.z)
	if d.length() < 0.01:
		return Vector3.ZERO
	return d.normalized() * speed


## Попадает ли сфера удара (центр, радиус) в цель (капсула: низ, высота, радиус).
static func sphere_hits_capsule(center: Vector3, r: float, base: Vector3, height: float, cap_r: float) -> bool:
	var y := clampf(center.y, base.y + cap_r, base.y + maxf(cap_r, height - cap_r))
	var closest := Vector3(base.x, y, base.z)
	return center.distance_to(closest) <= r + cap_r

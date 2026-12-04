class_name ArchetypeRules
extends RefCounted
## Решения архетипов врагов (COMBAT_AND_AI.md §5): маг выбирает приём, арбалетчик — укрытие, босс — фазу и окно
## уязвимости. Чистые функции под тесты; узлы — EnemyBrain-ы в src/enemies/brains/. Числа — data/combat.json.


## Маг: что делать сейчас. cd — оставшиеся перезарядки {teleport, shield, zone, orbs}; shield_up — щит уже стоит.
## Порядок: слишком близко → телепорт (или щит, если телепорт не готов); среднее → круг на земле; иначе — сферы;
## ничего не готово — «отойти» (держать дистанцию).
static func mage_action(dist: float, cd: Dictionary, shield_up: bool, m: Dictionary) -> String:
	if dist < float(m.get("panic_dist", 3.2)):
		if float(cd.get("teleport", 0.0)) <= 0.0:
			return "teleport"
		if not shield_up and float(cd.get("shield", 0.0)) <= 0.0:
			return "shield"
	if float(cd.get("zone", 0.0)) <= 0.0 and dist >= float(m.get("zone_min", 3.0)) and dist <= float(m.get("zone_max", 12.0)):
		return "zone"
	if float(cd.get("orbs", 0.0)) <= 0.0 and dist <= float(m.get("orbs_max", 16.0)):
		return "orbs"
	return "keep"


## Куда телепортироваться: точка из cands (Vector3), не ближе min_d и не дальше max_d от героя, не в зонах
## безопасности; среди подходящих — ближе к желаемой дистанции want_d. Нет подходящих — Vector3.INF.
static func teleport_spot(cands: Array, hero: Vector3, zones: Array, m: Dictionary) -> Vector3:
	var lo := float(m.get("teleport_min", 7.0))
	var hi := float(m.get("teleport_max", 13.0))
	var want := float(m.get("teleport_want", 10.0))
	var best := Vector3.INF
	var best_s := INF
	for c in cands:
		var p: Vector3 = c
		var d := Vector2(p.x - hero.x, p.z - hero.z).length()
		if d < lo or d > hi:
			continue
		if SpawnRules.in_zone(Vector2(p.x, p.z), zones) != "":
			continue
		var s := absf(d - want)
		if s < best_s:
			best_s = s
			best = p
	return best


## Арбалетчик: укрытие после выстрела — точка из covers, от которой до героя дальше keep_min, ближе keep_max,
## и которая не ближе к герою, чем стрелок сейчас (отходит, а не бежит навстречу). Ближайшая к стрелку. Нет — INF.
static func cover_spot(covers: Array, me: Vector3, hero: Vector3, keep_min: float, keep_max: float) -> Vector3:
	var best := Vector3.INF
	var best_d := INF
	var my_d := Vector2(me.x - hero.x, me.z - hero.z).length()
	for c in covers:
		var p: Vector3 = c
		var dh := Vector2(p.x - hero.x, p.z - hero.z).length()
		if dh < keep_min or dh > keep_max or dh < my_d - 1.0:
			continue
		var dm := Vector2(p.x - me.x, p.z - me.z).length()
		if dm < best_d:
			best_d = dm
			best = p
	return best


## Фаза босса по доле здоровья: пороги по убыванию, например [0.6, 0.3] → 1 до 60 %, 2 до 30 %, дальше 3.
static func phase_for(frac: float, thresholds: Array) -> int:
	var ph := 1
	for t in thresholds:
		if frac <= float(t):
			ph += 1
	return ph


## Серия ударов: сколько попаданий подряд (каждое не позже window после прошлого). Достигло need — окно уязвимости.
## Ответ: {count, broken}.
static func hit_streak(count: int, since_last: float, window: float, need: int) -> Dictionary:
	var c := count + 1 if since_last <= window else 1
	if need > 0 and c >= need:
		return {"count": 0, "broken": true}
	return {"count": c, "broken": false}


## Стражник отражает удар о щит героя: после blocked_max отбитых подряд — пинок-пролом (красный, щит не держит).
static func guard_after_block(blocked: int, blocked_max: int) -> String:
	if blocked_max > 0 and blocked >= blocked_max:
		return "guard_break"
	return "recoil"

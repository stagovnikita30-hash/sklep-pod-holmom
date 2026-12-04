class_name FoliageRules
extends RefCounted
## Правила приминания травы (FOLIAGE_AND_AMBIENCE.md §4): кто, каким пятном и с какой силой приминает траву.
## Чистая логика без узлов — под тесты (test_foliage_rules). Числа — в FoliageSettings (data/foliage.tres).
## Пятно: {r: радиус, м; s: сила 0..1,5 (1 — трава легла почти полностью; больше — дольше не поднимается)}.

const NONE := {"r": 0.0, "s": 0.0}


## Герой по состоянию: стоит — трава слегка расступилась у ног; идёт/бежит — шире; рывок — широкое пятно.
## state — имя состояния Player (move, dash, ride, swim, …), speed — скорость по земле, м/с.
static func hero_push(state: String, speed: float, s: FoliageSettings) -> Dictionary:
	match state:
		"ride", "swim", "dead":
			return NONE.duplicate()                         # верхом приминает лошадь; в воде травы нет
		"dash":
			return {"r": s.dash_radius, "s": 1.2}
		"roll":
			return {"r": s.hero_run_radius * 1.1, "s": 1.1}
	var k := clampf(speed / 6.0, 0.0, 1.0)
	if speed < 0.3:
		return {"r": s.hero_radius * 0.8, "s": 0.7}
	return {"r": lerpf(s.hero_radius, s.hero_run_radius, k), "s": lerpf(0.85, 1.0, k)}


## Всплеск при приземлении: падал со скоростью fall (м/с, положительная) — кольцо травы ложится от точки.
## Медленнее land_min_fall — без всплеска.
static func landing_push(fall: float, s: FoliageSettings) -> Dictionary:
	if fall < s.land_min_fall:
		return NONE.duplicate()
	var k := clampf((fall - s.land_min_fall) / 8.0, 0.0, 1.0)
	return {"r": s.land_radius * lerpf(0.75, 1.25, k), "s": lerpf(1.15, 1.45, k)}


## Лошадь по шагу (0 стоит, 1 шаг, 2 рысь, 3 галоп): чем быстрее — тем шире полоса и дольше след.
static func horse_push(gait: int, s: FoliageSettings) -> Dictionary:
	match gait:
		1:
			return {"r": s.horse_radius.x, "s": 0.95}
		2:
			return {"r": s.horse_radius.y, "s": 1.15}
		3:
			return {"r": s.horse_radius.z, "s": s.horse_gallop_strength}
	return {"r": s.horse_radius.x * 0.85, "s": 0.7}


## Любой другой толкатель (тележка, житель, враг): радиус и сила по скорости; стоящий — слабее.
static func generic_push(radius: float, strength: float, speed: float) -> Dictionary:
	return {"r": radius, "s": strength * lerpf(0.55, 1.0, clampf(speed / 3.0, 0.0, 1.0))}


## Множитель силы по высоте толкателя над землёй: в прыжке над травой и на мосту над лугом — ничего.
static func height_fade(h: float, max_h: float) -> float:
	return 1.0 - smoothstep(max_h * 0.5, max_h, h)


## Сила пятна в точке на расстоянии d от центра (мягкий край).
static func kernel(d: float, r: float, strength: float) -> float:
	if r <= 0.0 or d >= r:
		return 0.0
	return strength * (1.0 - smoothstep(r * 0.55, r, d))


## Сколько осталось от примятия силы s0 через age секунд (трава поднимается за recover секунд, сначала медленно).
## Та же формула — в шейдере (foliage_common.gdshaderinc: fol_trample_decay).
static func decay(s0: float, age: float, recover: float) -> float:
	if recover <= 0.0:
		return 0.0
	return s0 * (1.0 - smoothstep(0.12, 1.0, clampf(age / recover, 0.0, 1.0)))


## Наклон травинки (радианы) при силе s: не больше max_bend.
static func bend_angle(s: float, max_bend_deg: float) -> float:
	return deg_to_rad(max_bend_deg) * clampf(s, 0.0, 1.0)

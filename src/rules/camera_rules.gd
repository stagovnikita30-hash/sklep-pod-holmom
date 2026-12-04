class_name CameraRules
extends RefCounted
## Живая камера (COMBAT_AND_AI.md §2): чего камера хочет в этом кадре — дистанция, поле зрения, упреждение,
## мягкий захват, толчок. Чистые функции под тесты; узел — CameraRig. Числа — data/player.json → camera.
## Все новые ключи необязательны: без них камера ведёт себя как раньше (дистанция distance, FOV fov, без упреждения).


## Контекст кадра: {speed, sprint, air, dash, threat (0..1 — сколько врагов в бою рядом), boss, locked}.
## Ответ: {dist, fov, height} — цель, к которой CameraRig плавно идёт.
static func want(ctx: Dictionary, cfg: Dictionary) -> Dictionary:
	var dist := float(cfg.get("distance", 4.3))
	var fov := float(cfg.get("fov", 62.0))
	var height := float(cfg.get("height", 1.5))
	var threat := clampf(float(ctx.get("threat", 0.0)), 0.0, 1.0)
	if bool(ctx.get("locked", false)):
		dist = float(cfg.get("lock_distance", dist))
	elif threat > 0.0:
		dist = lerpf(dist, float(cfg.get("combat_distance", dist)), threat)
	if bool(ctx.get("boss", false)):
		dist = maxf(dist, float(cfg.get("boss_distance", dist)))
		height += float(cfg.get("boss_height_add", 0.0))
	if bool(ctx.get("sprint", false)):
		dist += float(cfg.get("sprint_distance_add", 0.0))
		fov += float(cfg.get("sprint_fov_add", 0.0))
	if bool(ctx.get("air", false)):
		dist += float(cfg.get("air_distance_add", 0.0))
		fov += float(cfg.get("air_fov_add", 0.0))
	if bool(ctx.get("dash", false)):
		fov += float(cfg.get("dash_fov_add", 0.0))
	return {"dist": dist, "fov": fov, "height": height}


## Упреждение: шарнир чуть впереди по ходу героя (видно, куда бежишь). vel — скорость героя, ноль при захвате цели.
static func lead(vel: Vector3, cfg: Dictionary) -> Vector3:
	var h := Vector3(vel.x, 0.0, vel.z)
	var top := maxf(0.1, float(cfg.get("lead_full_speed", 7.6)))
	var k := clampf(h.length() / top, 0.0, 1.0)
	if k < 0.05:
		return Vector3.ZERO
	return h.normalized() * float(cfg.get("lead", 0.0)) * k


## Угроза: сколько врагов в бою ближе r (каждый следующий весит меньше). 0 — никого, 1 — трое и больше.
static func threat(dists: Array, r: float) -> float:
	var t := 0.0
	for dv in dists:
		var dd := float(dv)
		if dd < r:
			t += 0.45 * (1.0 - dd / r) + 0.25
	return clampf(t, 0.0, 1.0)


## Мягкий захват: лучший враг для «подсказки» кадра — в конусе взгляда камеры и ближе soft_range.
## cands — [{pos: Vector3, alive: bool, alerted: bool}], cam_fwd — взгляд камеры по земле. Ответ — индекс или -1.
static func soft_pick(hero: Vector3, cam_fwd: Vector3, cands: Array, cfg: Dictionary) -> int:
	var rng := float(cfg.get("soft_range", 0.0))
	if rng <= 0.0:
		return -1
	var cone := deg_to_rad(float(cfg.get("soft_cone_deg", 70.0)))
	var f := Vector3(cam_fwd.x, 0.0, cam_fwd.z).normalized()
	var best := -1
	var best_s := INF
	for i in cands.size():
		var c: Dictionary = cands[i]
		if not bool(c.get("alive", true)) or not bool(c.get("alerted", true)):
			continue
		var to: Vector3 = (c["pos"] as Vector3) - hero
		to.y = 0.0
		var d := to.length()
		if d > rng or d < 0.3:
			continue
		var ang := f.angle_to(to / d)
		if ang > cone:
			continue
		var s := d + ang * 4.0          # ближе и ровнее по центру — лучше
		if s < best_s:
			best_s = s
			best = i
	return best


## Поворот камеры, чтобы герой и мягкая цель были в кадре: куда смотреть (yaw) — на середину между ними,
## но не дальше max_deg от нынешнего взгляда (мягко, а не как жёсткий захват).
static func soft_yaw(cur_yaw: float, hero: Vector3, target: Vector3, cfg: Dictionary) -> float:
	var mid := hero.lerp(target, float(cfg.get("soft_mid", 0.4)))
	var to := mid - hero
	to.y = 0.0
	if to.length() < 0.2:
		return cur_yaw
	var want_yaw := atan2(-to.x, -to.z)          # тот же счёт, что PlayerRules.yaw_of (−Z — «вперёд»)
	var diff := wrapf(want_yaw - cur_yaw, -PI, PI)
	var lim := deg_to_rad(float(cfg.get("soft_max_deg", 35.0)))
	return cur_yaw + clampf(diff, -lim, lim)


## Толчок камеры — пружина с затуханием (смещение off и скорость vel); шаг по реальному времени.
## Ответ: [off, vel]. Критическое затухание при damping = 2·√k.
static func spring_step(off: Vector3, vel: Vector3, dt: float, k: float, damping: float) -> Array:
	var acc := -off * k - vel * damping
	vel += acc * dt
	off += vel * dt
	if off.length() < 0.0005 and vel.length() < 0.005:
		return [Vector3.ZERO, Vector3.ZERO]
	return [off, vel]


## Сила толчка от взрыва/удара на расстоянии d (м): полная вблизи, к радиусу r — ноль.
static func impulse_falloff(strength: float, d: float, r: float) -> float:
	if r <= 0.0 or d >= r:
		return 0.0
	var k := 1.0 - d / r
	return strength * k * k

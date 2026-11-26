class_name LockRules
extends RefCounted
## Чистая логика захвата цели: кого взять, когда отпустить, на кого переключиться.
## Кандидат — словарь {"id", "pos": Vector3 (точка прицела), "visible": bool}. cfg — раздел "lock" из data/player.json.


## Индекс лучшей цели или -1: в пределах range от героя, внутри конуса cone_deg вокруг взгляда камеры (по горизонтали),
## видимая. Лучшая — ближе всех к центру взгляда; при равенстве углов — ближе к герою.
static func pick(cam_pos: Vector3, cam_fwd: Vector3, player_pos: Vector3, cands: Array, cfg: Dictionary) -> int:
	var rng := float(cfg.get("range", 15.0))
	var half := deg_to_rad(float(cfg.get("cone_deg", 60.0))) * 0.5
	var fwd := Vector3(cam_fwd.x, 0.0, cam_fwd.z).normalized()
	var best := -1
	var best_score := INF
	for i in cands.size():
		var c: Dictionary = cands[i]
		if not bool(c.get("visible", true)):
			continue
		var pos: Vector3 = c["pos"]
		var dist := Vector2(pos.x - player_pos.x, pos.z - player_pos.z).length()
		if dist > rng:
			continue
		var to := Vector3(pos.x - cam_pos.x, 0.0, pos.z - cam_pos.z)
		if to.length() < 0.01:
			continue
		var ang := fwd.angle_to(to.normalized()) if fwd.length() > 0.5 else 0.0
		if ang > half:
			continue
		var score := ang + dist / rng * 0.15
		if score < best_score:
			best_score = score
			best = i
	return best


## Отпустить цель: слишком далеко или не видна дольше lost_sight_sec.
static func should_break(player_pos: Vector3, target_pos: Vector3, unseen_sec: float, cfg: Dictionary) -> bool:
	var dist := Vector2(target_pos.x - player_pos.x, target_pos.z - player_pos.z).length()
	return dist > float(cfg.get("break_dist", 20.0)) or unseen_sec > float(cfg.get("lost_sight_sec", 1.0))


## Герой давит «от цели» (направление ввода смотрит от неё больше чем на ~110°).
static func is_away(to_target: Vector3, wish: Vector3) -> bool:
	var t := Vector2(to_target.x, to_target.z)
	var w := Vector2(wish.x, wish.z)
	if w.length() < 0.5 or t.length() < 0.01:
		return false
	return w.normalized().dot(t.normalized()) < -0.35


## Убегает — отпустить цель, чтобы камера смотрела, куда бежим: с бегом (Shift) почти сразу,
## без бега — когда уже отошёл дальше flee_dist и пятится дольше flee_sec.
static func should_flee(away_sec: float, sprint: bool, dist: float, cfg: Dictionary) -> bool:
	if sprint and away_sec > float(cfg.get("flee_sprint_sec", 0.15)):
		return true
	return away_sec > float(cfg.get("flee_sec", 1.0)) and dist > float(cfg.get("flee_dist", 8.0))


## Следующая цель при переключении: side = +1 вправо, -1 влево (относительно направления герой → текущая цель).
## Берётся ближайшая по углу в нужную сторону; нет такой — -1.
static func switch_to(player_pos: Vector3, current_pos: Vector3, cands: Array, side: int, cfg: Dictionary) -> int:
	var rng := float(cfg.get("range", 15.0))
	var base := Vector3(current_pos.x - player_pos.x, 0.0, current_pos.z - player_pos.z).normalized()
	var best := -1
	var best_ang := INF
	for i in cands.size():
		var c: Dictionary = cands[i]
		if not bool(c.get("visible", true)):
			continue
		var pos: Vector3 = c["pos"]
		var to := Vector3(pos.x - player_pos.x, 0.0, pos.z - player_pos.z)
		if to.length() > rng or to.length() < 0.01:
			continue
		var signed := base.signed_angle_to(to.normalized(), Vector3.UP)   # + влево (против часовой сверху)
		var ang := -signed * float(side)
		if ang > 0.02 and ang < best_ang:
			best_ang = ang
			best = i
	return best

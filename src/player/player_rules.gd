class_name PlayerRules
extends RefCounted
## Чистая логика героя (без узлов сцены): скорости, сглаживание, перекат, автопрыжок, направление от камеры.
## Все числа — из data/player.json (словарь cfg).


## Доля сглаживания за кадр, не зависящая от FPS: 1 - e^(-rate·dt).
static func smooth(rate: float, dt: float) -> float:
	return 1.0 - exp(-rate * dt)


## Желаемая скорость по силе наклона ввода (0..1) и спринту: слабый наклон — шаг, сильный — бег.
static func target_speed(input_len: float, sprint: bool, cfg: Dictionary) -> float:
	if input_len < 0.05:
		return 0.0
	if input_len < float(cfg.get("walk_input", 0.55)):
		return float(cfg.get("walk_speed", 2.0))
	if sprint:
		return float(cfg.get("sprint_speed", 7.6))
	return float(cfg.get("run_speed", 5.2))


## Направление движения в мире по вводу (x — вправо, y — назад, как Input.get_vector) и рысканью камеры.
static func cam_relative(input: Vector2, cam_yaw: float) -> Vector3:
	var fwd := Vector3(-sin(cam_yaw), 0.0, -cos(cam_yaw))
	var right := Vector3(cos(cam_yaw), 0.0, -sin(cam_yaw))
	return right * input.x - fwd * input.y


## Горизонтальная скорость к цели: величина — с разгоном/торможением, направление на земле поворачивает быстро
## (смена курса не гасит скорость, как в экшен-приключениях), в воздухе — медленно.
static func approach(current: Vector3, target: Vector3, dt: float, cfg: Dictionary, on_floor: bool) -> Vector3:
	if not on_floor:
		return current.move_toward(target, float(cfg.get("air_accel", 3.0)) * dt)
	var cur_len := current.length()
	var tgt_len := target.length()
	var a := float(cfg.get("accel", 16.0)) if tgt_len >= cur_len else float(cfg.get("decel", 20.0))
	var new_len := move_toward(cur_len, tgt_len, a * dt)
	if tgt_len < 0.001:
		return current.normalized() * new_len if cur_len > 0.001 else Vector3.ZERO
	var tdir := target / tgt_len
	if cur_len < 0.3:
		return tdir * new_len
	var cdir := current / cur_len
	var k := smooth(float(cfg.get("turn_rate", 14.0)) * 1.4, dt)
	# поворот вокруг вертикали (slerp на почти горизонтальных векторах ругался на «ненормальную ось» при аналоговом вводе)
	var ndir := tdir
	if cdir.dot(tdir) > -0.999:
		ndir = Vector3(cdir.x, 0.0, cdir.z).normalized().rotated(Vector3.UP, Vector3(cdir.x, 0.0, cdir.z).signed_angle_to(Vector3(tdir.x, 0.0, tdir.z), Vector3.UP) * k)
		ndir.y = lerpf(cdir.y, tdir.y, k)
	return ndir.normalized() * new_len


## Неуязвим ли герой в момент t переката (окно неуязвимости из данных).
static func roll_invulnerable(t: float, cfg: Dictionary) -> bool:
	var w: Array = cfg.get("roll_iframes", [0.033, 0.433])
	return t >= float(w[0]) and t <= float(w[1])


## Скорость переката: с roll_speed плавно падает до roll_end_speed к концу.
static func roll_speed_at(t: float, cfg: Dictionary) -> float:
	var total := maxf(0.01, float(cfg.get("roll_time", 0.55)))
	var k := clampf(t / total, 0.0, 1.0)
	return lerpf(float(cfg.get("roll_speed", 8.5)), float(cfg.get("roll_end_speed", 3.0)), k * k)


## Автопрыжок с края: только что сошёл с опоры (не прыжком), бежит достаточно быстро и не летит вверх.
static func should_auto_jump(was_on_floor: bool, on_floor: bool, horiz_speed: float, vy: float, cfg: Dictionary) -> bool:
	return was_on_floor and not on_floor and vy <= 0.1 and horiz_speed >= float(cfg.get("auto_jump_min_speed", 3.0))


## Поворот рысканья к цели по кратчайшей дуге со сглаживанием.
static func turn_toward(yaw: float, target_yaw: float, rate: float, dt: float) -> float:
	return yaw + wrapf(target_yaw - yaw, -PI, PI) * smooth(rate, dt)


## Рысканье, при котором -Z смотрит вдоль dir (как look_at в Godot).
static func yaw_of(dir: Vector3) -> float:
	return atan2(-dir.x, -dir.z)


## Клип ходьбы по скорости и скорость его воспроизведения, чтобы ноги не скользили.
static func locomotion_clip(speed: float, cfg: Dictionary) -> Array:
	var speeds: Dictionary = cfg.get("anim_speeds", {})
	if speed < 0.25:
		return ["Idle", 1.0]
	var clip := "Walk"
	if speed > float(speeds.get("walk_max", 1.2)):
		clip = "Jog_Slow"
	if speed > float(speeds.get("jog_max", 3.4)):
		clip = "Jog_Fwd"
	var native := float(speeds.get(clip, speed))
	return [clip, clampf(speed / maxf(0.1, native), 0.6, 2.2)]

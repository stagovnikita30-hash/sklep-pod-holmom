class_name CameraRig
extends Node3D
## Камера от третьего лица: шарнир на высоте плеч героя, отъезд назад с проверкой стен (сферой), мышь крутит.
## Режим захвата: камера сама встаёт за героем так, чтобы в кадре были и он, и цель.
## Работает в _process (с частотой экрана) и следует за сглаженным положением героя
## (physics interpolation): на мониторе 144 Гц нет дёрганья от физики 60 Гц.
## Сглаживание через 1 - e^(-rate·dt) — одинаково при любом FPS.

var player: Player
var camera: Camera3D
var yaw := 0.0
var pitch := 0.0
var cfg := {}
## Сценарий управляет камерой сам: настоящая мышь не мешает (окно не забирает курсор).
var scripted := false
var _dist := 4.3
var _idle_mouse := 0.0
var _recenter_to := NAN
var _hold_yaw := NAN
var _hold_input := Vector2.ZERO
var _captured_at := 0
var _last_mode := -1
var _pivot := Vector3.ZERO
var _sphere := SphereShape3D.new()
## Тряска: «травма» 0..1 спадает по реальному времени (и во время стоп-кадра), смещение = травма².
var _fov_punch := 0.0
var trauma := 0.0
var _shake_t := 0.0
const SHAKE_DECAY := 1.4
const SHAKE_ROT := Vector3(0.035, 0.035, 0.05)   # радианы: наклон, поворот, крен
## Живая камера (COMBAT_AND_AI.md §2, CameraRules): упреждение по ходу, дистанция и FOV по ситуации, мягкий захват,
## пружинный толчок от взрывов и сильных ударов, «усики» по бокам против столбов и стен.
var _lead := Vector3.ZERO
var _fov_cur := 62.0
var _height_cur := 1.5
var _kick := Vector3.ZERO          # смещение камеры от толчка (локально к шарниру)
var _kick_v := Vector3.ZERO
var _side := 0.0                   # сдвиг вбок от близкой стены (усики)
var soft_target: Node3D            # мягкая цель: в кадре, на неё наводится удар; жёсткий захват (Tab) сильнее
var last_want := {}                # для сценариев и панели: чего камера хотела в прошлом кадре
var _scan_t := 0.0
var _threat := 0.0
var _boss_near := false


func setup(p: Player) -> void:
	player = p
	cfg = p.cfg.get("camera", {})
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # двигаем сами каждый кадр экрана
	_sphere.radius = 0.25
	camera = Camera3D.new()
	camera.fov = float(cfg.get("fov", 62.0))
	camera.near = 0.08
	camera.far = 600.0
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)
	yaw = p.facing_yaw
	pitch = deg_to_rad(float(cfg.get("pitch_default", -14.0)))
	_dist = float(cfg.get("distance", 4.3))
	_fov_cur = camera.fov
	_height_cur = float(cfg.get("height", 1.5))
	snap()
	camera.current = true
	p.camera_rig = self
	Fx.trauma_added.connect(add_trauma)
	Fx.impulse_added.connect(impulse)


## Толчок камеры от события в точке pos (взрыв, сильный удар, парирование): сила падает к radius.
## Камеру отталкивает от точки (и чуть вверх), пружина возвращает её за ~0,3 с.
func impulse(pos: Vector3, strength: float, radius: float) -> void:
	if camera == null or not camera.is_inside_tree():
		return
	var cp := camera.global_position
	var k := CameraRules.impulse_falloff(strength, cp.distance_to(pos), radius)
	if k <= 0.0:
		return
	var away := cp - pos
	away = away.normalized() if away.length() > 0.05 else -global_transform.basis.z
	var local := global_transform.basis.inverse() * (away + Vector3.UP * 0.35).normalized()
	_kick_v += local * k * float(cfg.get("kick_speed", 2.4))
	add_trauma(k * float(cfg.get("kick_trauma", 0.25)))


## Краткий «толчок» поля зрения на сильном попадании.
func fov_punch(deg: float) -> void:
	_fov_punch = maxf(_fov_punch, deg)


func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)


## Сразу встать на место без сглаживания (начало уровня, телепорт).
func snap() -> void:
	_pivot = _pivot_target()
	_apply(1.0)


func _unhandled_input(ev: InputEvent) -> void:
	if player == null or scripted:
		return
	if ev is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var m := ev as InputEventMouseMotion
		# сразу после захвата курсора Windows присылает рывок к центру окна — его не считаем
		if Time.get_ticks_msec() - _captured_at < 300 or m.relative.length() > 400.0:
			return
		_mouse(m.relative)
	elif ev is InputEventMouseButton and ev.pressed:
		_wheel((ev as InputEventMouseButton).button_index)


func _mouse(rel: Vector2) -> void:
	var sens := float(cfg.get("sens", 0.0026))
	if player.lock_target == null:
		yaw -= rel.x * sens
		if not is_nan(_hold_yaw):
			_hold_yaw -= rel.x * sens
	pitch = clampf(pitch - rel.y * sens, deg_to_rad(float(cfg.get("pitch_min", -60.0))), deg_to_rad(float(cfg.get("pitch_max", 40.0))))
	_idle_mouse = 0.0
	_recenter_to = NAN


func _wheel(button: int) -> void:
	if player.lock_target == null:
		return
	if button == MOUSE_BUTTON_WHEEL_UP:
		player.switch_lock(-1)
	elif button == MOUSE_BUTTON_WHEEL_DOWN:
		player.switch_lock(1)


## Для сценариев: повернуть камеру как от движения мыши на dx, dy пикселей.
func look(dx: float, dy: float) -> void:
	var n := maxi(1, ceili(Vector2(dx, dy).length() / 100.0))
	for i in n:
		_mouse(Vector2(dx, dy) / n)


## Для сценариев: колесо мыши (1 — вниз, смена цели вправо; -1 — вверх, влево).
func wheel(dir: int) -> void:
	_wheel(MOUSE_BUTTON_WHEEL_DOWN if dir > 0 else MOUSE_BUTTON_WHEEL_UP)


## Убегаем от врага: камера плавно встаёт за спину по направлению бега, а управление
## «держит» прежний поворот, пока игрок не сменит направление — герой бежит ровно, без кругов.
func swing_behind(run_yaw: float, input: Vector2) -> void:
	_hold_yaw = yaw
	_hold_input = input
	_recenter_to = run_yaw


## Поворот, от которого считается направление WASD.
func control_yaw() -> float:
	return yaw if is_nan(_hold_yaw) else _hold_yaw


## Игрок отпустил клавиши или сменил направление больше чем на ~60° — управление снова от камеры.
## (Назад → назад-влево — это всё ещё бегство: держим, иначе «назад» вдруг поведёт обратно к врагу.)
func update_hold(input: Vector2) -> void:
	if is_nan(_hold_yaw):
		return
	if input.length() < 0.2 or absf(input.angle_to(_hold_input)) > deg_to_rad(float(cfg.get("hold_turn_deg", 60.0))):
		_hold_yaw = NAN


## Плавно встать за спину героя (нажал захват, а целей нет).
func recenter(target_yaw: float) -> void:
	_recenter_to = target_yaw


func _process(dt: float) -> void:
	if player == null or not player.is_inside_tree():
		return
	if Input.mouse_mode != _last_mode:
		_last_mode = Input.mouse_mode
		_captured_at = Time.get_ticks_msec()
	_idle_mouse += dt
	var target := player.lock_target
	var want_dist := float(cfg.get("distance", 4.3))
	if target != null:
		var tp := Player.lock_point(target)
		var hero := _hero_pos()
		var to := tp - hero
		to.y = 0.0
		if to.length() > 0.2:
			yaw = PlayerRules.turn_toward(yaw, PlayerRules.yaw_of(to), float(cfg.get("lock_rate", 7.0)), dt)
		# немного смотрим вниз на цель, если она ниже, и вверх — если выше
		var dist := maxf(1.0, Vector2(to.x, to.z).length())
		var want_pitch := clampf(atan2(tp.y - (hero.y + float(cfg.get("height", 1.5))), dist) - 0.22, deg_to_rad(-40.0), deg_to_rad(15.0))
		pitch = lerpf(pitch, want_pitch, PlayerRules.smooth(float(cfg.get("lock_rate", 7.0)) * 0.5, dt))
		want_dist = float(cfg.get("lock_distance", 4.8))
	elif not is_nan(_recenter_to):
		yaw = PlayerRules.turn_toward(yaw, _recenter_to, 10.0, dt)
		if absf(wrapf(_recenter_to - yaw, -PI, PI)) < 0.02:
			_recenter_to = NAN
	elif bool(Prefs.get_value("camera_follow")) and _idle_mouse > float(cfg.get("auto_delay", 1.2)):
		# сама разворачивается за спину, когда бежим и мышь не трогаем
		var hv := Vector2(player.velocity.x, player.velocity.z)
		if hv.length() > 3.0:
			# поворот по боковой составляющей бега (синус угла): вбок — быстро, прямо на камеру — никак
			# (иначе «назад» поворачивается вместе с камерой и герой бегает кругами)
			yaw += sin(wrapf(player.facing_yaw - yaw, -PI, PI)) * float(cfg.get("auto_rate", 1.2)) * dt
	_live(dt, target != null)
	if target == null and not is_nan(float(last_want.get("dist", NAN))):
		want_dist = float(last_want["dist"])
	_shake(dt)
	_dist = lerpf(_dist, want_dist, PlayerRules.smooth(float(cfg.get("dist_rate", 4.0)), dt))
	_pivot = _pivot.lerp(_pivot_target(), PlayerRules.smooth(float(cfg.get("follow_rate", 14.0)), dt))
	_apply(dt)


## Живость: что вокруг (угроза, босс), чего хочет кадр (CameraRules.want), упреждение, мягкий захват, пружина толчка.
## Без новых ключей в player.json → camera всё это молчит, камера как прежде.
func _live(dt: float, locked: bool) -> void:
	var real_dt := dt / maxf(Engine.time_scale, 0.0001)     # стоп-кадр не замораживает FOV и пружину
	_scan_t -= dt
	if _scan_t <= 0.0:
		_scan_t = 0.2
		_scan_enemies()
	var st := player.state
	var hv := Vector3(player.velocity.x, 0.0, player.velocity.z)
	var ctx := {"speed": hv.length(), "locked": locked, "threat": _threat, "boss": _boss_near,
		"sprint": st == Player.State.MOVE and hv.length() > float(player.cfg.get("run_speed", 5.0)) + 0.4,
		"air": st == Player.State.AIR, "dash": st == Player.State.DASH or st == Player.State.ROLL}
	last_want = CameraRules.want(ctx, cfg)
	last_want["threat"] = _threat
	_fov_cur = lerpf(_fov_cur, float(last_want["fov"]), PlayerRules.smooth(float(cfg.get("fov_rate", 5.0)), real_dt))
	_height_cur = lerpf(_height_cur, float(last_want["height"]), PlayerRules.smooth(3.0, dt))
	var want_lead := Vector3.ZERO if locked or st == Player.State.RIDE else CameraRules.lead(hv, cfg)
	_lead = _lead.lerp(want_lead, PlayerRules.smooth(float(cfg.get("lead_rate", 2.5)), dt))
	_soft(dt, locked)
	var sp := CameraRules.spring_step(_kick, _kick_v, real_dt, float(cfg.get("kick_k", 160.0)), float(cfg.get("kick_damp", 20.0)))
	_kick = sp[0]
	_kick_v = sp[1]
	last_want["soft"] = str(soft_target.name) if soft_target != null and is_instance_valid(soft_target) else ""


## Раз в 0,2 с: враги в бою рядом (угроза) и проснувшийся босс неподалёку.
func _scan_enemies() -> void:
	var dists: Array = []
	_boss_near = false
	var hero := _hero_pos()
	var r := float(cfg.get("combat_radius", 10.0))
	for n in get_tree().get_nodes_in_group("enemy"):
		var e := n as Enemy
		if e == null or e.is_dead() or not e.alerted or e.dormant:
			continue
		var d := e.global_position.distance_to(hero)
		dists.append(d)
		if e is Boss and (e as Boss).awake and d < float(cfg.get("boss_radius", 22.0)):
			_boss_near = true
	_threat = CameraRules.threat(dists, r)


## Мягкий захват: самый удобный враг впереди в кадре. Камера доворачивает, только если он уходит к краю кадра и
## герой не бежит (иначе поворот камеры искривил бы бег) и мышь не трогали; удар героя наводится на него.
func _soft(dt: float, locked: bool) -> void:
	soft_target = null
	if locked or float(cfg.get("soft_range", 0.0)) <= 0.0:
		return
	var hero := _hero_pos()
	var cands: Array = []
	var nodes: Array = []
	for n in get_tree().get_nodes_in_group("enemy"):
		var e := n as Enemy
		if e == null or e.dormant:
			continue
		cands.append({"pos": e.global_position, "alive": not e.is_dead(), "alerted": e.alerted})
		nodes.append(e)
	var i := CameraRules.soft_pick(hero, -global_transform.basis.z, cands, cfg)
	if i < 0:
		return
	soft_target = nodes[i]
	var hv := Vector2(player.velocity.x, player.velocity.z).length()
	if _idle_mouse < float(cfg.get("soft_mouse_idle", 0.5)) or hv > float(cfg.get("soft_max_speed", 2.5)):
		return
	var to := soft_target.global_position - hero
	to.y = 0.0
	var off := absf(wrapf(PlayerRules.yaw_of(to) - yaw, -PI, PI))
	if off < deg_to_rad(float(cfg.get("soft_edge_deg", 26.0))):
		return
	yaw = PlayerRules.turn_toward(yaw, CameraRules.soft_yaw(yaw, hero, soft_target.global_position, cfg), float(cfg.get("soft_rate", 2.2)), dt)


## Сглаженное (между шагами физики) положение героя.
func _hero_pos() -> Vector3:
	return player.get_global_transform_interpolated().origin


func _pivot_target() -> Vector3:
	var hero := _hero_pos()
	var p := hero + Vector3.UP * _height_cur + _lead
	if player.lock_target != null:
		# центр кадра немного смещён к цели, чтобы оба были видны
		var tp := Player.lock_point(player.lock_target)
		var off := (tp - p) * 0.25
		off.y *= 0.3
		p += off.limit_length(2.0)
	elif soft_target != null and is_instance_valid(soft_target):
		var so := (soft_target.global_position + Vector3.UP * 1.2 - p) * float(cfg.get("soft_frame", 0.12))
		so.y *= 0.2
		p += so.limit_length(1.0)
	# шарнир не должен оказаться в стене или под настилом моста: луч от груди героя к шарниру
	if is_inside_tree() and p.distance_to(hero) > 0.3:
		var from := hero + Vector3.UP * 1.0
		var q := PhysicsRayQueryParameters3D.create(from, p, Player.LAYER_WORLD, [player.get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			p = from + (p - from).normalized() * maxf(0.0, from.distance_to(hit["position"]) - 0.25)
	return p


## Поставить шарнир и камеру: отъезд назад до стены (сфера), к стене — сразу, от стены — плавно.
func _apply(dt: float) -> void:
	global_position = _pivot
	rotation = Vector3(pitch, yaw, 0.0)
	var back := global_transform.basis.z
	var want := _dist
	if is_inside_tree():
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = _sphere
		q.transform = Transform3D(Basis.IDENTITY, _pivot)
		q.motion = back * _dist
		q.collision_mask = Player.LAYER_WORLD
		q.exclude = [player.get_rid()]
		var r := get_world_3d().direct_space_state.cast_motion(q)
		if r.size() == 2 and r[0] < 1.0:
			want = maxf(0.4, _dist * r[0] - 0.1)
	var cur := camera.position.z
	var z := want if want < cur or dt >= 1.0 else lerpf(cur, want, PlayerRules.smooth(6.0, dt))
	# прижали к стене — камера плавно приподнимается и смотрит поверх головы; совсем вплотную — героя не рисуем
	var squeeze := clampf(1.0 - z / maxf(_dist, 0.1), 0.0, 1.0)
	var rise := squeeze * float(cfg.get("close_rise", 0.8))
	var y := rise if dt >= 1.0 else lerpf(camera.position.y, rise, PlayerRules.smooth(5.0, dt))
	# усики: стена или столб сбоку от камеры — сдвиг в сторону от неё (не влезаем в колонну на развороте)
	var side_want := 0.0
	var wr := float(cfg.get("whisker", 0.0))
	if wr > 0.0 and is_inside_tree() and dt < 1.0:
		var right := global_transform.basis.x
		var cam_at := _pivot + global_transform.basis.z * z + Vector3.UP * y
		var space := get_world_3d().direct_space_state
		for sgn in [1.0, -1.0]:
			var q2 := PhysicsRayQueryParameters3D.create(cam_at, cam_at + right * wr * sgn, Player.LAYER_WORLD, [player.get_rid()])
			var h2 := space.intersect_ray(q2)
			if not h2.is_empty():
				side_want -= sgn * (wr - cam_at.distance_to(h2["position"]))
	_side = side_want if dt >= 1.0 else lerpf(_side, side_want, PlayerRules.smooth(8.0, dt))
	camera.position = Vector3(_side, y, z) + _kick
	if player.view != null:
		var hide_at := float(cfg.get("hide_hero_dist", 0.75))
		if player.view.visible and z < hide_at:
			player.view.visible = false
		elif not player.view.visible and z > hide_at + 0.3:
			player.view.visible = true


## Тряска поворотом камеры (тело и прицел не трогает); суммы синусов — плавно, без «дребезга».
func _shake(dt: float) -> void:
	var real_dt := dt / maxf(Engine.time_scale, 0.0001)
	_fov_punch = maxf(0.0, _fov_punch - real_dt * 28.0)
	camera.fov = _fov_cur - _fov_punch
	trauma = maxf(0.0, trauma - SHAKE_DECAY * real_dt)
	var k := trauma * trauma * float(Prefs.get_value("shake")) if Prefs.v.has("shake") else trauma * trauma
	_shake_t += real_dt * 30.0
	camera.rotation = Vector3(SHAKE_ROT.x * k * sin(_shake_t * 1.7), SHAKE_ROT.y * k * sin(_shake_t * 2.3 + 1.0), SHAKE_ROT.z * k * sin(_shake_t * 1.1 + 2.0))


func forward() -> Vector3:
	return -camera.global_transform.basis.z

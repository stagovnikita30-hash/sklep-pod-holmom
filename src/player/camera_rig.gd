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
	snap()
	camera.current = true
	p.camera_rig = self
	Fx.trauma_added.connect(add_trauma)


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
	_shake(dt)
	_dist = lerpf(_dist, want_dist, PlayerRules.smooth(4.0, dt))
	_pivot = _pivot.lerp(_pivot_target(), PlayerRules.smooth(float(cfg.get("follow_rate", 14.0)), dt))
	_apply(dt)


## Сглаженное (между шагами физики) положение героя.
func _hero_pos() -> Vector3:
	return player.get_global_transform_interpolated().origin


func _pivot_target() -> Vector3:
	var p := _hero_pos() + Vector3.UP * float(cfg.get("height", 1.5))
	if player.lock_target != null:
		# центр кадра немного смещён к цели, чтобы оба были видны
		var tp := Player.lock_point(player.lock_target)
		var off := (tp - p) * 0.25
		off.y *= 0.3
		p += off.limit_length(2.0)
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
	camera.position = Vector3(0.0, y, z)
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
	camera.fov = float(cfg.get("fov", 62.0)) - _fov_punch
	trauma = maxf(0.0, trauma - SHAKE_DECAY * real_dt)
	var k := trauma * trauma * float(Prefs.get_value("shake")) if Prefs.v.has("shake") else trauma * trauma
	_shake_t += real_dt * 30.0
	camera.rotation = Vector3(SHAKE_ROT.x * k * sin(_shake_t * 1.7), SHAKE_ROT.y * k * sin(_shake_t * 2.3 + 1.0), SHAKE_ROT.z * k * sin(_shake_t * 1.1 + 2.0))


func forward() -> Vector3:
	return -camera.global_transform.basis.z

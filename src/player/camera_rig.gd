class_name CameraRig
extends Node3D
## Камера от третьего лица: шарнир на высоте плеч героя, пружина (не уходит в стены), мышь крутит.
## Режим захвата: камера сама встаёт за героем так, чтобы в кадре были и он, и цель.
## Сглаживание через 1 - e^(-rate·dt) — одинаково при любом FPS.

var player: Player
var camera: Camera3D
var arm: SpringArm3D
var yaw := 0.0
var pitch := 0.0
var cfg := {}
var _idle_mouse := 0.0
var _recenter_to := NAN
var _captured_at := 0
var _last_mode := -1


func setup(p: Player) -> void:
	player = p
	cfg = p.cfg.get("camera", {})
	top_level = true
	process_physics_priority = 10   # после героя
	arm = SpringArm3D.new()
	arm.spring_length = float(cfg.get("distance", 4.3))
	arm.margin = 0.2
	arm.collision_mask = Player.LAYER_WORLD
	var sph := SphereShape3D.new()
	sph.radius = 0.25
	arm.shape = sph
	add_child(arm)
	arm.add_excluded_object(p.get_rid())
	camera = Camera3D.new()
	camera.fov = float(cfg.get("fov", 62.0))
	camera.near = 0.08
	camera.far = 600.0
	arm.add_child(camera)
	yaw = p.facing_yaw
	pitch = deg_to_rad(float(cfg.get("pitch_default", -14.0)))
	global_position = _pivot_target()
	_apply()
	camera.current = true
	p.camera_rig = self


func _unhandled_input(ev: InputEvent) -> void:
	if player == null:
		return
	if ev is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var m := ev as InputEventMouseMotion
		# сразу после захвата курсора Windows присылает рывок к центру окна — его не считаем
		if Time.get_ticks_msec() - _captured_at < 300 or m.relative.length() > 400.0:
			return
		var sens := float(cfg.get("sens", 0.0026))
		if player.lock_target == null:
			yaw -= m.relative.x * sens
		pitch = clampf(pitch - m.relative.y * sens, deg_to_rad(float(cfg.get("pitch_min", -60.0))), deg_to_rad(float(cfg.get("pitch_max", 40.0))))
		_idle_mouse = 0.0
		_recenter_to = NAN
	elif ev is InputEventMouseButton and ev.pressed and player.lock_target != null:
		var b := (ev as InputEventMouseButton).button_index
		if b == MOUSE_BUTTON_WHEEL_UP:
			player.switch_lock(-1)
		elif b == MOUSE_BUTTON_WHEEL_DOWN:
			player.switch_lock(1)


## Мышь — для сценариев: повернуть камеру как от движения мыши на dx, dy пикселей.
func look(dx: float, dy: float) -> void:
	var was := Input.mouse_mode
	var was_at := _captured_at
	_captured_at = -100000
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var n := maxi(1, ceili(Vector2(dx, dy).length() / 100.0))   # мелкими шагами, как настоящая мышь
	for i in n:
		var ev := InputEventMouseMotion.new()
		ev.relative = Vector2(dx, dy) / n
		_unhandled_input(ev)
	Input.mouse_mode = was
	_captured_at = was_at


## Плавно встать за спину героя (нажал захват, а целей нет).
func recenter(target_yaw: float) -> void:
	_recenter_to = target_yaw


func _physics_process(dt: float) -> void:
	if player == null:
		return
	if Input.mouse_mode != _last_mode:
		_last_mode = Input.mouse_mode
		_captured_at = Time.get_ticks_msec()
	_idle_mouse += dt
	var target := player.lock_target
	if target != null:
		var tp := Player.lock_point(target)
		var to := tp - player.global_position
		to.y = 0.0
		if to.length() > 0.2:
			yaw = PlayerRules.turn_toward(yaw, PlayerRules.yaw_of(to), float(cfg.get("lock_rate", 7.0)), dt)
		# немного смотрим вниз на цель, если она ниже, и вверх — если выше
		var dist := maxf(1.0, Vector2(to.x, to.z).length())
		var want_pitch := clampf(atan2((tp.y - (player.global_position.y + float(cfg.get("height", 1.5)))), dist) - 0.22, deg_to_rad(-40.0), deg_to_rad(15.0))
		pitch = lerpf(pitch, want_pitch, PlayerRules.smooth(float(cfg.get("lock_rate", 7.0)) * 0.5, dt))
		arm.spring_length = lerpf(arm.spring_length, float(cfg.get("lock_distance", 4.8)), PlayerRules.smooth(4.0, dt))
	else:
		arm.spring_length = lerpf(arm.spring_length, float(cfg.get("distance", 4.3)), PlayerRules.smooth(4.0, dt))
		if not is_nan(_recenter_to):
			yaw = PlayerRules.turn_toward(yaw, _recenter_to, 10.0, dt)
			if absf(wrapf(_recenter_to - yaw, -PI, PI)) < 0.02:
				_recenter_to = NAN
		elif bool(Prefs.get_value("camera_follow")) and _idle_mouse > float(cfg.get("auto_delay", 1.2)):
			# сама разворачивается за спину, когда бежим и мышь не трогаем
			var hv := Vector2(player.velocity.x, player.velocity.z)
			if hv.length() > 3.0:
				yaw = PlayerRules.turn_toward(yaw, player.facing_yaw, float(cfg.get("auto_rate", 1.2)), dt)
	var k := PlayerRules.smooth(float(cfg.get("follow_rate", 14.0)), dt)
	global_position = global_position.lerp(_pivot_target(), k)
	_apply()


func _pivot_target() -> Vector3:
	var p := player.global_position + Vector3.UP * float(cfg.get("height", 1.5))
	if player.lock_target != null:
		# центр кадра немного смещён к цели, чтобы оба были видны
		var tp := Player.lock_point(player.lock_target)
		var off := (tp - p) * 0.25
		off.y *= 0.3
		p += off.limit_length(2.0)
	return p


func _apply() -> void:
	rotation = Vector3(pitch, yaw, 0.0)


func forward() -> Vector3:
	return -camera.global_transform.basis.z

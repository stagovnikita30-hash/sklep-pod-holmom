class_name Horse
extends CharacterBody3D
## Лошадь верхнего мира (WORLD_GEN_PLAN.md §7). Пока ничья — стоит в конюшне, E — купить. Своя — E сесть/слезть,
## WASD — ехать (поворачивает к направлению относительно камеры, а не идёт боком), Shift — галоп,
## G — покормить овсом (×2 скорости ровно на 60 с, пока сыта — новый овёс не берёт).
## Не прыгает с обрывов выше ledge_drop и не заходит в воду глубже water_max_depth; круче max_slope_deg — стена.
## Тело — временное, из коробок (своё); ноги качаются по шагу. Правила — HorseRules.

const RIDER_DROP := 0.55      # насколько ниже седла ставится герой (поза «сидя»: таз на седле)

var cfg: Dictionary = {}
var terrain: OverworldTerrain
var rider: Player
var boost_left := 0.0
var speed := 0.0
var facing := 0.0             # рысканье: вперёд = (−sin, 0, −cos), как у героя
var gait := HorseRules.Gait.STAND
var blocked_reason := ""
var _legs: Array = []         # Node3D-шарниры ног
var _head: Node3D
var _phase := 0.0
var _was := {}
var _saddle: HorseSaddle


func setup(c: Dictionary, t: OverworldTerrain) -> Horse:
	cfg = c
	terrain = t
	name = "Лошадь"
	collision_layer = Player.LAYER_ACTORS
	collision_mask = Player.LAYER_WORLD
	floor_max_angle = deg_to_rad(float(cfg.get("max_slope_deg", 38.0)))
	floor_snap_length = 0.7
	floor_constant_speed = true
	for z: float in [-0.65, 0.65]:
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.42
		cap.height = 1.5
		cs.shape = cap
		cs.position = Vector3(0, 0.75, z)
		add_child(cs)
	_build_body()
	_saddle = HorseSaddle.new()
	_saddle.horse = self
	_saddle.position = Vector3(0, 1.0, 0)
	add_child(_saddle)
	return self


func is_owned() -> bool:
	return Game.has_flag("horse_owned")


func feed_count() -> int:
	return Game.item_count("horse_feed")


## E у лошади: купить или сесть.
func use_by(p: Player) -> void:
	if not is_owned():
		var r := HorseRules.buy(Game.item_count("coin"), false, cfg)
		if not r["ok"]:
			Game.toast.emit("%s: лошадь стоит %d" % [HorseRules.reason_text(r["reason"], cfg), int(cfg.get("price", 120))])
			return
		Game.use_item("coin", int(cfg.get("price", 120)))
		Game.set_flag("horse_owned")
		Game.toast.emit("Лошадь твоя! E — сесть")
		return
	mount(p)


func mount(p: Player) -> void:
	if rider != null:
		return
	rider = p
	add_collision_exception_with(p)
	p.add_collision_exception_with(self)
	p.start_ride(self)
	_was = {"interact": true, "feed": Input.is_action_pressed("feed")}   # нажатие E, которым сели, не слезает сразу
	_place_rider()


func dismount() -> void:
	if rider == null:
		return
	var p := rider
	rider = null
	speed = 0.0
	var side := Vector3(cos(facing), 0.0, -sin(facing))
	var spot := global_position + side * 1.6
	for k in 4:                                   # слева, справа, сзади, впереди — где есть земля
		var dir := [side, -side, Vector3(sin(facing), 0, cos(facing)), Vector3(-sin(facing), 0, -cos(facing))][k] as Vector3
		var c := global_position + dir * 1.6
		var y := _floor_y(c)
		if not is_nan(y) and absf(y - global_position.y) < 1.2:
			spot = Vector3(c.x, y + 0.05, c.z)
			break
	p.end_ride(spot, facing)
	remove_collision_exception_with(p)              # пешком герой снова упирается в лошадь
	p.remove_collision_exception_with(self)


## Покормить (G верхом). Возвращает текст для подсказки.
func feed() -> String:
	var r := HorseRules.feed(feed_count(), boost_left, cfg)
	if not r["ok"]:
		return HorseRules.reason_text(r["reason"], cfg)
	Game.use_item("horse_feed", 1)
	boost_left = float(r["boost_left"])
	return "Лошадь сыта: скорость ×%s на %d с" % [str(float(cfg.get("boost_mul", 2.0))).trim_suffix(".0"), int(cfg.get("boost_sec", 60.0))]


func _pressed(action: String) -> bool:
	var down := Input.is_action_pressed(action)
	var was: bool = _was.get(action, false)
	_was[action] = down
	return down and not was


func _physics_process(dt: float) -> void:
	boost_left = HorseRules.tick(boost_left, dt)
	var input := Vector2.ZERO
	var sprint := false
	if rider != null:
		if _pressed("interact"):
			dismount()
		elif _pressed("feed"):
			Game.toast.emit(feed())
	if rider != null:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		sprint = Input.is_action_pressed("sprint")
	gait = HorseRules.gait_for(input.length(), sprint)
	var target := HorseRules.speed(gait, boost_left, cfg) * clampf(input.length() * 1.2, 0.0, 1.0)
	if input.length() > 0.1 and rider != null:
		var cam_yaw: float = rider.camera_rig.control_yaw() if rider.camera_rig != null else facing
		var wish := PlayerRules.cam_relative(input, cam_yaw)
		var want := atan2(-wish.x, -wish.z)
		var turn := float(cfg.get("turn_rate", 2.8)) * lerpf(1.4, 0.7, clampf(speed / 13.0, 0.0, 1.0))
		var diff := wrapf(want - facing, -PI, PI)
		facing += clampf(diff, -turn * dt, turn * dt)
		if absf(diff) > PI * 0.6:
			target = minf(target, float(cfg.get("walk_speed", 3.6)))    # разворот — на шагу, не на скаку
	var a := float(cfg.get("accel", 9.0)) if target > speed else float(cfg.get("brake", 14.0))
	speed = move_toward(speed, target, a * dt)
	var fwd := Vector3(-sin(facing), 0.0, -cos(facing))
	blocked_reason = ""
	if speed > 0.05:
		var ahead := global_position + fwd * (1.4 + speed * 0.12)
		var fy := _floor_y(ahead)
		var wy := terrain.water_at(ahead.x, ahead.z) if terrain != null else -INF
		if not HorseRules.can_step(global_position.y, fy, wy, cfg):
			blocked_reason = "ledge" if is_nan(fy) or global_position.y - fy > float(cfg.get("ledge_drop", 3.5)) else "water"
			speed = 0.0
	velocity.x = fwd.x * speed
	velocity.z = fwd.z * speed
	velocity.y = velocity.y - 24.0 * dt if not is_on_floor() else -0.5
	move_and_slide()
	var hv := Vector2(get_real_velocity().x, get_real_velocity().z).length()
	if hv < speed - 0.5 and is_on_wall():
		speed = hv                                 # упёрлась в стену/кручу — не копить скорость
	rotation.y = facing
	_animate(dt, hv)
	if rider != null:
		_place_rider()


func _place_rider() -> void:
	rider.global_position = global_position + Vector3.UP * (float(cfg.get("seat_h", 1.18)) - RIDER_DROP)
	rider.facing_yaw = facing
	rider.rotation.y = facing
	rider.velocity = get_real_velocity()          # скорость всадника = скорость лошади (камера, спутники, журнал)


## Высота опоры (земля, мост, дом) под точкой — лучом сверху вниз; NAN — опоры нет в пределах ledge_drop + 2.
func _floor_y(p: Vector3) -> float:
	var space := get_world_3d().direct_space_state
	var reach := Vector2(p.x - global_position.x, p.z - global_position.z).length()
	var from := Vector3(p.x, global_position.y + 2.5 + reach * 0.85, p.z)     # на подъёме до 40° луч начинается над склоном
	var to := Vector3(p.x, global_position.y - float(cfg.get("ledge_drop", 3.5)) - 2.0, p.z)
	var q := PhysicsRayQueryParameters3D.create(from, to, Player.LAYER_WORLD)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return NAN
	return (hit["position"] as Vector3).y


# ---------------------------------------------------------------- тело (временное, своё)

func _build_body() -> void:
	var coat := Color(0.42, 0.27, 0.16)
	var dark := Color(0.16, 0.11, 0.08)
	var kit := MeshKit.new()
	kit.box(Transform3D(Basis.IDENTITY, Vector3(0, 1.32, 0)), Vector3(0.78, 0.8, 2.0), coat)                     # туловище
	kit.box(Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3(0, 1.38, 0.95)), Vector3(0.74, 0.74, 0.5), coat.lightened(0.03))
	kit.box(Transform3D(Basis.IDENTITY, Vector3(0, 1.74, 0.05)), Vector3(0.84, 0.16, 0.8), Color(0.30, 0.16, 0.09))   # седло
	kit.box(Transform3D(Basis.IDENTITY, Vector3(0, 1.4, 0.05)), Vector3(0.9, 0.5, 0.05), Color(0.55, 0.12, 0.10))    # чепрак
	for sx: float in [-1.0, 1.0]:
		kit.box(Transform3D(Basis.IDENTITY, Vector3(sx * 0.47, 1.05, 0.05)), Vector3(0.04, 0.5, 0.04), dark)             # путлище
		kit.box(Transform3D(Basis.IDENTITY, Vector3(sx * 0.47, 0.78, 0.05)), Vector3(0.12, 0.05, 0.16), Color(0.6, 0.6, 0.62))
	kit.box(Transform3D(Basis(Vector3.RIGHT, -0.5), Vector3(0, 1.35, -1.08)), Vector3(0.14, 0.7, 0.14), dark)        # хвост
	var body := kit.instance("Тело")
	add_child(body)
	_head = Node3D.new()
	_head.name = "Голова"
	_head.position = Vector3(0, 1.55, -0.85)
	var hk := MeshKit.new()
	hk.box(Transform3D(Basis(Vector3.RIGHT, 0.75), Vector3(0, 0.32, -0.2)), Vector3(0.36, 0.95, 0.42), coat)        # шея
	hk.box(Transform3D(Basis(Vector3.RIGHT, 0.75), Vector3(0, 0.36, -0.12)), Vector3(0.1, 0.9, 0.2), dark)          # грива
	hk.box(Transform3D(Basis(Vector3.RIGHT, -0.35), Vector3(0, 0.72, -0.62)), Vector3(0.3, 0.32, 0.66), coat)       # морда
	hk.box(Transform3D(Basis.IDENTITY, Vector3(0, 0.62, -0.95)), Vector3(0.26, 0.2, 0.16), dark)
	for sx: float in [-1.0, 1.0]:
		hk.box(Transform3D(Basis.IDENTITY, Vector3(sx * 0.09, 0.98, -0.42)), Vector3(0.07, 0.18, 0.06), coat.darkened(0.1))   # уши
		hk.box(Transform3D(Basis.IDENTITY, Vector3(sx * 0.155, 0.78, -0.58)), Vector3(0.02, 0.06, 0.06), Color(0.05, 0.04, 0.03))   # глаза
	_head.add_child(hk.instance("Вид"))
	add_child(_head)
	for leg in 4:
		var pivot := Node3D.new()
		pivot.name = "Нога%d" % leg
		pivot.position = Vector3(0.24 if leg % 2 == 0 else -0.24, 1.0, -0.72 if leg < 2 else 0.78)
		var lk := MeshKit.new()
		lk.box(Transform3D(Basis.IDENTITY, Vector3(0, -0.28, 0)), Vector3(0.18, 0.6, 0.22), coat)
		lk.box(Transform3D(Basis.IDENTITY, Vector3(0, -0.74, 0)), Vector3(0.12, 0.42, 0.13), coat.darkened(0.1))
		lk.box(Transform3D(Basis.IDENTITY, Vector3(0, -0.96, 0.01)), Vector3(0.16, 0.1, 0.18), dark)                  # копыто
		pivot.add_child(lk.instance("Вид"))
		add_child(pivot)
		_legs.append(pivot)


func _animate(dt: float, hv: float) -> void:
	var rate := 1.6 + hv * 0.42
	_phase += dt * rate * (1.0 if hv > 0.2 else 0.0)
	var amp := clampf(hv / 6.0, 0.0, 1.0) * 0.6
	var offs := [0.0, PI, PI, 0.0] if gait != HorseRules.Gait.GALLOP else [0.0, 0.4, PI, PI + 0.4]
	for i in _legs.size():
		var pv: Node3D = _legs[i]
		pv.rotation.x = lerp_angle(pv.rotation.x, sin(_phase * TAU * 0.5 + offs[i]) * amp, minf(1.0, dt * 12.0))
	if _head != null:
		_head.rotation.x = sin(_phase * TAU) * 0.05 * amp + (0.25 if hv < 0.2 else 0.0)

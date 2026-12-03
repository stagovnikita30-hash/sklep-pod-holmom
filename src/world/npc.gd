class_name Npc
extends Interactable
## Житель деревни: стоит, дышит, поворачивается к герою; E — разговор из файла .dtl (data/world.json → npcs).
## path — маршрут [[x, z], …]: ходит по нему туда-обратно; герой рядом — останавливается и смотрит на него.
## look — облик из data/looks.json (гном-кузнец и т. п.).
## Своя жизнь: anim — поза, когда стоит (сидит на земле, на лавке); work — работа на месте (молот, топор), раз в work_every с;
## cart — толкает перед собой тележку (goods — ящики и мешки, logs — брёвна), колёса крутятся на ходу.
## routine — распорядок (отзыв 27.11 ночью: «чтобы делали что-то, а не туда-сюда»): остановки [{at, do, for}] по кругу —
## дойти, делать дело do (клип: черпать воду, рубить, торговать, сидеть) for секунд, дальше. home — дом: в 21:00 житель
## уходит туда и пропадает до 6:00 (стражники дома не имеют — стоят и ночью).
## Не враг: не в группах hurtable и lock_target — меч, магия и захват цели его не трогают.

const TURN_RATE := 6.0

var id := ""
var title := ""
var dialogue := ""
var view: ActorView
var _home_yaw := 0.0
var _want_yaw := 0.0
var _talk_until := 0.0
var path: Array = []           # точки маршрута (Vector3), пусто — стоит
var _wp := 0
var _dir := 1
var _pause := 0.0
const WALK := 1.25
const BODY_R := 0.35
const CART_Z := -1.35          # тележка впереди жителя (−Z — его «вперёд»)
const CART_SIZE := Vector3(1.35, 1.1, 1.45)
var _by_player := false                     # путь закрыл герой — его не проходим насквозь никогда
const GIVE_UP := 2.0                        # с. столько ждёт и ищет обход, потом идёт по маршруту как раньше
const LOOK_AHEAD := 0.45       # на сколько вперёд проверять путь (м)
const ARRIVE_FREE := 1.2       # ближе к точке — без проверки пути
const SIDESTEP_DEG := [35.0, -35.0, 70.0, -70.0]
var _blocked_t := 0.0          # сколько секунд путь закрыт (герой, враг, ящик, тележка другого)
var _probe: PhysicsShapeQueryParameters3D
var idle_anim := "Idle"
var work_anim := ""
var work_every := 2.5
var _work_t := 0.0
var _cart: Node3D
var _wheels: Array = []
var routine: Array = []        # [{at: Vector3, do: String, for: float}]
var _ri := 0
var _r_left := -1.0            # сколько ещё делать дело на остановке (−1 — идёт к ней)
var _r_clip_t := 0.0
var home := Vector3.INF        # дом на ночь (INF — нет)
var _hidden := false
const NIGHT_FROM := 21.0
const NIGHT_TO := 6.0
const LOOPED := ["Idle", "Sit_Floor_Idle", "Sit_Chair_Idle", "Lie_Idle", "Spellcasting", "Blocking", "2H_Melee_Idle", "Unarmed_Idle"]


func setup(d: Dictionary) -> Npc:
	id = str(d["id"])
	title = str(d.get("name", id))
	name = title
	dialogue = str(d["dialogue"])
	prompt = "Говорить: " + title
	reach = 2.6
	use_time = 0.0
	view = ActorView.new()
	view.name = "View"
	add_child(view)
	var look := Enemy.look_of(d)
	view.setup(str(look.get("base", d.get("model", ""))), float(d.get("height", look.get("height", 2.0))), 180.0)
	if not look.is_empty():
		view.apply_look(look)
	elif view.scene_mode:
		view.show_items(d.get("items", []))
		view.set_proportions(ActorView.body_scales(str(d.get("body", ActorView.default_npc_body()))))
	idle_anim = str(d.get("anim", "Idle")) if view.has_clip(str(d.get("anim", "Idle"))) else "Idle"
	work_anim = str(d.get("work", "")) if view.has_clip(str(d.get("work", ""))) else ""
	work_every = float(d.get("work_every", 2.5))
	_work_t = randf() * work_every
	view.play(idle_anim, 0.0)
	# тело — капсула (герой обтекает жителя, а не цепляется за угол коробки)
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = BODY_R
	cap.height = 1.85
	col.shape = cap
	col.position.y = 0.925
	add_child(col)
	if d.has("cart"):
		_build_cart(str(d["cart"]))
	return self


## Ручная тележка перед жителем: кузов, два колеса, ручки к рукам; груз — ящики с мешками или брёвна.
func _build_cart(load_kind: String) -> void:
	_cart = Node3D.new()
	_cart.name = "Тележка"
	_cart.position = Vector3(0.0, 0.0, CART_Z)
	add_child(_cart)
	# форма тележки на теле жителя: герой и враги в неё упираются, а не проходят насквозь
	var cs := Prop.box_shape(CART_SIZE)
	cs.name = "ТележкаФорма"
	cs.position = Vector3(0.0, CART_SIZE.y * 0.5, CART_Z)
	add_child(cs)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.52, 0.36, 0.22)
	wood.roughness = 0.9
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.3, 0.2, 0.12)
	dark.roughness = 0.9
	_box(_cart, Vector3(0, 0.62, 0), Vector3(1.1, 0.12, 1.3), wood)
	for sx in [-1.0, 1.0]:
		_box(_cart, Vector3(sx * 0.55, 0.82, 0), Vector3(0.06, 0.32, 1.3), wood)
		_box(_cart, Vector3(sx * 0.3, 0.78, 0.95), Vector3(0.07, 0.07, 0.8), dark)       # ручки к жителю
		var w := MeshInstance3D.new()
		var cy := CylinderMesh.new()
		cy.top_radius = 0.36
		cy.bottom_radius = 0.36
		cy.height = 0.1
		cy.radial_segments = 10
		w.mesh = cy
		w.material_override = dark
		w.rotation.z = PI * 0.5
		w.position = Vector3(sx * 0.62, 0.36, 0.0)
		_cart.add_child(w)
		_wheels.append(w)
	if load_kind == "logs":
		for i in 3:
			var lg := MeshInstance3D.new()
			var lc := CylinderMesh.new()
			lc.top_radius = 0.14
			lc.bottom_radius = 0.14
			lc.height = 1.5
			lg.mesh = lc
			lg.material_override = wood
			lg.rotation.x = PI * 0.5
			lg.position = Vector3((i - 1) * 0.3, 0.84 + (0.22 if i == 1 else 0.0), 0.0)
			_cart.add_child(lg)
	else:
		for m in [["hex/crate_A_big.gltf", Vector3(-0.22, 0.68, -0.2), 1.6], ["hex/sack.gltf", Vector3(0.25, 0.68, 0.25), 2.0],
				["hex/barrel.gltf", Vector3(0.22, 0.68, -0.3), 1.5]]:
			var ps := load("res://assets/kaykit/" + str(m[0])) as PackedScene
			if ps != null:
				var it := ps.instantiate() as Node3D
				it.position = m[1]
				it.scale = Vector3.ONE * float(m[2])
				_cart.add_child(it)


func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)


func place(pos: Vector3, yaw: float) -> void:
	position = pos
	rotation.y = yaw
	_home_yaw = yaw
	_want_yaw = yaw


func interact(p: Player) -> void:
	var to := p.global_position - global_position
	to.y = 0.0
	if to.length() > 0.1:
		_want_yaw = PlayerRules.yaw_of(to)
	var lvl := get_parent() as Level
	if lvl != null:
		lvl.talk(dialogue)
		if not lvl.dialogue.closed.is_connected(_on_closed):
			lvl.dialogue.closed.connect(_on_closed)


func _on_closed() -> void:
	_talk_until = Time.get_ticks_msec() / 1000.0 + 3.0     # постоит лицом к герою и отвернётся


func can_interact(_p: Player) -> bool:
	return not _hidden


func _physics_process(dt: float) -> void:
	var lvl := get_parent() as Level
	var now := Time.get_ticks_msec() / 1000.0
	var hero: Node3D = lvl.player if lvl != null else null
	var near := hero != null and hero.global_position.distance_to(global_position) < 3.2
	var busy := near or now <= _talk_until or (lvl != null and lvl.dialogue.talking)
	if home != Vector3.INF and _night_tick(dt, busy):
		return
	if routine.size() >= 1 and not busy:
		_routine_tick(dt)
		return
	if path.size() >= 2 and not busy:
		_walk(dt)
		return
	if near and path.size() >= 2:
		var to := hero.global_position - global_position
		to.y = 0.0
		if to.length() > 0.1:
			_want_yaw = PlayerRules.yaw_of(to)
		view.play(idle_anim, 0.25)
	elif lvl != null and not lvl.dialogue.talking and now > _talk_until:
		_want_yaw = _home_yaw
		_work_tick(dt, near)
	rotation.y = PlayerRules.turn_toward(rotation.y, _want_yaw, TURN_RATE, dt)


static func is_night() -> bool:
	return Game.clock >= NIGHT_FROM or Game.clock < NIGHT_TO


## Ночь: дойти до дома и пропасть до утра; утром выйти. true — ночной ход занял кадр.
func _night_tick(dt: float, busy: bool) -> bool:
	if is_night():
		if _hidden:
			return true
		if busy:
			return false
		if _go_to(home, dt):
			_hide(true)
		return true
	if _hidden:
		_hide(false)
		_r_left = -1.0
	return false


func _hide(on: bool) -> void:
	_hidden = on
	visible = not on
	collision_layer = 0 if on else Player.LAYER_WORLD


## Распорядок: идти к остановке, там делать дело, потом следующая (по кругу).
func _routine_tick(dt: float) -> void:
	var st: Dictionary = routine[_ri]
	if _r_left < 0.0:
		if _go_to(st["at"], dt):
			_r_left = float(st.get("for", 5.0))
			_r_clip_t = 0.0
			if st.has("face"):
				_want_yaw = deg_to_rad(float(st["face"]))
				_home_yaw = _want_yaw
		return
	_r_left -= dt
	rotation.y = PlayerRules.turn_toward(rotation.y, _want_yaw, TURN_RATE, dt)
	var clip := str(st.get("do", "Idle"))
	if not view.has_clip(clip):
		clip = idle_anim
	if clip in LOOPED:
		view.play(clip, 0.3)
	else:
		_r_clip_t -= dt
		if _r_clip_t <= 0.0:
			view.play_from(clip, 0.0, 1.0, 0.15)            # дело раз за разом: черпать, рубить, поднимать
			_r_clip_t = maxf(0.8, view.clip_length(clip)) + float(st.get("gap", 0.6))
	if _r_left <= 0.0:
		_r_left = -1.0
		_ri = (_ri + 1) % routine.size()


## Шаг к точке по земле; true — дошёл.
func _go_to(target: Vector3, dt: float) -> bool:
	var to := target - global_position
	to.y = 0.0
	if to.length() < 0.3:
		return true
	var dir := _free_dir(to.normalized(), dt, to.length())
	if dir == Vector3.ZERO:
		view.play(idle_anim, 0.25)        # путь закрыт — стоит и ждёт, а не въезжает тележкой в героя или ящик
		return false
	var step := dir * minf(WALK * dt, to.length())
	global_position += step
	var par := get_parent()
	if par != null and par.has_method("ground_y"):
		global_position.y = float(par.call("ground_y", global_position.x, global_position.z))
	_want_yaw = PlayerRules.yaw_of(dir)
	rotation.y = PlayerRules.turn_toward(rotation.y, _want_yaw, TURN_RATE, dt)
	view.play("Walk", 0.25, 1.0)
	for w in _wheels:
		(w as Node3D).rotate_x(-WALK * dt / 0.36)
	return false


## Работа на месте: удар молотом или топором раз в work_every секунд; герой рядом — прерывается.
func _work_tick(dt: float, near: bool) -> void:
	if work_anim == "" or near:
		return
	_work_t -= dt
	if _work_t <= 0.0:
		_work_t = work_every
		view.play_from(work_anim, 0.0, 1.0, 0.12)
	elif _work_t < work_every - 1.1:
		view.play(idle_anim, 0.3)


## Идти к следующей точке маршрута (по земле), в конце — пауза и обратно.
func _walk(dt: float) -> void:
	if _pause > 0.0:
		_pause -= dt
		view.play(idle_anim, 0.25)
		return
	var target: Vector3 = path[_wp]
	var to := target - global_position
	to.y = 0.0
	if to.length() < 0.25:
		_wp += _dir
		if _wp >= path.size() or _wp < 0:
			_dir = -_dir
			_wp = clampi(_wp + _dir * 2, 0, path.size() - 1)
			_pause = randf_range(1.5, 4.0)
		return
	var dir := _free_dir(to.normalized(), dt, to.length())
	if dir == Vector3.ZERO:
		view.play(idle_anim, 0.25)
		return
	var step := dir * minf(WALK * dt, to.length())
	global_position += step
	var par := get_parent()
	if par != null and par.has_method("ground_y"):
		global_position.y = float(par.call("ground_y", global_position.x, global_position.z))
	_want_yaw = PlayerRules.yaw_of(dir)
	_home_yaw = _want_yaw
	rotation.y = PlayerRules.turn_toward(rotation.y, _want_yaw, TURN_RATE, dt)
	view.play("Walk", 0.25, 1.0)
	for w in _wheels:
		(w as Node3D).rotate_x(-WALK * dt / 0.36)


## Куда шагнуть: прямо, если свободно; иначе обход под углом (сначала ±35°, потом ±70°); всё закрыто — ZERO.
## Проверка — объёмом «житель + тележка», сдвинутым на LOOK_AHEAD по направлению, выше земли (рельеф не считается).
func _free_dir(dir: Vector3, dt: float, left: float = INF) -> Vector3:
	if not is_inside_tree() or left < ARRIVE_FREE:
		return dir                          # у самой остановки (колодец, прилавок) не проверяем: подходит вплотную
	if not _path_blocked(dir):
		_blocked_t = 0.0
		return dir
	_blocked_t += dt
	var hero_ahead := _by_player
	if _blocked_t > 0.6:                    # не дёргаться сразу: герой может просто пройти мимо
		for deg in SIDESTEP_DEG:
			var alt := dir.rotated(Vector3.UP, deg_to_rad(deg))
			if not _path_blocked(alt):
				return alt
	if _blocked_t > GIVE_UP and not hero_ahead: # обойти не вышло (прилавок, узкий проход по старому маршруту) —
		return dir                           # идём как раньше, сквозь: житель не должен застревать навсегда
	return Vector3.ZERO


func _path_blocked(dir: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	if _probe == null:
		_probe = PhysicsShapeQueryParameters3D.new()
		var box := BoxShape3D.new()
		var length := (absf(CART_Z) + CART_SIZE.z * 0.5 + BODY_R) if _cart != null else BODY_R * 2.0
		box.size = Vector3(CART_SIZE.x if _cart != null else BODY_R * 2.0, 1.2, length)
		_probe.shape = box
		_probe.collision_mask = Player.LAYER_WORLD | Player.LAYER_PLAYER | Player.LAYER_ACTORS
		_probe.exclude = [get_rid()]
	var length_z := ((_probe.shape as BoxShape3D).size.z)
	var yaw := PlayerRules.yaw_of(dir)
	var basis := Basis(Vector3.UP, yaw)
	# центр объёма: от жителя вперёд на половину длины (тележка спереди) + шаг проверки
	var fwd := basis * Vector3(0.0, 0.0, -1.0)
	var centre := global_position + fwd * (length_z * 0.5 - BODY_R + LOOK_AHEAD) + Vector3.UP * 1.15
	_probe.transform = Transform3D(basis, centre)
	var blocked := false
	_by_player = false
	for hit in space.intersect_shape(_probe, 8):
		var rid: RID = hit.get("rid", RID())
		var idx := int(hit.get("shape", 0))
		if rid.is_valid() and PhysicsServer3D.shape_get_type(PhysicsServer3D.body_get_shape(rid, idx)) == PhysicsServer3D.SHAPE_HEIGHTMAP:
			continue
		blocked = true
		if hit.get("collider") is Player:
			_by_player = true
	return blocked


func debug_state() -> Dictionary:
	return {"name": str(name), "yaw": snappedf(rad_to_deg(rotation.y), 0.1), "hidden": _hidden, "stop": _ri, "blocked": snappedf(_blocked_t, 0.01),
		"pos": [snappedf(global_position.x, 0.01), snappedf(global_position.y, 0.01), snappedf(global_position.z, 0.01)]}

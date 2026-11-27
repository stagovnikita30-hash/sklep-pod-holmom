class_name Golem
extends CharacterBody3D
## Каменный голем — союзник на время (заклинание «Голем», клавиша 5). Идёт за героем, сам выбирает ближайшего
## заметившего героя врага и бьёт его кулаками оземь (урон, сбивает равновесие, отбрасывает). Враги его не трогают —
## бой по-прежнему про героя; голем — помощь. Через life секунд рассыпается. Новый призыв — продлевает время.

signal gone

const SPEED := 4.2
const FOLLOW_DIST := 3.2
const SEEK_RADIUS := 13.0
const HIT_RANGE := 2.3

var hero: Player
var view: ActorView
var life := 20.0
var cfg := {}
var target: Enemy
var _t := 0.0
var _cd := 0.6
var _atk := -1.0          # время в ударе (−1 — не бьёт)
var _hit_done := false
var _yaw := 0.0
var _crumbling := false


func setup(p: Player, sp: Dictionary) -> Golem:
	hero = p
	cfg = sp
	life = float(sp.get("life", 20.0))
	name = "Голем"
	collision_layer = 0                       # не толкается с героем и врагами
	collision_mask = Player.LAYER_WORLD
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.55
	cap.height = 2.6
	col.shape = cap
	col.position.y = 1.3
	add_child(col)
	view = ActorView.new()
	add_child(view)
	var look: Dictionary = Enemy.look_of({"look": "golem"})
	view.setup(str(look.get("base", "")), float(sp.get("height", 3.0)), 180.0)
	view.apply_look(look)
	view.play("Idle", 0.0)
	add_to_group("ally")
	return self


## Появиться рядом с героем: из земли, с пылью и треском камня.
func appear(at: Vector3, yaw: float) -> void:
	global_position = at
	_yaw = yaw
	rotation.y = yaw
	reset_physics_interpolation()
	view.scale = Vector3.ONE * 0.2
	create_tween().tween_property(view, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Fx.dust_ring(get_parent(), at, 2.0)
	Fx.shake(0.35)
	Audio.play_at("summon", at, -2.0, 0.8)
	Audio.play_at("cry_stone", at, -4.0, 0.8)


## Ещё раз позвали, пока стоит, — время заново.
func refresh() -> void:
	_t = 0.0
	Fx.spark(get_parent(), global_position + Vector3.UP * 2.0, "tell")


func _physics_process(dt: float) -> void:
	if _crumbling:
		return
	_t += dt
	if _t >= life or hero == null or not is_instance_valid(hero) or hero.state == Player.State.DEAD:
		_crumble()
		return
	if not is_on_floor():
		velocity.y -= 24.0 * dt
	else:
		velocity.y = -0.5
	_cd = maxf(0.0, _cd - dt)
	if _atk >= 0.0:
		_attack(dt)
	else:
		_pick_target()
		var want := Vector3.ZERO
		if target != null:
			var to := target.global_position - global_position
			to.y = 0.0
			if to.length() <= HIT_RANGE and _cd <= 0.0:
				_start_attack()
			elif to.length() > HIT_RANGE * 0.8:
				want = to.normalized() * SPEED
			_face(to, dt)
		else:
			# рядом с героем, чуть позади-справа
			var spot := hero.global_position + Vector3(-sin(hero.facing_yaw), 0, -cos(hero.facing_yaw)) * -2.0 \
				+ Vector3(cos(hero.facing_yaw), 0, -sin(hero.facing_yaw)) * 1.6
			var to := spot - global_position
			to.y = 0.0
			if to.length() > 0.8:
				want = to.normalized() * SPEED * clampf(to.length() / FOLLOW_DIST, 0.4, 1.3)
				_face(to, dt)
		velocity.x = lerpf(velocity.x, want.x, minf(1.0, 10.0 * dt))
		velocity.z = lerpf(velocity.z, want.z, minf(1.0, 10.0 * dt))
		var hv := Vector2(velocity.x, velocity.z).length()
		view.play("Walk" if hv > 0.5 else "Idle", 0.2, clampf(hv / 3.0, 0.7, 1.3))
	move_and_slide()
	# застрял далеко от героя (за дверью, на другом этаже) — подтянуть к нему
	if global_position.distance_to(hero.global_position) > 24.0:
		appear(hero.global_position + Vector3(1.5, 0.2, 1.5), hero.facing_yaw)


func _face(dir: Vector3, dt: float) -> void:
	if dir.length() < 0.05:
		return
	_yaw = PlayerRules.turn_toward(_yaw, PlayerRules.yaw_of(dir), 6.0, dt)
	rotation.y = _yaw


## Ближайший к голему враг, что заметил героя (спящих хозяев залов не трогаем).
func _pick_target() -> void:
	if target != null and (not is_instance_valid(target) or target.is_dead() or target.dormant):
		target = null
	if target != null and target.global_position.distance_to(hero.global_position) < SEEK_RADIUS + 3.0:
		return
	target = null
	var best := INF
	for n in get_tree().get_nodes_in_group("enemy"):
		var e := n as Enemy
		if e == null or e.is_dead() or e.dormant or not e.alerted:
			continue
		if e.global_position.distance_to(hero.global_position) > SEEK_RADIUS:
			continue
		var d := e.global_position.distance_to(global_position)
		if d < best:
			best = d
			target = e


func _start_attack() -> void:
	_atk = 0.0
	_hit_done = false
	velocity.x = 0.0
	velocity.z = 0.0
	view.restart("2H_Melee_Attack_Chop", 0.08, 0.8)


func _attack(dt: float) -> void:
	_atk += dt
	velocity.x = 0.0
	velocity.z = 0.0
	if not _hit_done and _atk >= 0.55:
		_hit_done = true
		var fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
		var at := global_position + fwd * 1.5
		Fx.dust_ring(get_parent(), at, 1.6)
		Fx.shake(0.2)
		Audio.play_at("hit_stone", at, -1.0, 0.8)
		for n in get_tree().get_nodes_in_group("enemy"):
			var e := n as Enemy
			if e == null or e.is_dead():
				continue
			if Vector2(e.global_position.x - at.x, e.global_position.z - at.z).length() <= 1.9:
				# босса голем только царапает: урон 1, не сбивает с ног — бой с боссом остаётся за героем
				var boss := e is Boss
				e.take_hit({"source": self, "damage": 1 if boss else int(cfg.get("damage", 2)), "poise": 0.0 if boss else float(cfg.get("poise", 4.0)),
					"knockback": 0.0 if boss else float(cfg.get("knockback", 6.0)), "kind": "golem", "pos": e.global_position + Vector3.UP * 1.0})
	if _atk >= 1.05:
		_atk = -1.0
		_cd = float(cfg.get("rest", 1.3))


func _crumble() -> void:
	if _crumbling:
		return
	_crumbling = true
	Fx.dust_ring(get_parent(), global_position, 1.8)
	Audio.play_at("break_stone", global_position, -2.0, 0.8)
	var tw := create_tween()
	tw.tween_property(view, "scale", Vector3(1.0, 0.05, 1.0), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		gone.emit()
		queue_free())


func debug_state() -> Dictionary:
	return {"name": str(name), "life_left": snappedf(life - _t, 0.1), "target": str(target.name) if target != null else "",
		"attacking": _atk >= 0.0, "pos": [snappedf(global_position.x, 0.01), snappedf(global_position.y, 0.01), snappedf(global_position.z, 0.01)]}

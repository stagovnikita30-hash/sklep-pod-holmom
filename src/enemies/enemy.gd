class_name Enemy
extends CharacterBody3D
## Враг. Тип и числа — data/combat.json → enemies. Два поведения:
## swordsman — подходит, просит жетон ближней атаки, замах (блик оружия) → удар → восстановление; без жетона кружит;
## archer — держит дистанцию, просит жетон дальней атаки, натягивает лук → стрела → восстановление.
## Удар героя: урон, сбитое равновесие → ошеломлён (можно контратаковать и схватить). Парирование героя ошеломляет.
## Мелкого (small) можно схватить и без ошеломления. Брошенный бьёт тех, в кого врежется.

signal died(enemy: Enemy)

enum S { IDLE, CHASE, CIRCLE, TELEGRAPH, ATTACK, RECOVER, DRAW, HIT, STUNNED, GRABBED, THROWN, DEAD }
const NAMES := {S.IDLE: "idle", S.CHASE: "chase", S.CIRCLE: "circle", S.TELEGRAPH: "telegraph", S.ATTACK: "attack",
	S.RECOVER: "recover", S.DRAW: "draw", S.HIT: "hit", S.STUNNED: "stunned", S.GRABBED: "grabbed", S.THROWN: "thrown",
	S.DEAD: "dead"}

var kind := "swordsman"
var d := {}                 # данные типа
var view: ActorView
var tokens: AttackTokens
var target: Player
var state := S.IDLE
var state_time := 0.0
var hp := 5
var max_hp := 5
var poise := 3.0
var facing_yaw := 0.0
var alerted := false
var last_result := ""       # чем кончился последний удар по герою: parry / block / hit / dodged
## Замер для сценариев: ИИ сам ничего не решает (стоит и смотрит на героя), удары — только по команде.
var frozen := false
var _since_hit := 99.0
var _cooldown := 0.0
var _knock := Vector3.ZERO
var _atk_done := false
var _told := false          # блик перед ударом уже показан
var _circle_dir := 1.0
var _stun_len := 1.2
var _holder: Player
var _thrown_hit := {}
var _bar: Node3D
var _bar_fg: MeshInstance3D
var _height := 1.4
var _token_t := 0.0         # сколько держим жетон без удара (застрял за камнем — отдаём)
const TOKEN_TIMEOUT := 4.0
var _radius := 0.35
var _col: CollisionShape3D


func setup(kind_: String, defs: Dictionary, tok: AttackTokens, title: String = "") -> Enemy:
	kind = kind_
	d = defs.get(kind_, {})
	tokens = tok
	name = title if title != "" else str(d.get("name", kind_))
	max_hp = int(d.get("hp", 5))
	hp = max_hp
	poise = float(d.get("poise", 3))
	_height = float(d.get("height", 1.4))
	_radius = clampf(_height * 0.22, 0.28, 0.6)
	_circle_dir = 1.0 if randf() < 0.5 else -1.0
	collision_layer = Player.LAYER_ACTORS
	collision_mask = Player.LAYER_WORLD | Player.LAYER_PLAYER | Player.LAYER_ACTORS
	floor_snap_length = 0.4
	_col = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = _radius
	cap.height = maxf(_height, _radius * 2.0)
	_col.shape = cap
	_col.position.y = cap.height * 0.5
	add_child(_col)
	view = ActorView.new()
	add_child(view)
	view.setup(str(d.get("model", "")), _height, 180.0)
	for it in d.get("items", []):
		view.attach_item(str(it[0]), str(it[1]))
	view.play("Sword_Idle", 0.0)
	_build_bar()
	add_to_group("lock_target")
	add_to_group("hurtable")
	add_to_group("enemy")
	facing_yaw = rotation.y
	return self


func _physics_process(dt: float) -> void:
	state_time += dt
	_since_hit += dt
	_cooldown = maxf(0.0, _cooldown - dt)
	if target == null or not is_instance_valid(target):
		target = get_tree().get_first_node_in_group("player") as Player
	match state:
		S.IDLE:
			_idle(dt)
		S.CHASE, S.CIRCLE:
			_engage(dt)
		S.TELEGRAPH:
			_telegraph(dt)
		S.ATTACK:
			_attack(dt)
		S.RECOVER:
			_recover(dt)
		S.DRAW:
			_draw(dt)
		S.HIT, S.STUNNED:
			_reel(dt)
		S.GRABBED:
			_grabbed(dt)
		S.THROWN:
			_thrown(dt)
		S.DEAD:
			_knock = _knock.move_toward(Vector3.ZERO, 10.0 * dt)
			velocity.x = _knock.x
			velocity.z = _knock.z
	if state != S.GRABBED:
		velocity.y -= 24.0 * dt
		if is_on_floor() and velocity.y < 0.0 and state != S.THROWN:
			velocity.y = -0.5
		move_and_slide()
	rotation.y = facing_yaw
	_update_bar()


# ---------------------------------------------------------------- восприятие и сближение

func _player_dist() -> float:
	if target == null:
		return INF
	var to := target.global_position - global_position
	return Vector2(to.x, to.z).length()


func _sees_player() -> bool:
	if target == null or target.state == Player.State.DEAD:
		return false
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * _height * 0.85, target.global_position + Vector3.UP * 1.3, Player.LAYER_WORLD)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _idle(dt: float) -> void:
	_slow(dt)
	if frozen:
		_face_player(dt, 10.0)
		view.play("Sword_Idle" if kind == "swordsman" else "Idle", 0.2)
		return
	view.play("Sword_Idle" if kind == "swordsman" else "Idle", 0.2)
	if target != null and _player_dist() < float(d.get("notice", 12.0)) and _sees_player():
		alerted = true
		_cry("alert")
		Audio.combat_ping()
		_go(S.CHASE)


func _engage(dt: float) -> void:
	if frozen:
		_drop_token()
		_go(S.IDLE)
		return
	if target == null or target.state == Player.State.DEAD or _player_dist() > float(d.get("lose", 22.0)):
		_drop_token()
		_go(S.IDLE)
		return
	_face_player(dt, 10.0)
	if kind == "archer":
		_archer_engage(dt)
	else:
		_sword_engage(dt)


func _sword_engage(dt: float) -> void:
	var dist := _player_dist()
	var atk: Dictionary = d.get("attack", {})
	var rng := float(atk.get("range", 1.9))
	var has_token := tokens != null and tokens.has(get_instance_id())
	if has_token:
		_token_t += dt
		if _token_t > TOKEN_TIMEOUT:
			_drop_token()
			_cooldown = 1.0
			has_token = false
	# нападает только тот, кого герой видит на экране: со спины не бьют (как в жанре)
	if not has_token and _cooldown <= 0.0 and dist < float(d.get("circle_dist", 5.5)) + 2.0 and tokens != null and on_screen():
		has_token = tokens.request(get_instance_id(), "melee")
		_token_t = 0.0
	if has_token:
		if dist > rng:
			_move_toward_player(dt, float(d.get("run_speed", 4.2)), "Jog_Fwd")
			state = S.CHASE
		else:
			_start_telegraph()
	else:
		var cd := float(d.get("circle_dist", 5.5))
		if dist > cd + 1.0:
			_move_toward_player(dt, float(d.get("run_speed", 4.2)), "Jog_Fwd")
			state = S.CHASE
		else:
			# кружит на расстоянии и ждёт очереди
			var to := (target.global_position - global_position)
			to.y = 0.0
			# вне экрана — обходит в сторону взгляда камеры, чтобы зайти спереди
			if not on_screen():
				_circle_dir = _side_to_front()
			var tangent := to.normalized().cross(Vector3.UP) * _circle_dir
			var radial := to.normalized() * clampf(dist - cd, -1.0, 1.0)
			_steer((tangent + radial).normalized() * float(d.get("walk_speed", 2.2)), dt)
			view.play("Walk", 0.2)
			state = S.CIRCLE


func _archer_engage(dt: float) -> void:
	var dist := _player_dist()
	var lo := float(d.get("keep_min", 7.0))
	var hi := float(d.get("keep_max", 13.0))
	if dist < lo:
		var away := global_position - target.global_position
		away.y = 0.0
		_steer(away.normalized() * float(d.get("walk_speed", 2.0)), dt)
		view.play("Walk", 0.2, 0.9)
	elif dist > hi:
		_move_toward_player(dt, float(d.get("run_speed", 3.6)), "Jog_Fwd")
	else:
		_slow(dt)
		view.play("Idle", 0.2)
		if _cooldown <= 0.0 and _sees_player() and tokens != null and tokens.request(get_instance_id(), "ranged"):
			_go(S.DRAW)
			var sh: Dictionary = d.get("shoot", {})
			view.play_from(str(sh.get("clip", "Spell_Simple_Enter")), 0.0, 0.66, 0.1)


## Виден ли враг в кадре героя (в пределах ~65° от взгляда камеры).
func on_screen() -> bool:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return true
	var to := global_position + Vector3.UP * _height * 0.6 - cam.global_position
	return (-cam.global_transform.basis.z).angle_to(to.normalized()) < deg_to_rad(65.0)


## В какую сторону кружить, чтобы выйти перед камерой: +1 или -1.
func _side_to_front() -> float:
	var cam := get_viewport().get_camera_3d()
	if cam == null or target == null:
		return _circle_dir
	var to_me := global_position - target.global_position
	var cam_fwd := -cam.global_transform.basis.z
	return 1.0 if to_me.cross(Vector3.UP).dot(cam_fwd) < 0.0 else -1.0


func _move_toward_player(dt: float, speed: float, clip: String) -> void:
	var to := target.global_position - global_position
	to.y = 0.0
	_steer(to.normalized() * speed, dt)
	view.play(clip, 0.2, clampf(speed / 4.4, 0.6, 1.3))


## Скорость к желаемой с ускорением и лёгким расталкиванием с другими врагами.
func _steer(want: Vector3, dt: float) -> void:
	var push := Vector3.ZERO
	for n in get_tree().get_nodes_in_group("enemy"):
		var e := n as Node3D
		if e == self or e == null:
			continue
		var off := global_position - e.global_position
		off.y = 0.0
		var l := off.length()
		if l > 0.01 and l < 1.4:
			push += off / l * (1.4 - l) * 2.5
	var v := Vector3(velocity.x, 0.0, velocity.z).move_toward(want + push, 14.0 * dt)
	velocity.x = v.x
	velocity.z = v.z


func _slow(dt: float) -> void:
	var v := Vector3(velocity.x, 0.0, velocity.z).move_toward(Vector3.ZERO, 14.0 * dt)
	velocity.x = v.x
	velocity.z = v.z


func _face_player(dt: float, rate: float) -> void:
	if target == null:
		return
	var to := target.global_position - global_position
	if Vector2(to.x, to.z).length() > 0.05:
		facing_yaw = PlayerRules.turn_toward(facing_yaw, PlayerRules.yaw_of(to), rate, dt)


func _forward() -> Vector3:
	return Vector3(-sin(facing_yaw), 0.0, -cos(facing_yaw))


# ---------------------------------------------------------------- удар мечника

## Начать замах сейчас (сценарии тоже зовут это напрямую, чтобы проверить парирование точно по времени).
func start_attack_now() -> void:
	if state in [S.DEAD, S.GRABBED, S.THROWN, S.STUNNED]:
		return
	if tokens != null:
		tokens.request(get_instance_id(), "melee")
	if kind == "archer":
		_go(S.DRAW)
		view.play_from(str(d.get("shoot", {}).get("clip", "Spell_Simple_Enter")), 0.0, 0.66, 0.1)
	else:
		_start_telegraph()


func _start_telegraph() -> void:
	var atk: Dictionary = d.get("attack", {})
	_go(S.TELEGRAPH)
	_atk_done = false
	_told = false
	view.play_from(str(atk.get("clip", "Sword_Attack")), float(atk.get("clip_from", 0.0)), float(atk.get("clip_speed", 0.85)), 0.06)
	Audio.play_at("cry_growl" if kind == "swordsman" else "step", global_position, -12.0, 1.2)


func _telegraph(dt: float) -> void:
	_slow(dt)
	_face_player(dt, 6.0)
	var atk: Dictionary = d.get("attack", {})
	var tele := float(atk.get("telegraph", 0.47))
	# блик и щелчок — чуть раньше окна парирования (реакция человека ~0,25 с): увидел блик → поднимай щит
	var lead := 0.42
	if target != null:
		lead = float(target.ccfg.get("block", {}).get("tell_lead", 0.42))
	if not _told and state_time >= tele - lead:
		_told = true
		Fx.spark(get_parent(), global_position + Vector3.UP * _height * 0.85 + _forward() * 0.45, "tell")
		view.flash(Color(1.0, 0.85, 0.45), 0.25)
		Audio.play_at("ui_quill", global_position, -2.0, 1.8)
	var k := 1.0 - state_time / maxf(0.01, tele)
	if state_time > tele * 0.6:
		var f := _forward() * float(atk.get("lunge", 3.0)) * clampf(k + 0.4, 0.0, 1.0)
		velocity.x = f.x
		velocity.z = f.z
	if state_time >= tele:
		_go(S.ATTACK)
		Audio.play_at("whoosh", global_position, -6.0, 0.85)


func _attack(dt: float) -> void:
	_slow(dt)
	var atk: Dictionary = d.get("attack", {})
	if not _atk_done and target != null:
		var center := global_position + _forward() * float(atk.get("reach", 1.2)) + Vector3.UP * _height * 0.6
		if CombatRules.sphere_hits_capsule(center, float(atk.get("radius", 0.9)), target.global_position, 1.75, 0.32) \
				and Sight.clear(get_world_3d(), global_position + Vector3.UP * _height * 0.6, target.global_position + Vector3.UP * 1.0, [self, target]):
			_atk_done = true
			last_result = target.receive_hit({"source": self, "damage": int(atk.get("damage", 1)),
				"knockback": float(atk.get("knockback", 4.0)), "kind": "melee", "pos": center})
			match last_result:
				"parry":
					_stun(float(d.get("stun_sec", 1.2)))
					return
				"block":
					_knock = CombatRules.knockback(target.global_position, global_position, 2.0)
	if state_time >= float(atk.get("active", 0.14)):
		_go(S.RECOVER)


func _recover(dt: float) -> void:
	_knock = _knock.move_toward(Vector3.ZERO, 10.0 * dt)
	velocity.x = _knock.x
	velocity.z = _knock.z
	var rec := float(d.get("attack", {}).get("recovery", 0.9)) if kind == "swordsman" else float(d.get("shoot", {}).get("recovery", 0.7))
	if state_time >= rec:
		_drop_token()
		_cooldown = float(d.get("attack", d.get("shoot", {})).get("cooldown", 1.2))
		_go(S.CHASE)


# ---------------------------------------------------------------- лук

func _draw(dt: float) -> void:
	_slow(dt)
	_face_player(dt, 8.0)
	var sh: Dictionary = d.get("shoot", {})
	if state_time > 0.5:
		view.play(str(sh.get("hold_clip", "Spell_Simple_Idle")), 0.15)
	if state_time >= float(sh.get("draw", 0.8)):
		_shoot()
		_go(S.RECOVER)
		view.play_from(str(sh.get("release_clip", "Spell_Simple_Shoot")), 0.0, 1.0, 0.05)


func _shoot() -> void:
	if target == null:
		return
	var sh: Dictionary = d.get("shoot", {})
	var from := global_position + Vector3.UP * _height * 0.8 + _forward() * 0.5
	var aim := target.global_position + Vector3.UP * 1.2
	var dir := (aim - from).normalized()
	var spread := deg_to_rad(float(sh.get("spread_deg", 2.0)))
	dir = dir.rotated(Vector3.UP, randf_range(-spread, spread))
	var arrow := Arrow.new()
	get_parent().add_child(arrow)
	arrow.launch(self, from, dir * float(sh.get("arrow_speed", 17.0)), int(sh.get("damage", 1)), float(sh.get("knockback", 2.0)))
	Audio.play_at("shoot", from, -4.0, randf_range(1.1, 1.3))


# ---------------------------------------------------------------- получить удар

## Сфера удара героя проверяется против этой капсулы.
func hurtbox() -> Dictionary:
	return {"base": global_position, "height": _height, "radius": _radius}


func lock_point() -> Vector3:
	return global_position + Vector3.UP * _height * 0.72


func is_stunned() -> bool:
	return state == S.STUNNED


func is_dead() -> bool:
	return state == S.DEAD


func can_be_grabbed() -> bool:
	return state == S.STUNNED or (bool(d.get("small", false)) and state in [S.IDLE, S.CHASE, S.CIRCLE, S.HIT, S.RECOVER])


## Удар героя: hit = {source, damage, poise, knockback, kind, pos}. Ответ "hit" или "ignored".
func take_hit(hit: Dictionary) -> String:
	if state in [S.DEAD, S.GRABBED]:
		return "ignored"
	var src := hit.get("source") as Node3D
	var counter := str(hit.get("kind", "")) == "counter"
	hp = maxi(0, hp - int(hit.get("damage", 1)))
	_since_hit = 0.0
	alerted = true
	Audio.combat_ping()
	var wind := str(hit.get("kind", "")) == "wind"
	Fx.spark(get_parent(), hit.get("pos", global_position + Vector3.UP), "hit")
	if not wind:
		Fx.spark(get_parent(), global_position + Vector3.UP * _height * 0.6, "blood")
	view.flash(Color(1.0, 1.0, 1.0), 0.16)
	Audio.play_at("hit_physical", global_position, 1.5, randf_range(0.95, 1.15))
	if wind:
		Audio.play_at("magic_wind", global_position, -8.0, 1.2)
	elif int(hit.get("damage", 1)) >= 2:
		Audio.play_at("crash", global_position, -8.0, 0.8)
	if is_instance_valid(src):
		_knock = CombatRules.knockback(src.global_position, global_position, float(hit.get("knockback", 2.0)))
	if hp <= 0:
		_die()
		return "hit"
	if not wind:
		_cry("hurt")
	var pr := CombatRules.poise_hit(poise, float(hit.get("poise", 1.0)), float(d.get("poise", 3)))
	poise = float(pr["left"])
	if pr["broken"] or counter:
		_stun(float(d.get("stun_sec", 1.2)))
	elif state in [S.IDLE, S.CHASE, S.CIRCLE, S.RECOVER, S.DRAW]:
		# сбили замах лучника и шаги; замах мечника держит (иначе его можно «запинать» без парирования)
		_drop_token()
		_go(S.HIT)
		view.restart("Hit_Chest", 0.04, 1.0)
	return "hit"


func _stun(sec: float) -> void:
	_drop_token()
	_stun_len = sec
	_go(S.STUNNED)
	view.play_from("Hit_Head", 0.0, 0.45, 0.05)
	poise = float(d.get("poise", 3))


func _reel(dt: float) -> void:
	_knock = _knock.move_toward(Vector3.ZERO, 12.0 * dt)
	velocity.x = _knock.x
	velocity.z = _knock.z
	var len := _stun_len if state == S.STUNNED else float(d.get("hit_stun", 0.3))
	if state_time >= len:
		_go(S.CHASE if alerted else S.IDLE)
	# равновесие восстанавливается, если давно не били
	if _since_hit > float(d.get("poise_reset", 2.0)):
		poise = float(d.get("poise", 3))


func _die() -> void:
	_drop_token()
	if _holder != null:
		_holder = null
	_go(S.DEAD)
	_cry("death")
	view.hold_end("Death01", 0.08, 1.3)
	remove_from_group("lock_target")
	remove_from_group("hurtable")
	remove_from_group("enemy")
	collision_layer = 0
	collision_mask = Player.LAYER_WORLD
	if _bar != null:
		_bar.visible = false
	Trace.line("enemy died " + str(name))
	died.emit(self)
	var tw := create_tween()
	tw.tween_interval(4.0)
	tw.tween_property(self, "position:y", position.y - 1.6, 1.5)
	tw.tween_callback(queue_free)


# ---------------------------------------------------------------- захват и бросок

func on_grabbed(by: Player) -> void:
	_drop_token()
	_holder = by
	_go(S.GRABBED)
	collision_layer = 0
	velocity = Vector3.ZERO
	view.play_from("Hit_Chest", 0.15, 0.0, 0.05)


func _grabbed(_dt: float) -> void:
	if _holder == null or not is_instance_valid(_holder):
		on_released(true)
		return
	global_position = _holder.hold_point() - Vector3.UP * _height * 0.35
	facing_yaw = _holder.facing_yaw + PI


func on_released(break_free: bool) -> void:
	_holder = null
	collision_layer = Player.LAYER_ACTORS
	if state == S.GRABBED:
		_go(S.HIT)
		view.restart("Hit_Chest", 0.04, 1.0)
		if break_free:
			_cry("alert")


func on_thrown(by: Player, vel: Vector3, dmg: int) -> void:
	_holder = null
	_go(S.THROWN)
	velocity = vel
	_thrown_hit = {by.get_instance_id(): true}
	_thrown_dmg = dmg
	collision_layer = 0
	view.play("Jump", 0.05)


var _thrown_dmg := 2


func _thrown(_dt: float) -> void:
	# сбивает тех, в кого врезался в полёте
	for n in get_tree().get_nodes_in_group("hurtable"):
		var e := n as Node3D
		if e == self or e == null or _thrown_hit.has(e.get_instance_id()) or not e.has_method("hurtbox"):
			continue
		var hb: Dictionary = e.call("hurtbox")
		if CombatRules.sphere_hits_capsule(global_position + Vector3.UP * _height * 0.5, _radius + 0.2, hb["base"], float(hb["height"]), float(hb["radius"])):
			_thrown_hit[e.get_instance_id()] = true
			e.call("take_hit", {"source": self, "damage": _thrown_dmg, "poise": 3.0, "knockback": 5.0, "kind": "thrown",
				"pos": global_position + Vector3.UP * _height * 0.5})
	if state_time > 0.15 and is_on_floor():
		collision_layer = Player.LAYER_ACTORS
		Audio.play_at("crash", global_position, -3.0, 1.2)
		Fx.shake(0.35)
		take_hit({"source": null, "damage": _thrown_dmg, "poise": 99.0, "knockback": 0.0, "kind": "thrown",
			"pos": global_position + Vector3.UP * 0.3})
		if state != S.DEAD:
			_stun(1.0)
	elif state_time > 3.0:
		_stun(1.0)


# ---------------------------------------------------------------- общее

func _go(s: S) -> void:
	state = s
	state_time = 0.0


func _drop_token() -> void:
	if tokens != null:
		tokens.release(get_instance_id())


func _cry(what: String) -> void:
	var ev := str(d.get("cries", {}).get(what, ""))
	if ev != "":
		Audio.play_at(ev, global_position, -3.0, randf_range(0.9, 1.15))


func _build_bar() -> void:
	_bar = Node3D.new()
	_bar.top_level = true
	add_child(_bar)
	var bg := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.8, 0.09)
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.albedo_color = Color(0.05, 0.03, 0.03, 0.75)
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.no_depth_test = true
	bm.render_priority = 1
	q.material = bm
	bg.mesh = q
	bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bar.add_child(bg)
	_bar_fg = MeshInstance3D.new()
	var q2 := QuadMesh.new()
	q2.size = Vector2(0.76, 0.06)
	q2.center_offset = Vector3(0.38, 0, 0.001)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(0.85, 0.2, 0.15)
	fm.no_depth_test = true
	fm.render_priority = 2
	q2.material = fm
	_bar_fg.mesh = q2
	_bar_fg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bar_fg.position = Vector3(-0.38, 0, 0)
	_bar.add_child(_bar_fg)
	_bar.visible = false


## Полоска здоровья над головой: видна, если ранен или захвачен героем; повёрнута к камере.
func _update_bar() -> void:
	if _bar == null or state == S.DEAD:
		return
	_bar.visible = hp < max_hp or (target != null and target.lock_target == self)
	if not _bar.visible:
		return
	_bar_fg.scale.x = maxf(0.001, float(hp) / float(max_hp))
	var cam := get_viewport().get_camera_3d()
	var basis := cam.global_transform.basis if cam != null else Basis.IDENTITY
	_bar.global_transform = Transform3D(basis, get_global_transform_interpolated().origin + Vector3.UP * (_height + 0.35))


func debug_state() -> Dictionary:
	return {"name": str(name), "state": NAMES[state], "hp": hp, "poise": poise, "last": last_result,
		"pos": [snappedf(global_position.x, 0.01), snappedf(global_position.y, 0.01), snappedf(global_position.z, 0.01)]}

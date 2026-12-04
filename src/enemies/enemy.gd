class_name Enemy
extends CharacterBody3D
## Враг. Тип и числа — data/combat.json → enemies. Два поведения:
## swordsman — подходит, просит жетон ближней атаки, замах (блик оружия) → удар → восстановление; без жетона кружит;
## archer — держит дистанцию, просит жетон дальней атаки, натягивает лук → стрела → восстановление.
## Удар героя: урон, сбитое равновесие → ошеломлён (можно контратаковать и схватить). Парирование героя ошеломляет.
## Мелкого (small) можно схватить и без ошеломления. Брошенный бьёт тех, в кого врежется.
## Крупным (громила, босс) в данных: no_flinch — не вздрагивает от обычных ударов, no_grab — не схватить,
## parries — сколько парирований подряд до ошеломления, knock_scale — насколько его отбрасывает, counter_stun —
## ошеломляет ли контратака, wind_proof — ветер не сбивает. leash — комната: за её пределы не гонится.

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
## Хозяин запертого зала (босс, громила): до начала боя спит — не замечает героя и не получает урона
## (из-за двери не убить огнём). Бой начинается, когда герой вошёл и двери закрылись (Crypt._lock_start).
var dormant := false
var ignored_hits := 0       # сколько ударов отскочило, пока спал (для проверок)
var immune_hits := 0        # сколько ударов «не взяло» (стихия, к которой неуязвим)
var weak_hits := 0          # сколько ударов попало в слабость
var ranged := false         # стреляет издали (лучник, маги): в данных есть "shoot"
var _frac := 0.0            # дробь урона при стойкости (каждый второй удар проходит)
var _fled := false          # трус уже убегал
var _flee_until := -1.0
var _flee_pending := false  # решил удрать — побежит, как только снова сможет двигаться (после оглушения)
static var _looks := {}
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
var home := Vector3.ZERO
var leash := Rect2()        # прямоугольник комнаты по xz; пустой — без привязи
var _leash_t := 0.0
var atk_id := ""            # текущий удар (у врагов с несколькими ударами: attacks в combat.json)
var history: Array = []     # какие удары уже были (чтобы не повторяться)
var mood := {}              # характер этого боя (AttackPick.make_mood) — у каждой попытки свой
var mood_bias := {}         # «Кошмар»: множители характера поверх броска (chain, rest)
var _pending := ""          # выбранный, но ещё не начатый удар (подходит на дистанцию)
var _chain_tele := -1.0     # замах удара в связке (короче обычного)
var _parried := 0           # парирований подряд (сбрасывается ошеломлением и временем)
var _parried_at := -99.0
var _clock := 0.0
## Этап 7 (COMBAT_AND_AI.md §5): сменный мозг (data: "brain"), щит стража ("guard"), реакция на блок героя
## ("block_react"), отброс при парировании (player.block.parry_push), распад после смерти (DeathFx).
var brain: EnemyBrain
var _reel_len := -1.0
var _blocked := 0           # ударов подряд, отбитых щитом героя
var guard_blocks := 0       # сколько ударов героя страж принял на щит
var guard_breaks := 0       # сколько раз страж пошёл на пролом после блоков героя
var death_fx := ""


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
	var look := look_of(d)
	view.setup(str(look.get("base", d.get("model", ""))), _height, 180.0)
	if look.is_empty():
		for it in d.get("items", []):
			view.attach_item(str(it[0]), str(it[1]))
	else:
		view.apply_look(look)
	ranged = d.has("shoot")
	view.play("Sword_Idle", 0.0)
	_build_bar()
	add_to_group("lock_target")
	add_to_group("hurtable")
	add_to_group("enemy")
	facing_yaw = rotation.y
	if d.has("attacks"):
		roll_mood()
		atk_id = str(d.get("first_attack", (d["attacks"] as Dictionary).keys()[0]))
	if d.has("brain"):
		brain = EnemyBrain.make(str(d["brain"]), self)
	return self


## Взгляд врага (кинжалы и отбитые стрелы решают по нему, «в спину» ли попали).
func forward_dir() -> Vector3:
	return _forward()


## Облик персонажа Словоплёта из data/looks.json (поле "look" у типа врага); пусто — своя модель "model".
static func look_of(defs: Dictionary) -> Dictionary:
	if not defs.has("look"):
		return {}
	if _looks.is_empty():
		var f := FileAccess.open("res://data/looks.json", FileAccess.READ)
		if f != null:
			_looks = JSON.parse_string(f.get_as_text())
	return _looks.get(str(defs["look"]), {})


## Новый характер боя (веса ударов и связок) — при появлении и при каждом новом заходе в бой.
func roll_mood() -> void:
	var rolls: Array = []
	for i in 12:
		rolls.append(randf())
	mood = AttackPick.make_mood((d.get("attacks", {}) as Dictionary).keys(), rolls)
	for k in mood_bias:
		mood[k] = float(mood.get(k, 1.0)) * float(mood_bias[k])


func phase_level() -> int:
	return 1


func _physics_process(dt: float) -> void:
	state_time += dt
	_clock += dt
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


## Герой в комнате врага (или привязи нет).
func in_leash() -> bool:
	if target == null or leash.size == Vector2.ZERO:
		return true
	return leash.grow(0.4).has_point(Vector2(target.global_position.x, target.global_position.z))


func _idle(dt: float) -> void:
	var rest := "Idle" if ranged else "Sword_Idle"
	if frozen:
		_slow(dt)
		_face_player(dt, 10.0)
		view.play(rest, 0.2)
		return
	var back := home - global_position
	back.y = 0.0
	if leash.size != Vector2.ZERO and back.length() > 1.5 and not in_leash():
		facing_yaw = PlayerRules.turn_toward(facing_yaw, PlayerRules.yaw_of(back), 8.0, dt)
		_steer(back.normalized() * float(d.get("walk_speed", 2.0)), dt)
		view.play("Walk", 0.2)
		return
	_slow(dt)
	view.play(rest, 0.2)
	if not dormant and target != null and in_leash() and _player_dist() < float(d.get("notice", 12.0)) and _sees_player():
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
	_leash_t = 0.0 if in_leash() else _leash_t + dt
	if _leash_t > 1.2:          # герой ушёл из комнаты — не гонимся сквозь стены
		_leash_t = 0.0
		alerted = false
		_drop_token()
		_go(S.IDLE)
		return
	if _flee_pending:
		_flee_pending = false
		_flee_until = _clock + float(d.get("flee_sec", 2.5))
	if _clock < _flee_until:
		_run_away(dt)
		return
	if brain != null and brain.engage(dt):
		return
	_face_player(dt, 10.0)
	if ranged:
		_archer_engage(dt)
	else:
		_sword_engage(dt)


## Трус (гоблин): почти побит — пару секунд удирает от героя, потом возвращается.
func _run_away(dt: float) -> void:
	_drop_token()
	var away := global_position - target.global_position
	away.y = 0.0
	if away.length() < 0.01:
		away = -_forward()
	facing_yaw = PlayerRules.turn_toward(facing_yaw, PlayerRules.yaw_of(away), 10.0, dt)
	_steer(_avoid(away.normalized()) * float(d.get("run_speed", 4.2)) * 1.1, dt)
	view.play("Jog_Fwd", 0.15, 1.25)
	state = S.CHASE


func _sword_engage(dt: float) -> void:
	var dist := _player_dist()
	var atk: Dictionary = atk_data()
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
	if has_token and d.has("attacks"):
		if _pending == "":
			_pending = AttackPick.choose(d["attacks"], dist, phase_level(), history, _behind(), randf(), mood, d.get("bands", {}))
			if _pending == "":
				_pending = str(d.get("first_attack", atk_id))
		rng = float((d["attacks"] as Dictionary).get(_pending, {}).get("range", rng))
		if dist > rng:
			_move_toward_player(dt, float(d.get("run_speed", 4.2)), "Jog_Fwd")
			state = S.CHASE
		else:
			begin_attack(_pending)
			_pending = ""
	elif has_token:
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
		var sees := _sees_player()
		_nolos_t = 0.0 if sees else _nolos_t + dt
		if _cooldown <= 0.0 and sees and tokens != null and tokens.request(get_instance_id(), "ranged"):
			_go(S.DRAW)
			var sh: Dictionary = d.get("shoot", {})
			view.play_from(str(sh.get("clip", "Spell_Simple_Enter")), 0.0, 0.66, 0.1)
			return
		if not bool(d.get("strafe", false)):
			_slow(dt)                     # старый лучник склепа стоит на месте (головоломки рассчитаны на это)
			view.play("Idle", 0.2)
			return
		# не стоять столбом: переступать вбок, а если героя не видно — обходить его по кругу, пока не увидит
		_strafe_t -= dt
		if _strafe_t <= 0.0:
			_strafe_t = randf_range(1.6, 2.8)
			_circle_dir = -_circle_dir if randf() < 0.5 else _circle_dir
		var to := target.global_position - global_position
		to.y = 0.0
		var side := to.normalized().cross(Vector3.UP) * _circle_dir
		var spd := float(d.get("walk_speed", 2.0)) * (1.0 if _nolos_t > 0.8 else 0.45)
		var want := _avoid(side) * spd
		if _nolos_t > 3.5:
			want = _avoid(to.normalized()) * spd       # обход не помог — подойти ближе
		_steer(want, dt)
		if view.has_clip("Strafe_R"):
			view.play("Strafe_R" if _circle_dir > 0.0 else "Strafe_L", 0.2, 0.8)
		else:
			view.play("Walk", 0.2, 0.8)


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
	_steer(_avoid(to.normalized()) * speed, dt)
	view.play(clip, 0.2, clampf(speed / 4.4, 0.6, 1.3))


var _nolos_t := 0.0
var _strafe_t := 0.0
var _avoid_side := 1.0
var _avoid_until := -1.0


## Обход препятствий «усиками»: путь прямо закрыт колонной или стеной — свободное направление, ближайшее к нужному.
## Сторону обхода держим ~1 с, чтобы враг не дёргался туда-сюда.
func _avoid(dir: Vector3) -> Vector3:
	if dir.length() < 0.01 or not is_inside_tree():
		return dir
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3.UP * 0.6
	var reach := _radius + 1.1
	if _clear(space, from, dir, reach):
		return dir
	if _clock > _avoid_until:
		_avoid_side = _circle_dir
	for a in [35.0, 70.0, 105.0, 140.0]:
		for s in [_avoid_side, -_avoid_side]:
			var nd := dir.rotated(Vector3.UP, deg_to_rad(a) * s)
			if _clear(space, from, nd, reach):
				_avoid_side = s
				_avoid_until = _clock + 1.0
				return nd
	return dir


func _clear(space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3, reach: float) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * reach, Player.LAYER_WORLD)
	q.exclude = [get_rid()]
	return space.intersect_ray(q).is_empty()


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
	if brain != null and brain.force(atk_id):
		return
	if ranged:
		_go(S.DRAW)
		view.play_from(str(d.get("shoot", {}).get("clip", "Spell_Simple_Enter")), 0.0, 0.66, 0.1)
	else:
		_start_telegraph()


## Данные текущего удара (у босса и громилы их несколько — attacks, у остальных один — attack).
func atk_data() -> Dictionary:
	if d.has("attacks"):
		return (d["attacks"] as Dictionary).get(atk_id, {})
	return d.get("attack", {})


## Начать удар id (из attacks): запомнить в истории, замах.
func begin_attack(id: String) -> void:
	atk_id = id
	history.append(id)
	if history.size() > 12:
		history.pop_front()
	_chain_tele = -1.0
	_start_telegraph()


## Длина замаха: в связке — короче, но не меньше chain_min (по умолчанию 0,6 с) и не меньше времени до блика.
func tele_len() -> float:
	var tele := float(atk_data().get("telegraph", 0.47))
	if _chain_tele > 0.0:
		return _chain_tele
	return tele


## Герой за спиной (дальше 110° от взгляда).
func _behind() -> bool:
	if target == null:
		return false
	var to := target.global_position - global_position
	to.y = 0.0
	return to.length() > 0.1 and _forward().angle_to(to.normalized()) > deg_to_rad(110.0)


func _start_telegraph() -> void:
	var atk: Dictionary = atk_data()
	_go(S.TELEGRAPH)
	_atk_done = false
	_told = false
	view.play_from(str(atk.get("clip", "Sword_Attack")), float(atk.get("clip_from", 0.0)), float(atk.get("clip_speed", 0.85)), 0.06)
	Audio.play_at("step" if ranged else "cry_growl", global_position, -12.0, float(atk.get("growl_pitch", 1.2)))


func _telegraph(dt: float) -> void:
	_slow(dt)
	_face_player(dt, 6.0)
	var atk: Dictionary = atk_data()
	var tele := tele_len()
	# блик и щелчок — чуть раньше окна парирования (реакция человека ~0,25 с): увидел блик → поднимай щит
	var lead := 0.42
	if target != null:
		lead = float(target.ccfg.get("block", {}).get("tell_lead", 0.42))
	if not _told and state_time >= tele - lead:
		_told = true
		# жёлтая вспышка — можно парировать; красная — только щит или перекат
		var danger := bool(atk.get("unparryable", false)) or bool(atk.get("unblockable", false))
		var lvl := get_parent() as Level
		if lvl != null:
			lvl.tip(str(atk.get("tip", "slam" if str(atk.get("type", "")) == "slam" else ("danger" if danger else "first_enemy"))))
		Fx.spark(get_parent(), global_position + Vector3.UP * _height * 0.85 + _forward() * 0.45, "danger" if danger else "tell")
		view.flash(Color(1.0, 0.2, 0.12) if danger else Color(1.0, 0.85, 0.45), 0.25 if not danger else 0.4)
		Audio.play_at("ui_quill", global_position, -2.0, 1.1 if danger else 1.8)
	var k := 1.0 - state_time / maxf(0.01, tele)
	if atk.has("leap_speed") and target != null:
		# прыжок или рывок к герою: долетает к концу замаха, не дальше удара
		var from := float(atk.get("leap_from", 0.45))
		if state_time > tele * from:
			var to := target.global_position - global_position
			to.y = 0.0
			var left := maxf(0.05, tele - state_time)
			var spd := minf(float(atk["leap_speed"]), maxf(0.0, to.length() - float(atk.get("reach", 1.5))) / left)
			var f := to.normalized() * spd
			velocity.x = f.x
			velocity.z = f.z
			var hop := float(atk.get("hop", 0.0))
			if hop > 0.0:
				view.position.y = sin(clampf((state_time - tele * from) / (tele * (1.0 - from)), 0.0, 1.0) * PI) * hop
	elif state_time > tele * 0.6:
		var f := _forward() * float(atk.get("lunge", 3.0)) * clampf(k + 0.4, 0.0, 1.0)
		velocity.x = f.x
		velocity.z = f.z
	if state_time >= tele:
		view.position.y = 0.0
		_go(S.ATTACK)
		Audio.play_at("whoosh", global_position, -6.0, 0.85)


func _attack(dt: float) -> void:
	_slow(dt)
	var atk: Dictionary = atk_data()
	if not _atk_done and target != null:
		var center := global_position + _forward() * float(atk.get("reach", 1.2)) + Vector3.UP * _height * 0.6
		if CombatRules.sphere_hits_capsule(center, float(atk.get("radius", 0.9)), target.global_position, 1.75, 0.32) \
				and Sight.clear(get_world_3d(), global_position + Vector3.UP * _height * 0.6, target.global_position + Vector3.UP * 1.0, [self, target]):
			_atk_done = true
			last_result = target.receive_hit({"source": self, "damage": int(atk.get("damage", 1)),
				"knockback": float(atk.get("knockback", 4.0)), "kind": "melee", "pos": center,
				"unparryable": bool(atk.get("unparryable", false)), "unblockable": bool(atk.get("unblockable", false))})
			match last_result:
				"parry":
					_on_parried()
					return
				"block":
					_knock = CombatRules.knockback(target.global_position, global_position, 2.0)
					if d.has("block_react"):
						_on_blocked()
						return
	if state_time >= float(atk.get("active", 0.14)):
		_go(S.RECOVER)


## Удар о щит героя (страж, приём референса: самурай отшатывается после удара в блок). После blocked_max блоков
## подряд — следующий удар «пролом» (break_attack, красная вспышка: щит не держит, только перекат).
func _on_blocked() -> void:
	var br: Dictionary = d["block_react"]
	_blocked += 1
	var what := ArchetypeRules.guard_after_block(_blocked, int(br.get("blocked_max", 2)))
	_knock = CombatRules.knockback(target.global_position, global_position, float(br.get("push", 3.2)))
	_drop_token()
	_go(S.HIT)
	_reel_len = float(br.get("recoil_sec", 0.55))
	view.restart("Hit_Chest", 0.04, 0.8)
	Audio.play_at("hit_wall", global_position, -2.0, 0.75)
	if what == "guard_break" and d.has("attacks"):
		_blocked = 0
		guard_breaks += 1
		_pending = str(br.get("break_attack", "bash"))
		_cooldown = 0.0
		_cry("alert")
	else:
		_cooldown = minf(_cooldown, 0.3)


## Щит стража (data "guard"): удар героя спереди в спокойных состояниях принят на щит — искры, отброс героя.
## Держит только удары из blocks (лёгкие удары серии, кинжал спереди); со спины, третий удар серии, тяжёлый,
## с прыжка, взрыв, магия, бросок — проходят. Во время своего удара и после него страж открыт.
func _guards(hit: Dictionary) -> bool:
	var g: Dictionary = d["guard"]
	if not state in [S.IDLE, S.CHASE, S.CIRCLE]:       # после своего удара (RECOVER) страж открыт — наказывай
		return false
	if not str(hit.get("kind", "")) in (g.get("blocks", ["light1", "light2", "dagger", "deflect"]) as Array):
		return false             # щитом берёт только перечисленное (лёгкие удары, кинжал спереди); остальное проходит
	if bool(hit.get("from_behind", false)):
		return false
	var src := hit.get("source") as Node3D
	var from: Vector3 = src.global_position if is_instance_valid(src) else hit.get("pos", global_position)
	var to := from - global_position
	to.y = 0.0
	if to.length() < 0.05 or rad_to_deg(_forward().angle_to(to.normalized())) > float(g.get("front_deg", 70.0)):
		return false
	guard_blocks += 1
	_face_player(1.0, 20.0)
	Fx.spark(get_parent(), hit.get("pos", global_position + Vector3.UP), "block")
	Audio.play_at("hit_wall", global_position, -1.0, randf_range(1.0, 1.15))
	view.flash(Color(0.8, 0.85, 1.0), 0.1)
	if src is Player:
		var pl := src as Player
		var push := CombatRules.knockback(global_position, pl.global_position, float(g.get("push_hero", 2.5)))
		pl.velocity.x = push.x
		pl.velocity.z = push.z
		Fx.hitstop(0.05)
	poise = maxf(0.0, poise - float(hit.get("poise", 1.0)) * float(g.get("poise_mul", 0.5)))
	if poise <= 0.0:
		_stun(float(d.get("stun_sec", 1.2)))      # щит пробит упорством
	if get_parent() is Level:
		(get_parent() as Level).tip("guard")
	return true


## Герой парировал: мелкий враг ошеломлён сразу, крупному нужно несколько парирований подряд — до того он шатается.
func _on_parried() -> void:
	var push := float(target.ccfg.get("block", {}).get("parry_push", 0.0)) * float(d.get("knock_scale", 1.0)) if target != null else 0.0
	if push > 0.0:
		_knock = CombatRules.knockback(target.global_position, global_position, push)
	_parried = CombatRules.parry_count(_parried, _clock - _parried_at, float(d.get("parry_memory", 9.0)))
	_parried_at = _clock
	if _parried >= int(d.get("parries", 1)):
		_parried = 0
		_stun(float(d.get("stun_sec", 1.2)))
	else:
		_drop_token()
		_stun_len = float(d.get("stagger_sec", 0.8))
		_go(S.HIT)
		view.restart("Hit_Chest", 0.04, 0.7)


func _recover(dt: float) -> void:
	_knock = _knock.move_toward(Vector3.ZERO, 10.0 * dt)
	velocity.x = _knock.x
	velocity.z = _knock.z
	var src: Dictionary = d.get("shoot", {}) if ranged else atk_data()
	if state_time >= float(src.get("recovery", 0.9)):
		_drop_token()
		_cooldown = float(src.get("cooldown", 1.2)) * float(mood.get("rest", 1.0))
		_go(S.CHASE)


# ---------------------------------------------------------------- лук

func _draw(dt: float) -> void:
	if brain != null and brain.draw(dt):
		return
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
	arrow.style = sh.get("bolt", {})
	get_parent().add_child(arrow)
	arrow.launch(self, from, dir * float(sh.get("arrow_speed", 17.0)), int(sh.get("damage", 1)), float(sh.get("knockback", 2.0)))
	Audio.play_at(str(sh.get("sound", "shoot")), from, -4.0, randf_range(1.1, 1.3))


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
	if bool(d.get("no_grab", false)):
		return false
	return state == S.STUNNED or (bool(d.get("small", false)) and state in [S.IDLE, S.CHASE, S.CIRCLE, S.HIT, S.RECOVER])


## Удар героя: hit = {source, damage, poise, knockback, kind, pos}. Ответ "hit" или "ignored".
func take_hit(hit: Dictionary) -> String:
	if state in [S.DEAD, S.GRABBED]:
		return "ignored"
	if dormant:
		ignored_hits += 1
		if get_parent() is Level:
			(get_parent() as Level).tip("boss_door")
		# спит до начала боя: удар отскакивает, видно и слышно, что так нельзя
		Fx.spark(get_parent(), hit.get("pos", global_position + Vector3.UP), "block")
		Audio.play_at("hit_wall", global_position, -6.0, 0.7)
		return "ignored"
	if brain != null:
		var br := brain.on_hit(hit)
		if br != "":
			return br
	if d.has("guard") and _guards(hit):
		return "ignored"
	var src := hit.get("source") as Node3D
	var counter := str(hit.get("kind", "")) == "counter"
	# стихия: слабость ×2, стойкость ×0,5 (дробь копится), неуязвимость — удар не берёт
	var k := ElementRules.scale(ElementRules.element_of(str(hit.get("kind", ""))), d)
	if k <= 0.0:
		immune_hits += 1
		Fx.spark(get_parent(), hit.get("pos", global_position + Vector3.UP), "block")
		Fx.float_text(get_parent(), global_position + Vector3.UP * (_height + 0.6), "не берёт", Color(0.75, 0.8, 0.9))
		Audio.play_at("hit_wall", global_position, -6.0, 0.8)
		if get_parent() is Level:
			(get_parent() as Level).tip("immune")
		alerted = true
		return "ignored"
	var dealt := ElementRules.apply(int(hit.get("damage", 1)), k, _frac)
	_frac = float(dealt["frac"])
	if k > 1.0:
		weak_hits += 1
		Fx.float_text(get_parent(), global_position + Vector3.UP * (_height + 0.6), "слабость!", Color(1.0, 0.8, 0.3))
		if get_parent() is Level:
			(get_parent() as Level).tip("weak")
	hp = maxi(0, hp - int(dealt["damage"]))
	if bool(d.get("coward", false)) and not _fled and hp > 0 and hp <= ceili(max_hp * 0.4):
		_fled = true
		_flee_pending = true
		Audio.play_at("flee", global_position, -4.0, 1.3)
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
		_knock = CombatRules.knockback(src.global_position, global_position, float(hit.get("knockback", 2.0)) * float(d.get("knock_scale", 1.0)))
	if hp <= 0:
		_die()
		return "hit"
	if not wind:
		_cry("hurt")
	if bool(d.get("no_flinch", false)) and not wind:
		_recoil(src)
	if state == S.STUNNED and bool(d.get("no_flinch", false)):
		return "hit"          # крупный уже ошеломлён — бить можно, но не продлевать без конца
	var pr := CombatRules.poise_hit(poise, 0.0 if wind and bool(d.get("wind_proof", false)) else float(hit.get("poise", 1.0)) * k, float(d.get("poise", 3)))
	poise = float(pr["left"])
	if pr["broken"] or (counter and bool(d.get("counter_stun", true))):
		_stun(float(d.get("stun_sec", 1.2)))
	elif not bool(d.get("no_flinch", false)) and state in [S.IDLE, S.CHASE, S.CIRCLE, S.RECOVER, S.DRAW]:
		# сбили замах лучника и шаги; замах мечника держит (иначе его можно «запинать» без парирования)
		_drop_token()
		_go(S.HIT)
		view.restart("Hit_Chest", 0.04, 1.0)
	return "hit"


## Крупный враг не прерывает удар, но удар по нему чувствуется: отшатывается корпусом, звук тяжелее, стоп-кадр длиннее.
func _recoil(src: Node3D) -> void:
	var away := -_forward()
	if is_instance_valid(src):
		away = global_position - src.global_position
		away.y = 0.0
		away = away.normalized() if away.length() > 0.01 else -_forward()
	var local := global_transform.basis.inverse() * away * 0.22
	var tw := view.create_tween()          # только по горизонтали: высоту трогает прыжок-удар
	tw.tween_property(view, "position:x", local.x, 0.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(view, "position:z", local.z, 0.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(view, "scale", Vector3(1.04, 0.94, 1.04), 0.05)
	tw.tween_property(view, "position:x", 0.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(view, "position:z", 0.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(view, "scale", Vector3.ONE, 0.16)
	Audio.play_at("hit_stone", global_position, -1.0, randf_range(0.6, 0.72))
	Fx.hitstop(0.035)
	Fx.shake(0.18)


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
	var len := _stun_len if state == S.STUNNED or _stun_len != 0.0 and bool(d.get("no_flinch", false)) else float(d.get("hit_stun", 0.3))
	if _reel_len > 0.0 and state == S.HIT:
		len = _reel_len
	if state_time >= len:
		_go(S.CHASE if alerted else S.IDLE)
	# равновесие восстанавливается, если давно не били
	if _since_hit > float(d.get("poise_reset", 2.0)):
		poise = float(d.get("poise", 3))


## Вернуть в начало боя (герой погиб в закрытой комнате).
func reset_fight() -> void:
	if state == S.DEAD:
		return
	_drop_token()
	if _holder != null:
		_holder = null
	hp = max_hp
	poise = float(d.get("poise", 3))
	_parried = 0
	_cooldown = 1.0
	_knock = Vector3.ZERO
	velocity = Vector3.ZERO
	alerted = false
	collision_layer = Player.LAYER_ACTORS
	global_position = home
	reset_physics_interpolation()
	history.clear()
	_pending = ""
	if d.has("attacks"):
		roll_mood()
	_go(S.IDLE)


func _die() -> void:
	_drop_token()
	if _holder != null:
		_holder = null
	_go(S.DEAD)
	_death_sound()
	view.hold_end("Death01", 0.08, 1.3)
	if brain != null:
		brain.on_die()
	_death_fx()
	remove_from_group("lock_target")
	remove_from_group("hurtable")
	remove_from_group("enemy")
	collision_layer = 0
	collision_mask = Player.LAYER_WORLD
	if _bar != null:
		_bar.visible = false
	Trace.line("enemy died " + str(name))
	var coins := int(d.get("coins", 0))
	if coins > 0 and Game.trial.is_empty() and get_parent() != null:
		var pk := Pickup.new()
		get_parent().add_child(pk)
		pk.setup("coin", global_position + Vector3.UP * 0.1, coins)
	var crys := int(d.get("crystals", 0))
	if crys > 0 and Game.trial.is_empty() and get_parent() != null:
		var pc := Pickup.new()
		get_parent().add_child(pc)
		pc.setup("crystal", global_position + Vector3(0.6, 0.1, 0.3), crys)     # кристаллы — для гильдии (обмен)
	var od: Dictionary = d.get("on_death", {})
	if od.has("zone") and get_parent() != null:
		var hz := Hazard.new()
		get_parent().add_child(hz)
		hz.global_position = global_position
		hz.setup(str(od["zone"]), float(od.get("radius", 1.8)), float(od.get("sec", 6.0)))
		Audio.play_at("surface_" + str(od["zone"]) if str(od["zone"]) != "ink" else "surface_oil", global_position, -2.0)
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
	if s == S.RECOVER and state == S.ATTACK and _try_chain():
		return
	_reel_len = -1.0
	if s in [S.STUNNED, S.DEAD]:
		_blocked = 0
	state = s
	state_time = 0.0
	if view != null and s != S.TELEGRAPH:
		view.position.y = 0.0


## Связка: после удара сразу следующий (данные chain). Замах связки короче, но не меньше chain_min и блика.
func _try_chain() -> bool:
	if not d.has("attacks") or frozen or target == null or target.state == Player.State.DEAD:
		return false
	var nx := AttackPick.chain(d["attacks"], atk_id, phase_level(), randf(), mood)
	if nx == "":
		return false
	var a: Dictionary = (d["attacks"] as Dictionary)[nx]
	var lead := float(target.ccfg.get("block", {}).get("tell_lead", 0.42))
	var ct := maxf(maxf(float(d.get("chain_min", 0.6)), lead + 0.18), float(a.get("telegraph", 0.6)) * float(d.get("chain_k", 0.8)))
	atk_id = nx
	history.append(nx)
	_start_telegraph()
	_chain_tele = ct
	return true


func _drop_token() -> void:
	if tokens != null:
		tokens.release(get_instance_id())


var _bark_at := -99.0


## Выкрик: записанный голос (audio/voice/<тип>_<вид>.wav) или прежний неречевой звук.
## Голос — не чаще раза в 2,5 с; «больно» — через раз и вперемешку с репликой react.
## Звук смерти: свой синтез по классу врага (лёгкий / громила — DeathSoundRules, data/living_world.json) и поверх —
## записанный голос, если он есть. Неречевой «крик» тела (кости, камень, слизь) звучит вместе с синтезом, голосовая
## заглушка — нет. Нет файлов синтеза — как раньше, только крик.
## Распад тела (COMBAT_AND_AI.md §4.1): вид — DeathFx.style_for; настройки — combat.json → death_fx. Узел врага живёт
## прежние ~5,5 с (проверки и комнаты на это рассчитаны), скрывается только модель.
func _death_fx() -> void:
	var lvl := get_parent() as Level
	if lvl == null or view == null:
		return
	var cfg: Dictionary = lvl.combat.get("death_fx", {})
	if cfg.is_empty() or not bool(cfg.get("enabled", true)):
		return
	death_fx = DeathFx.style_for(kind, d)
	if death_fx == "none":
		return
	DeathFx.play(lvl, view, global_position, _height, death_fx, cfg)


func _death_sound() -> void:
	var c := DeathSoundRules.cfg()
	var ev := DeathSoundRules.event(DeathSoundRules.voice_class(kind, d, c), c)
	if SfxBank.variants(ev).is_empty():
		ev = DeathSoundRules.event(DeathSoundRules.klass(kind, d, c), c)
	if SfxBank.variants(ev).is_empty():
		_cry("death")
		return
	Audio.play_at(ev, global_position + Vector3.UP * _height * 0.6, float(c.get("volume_db", 0.0)))
	var material := DeathSoundRules.keep_material_cry(str(d.get("cries", {}).get("death", "")), c)
	if bool(c.get("keep_voice", true)) or material:
		_cry("death", material)


func _cry(what: String, fallback: bool = true) -> void:
	var voiced := false
	if _clock - _bark_at > 2.5 or what == "death":
		var pick := what
		if what == "hurt" and randf() < 0.5:
			pick = "react"
		var s := VoiceLines.stream(VoiceLines.bark_path(kind, pick))
		if s == null and pick == "react":
			s = VoiceLines.stream(VoiceLines.bark_path(kind, "hurt"))
		if s != null and (what != "hurt" or randf() < 0.6):
			var p := AudioStreamPlayer3D.new()
			p.stream = s
			p.bus = "Creatures" if AudioServer.get_bus_index("Creatures") >= 0 else "Master"
			p.unit_size = 6.0
			p.max_distance = 40.0
			p.volume_db = 2.0
			p.pitch_scale = randf_range(0.97, 1.03)
			get_parent().add_child(p)
			p.global_position = global_position + Vector3.UP * _height * 0.8
			p.finished.connect(p.queue_free)
			p.play()
			_bark_at = _clock
			voiced = true
	if voiced or not fallback:
		return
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
	return {"name": str(name), "state": NAMES[state], "hp": hp, "poise": poise, "last": last_result, "ignored_hits": ignored_hits, "dormant": dormant,
		"immune_hits": immune_hits, "weak_hits": weak_hits, "fleeing": _flee_pending or _clock < _flee_until,
		"dist": snappedf(_player_dist(), 0.01) if target != null else -1.0,
		"pos": [snappedf(global_position.x, 0.01), snappedf(global_position.y, 0.01), snappedf(global_position.z, 0.01)],
		"guard_blocks": guard_blocks, "guard_breaks": guard_breaks, "death_fx": death_fx, "attack_id": atk_id,
		"brain": brain.debug() if brain != null else {}}.merged(brain.debug() if brain != null else {})

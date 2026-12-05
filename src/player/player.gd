class_name Player
extends CharacterBody3D
## Герой: ходьба, бег, спринт, перекат, автопрыжок с края, захват цели — и бой:
## связка из трёх ударов, зарядка и сильный удар (держать ЛКМ), щит (ПКМ), парирование щитом в момент удара
## → враг ошеломлён → контратака (ЛКМ), захват (F) ошеломлённого или мелкого врага и бросок (F или ЛКМ),
## здоровье, неуязвимость после попадания, смерть и возрождение.
## Ввод читается опросом в _physics_process (сценарий подаёт его через Input.action_press).
## Числа — data/player.json и data/combat.json; чистая логика — PlayerRules, LockRules, CombatRules.

signal state_changed(state: String)
signal lock_changed(target: Node3D)
signal hp_changed(hp: int, max_hp: int)
signal mana_changed(mana: float, max_mana: float)
signal spell_denied(id: String)
signal died
signal combat_event(kind: String)

enum State { MOVE, ROLL, AIR, ATTACK, CHARGE, BLOCK, PARRY, HURT, GRAB, THROW, DEAD, CAST, USE, SWIM, DASH, RIDE, SLAM, TOSS }
const STATE_NAMES := {State.MOVE: "move", State.ROLL: "roll", State.AIR: "air", State.ATTACK: "attack",
	State.CHARGE: "charge", State.BLOCK: "block", State.PARRY: "parry", State.HURT: "hurt", State.GRAB: "grab",
	State.THROW: "throw", State.DEAD: "dead", State.CAST: "cast", State.USE: "use", State.SWIM: "swim", State.DASH: "dash", State.RIDE: "ride",
	State.SLAM: "slam", State.TOSS: "toss"}
const LAYER_WORLD := 1
const LAYER_PLAYER := 2
const LAYER_ACTORS := 4

var cfg := {}
var ccfg := {}            # data/combat.json → player
var view: ActorView
## Идёт разговор: герой стоит, нажатия читает окно разговора (DialogueBox).
var talking := false
var camera_rig: CameraRig
var state := State.MOVE
var state_time := 0.0
var facing_yaw := 0.0
var lock_target: Node3D
var invulnerable := false
var buffer: InputBuffer
var hp := 10
var max_hp := 10
var mana := 10.0
var max_mana := 10.0
var scfg := {}             # data/spells.json
var spell_id := ""
var ward_left := 0
var ward_until := -INF
var nearest: Interactable
var _use_target: Interactable
var _use_fired := false
var _since_cast := 99.0
var _cast_fired := false
var _cast_dir := Vector3.FORWARD
var attack_id := ""
var last_defense := ""      # parry / block / hit / dodged — для сценариев
var parry_flash := 0.0
var last_hit_info := ""     # кто ударил и откуда — для журнала
var hits_landed := 0
var grabbed: Node3D
var _now := 0.0
var _roll_dir := Vector3.FORWARD
var _was_on_floor := true
var _unseen := 0.0
var _land_lock := 0.0
var _atk := {}
var _atk_hit := {}
var _atk_press_at := -INF
var _guard_at := -INF
var _prev_guard_at := -INF
var _hurt_until := -INF
var _slow_until := -INF
var _slow_mul := 1.0
var _counter_target: Node3D
var _counter_until := -INF
var _knock := Vector3.ZERO
var _slash_done := false
var ward_mesh: Node3D
var _push_t := 0.0          # сколько герой упирается в толкаемый ящик
var _was_pressed := {}      # действие → было ли нажато в прошлом кадре (свой «только что нажал»)
var _atk_held := 0.0        # сколько держат кнопку удара
## Прыжок, рывок, живость тела (CHARACTER_PIPELINE.md §4; числа — player.json → jump, dash, juice, anim).
var juice: BodyJuice
var stats := {}             # итог веток развития (ProgressionRules): air_jumps, air_dash, jump_mul, …
var _floor_at := 0.0        # когда последний раз стоял на земле (для «прыжка с края» — coyote)
var _jumped := false        # этот полёт начат прыжком (можно срезать высоту, отпустив кнопку)
var _air_jumps_used := 0
var _air_dash_used := false
var _fall_speed := 0.0      # самая большая скорость падения в этом полёте
var _dash_dir := Vector3.FORWARD
var _dash_air := false
var last_jump := ""         # ground / coyote / air — для сценариев
var step_count := 0         # сколько раз поднялся на ступеньку — для сценариев
var last_land := ""         # run / stand / hard — для сценариев
var _in_jump := false       # в воздухе после своего прыжка (а не сорвался с края)
## Бой этапа 7 (COMBAT_AND_AI.md §3): дуга клинка, удар в падении, метательные кинжалы с рикошетом.
var _arc_p := -1.0          # докуда клинок прошёл дугу в прошлом кадре (SwordArc)
var arc_checks := 0         # сколько кусков дуги проверено (сценарии: удар идёт только на активных кадрах)
var daggers := 0            # кинжалов в запасе (player → daggers в combat.json)
var _dagger_t := 0.0
var _throw_hold := 0.0
var aiming := false         # держит бросок — видна линия полёта с отскоками
var _aim_line: MeshInstance3D
var aim_path: Array = []    # точки линии полёта (сценарии)
var _toss_quick := true
var _toss_done := false
var throws := 0
var ricochet_hits := 0      # попаданий кинжалом после отскока (сценарии, сюжет)
var _slam_phase := ""       # hang / dive / land
var slams := 0


func _ready() -> void:
	cfg = Content.load_json("res://data/player.json")
	ccfg = Content.load_json("res://data/combat.json").get("player", {})
	max_hp = int(ccfg.get("hp", 10))
	hp = max_hp
	scfg = Content.load_json("res://data/spells.json")
	max_mana = float(scfg.get("mana", {}).get("max", 10))
	mana = max_mana
	ward_mesh = WardShell.make()
	add_child(ward_mesh)
	buffer = InputBuffer.new(float(cfg.get("buffer_sec", 0.15)))
	collision_layer = LAYER_PLAYER
	collision_mask = LAYER_WORLD | LAYER_ACTORS
	floor_snap_length = 0.45
	floor_max_angle = deg_to_rad(50.0)
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = float(cfg.get("capsule_radius", 0.32))
	cap.height = float(cfg.get("capsule_height", 1.75))
	col.shape = cap
	col.position.y = cap.height * 0.5
	add_child(col)
	view = ActorView.new()
	view.name = "View"
	add_child(view)
	view.setup(str(cfg.get("model", "")), float(cfg.get("model_height", 1.75)), float(cfg.get("model_yaw_deg", 0.0)))
	# у героя-мультяшки ноги короче образца: полная поправка шага (×1,5) даёт мельтешение — потолок из данных
	view.stride_mul = minf(view.stride_mul, float(cfg.get("stride_mul_max", 9.0)))
	if view.scene_mode:
		view.show_items(cfg.get("items", []))
		view.set_proportions(ActorView.body_scales(str(cfg.get("body", "")), cfg.get("proportions", {})))
	else:
		Gear.hide_bone(view, "weapon_r")
		Gear.attach_sword(view)
		Gear.attach_shield(view)
	facing_yaw = rotation.y
	add_to_group("player")
	juice = BodyJuice.new(view, cfg.get("juice", {}))
	daggers = int(ccfg.get("daggers", {}).get("max", 0))
	refresh_stats()
	Game.changed.connect(refresh_stats)


## Пересчитать числа героя по открытым узлам веток развития (Game.progress).
func refresh_stats() -> void:
	stats = ProgressionRules.stats(ProgressionRules.data(), Game.progress.get("unlocked", []))


func stat(id: String, def: Variant = 0.0) -> Variant:
	return stats.get(id, def)


func _physics_process(dt: float) -> void:
	_now += dt
	state_time += dt
	if state == State.RIDE:      # верхом героя ведёт лошадь (src/worldgen/horse.gd): своё движение и кнопки молчат
		return
	_read_buttons()
	if state == State.RIDE:      # сел только что (E у лошади)
		return
	_update_lock(dt)
	_update_magic(dt)
	_update_throw(dt)
	_update_interact()
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if talking:
		input = Vector2.ZERO
	if camera_rig != null:
		camera_rig.update_hold(input)
	var cam_yaw := camera_rig.control_yaw() if camera_rig != null else 0.0
	var wish := PlayerRules.cam_relative(input, cam_yaw)
	_flee_check(dt, wish, input)
	_water_check()
	_fed_tick(dt)
	match state:
		State.MOVE:
			_move(dt, input, wish, _slow_mul if _now < _slow_until else 1.0)
		State.ROLL:
			_roll(dt)
		State.AIR:
			_air(dt, input, wish)
		State.ATTACK:
			_attack(dt, input, wish)
		State.CHARGE:
			_charge(dt, input, wish)
		State.BLOCK:
			_block(dt, input, wish)
		State.PARRY:
			_parry(dt)
		State.HURT:
			_hurt(dt)
		State.CAST:
			_cast(dt)
		State.USE:
			_use(dt)
		State.GRAB:
			_grab(dt, input, wish)
		State.THROW:
			_throw(dt)
		State.DEAD:
			_dead(dt)
		State.SWIM:
			_swim(dt, input, wish)
		State.DASH:
			_dash(dt)
		State.SLAM:
			_slam(dt)
		State.TOSS:
			_toss(dt)
	if state != State.SWIM and not (state == State.DASH and _dash_air) and not (state == State.SLAM and _slam_phase != "land"):   # в воде, в рывке-в-воздухе и в ударе с неба тяжесть не тянет
		velocity.y = maxf(velocity.y - float(cfg.get("gravity", 24.0)) * _apex_mul() * dt, -float(cfg.get("max_fall_speed", 40.0)))
	if is_on_floor() and velocity.y < 0.0:
		velocity.y = -0.5
	var pre_slide := velocity
	move_and_slide()
	_try_step(wish, pre_slide)
	_after_move()
	_push_blocks(dt, wish)
	rotation.y = facing_yaw
	_juice_tick(dt)


## Нажатие = переход «не нажато → нажато» между кадрами физики; щелчок, нажатый и отпущенный внутри одного кадра,
## ловится штатным just_pressed. Одно нажатие засчитывается ровно один раз, в каком бы порядке ни обрабатывались узлы.
func _pressed_now(action: String) -> bool:
	var down := Input.is_action_pressed(action)
	var was: bool = _was_pressed.get(action, false)
	_was_pressed[action] = down
	if down:
		return not was
	return not was and Input.is_action_just_pressed(action)


func _read_buttons() -> void:
	var dt := get_physics_process_delta_time()
	_atk_held = _atk_held + dt if Input.is_action_pressed("attack") else 0.0
	var roll := _pressed_now("roll")
	var atk := _pressed_now("attack")
	var grab := _pressed_now("grab")
	var blk := _pressed_now("block")
	var lock := _pressed_now("lock")
	var jmp := _pressed_now("jump")
	var dsh := _pressed_now("dash")
	if state == State.DEAD:
		return
	if talking:
		roll = false
		atk = false
		grab = false
		blk = false
		lock = false
		jmp = false
		dsh = false
	if roll:
		buffer.push("roll", _now)
	if jmp:
		buffer.push("jump", _now)
	if dsh:
		buffer.push("dash", _now)
	if atk:
		buffer.push("attack", _now)
		_atk_press_at = _now
	if grab:
		buffer.push("grab", _now)
	if blk:
		_prev_guard_at = _guard_at
		_guard_at = _now
	if lock:
		_toggle_lock()
	var spell_keys: Array = []
	for i in range(1, 6):
		spell_keys.append(_pressed_now("spell_%d" % i))
	var use := _pressed_now("interact")
	var drink := _pressed_now("potion")
	if talking:
		return                                   # в разговоре нажатия читает окно; здесь — только чтобы не «залипли»
	for i in range(1, 6):
		if spell_keys[i - 1]:
			buffer.push("spell_%d" % i, _now)
	if use:
		buffer.push("interact", _now)
	if drink:
		buffer.push("potion", _now)


# ---------------------------------------------------------------- передвижение

func _move(dt: float, input: Vector2, wish: Vector3, speed_mul: float) -> void:
	_land_lock = maxf(0.0, _land_lock - dt)
	_steer(dt, input, wish, speed_mul, Input.is_action_pressed("sprint") and lock_target == null and state == State.MOVE)
	if state != State.MOVE:
		return
	if buffer.consume("roll", _now):
		_start_roll(wish if input.length() > 0.2 else _forward())
		return
	if buffer.consume("jump", _now):
		_start_jump("ground")
		return
	if buffer.consume("dash", _now):
		_start_dash(wish if input.length() > 0.2 else _forward(), false)
		return
	if _try_attack():
		return
	if buffer.consume("grab", _now):
		_try_grab()
		if state != State.MOVE:
			return
	if _try_spell():
		return
	if buffer.consume("interact", _now) and nearest != null:
		_start_use(nearest)
		return
	if Input.is_action_pressed("block"):
		_set_state(State.BLOCK)
		view.play(str(ccfg.get("block", {}).get("clip", "Spell_Simple_Idle")), 0.08)
		return
	_play_locomotion(Vector2(velocity.x, velocity.z).length())


## Скорость и поворот по вводу (общая часть ходьбы, щита, переноски).
func _steer(dt: float, input: Vector2, wish: Vector3, speed_mul: float, sprint: bool) -> void:
	var horiz := Vector3(velocity.x, 0.0, velocity.z)
	var target := Vector3.ZERO
	if input.length() > 0.05:
		target = wish.normalized() * PlayerRules.target_speed(input.length(), sprint and not aiming, cfg) * speed_mul \
			* (float(ccfg.get("daggers", {}).get("aim_speed_mul", 0.55)) if aiming else 1.0)
	horiz = PlayerRules.approach(horiz, target, dt, cfg, true)
	velocity.x = horiz.x
	velocity.z = horiz.z
	if aiming and camera_rig != null:
		facing_yaw = PlayerRules.turn_toward(facing_yaw, camera_rig.yaw, float(cfg.get("turn_rate", 14.0)), dt)
	elif lock_target != null:
		facing_yaw = PlayerRules.turn_toward(facing_yaw, PlayerRules.yaw_of(lock_target.global_position - global_position), float(cfg.get("turn_rate", 14.0)), dt)
	elif input.length() > 0.2 and wish.length() > 0.05:
		# поворот — туда, куда жмёт игрок. НЕ туда, куда герой летит: толчок от удара врага не должен
		# разворачивать его спиной к врагу (щит тогда не закрывает)
		facing_yaw = PlayerRules.turn_toward(facing_yaw, PlayerRules.yaw_of(wish), float(cfg.get("turn_rate", 14.0)), dt)


func _start_roll(dir: Vector3) -> void:
	_roll_dir = Vector3(dir.x, 0.0, dir.z).normalized()
	if _roll_dir.length() < 0.5:
		_roll_dir = _forward()
	if lock_target == null:
		facing_yaw = PlayerRules.yaw_of(_roll_dir)
	_release_grab(false)
	_set_state(State.ROLL)
	var clip := _dodge_clip(_roll_dir)
	var length := view.clip_length(clip)
	view.restart(clip, 0.06, length / maxf(0.1, float(cfg.get("roll_time", 0.55))) if length > 0.0 else 1.0)



## Клип отпрыжки по стороне относительно взгляда (при захвате цели герой смотрит на врага).
func _dodge_clip(dir: Vector3) -> String:
	if lock_target == null or not view.has_clip("Dodge_L"):
		return "Dodge_F" if view.has_clip("Dodge_F") else "Roll"
	var f := _forward().dot(dir)
	var r := dir.dot(_forward().cross(Vector3.UP))
	if absf(f) >= absf(r):
		return "Dodge_F" if f >= 0.0 else "Dodge_B"
	return "Dodge_R" if r > 0.0 else "Dodge_L"


func _roll(_dt: float) -> void:
	invulnerable = PlayerRules.roll_invulnerable(state_time, cfg)
	var v := _roll_dir * PlayerRules.roll_speed_at(state_time, cfg)
	velocity.x = v.x
	velocity.z = v.z
	if state_time >= float(cfg.get("roll_time", 0.55)):
		invulnerable = false
		if buffer.peek(_now) == "roll":
			buffer.consume("roll", _now)
			var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
			var cam_yaw := camera_rig.control_yaw() if camera_rig != null else 0.0
			_start_roll(PlayerRules.cam_relative(input, cam_yaw) if input.length() > 0.2 else _roll_dir)
		elif buffer.peek(_now) == "attack":
			_set_state(State.MOVE)
			_try_attack()
		else:
			_set_state(State.MOVE)


func _air(dt: float, input: Vector2, wish: Vector3) -> void:
	var horiz := Vector3(velocity.x, 0.0, velocity.z)
	var target := wish.normalized() * horiz.length() if input.length() > 0.05 else horiz
	horiz = PlayerRules.approach(horiz, target, dt, cfg, false)
	velocity.x = horiz.x
	velocity.z = horiz.z
	if lock_target != null:
		facing_yaw = PlayerRules.turn_toward(facing_yaw, PlayerRules.yaw_of(lock_target.global_position - global_position), float(cfg.get("turn_rate", 14.0)), dt)
	elif input.length() > 0.2 and wish.length() > 0.05:
		facing_yaw = PlayerRules.turn_toward(facing_yaw, PlayerRules.yaw_of(wish), float(cfg.get("turn_rate", 14.0)) * 0.6, dt)
	_fall_speed = maxf(_fall_speed, -velocity.y)
	var jc: Dictionary = cfg.get("jump", {})
	# короткое нажатие — низкий прыжок: отпустил кнопку на подъёме — скорость вверх срезается
	if _jumped and velocity.y > 0.0 and not Input.is_action_pressed("jump"):
		velocity.y *= float(jc.get("cut", 0.5))
		_jumped = false
	if buffer.peek(_now) == "jump":
		if not _jumped and _air_jumps_used == 0 and _now - _floor_at <= float(jc.get("coyote", 0.1)) and velocity.y <= 0.5:
			buffer.consume("jump", _now)
			_start_jump("coyote")
			return
		if _air_jumps_used < int(stat("air_jumps", 0)):
			buffer.consume("jump", _now)
			_start_jump("air")
			return
	if buffer.peek(_now) == "attack" and _can_slam():
		buffer.consume("attack", _now)
		_start_slam()
		return
	if buffer.peek(_now) == "dash" and bool(stat("air_dash", false)) and not _air_dash_used:
		buffer.consume("dash", _now)
		_start_dash(wish if input.length() > 0.2 else _forward(), true)
		return
	var an: Dictionary = cfg.get("anim", {})
	var hold := float(an.get("jump_start", {}).get("hold", 0.16))
	if view.current == view.resolve("Jump_Start") and state_time < hold:
		return                                     # толчок дотягивает до конца, потом — поза полёта
	view.play("Jump", float(an.get("air", {}).get("blend", 0.12)))


# ---------------------------------------------------------------- прыжок и рывок

## Прыжок: ground — с земли, coyote — в первые доли секунды после схода с края, air — второй прыжок (ветка «Ловкость»).
func _start_jump(kind: String) -> void:
	var jc: Dictionary = cfg.get("jump", {})
	var an: Dictionary = cfg.get("anim", {}).get("jump_start", {})
	var spd := float(jc.get("speed", 7.4)) * float(stat("jump_mul", 1.0))
	if kind == "air":
		spd = float(jc.get("air_speed", 6.6)) * float(stat("jump_mul", 1.0))
		_air_jumps_used += 1
		juice.flip()
	else:
		var jz: Dictionary = cfg.get("juice", {})
		juice.takeoff(float(jz.get("takeoff_crouch", 0.22)), float(jz.get("jump_stretch", 0.14)), float(jz.get("takeoff_time", 0.05)))
	velocity.y = spd
	_jumped = true
	_fall_speed = 0.0
	last_jump = kind
	_in_jump = true
	_set_state(State.AIR)
	view.restart("Jump_Start", float(an.get("blend", 0.04)), float(an.get("speed", 1.5)))
	Audio.play_at("whoosh", global_position, -10.0, randf_range(1.25, 1.4))
	Trace.line("player jump " + kind)


## Рывок (уклон-рывок, GAME_BIBLE §5.2): короткий и резкий, неуязвимость в начале; в воздухе — без падения.
func _start_dash(dir: Vector3, air: bool) -> void:
	_dash_dir = Vector3(dir.x, 0.0, dir.z).normalized()
	if _dash_dir.length() < 0.5:
		_dash_dir = _forward()
	_dash_air = air
	if air:
		_air_dash_used = true
	if lock_target == null:
		facing_yaw = PlayerRules.yaw_of(_dash_dir)
	_release_grab(false)
	_set_state(State.DASH)
	var dc: Dictionary = cfg.get("dash", {})
	var clip := _dodge_clip(_dash_dir)
	var length := view.clip_length(clip)
	view.restart(clip, float(cfg.get("anim", {}).get("dash", {}).get("blend", 0.04)),
		(length / maxf(0.1, float(dc.get("time", 0.35)))) * float(dc.get("clip_rate", 0.75)) if length > 0.0 else 1.0)
	juice.punch(-float(cfg.get("juice", {}).get("dash_stretch", 0.1)))
	if air:
		velocity.y = 0.0
	Trace.line("player dash " + ("air" if air else "ground"))


func _dash(_dt: float) -> void:
	var dc: Dictionary = cfg.get("dash", {})
	var T := float(dc.get("time", 0.35))
	var t := clampf(state_time / T, 0.0, 1.0)
	invulnerable = state_time <= float(dc.get("iframes", 0.2)) + float(stat("dash_iframes_bonus", 0.0))
	var spd := lerpf(float(dc.get("speed", 11.0)), float(dc.get("end_speed", 3.5)), t * t)
	velocity.x = _dash_dir.x * spd
	velocity.z = _dash_dir.z * spd
	if _dash_air:
		velocity.y = 0.0
	if state_time >= T:
		invulnerable = false
		_dash_air = false
		if not is_on_floor():
			_set_state(State.AIR)
		elif buffer.peek(_now) == "attack":
			_set_state(State.MOVE)
			_try_attack()
		else:
			_set_state(State.MOVE)


## Зависание на вершине прыжка (как у Хиро: ~0,2 с почти на месте, CHARACTER_PIPELINE.md §12):
## пока вертикальная скорость мала, тяжесть слабее. Только в прыжке героя, не при падении с края.
func _apex_mul() -> float:
	if state != State.AIR or not _in_jump:
		return 1.0
	var jc: Dictionary = cfg.get("jump", {})
	if absf(velocity.y) < float(jc.get("apex_speed", 1.5)):
		return float(jc.get("apex_gravity_mul", 0.5))
	return 1.0


## Живость тела: наклон в разгоне и беге, пружина сжатия (BodyJuice).
func _juice_tick(dt: float) -> void:
	if juice == null:
		return
	var horiz := Vector2(velocity.x, velocity.z).length()
	var lean := 0.0
	if state == State.MOVE or state == State.AIR:
		lean = clampf(horiz / maxf(0.1, float(cfg.get("sprint_speed", 7.6))), 0.0, 1.0)
	elif state == State.DASH:
		lean = 1.0
	juice.tick(dt, lean)


var _fed_t := 0.0


## Сытость (поел дома): пока не прошла — сердце раз в 15 секунд.
func _fed_tick(dt: float) -> void:
	if Game.fed <= 0.0 or state == State.DEAD:
		return
	Game.fed = maxf(0.0, Game.fed - dt)
	_fed_t += dt
	if _fed_t >= 15.0:
		_fed_t = 0.0
		if hp < max_hp:
			hp += 1
			hp_changed.emit(hp, max_hp)


# ---------------------------------------------------------------- вода (отзыв 27.11: «чтобы можно было плавать»)

const SWIM_IN := 1.2          # глубже — плывём (м от ног до поверхности)
const SWIM_OUT := 0.9         # мельче — снова идём по дну
const SWIM_SINK := 1.05       # тело под водой, голова над ней
var water_y := -INF           # поверхность воды под героем (−INF — воды нет)


## Глубоко — поплыть; у берега — снова встать. Уровень знает, где вода (World.water_at).
func _water_check() -> void:
	var lvl := get_parent()
	water_y = float(lvl.call("water_at", global_position.x, global_position.z)) if lvl != null and lvl.has_method("water_at") else -INF
	if state == State.DEAD:
		return
	var depth := water_y - global_position.y
	if state != State.SWIM and depth > SWIM_IN:
		if state in [State.MOVE, State.AIR, State.ROLL, State.HURT]:
			_set_state(State.SWIM)
			velocity.y = minf(velocity.y, 0.0) * 0.2
			Audio.play_at("splash_2", global_position, -2.0, 0.9)
			Fx.spark(get_parent(), Vector3(global_position.x, water_y, global_position.z), "block")
	elif state == State.SWIM:
		var ground: float = float(lvl.call("ground_y", global_position.x, global_position.z)) if lvl.has_method("ground_y") else -INF
		if water_y == -INF or water_y - ground < SWIM_OUT + 0.05:
			_set_state(State.MOVE)


## Плыть: медленнее, без ударов и переката; тело держится у поверхности, слегка качаясь.
func _swim(dt: float, input: Vector2, wish: Vector3) -> void:
	var sp := 3.0 if not Input.is_action_pressed("sprint") else 4.3
	var want := wish.normalized() * sp if input.length() > 0.1 else Vector3.ZERO
	velocity.x = lerpf(velocity.x, want.x, minf(1.0, 3.5 * dt))
	velocity.z = lerpf(velocity.z, want.z, minf(1.0, 3.5 * dt))
	var target := water_y - SWIM_SINK + sin(_now * 2.2) * 0.05
	velocity.y = clampf((target - global_position.y) * 6.0, -3.0, 3.0)
	if want.length() > 0.1:
		facing_yaw = PlayerRules.turn_toward(facing_yaw, PlayerRules.yaw_of(want), 8.0, dt)
		view.play("Walk", 0.2, 0.8)
	else:
		view.play("Idle", 0.25, 0.7)
	buffer.consume("attack", _now)
	buffer.consume("roll", _now)


## После шага физики: сошёл с края — автопрыжок или падение; приземлился — обратно в ходьбу.
func _after_move() -> void:
	var on_floor := is_on_floor()
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	if state == State.MOVE and not on_floor:
		if PlayerRules.should_auto_jump(_was_on_floor, on_floor, horiz_speed, velocity.y, cfg):
			velocity.y = float(cfg.get("auto_jump_speed", 6.0))
			view.restart("Jump_Start", 0.05)
			Trace.line("player auto_jump")
		_set_state(State.AIR)
	elif state == State.AIR and on_floor:
		_set_state(State.MOVE)
		var land: Dictionary = cfg.get("anim", {}).get("land", {})
		var hard := _fall_speed >= float(cfg.get("jump", {}).get("hard_land_speed", 11.0))
		var jz: Dictionary = cfg.get("juice", {})
		var squash := clampf(_fall_speed / 14.0, 0.25, 1.0) * float(jz.get("land_squash", 0.3))
		# два приземления (CHARACTER_PIPELINE.md §12): на бегу — без заминки, бег продолжается, сжатие мягче;
		# с места или жёсткое — клип приземления и короткий замок
		var running := not hard and horiz_speed >= float(land.get("run_min_speed", 1.5))
		if running:
			_land_lock = 0.0
			squash *= float(jz.get("run_land_mul", 0.55))
			last_land = "run"
		else:
			view.restart("Jump_Land", float(land.get("blend", 0.04)), float(land.get("speed", 1.5)))
			_land_lock = float(land.get("hard_lock", 0.24)) if hard else float(land.get("lock", 0.1))
			last_land = "hard" if hard else "stand"
		juice.punch(squash)
		if hard and camera_rig != null and camera_rig.has_method("add_trauma"):
			camera_rig.call("add_trauma", 0.25)
	if on_floor:
		_floor_at = _now
		_jumped = false
		_in_jump = false
		_air_jumps_used = 0
		_air_dash_used = false
		if state != State.AIR:
			_fall_speed = 0.0
	_was_on_floor = on_floor


func _play_locomotion(speed: float) -> void:
	if _land_lock > 0.0 and view.current == "Jump_Land":
		return
	var lc := PlayerRules.locomotion_clip(speed, cfg)
	if lock_target != null and speed > 0.3 and view.has_clip("Strafe_L"):
		# герой смотрит на цель, а ноги идут боком, вперёд или назад
		var v := Vector3(velocity.x, 0.0, velocity.z).normalized()
		var fw := _forward().dot(v)
		var rt := v.dot(_forward().cross(Vector3.UP))
		var clip := "" if absf(fw) >= absf(rt) else ("Strafe_R" if rt > 0.0 else "Strafe_L")
		if fw < -0.3 and absf(fw) >= absf(rt):
			# назад — бег задом наперёд (отдельного клипа бега назад нет)
			view.play("Jog_Fwd", 0.18, -clampf(speed / 3.5, 0.6, 1.6))
			return
		if clip != "":
			view.play(clip, 0.18, clampf(speed / 3.5, 0.6, 1.6))
			return
	if not view.has_clip(str(lc[0])):
		lc[0] = "Jog_Fwd"
	view.play(str(lc[0]), 0.18, float(lc[1]))


## Упёрся в ящик и давит в его сторону — через 0,25 с ящик сдвигается на клетку.
## Лучом, а не по столкновениям скольжения: прижатый вплотную герой сообщает о них только в первый кадр.
## Ступенька без прыжка (как шаг 0,4 м у Тило в Ghost of a Tale, CHARACTER_PIPELINE.md §12): упёрся на ходу в низкий
## край (бордюр, ступень, порог) — тело поднимается на него. Не на врагов и не на толкаемые ящики.
func _try_step(wish: Vector3, pre_slide: Vector3) -> void:
	var h := float(cfg.get("step_height", 0.38))
	if h <= 0.0 or state != State.MOVE or not is_on_floor() or not is_on_wall() or wish.length() < 0.2:
		return
	var dir := Vector3(wish.x, 0.0, wish.z).normalized()
	if dir.dot(get_wall_normal()) > -0.5:
		return                                         # стена не впереди, а сбоку — просто скользим
	var t := global_transform
	if test_move(t, Vector3.UP * h):
		return                                         # над головой потолок
	var up := t.translated(Vector3.UP * h)
	var fwd := dir * (float(cfg.get("capsule_radius", 0.32)) * 0.6)
	if test_move(up, fwd):
		return                                         # и на высоте ступеньки впереди стена — это не ступень
	var col := KinematicCollision3D.new()
	if not test_move(up.translated(fwd), Vector3.DOWN * (h + 0.05), col):
		return
	if col.get_normal().y < 0.7 or col.get_collider() is CharacterBody3D or col.get_collider() is PushBlock:
		return
	var rise := h - col.get_travel().length()
	if rise < 0.04:
		return
	global_position += Vector3.UP * (rise + 0.01) + fwd * 0.5
	velocity.x = pre_slide.x                           # бег не спотыкается о бордюр: скорость до удара о край
	velocity.z = pre_slide.z
	step_count += 1


func _push_blocks(dt: float, wish: Vector3) -> void:
	var b: PushBlock = null
	var axis := Vector3.ZERO
	if state == State.MOVE and is_on_floor() and wish.length() > 0.2:
		var from := global_position + Vector3.UP * 0.4
		var q := PhysicsRayQueryParameters3D.create(from, from + wish.normalized() * (float(cfg.get("capsule_radius", 0.32)) + 0.18), LAYER_WORLD)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty() and wish.normalized().dot(-(hit["normal"] as Vector3)) > 0.75:
			b = hit["collider"] as PushBlock
			axis = SpellRules.snap_axis(-(hit["normal"] as Vector3))
	if b == null:
		_push_t = 0.0
		return
	# прилипнуть к ящику: не скользить вдоль грани, а плавно встать напротив его середины (как в Зельде)
	var off := b.global_position - global_position
	off.y = 0.0
	var lateral := off - axis * off.dot(axis)
	velocity.x = lateral.x * 6.0
	velocity.z = lateral.z * 6.0
	_push_t += dt
	if _push_t >= 0.25 and not b.busy:
		_push_t = 0.0
		b.try_push(wish)


# ---------------------------------------------------------------- удары

func _attacks() -> Dictionary:
	return ccfg.get("attacks", {})


## Нажата атака (в буфере): контратака после парирования, иначе первый удар связки.
func _try_attack() -> bool:
	if not buffer.consume("attack", _now):
		return false
	if _counter_until >= _now and is_instance_valid(_counter_target) and _counter_target.has_method("is_stunned") \
			and _counter_target.call("is_stunned") and global_position.distance_to(_counter_target.global_position) < 4.0:
		facing_yaw = PlayerRules.yaw_of(_counter_target.global_position - global_position)
		_start_attack("counter")
		_counter_until = -INF
		return true
	_start_attack(CombatRules.next_attack("", 0.0, _attacks(), 99.0))
	return true


func _start_attack(id: String) -> void:
	var atk: Dictionary = _attacks().get(id, {})
	if atk.is_empty():
		return
	attack_id = id
	_atk = atk
	_atk_hit.clear()
	_arc_p = -1.0
	_slash_done = false
	_set_state(State.ATTACK)
	var spd := float(atk.get("clip_speed", 1.0))
	view.play_from(str(atk.get("clip", "Sword_Attack")), float(atk.get("clip_from", 0.0)), spd, 0.05)
	Audio.play_at(str(atk.get("sound", "whoosh")), global_position, -4.0, randf_range(0.95, 1.1))
	Trace.line("player attack " + id)
	combat_event.emit("attack_" + id)


func _attack(dt: float, input: Vector2, wish: Vector3) -> void:
	var ph := CombatRules.phase(state_time, _atk)
	var fwd := _forward()
	var horiz := Vector3(velocity.x, 0.0, velocity.z)
	if ph == "startup":
		_aim(dt)
		var k := 1.0 - state_time / maxf(0.01, float(_atk.get("startup", 0.2)))
		horiz = fwd * float(_atk.get("lunge", 0.0)) * clampf(k + 0.3, 0.0, 1.0)
	else:
		horiz = horiz.move_toward(Vector3.ZERO, float(cfg.get("decel", 20.0)) * dt)
	velocity.x = horiz.x
	velocity.z = horiz.z
	if ph == "active":
		if not _slash_done:
			_slash_done = true
			var tilt := float(_atk.get("slash", 0.0))
			Fx.slash(get_parent(), global_position + Vector3.UP * (1.1 if float(_atk.get("reach", 1.0)) > 0.0 else 1.0),
				facing_yaw, tilt, float(_atk.get("reach", 1.0)) <= 0.01,
				Color(1.0, 0.75, 0.5) if attack_id in ["heavy", "counter"] else Color(1.0, 0.95, 0.78))
		_hit_check()
	# зарядка: держит кнопку с самого нажатия — после удара переходит в зарядку сильного
	var holding := _atk_held >= float(ccfg.get("heavy_hold", 0.32)) and attack_id in ["light1", "light2", "light3"]
	if ph == "recovery" or ph == "done":
		if buffer.peek(_now) == "roll":
			buffer.consume("roll", _now)
			_start_roll(wish if input.length() > 0.2 else fwd)
			return
		if holding and ph != "startup":
			_set_state(State.CHARGE)
			var ch: Dictionary = ccfg.get("charge", {})
			view.play_from(str(ch.get("clip", "Sword_Idle")), float(ch.get("from", 0.0)), 0.0, 0.12)
			Fx.spark(get_parent(), global_position + _forward() * 0.6 + Vector3.UP * 1.3, "tell")
			return
		if CombatRules.can_chain(state_time, _atk) and buffer.peek(_now) == "attack":
			buffer.consume("attack", _now)
			var nxt := CombatRules.next_attack(attack_id, 0.0, _attacks(), 99.0)
			if nxt != "":
				_start_attack(nxt)
				return
		if Input.is_action_pressed("block") and ph == "recovery":
			attack_id = ""
			_set_state(State.BLOCK)
			view.play(str(ccfg.get("block", {}).get("clip", "Spell_Simple_Idle")), 0.08)
			return
	if ph == "done":
		attack_id = ""
		_set_state(State.MOVE)


## В замахе — довернуть к цели: захваченной, иначе к ближайшему врагу впереди (мягкое наведение).
func _aim(dt: float) -> void:
	var t := lock_target
	if t == null and camera_rig != null and is_instance_valid(camera_rig.soft_target) \
			and global_position.distance_to(camera_rig.soft_target.global_position) <= float(ccfg.get("soft_aim_range", 4.5)):
		t = camera_rig.soft_target         # мягкий захват: удар наводится на врага в кадре
	if t == null:
		t = _nearest_hurtable(3.2, 100.0)
	if t != null:
		facing_yaw = PlayerRules.turn_toward(facing_yaw, PlayerRules.yaw_of(t.global_position - global_position), float(ccfg.get("attack_turn_rate", 18.0)), dt)


## Проверка попаданий: дуга клинка (SwordArc — кусок дуги от прошлого кадра до этого, только на активных кадрах),
## у ударов без дуги в данных — прежняя сфера перед героем. Каждый противник получает удар один раз за взмах.
func _hit_check() -> void:
	var center := global_position + _forward() * float(_atk.get("reach", 1.2)) + Vector3.UP * 1.0
	var r := float(_atk.get("radius", 0.9))
	var blades: Array = []
	if SwordArc.has_arc(_atk):
		var p1 := SwordArc.progress(state_time, _atk)
		if p1 < 0.0:
			return
		var p0 := _arc_p if _arc_p >= 0.0 else 0.0
		_arc_p = p1
		blades = SwordArc.blades(_atk["arc"], p0, p1, global_position, facing_yaw)
		arc_checks += 1
	var first := _atk_hit.is_empty()
	var landed := false
	for n in get_tree().get_nodes_in_group("hurtable"):
		var node := n as Node3D
		if node == null or _atk_hit.has(node.get_instance_id()) or not node.has_method("hurtbox"):
			continue
		var hb: Dictionary = node.call("hurtbox")
		var hit_at := center
		if blades.is_empty():
			if not CombatRules.sphere_hits_capsule(center, r, hb["base"], float(hb["height"]), float(hb["radius"])):
				continue
		else:
			var got := false
			for bl in blades:
				if SwordArc.blade_hits_capsule(bl[0], bl[1], float(_atk["arc"].get("blade_r", 0.14)), hb["base"], float(hb["height"]), float(hb["radius"])):
					got = true
					hit_at = (bl[0] as Vector3).lerp(bl[1], 0.75)
					break
			if not got:
				continue
		if not Sight.reaches(global_position + Vector3.UP * 1.0, node, self):
			continue
		_atk_hit[node.get_instance_id()] = true
		var res := str(node.call("take_hit", {
			"source": self, "damage": int(_atk.get("damage", 1)), "poise": float(_atk.get("poise", 1)),
			"knockback": float(_atk.get("knockback", 2.0)), "kind": attack_id, "pos": hit_at,
		}))
		if res != "ignored":
			landed = true
			hits_landed += 1
	if landed:
		_give_mana(float(scfg.get("mana", {}).get("per_hit", 0.5)))
	if landed and first:
		Fx.hitstop(float(_atk.get("hitstop", 0.05)))
		Fx.shake(float(_atk.get("trauma", 0.3)))
		if camera_rig != null and attack_id in ["light3", "heavy", "counter"]:
			camera_rig.fov_punch(5.0 if attack_id != "light3" else 3.0)
		if float(_atk.get("impulse", 0.0)) > 0.0:
			Fx.impulse(center, float(_atk.get("impulse", 0.0)), 8.0)


func _charge(dt: float, input: Vector2, wish: Vector3) -> void:
	_steer(dt, input, wish, 0.4, false)
	if not Input.is_action_pressed("attack"):
		_start_attack("heavy")
	elif buffer.consume("roll", _now):
		_start_roll(wish if input.length() > 0.2 else _forward())


# ---------------------------------------------------------------- удар с неба (Mini Ninjas: jump SLAM)

## Можно ли ударить с неба: в воздухе, выше min_height над землёй (низко — обычное приземление).
func _can_slam() -> bool:
	var sc: Dictionary = ccfg.get("air_slam", {})
	if sc.is_empty() or state != State.AIR:
		return false
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.1, global_position - Vector3.UP * float(sc.get("min_height", 0.7)), LAYER_WORLD, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Зависание на миг (как Хиро: ~0,12 с), потом отвесное падение, на земле — удар по кругу.
func _start_slam() -> void:
	var sc: Dictionary = ccfg.get("air_slam", {})
	_set_state(State.SLAM)
	_slam_phase = "hang"
	attack_id = "air_slam"
	_atk_hit.clear()
	velocity = Vector3(velocity.x * 0.2, float(sc.get("hang_rise", 1.2)), velocity.z * 0.2)
	view.play_from(str(sc.get("clip", "1H_Melee_Attack_Jump_Chop")), float(sc.get("clip_from", 0.0)), float(sc.get("clip_speed", 1.4)), 0.04)
	juice.punch(-0.12)
	Audio.play_at("whoosh", global_position, -3.0, 0.75)
	Trace.line("player air_slam")
	combat_event.emit("attack_air_slam")


func _slam(dt: float) -> void:
	var sc: Dictionary = ccfg.get("air_slam", {})
	match _slam_phase:
		"hang":
			velocity.y = move_toward(velocity.y, 0.0, 14.0 * dt)
			_aim(dt)
			if state_time >= float(sc.get("hang", 0.12)):
				_slam_phase = "dive"
				var t := lock_target if lock_target != null else _nearest_hurtable(float(sc.get("seek", 3.0)), 120.0)
				var h := Vector3.ZERO
				if t != null:
					h = t.global_position - global_position
					h.y = 0.0
					h = h.limit_length(float(sc.get("seek", 3.0))) * 2.5
				velocity = Vector3(h.x, -float(sc.get("dive_speed", 20.0)), h.z)
		"dive":
			velocity.y = -float(sc.get("dive_speed", 20.0))
			if is_on_floor() or state_time > 1.6:
				_slam_land(sc)
		"land":
			velocity.x = move_toward(velocity.x, 0.0, 30.0 * dt)
			velocity.z = move_toward(velocity.z, 0.0, 30.0 * dt)
			if state_time >= float(sc.get("recovery", 0.38)):
				attack_id = ""
				_slam_phase = ""
				_set_state(State.MOVE)


func _slam_land(sc: Dictionary) -> void:
	_slam_phase = "land"
	state_time = 0.0
	slams += 1
	var r := float(sc.get("radius", 2.4))
	var landed := false
	for n in get_tree().get_nodes_in_group("hurtable"):
		var node := n as Node3D
		if node == null or not node.has_method("hurtbox"):
			continue
		var hb: Dictionary = node.call("hurtbox")
		var base: Vector3 = hb["base"]
		if Vector2(base.x - global_position.x, base.z - global_position.z).length() > r + float(hb["radius"]) or absf(base.y - global_position.y) > 1.6:
			continue
		if not Sight.reaches(global_position + Vector3.UP * 0.6, node, self):
			continue
		var res := str(node.call("take_hit", {"source": self, "damage": int(sc.get("damage", 2)), "poise": float(sc.get("poise", 3)),
			"knockback": float(sc.get("knockback", 6.0)), "kind": "air_slam", "pos": base + Vector3.UP * 0.6}))
		if res != "ignored":
			landed = true
			hits_landed += 1
	Fx.dust_ring(get_parent(), global_position + Vector3.UP * 0.05, r)
	Fx.shake(float(sc.get("trauma", 0.55)))
	Fx.impulse(global_position, float(sc.get("impulse", 0.8)), 10.0)
	SwingingChain.blast_at(get_tree(), global_position, r * 1.5, 2.0)
	juice.punch(0.35)
	Audio.play_at("crash", global_position, -2.0, 1.1)
	if landed:
		Fx.hitstop(float(sc.get("hitstop", 0.09)))
	view.restart("Jump_Land", 0.04, 1.4)
	Trace.line("player air_slam land hits=%s" % str(landed))
	combat_event.emit("air_slam")


# ---------------------------------------------------------------- метательные кинжалы и рикошет

## Запас кинжалов пополняется сам; держит кнопку броска — видна линия полёта с отскоками от стен; отпустил — бросок.
## Короткое нажатие — бросок сразу в цель (захват, мягкий захват или по взгляду камеры).
func _update_throw(dt: float) -> void:
	var dc: Dictionary = ccfg.get("daggers", {})
	if dc.is_empty():
		return
	var mx := int(dc.get("max", 5))
	if daggers < mx:
		_dagger_t += dt
		if _dagger_t >= float(dc.get("regen_sec", 3.0)):
			_dagger_t = 0.0
			daggers += 1
	else:
		_dagger_t = 0.0
	var ok_state := state in [State.MOVE, State.AIR, State.BLOCK]
	if talking or not ok_state and state != State.TOSS:
		_throw_hold = 0.0
		_aim_off()
		return
	if Input.is_action_pressed("throw"):
		_throw_hold += dt
		if _throw_hold >= float(dc.get("aim_delay", 0.16)) and ok_state:
			aiming = true
			_draw_aim(dc)
		return
	if _throw_hold > 0.0:
		var was_aiming := aiming
		_throw_hold = 0.0
		_aim_off()
		if ok_state:
			if daggers > 0:
				_start_toss(not was_aiming)
			else:
				Audio.play_at("refusal", global_position, -8.0)


## Направление броска: прицел — по взгляду камеры (по земле); быстрый — в захват, в мягкую цель, иначе по камере.
func _throw_dir(quick: bool) -> Vector3:
	var from := hand_point()
	var t: Node3D = null
	if quick:
		t = lock_target
		if t == null and camera_rig != null and is_instance_valid(camera_rig.soft_target):
			t = camera_rig.soft_target
	if t != null:
		var aim := (t.call("lock_point") as Vector3) if t.has_method("lock_point") else t.global_position + Vector3.UP
		return (aim - from).normalized()
	var y := camera_rig.yaw if camera_rig != null else facing_yaw
	return Vector3(-sin(y), 0.02, -cos(y)).normalized()


func hand_point() -> Vector3:
	return global_position + Vector3.UP * 1.3 + _forward() * 0.35


func _start_toss(quick: bool) -> void:
	_toss_quick = quick
	_toss_done = false
	var d := _throw_dir(quick)
	facing_yaw = PlayerRules.yaw_of(d)
	_set_state(State.TOSS)
	view.play_from("Throw", 0.35, 1.8, 0.04)


func _toss(dt: float) -> void:
	var dc: Dictionary = ccfg.get("daggers", {})
	if is_on_floor():
		velocity.x = move_toward(velocity.x, 0.0, 20.0 * dt)
		velocity.z = move_toward(velocity.z, 0.0, 20.0 * dt)
	if not _toss_done and state_time >= float(dc.get("release", 0.12)):
		_toss_done = true
		var dir := _throw_dir(_toss_quick)
		var dg := Dagger.new()
		get_parent().add_child(dg)
		dg.launch(self, hand_point(), dir * float(dc.get("speed", 24.0)), dc)
		daggers -= 1
		throws += 1
		Audio.play_at("whoosh", global_position, -6.0, 1.6)
		Trace.line("player throw dagger dir %s" % str(dir))
		combat_event.emit("dagger_throw")
	if state_time >= float(dc.get("recovery", 0.3)):
		_set_state(State.MOVE if is_on_floor() else State.AIR)


## Линия полёта кинжала: тот же расчёт отскоков, что у самого кинжала (RicochetRules.trace).
func _draw_aim(dc: Dictionary) -> void:
	var from := hand_point()
	var v := _throw_dir(false) * float(dc.get("speed", 24.0))
	var space := get_world_3d().direct_space_state
	var me := get_rid()
	aim_path = RicochetRules.trace(from, v, dc, func(a: Vector3, b: Vector3) -> Dictionary:
		var q := PhysicsRayQueryParameters3D.create(a, b, LAYER_WORLD | LAYER_ACTORS, [me])
		var h := space.intersect_ray(q)
		if h.is_empty():
			return {}
		return {"position": h["position"], "normal": h["normal"], "stop": not (h["collider"] is StaticBody3D or h["collider"] is CSGShape3D)},
		float(dc.get("aim_time", 0.9)))
	if _aim_line == null:
		_aim_line = MeshInstance3D.new()
		_aim_line.name = "ЛинияБроска"
		_aim_line.top_level = true
		_aim_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_aim_line.mesh = ImmediateMesh.new()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.vertex_color_use_as_albedo = true
		m.no_depth_test = false
		_aim_line.material_override = m
		add_child(_aim_line)
	_aim_line.global_transform = Transform3D.IDENTITY
	_aim_line.visible = true
	var im := _aim_line.mesh as ImmediateMesh
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	var seg_i := 0
	for i in range(aim_path.size() - 1):
		var a: Vector3 = aim_path[i]
		var b: Vector3 = aim_path[i + 1]
		var col := Color(1.0, 0.92, 0.6, 0.85) if i == 0 else Color(1.0, 0.55, 0.25, 0.85)   # после отскока — тёплый цвет
		var dl := a.distance_to(b)
		var k := 0.0
		while k < dl:                                    # пунктир 0,35 / 0,2 м
			var k2 := minf(dl, k + 0.35)
			im.surface_set_color(col)
			im.surface_add_vertex(a.lerp(b, k / dl))
			im.surface_set_color(col)
			im.surface_add_vertex(a.lerp(b, k2 / dl))
			k += 0.55
			seg_i += 1
		if i > 0:                                        # крестик в точке отскока
			for ax in [Vector3(0.18, 0, 0), Vector3(0, 0.18, 0), Vector3(0, 0, 0.18)]:
				im.surface_set_color(Color(1.0, 0.4, 0.2, 1.0))
				im.surface_add_vertex(a - ax)
				im.surface_set_color(Color(1.0, 0.4, 0.2, 1.0))
				im.surface_add_vertex(a + ax)
	if seg_i == 0:
		im.surface_add_vertex(from)
		im.surface_add_vertex(from)
	im.surface_end()


func _aim_off() -> void:
	aiming = false
	if _aim_line != null:
		_aim_line.visible = false


# ---------------------------------------------------------------- щит и парирование

func _block(dt: float, input: Vector2, wish: Vector3) -> void:
	var blk: Dictionary = ccfg.get("block", {})
	_steer(dt, input, wish, float(blk.get("speed_mul", 0.45)), false)
	view.play(str(blk.get("clip", "Spell_Simple_Idle")), 0.08)
	if not Input.is_action_pressed("block"):
		_set_state(State.MOVE)
		return
	if buffer.consume("roll", _now):
		_start_roll(wish if input.length() > 0.2 else _forward())
	elif buffer.consume("dash", _now):
		_start_dash(wish if input.length() > 0.2 else _forward(), false)    # рывок прямо из-за щита
	elif _try_spell():
		return
	elif _counter_until >= _now and buffer.peek(_now) == "attack":
		_set_state(State.MOVE)
		_try_attack()


func _parry(dt: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 20.0 * dt)
	velocity.z = move_toward(velocity.z, 0.0, 20.0 * dt)
	if buffer.peek(_now) == "attack" and state_time > 0.05:
		_set_state(State.MOVE)
		_try_attack()
		return
	if state_time >= 0.3:
		_set_state(State.BLOCK if Input.is_action_pressed("block") else State.MOVE)


## Удар по герою. hit: {source, damage, knockback, kind ("melee"/"arrow"), pos}.
## Ответ: "dodged" (перекат), "ignored" (неуязвим после попадания, мёртв), "parry", "block", "hit".
func receive_hit(hit: Dictionary) -> String:
	if state == State.DEAD or state == State.RIDE or _now < _hurt_until:
		return "ignored"
	if invulnerable:
		last_defense = "dodged"
		return "dodged"
	if ward_left > 0 and _now < ward_until:
		# оберег поглощает удар целиком
		ward_left = int(SpellRules.absorb(ward_left)["left"])
		last_defense = "ward"
		Fx.hitstop(0.04)
		Fx.shake(0.25)
		Fx.spark(get_parent(), hit.get("pos", global_position + Vector3.UP * 1.2), "parry")
		Audio.play_at("ward", global_position, -2.0, randf_range(0.95, 1.05))
		if ward_left == 0:
			ward_until = -INF
		Trace.line("player ward absorb, left %d" % ward_left)
		combat_event.emit("ward")
		return "ward"
	var src := hit.get("source") as Node3D
	var src_pos: Vector3 = src.global_position if is_instance_valid(src) else hit.get("pos", global_position)
	var blk: Dictionary = ccfg.get("block", {})
	var guarding := state in [State.BLOCK, State.PARRY]
	var arc := CombatRules.in_guard_arc(global_position, _forward(), src_pos, float(blk.get("guard_deg", 120.0)))
	var res := CombatRules.defend(_now, guarding, _guard_at, _prev_guard_at, arc, blk)
	res = CombatRules.limit_defense(res, hit)
	last_defense = res
	var hit_pos: Vector3 = hit.get("pos", global_position + Vector3.UP)
	match res:
		"parry":
			_set_state(State.PARRY)
			view.restart(str(blk.get("parry_clip", "Spell_Simple_Shoot")), 0.04, float(blk.get("parry_speed", 1.6)))
			parry_flash = 1.0
			if str(hit.get("kind", "melee")) == "melee" and is_instance_valid(src):
				_counter_target = src
				_counter_until = _now + 1.3
			Fx.impact(float(blk.get("parry_hitstop", 0.12)), float(blk.get("parry_slowmo", 0.35)), float(blk.get("parry_slowmo_sec", 0.5)))
			Fx.shake(float(blk.get("parry_trauma", 0.45)))
			Fx.impulse(hit_pos, float(blk.get("parry_impulse", 0.0)), 8.0)
			if camera_rig != null:
				camera_rig.fov_punch(6.0)
			view.flash(Color(0.6, 0.85, 1.0), 0.2)
			Fx.spark(get_parent(), hit_pos, "parry")
			Audio.play_at("break_metal", global_position, -2.0, randf_range(1.05, 1.2))
		"block":
			var push := CombatRules.knockback(src_pos, global_position, float(blk.get("block_push", 2.5)))
			velocity.x = push.x
			velocity.z = push.z
			Fx.hitstop(float(blk.get("block_hitstop", 0.04)))
			Fx.shake(0.2)
			Fx.spark(get_parent(), hit_pos, "block")
			Audio.play_at("hit_wall", global_position, -3.0, randf_range(0.9, 1.05))
		_:
			hp = maxi(0, hp - int(hit.get("damage", 1)))
			hp_changed.emit(hp, max_hp)
			_knock = CombatRules.knockback(src_pos, global_position, float(hit.get("knockback", 3.0)))
			_hurt_until = _now + float(ccfg.get("hurt_iframes", 0.6))
			_release_grab(false)
			Fx.hitstop(0.09)
			Fx.shake(0.65)
			view.flash(Color(1.0, 0.25, 0.2), 0.25)
			Fx.spark(get_parent(), hit_pos, "blood")
			Audio.play_at("hit_physical", global_position, 1.0, randf_range(0.8, 0.92))
			if hp <= 0:
				_die()
			else:
				_set_state(State.HURT)
				view.restart("Hit_Chest", 0.04, 1.0)
	var ang := rad_to_deg(_forward().angle_to(Vector3(src_pos.x - global_position.x, 0, src_pos.z - global_position.z).normalized()))
	last_hit_info = "%s от %s, %.0f° от взгляда, щит=%s, нажат за %.2f с до удара (прошлое нажатие %.2f с назад)" % [res,
		str(src.name) if is_instance_valid(src) else "?", ang, str(guarding), _now - _guard_at if _guard_at > -INF else -1.0,
		_guard_at - _prev_guard_at if _prev_guard_at > -INF and _guard_at > -INF else -1.0]
	Trace.line("player defend " + last_hit_info)
	combat_event.emit(res)
	return res


func _hurt(dt: float) -> void:
	_knock = _knock.move_toward(Vector3.ZERO, 14.0 * dt)
	velocity.x = _knock.x
	velocity.z = _knock.z
	if state_time >= float(ccfg.get("hit_stun", 0.35)):
		_set_state(State.MOVE)


func _die() -> void:
	_set_state(State.DEAD)
	_set_lock(null)
	view.hold_end("Death01", 0.1, 1.2)
	var dc := DeathSoundRules.cfg()                  # свой синтез «смерть героя» (tools/gen_death_sfx.py); нет файла — прежний
	var dev := DeathSoundRules.event("hero", dc)
	Audio.play_at(dev if not SfxBank.variants(dev).is_empty() else "death", global_position + Vector3.UP, float(dc.get("hero_volume_db", 0.0)))
	Trace.line("player died")
	died.emit()


func _dead(dt: float) -> void:
	_knock = _knock.move_toward(Vector3.ZERO, 10.0 * dt)
	velocity.x = _knock.x
	velocity.z = _knock.z


## Возрождение у точки (уровень решает, где).
func respawn(pos: Vector3, yaw: float) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	facing_yaw = yaw
	rotation.y = yaw
	hp = max_hp
	hp_changed.emit(hp, max_hp)
	_hurt_until = _now + 1.0
	mana = max_mana
	mana_changed.emit(mana, max_mana)
	ward_left = 0
	daggers = int(ccfg.get("daggers", {}).get("max", 0))
	_aim_off()
	buffer.clear()
	_set_state(State.MOVE)
	view.play("Idle", 0.0)
	reset_physics_interpolation()
	if camera_rig != null:
		camera_rig.yaw = yaw
		camera_rig.snap()


# ---------------------------------------------------------------- магия

func _update_magic(dt: float) -> void:
	_since_cast += dt
	var before := mana
	mana = SpellRules.regen(mana, dt, _since_cast, scfg.get("mana", {}))
	if absf(before - mana) > 0.0001:
		mana_changed.emit(mana, max_mana)
	if ward_mesh != null:
		ward_mesh.visible = ward_left > 0 and _now < ward_until
		if ward_left > 0 and _now >= ward_until:
			ward_left = 0


func _give_mana(n: float) -> void:
	mana = minf(max_mana, mana + n)
	mana_changed.emit(mana, max_mana)


## Нажата клавиша заклинания (1–4) и хватает маны — начать. Не хватает — сухой звук и вспышка слота.
## Зелье (Q): лечит, но пока пьёшь — стоишь (уязвим). Нет зелий или здоровье полное — отказ.
const POTION := {"cast": 0.55, "recover": 0.35, "clip": "Use_Item", "clip_speed": 1.2, "cost": 0, "heal": 6}


func _try_potion() -> bool:
	if not buffer.consume("potion", _now):
		return false
	if Game.item_count("potion") <= 0 or hp >= max_hp:
		Audio.play_at("refusal", global_position, -6.0)
		Game.toast.emit("Нет зелий" if Game.item_count("potion") <= 0 else "Здоровье и так полное")
		return false
	_start_cast("potion", POTION)
	return true


func _try_spell() -> bool:
	if _try_potion():
		return true
	for i in range(1, 6):
		if not buffer.consume("spell_%d" % i, _now):
			continue
		for id in scfg.get("spells", {}).keys():
			var sp: Dictionary = scfg["spells"][id]
			if int(sp.get("key", 0)) != i:
				continue
			if not Game.knows(id) or (id == "golem" and not Game.trial.is_empty()):
				spell_denied.emit(id)
				return false
			if not SpellRules.can_cast(mana, float(sp.get("cost", 1))):
				spell_denied.emit(id)
				Audio.play_at("refusal", global_position, -6.0)
				return false
			if id == "ward" and ward_left > 0 and _now < ward_until:
				spell_denied.emit(id)
				return false
			_start_cast(id, sp)
			return true
	return false


func _start_cast(id: String, sp: Dictionary) -> void:
	spell_id = id
	mana -= float(sp.get("cost", 1))
	mana_changed.emit(mana, max_mana)
	_since_cast = 0.0
	_cast_fired = false
	_release_grab(false)
	# смотреть туда, куда целится камера; с захватом — на цель
	if lock_target != null:
		facing_yaw = PlayerRules.yaw_of(lock_target.global_position - global_position)
	elif camera_rig != null:
		facing_yaw = camera_rig.yaw
	_cast_dir = _forward()
	_set_state(State.CAST)
	view.play_from(str(sp.get("clip", "Spellcast_Shoot")), float(sp.get("clip_from", 0.0)), float(sp.get("clip_speed", 1.0)), 0.06)
	if id != "potion":
		Audio.play_at("conjure", global_position, -8.0, 1.1)
	Trace.line("player cast " + id)
	combat_event.emit("cast_" + id)


func _cast(dt: float) -> void:
	var sp: Dictionary = POTION if spell_id == "potion" else scfg.get("spells", {}).get(spell_id, {})
	var slow := 8.0 if spell_id in ["ward", "heal", "potion"] else 16.0
	var v := Vector3(velocity.x, 0.0, velocity.z).move_toward(Vector3.ZERO, slow * dt)
	velocity.x = v.x
	velocity.z = v.z
	if not _cast_fired and state_time >= float(sp.get("cast", 0.3)):
		_cast_fired = true
		_release_spell(sp)
	if _cast_fired and buffer.peek(_now) == "roll":
		buffer.consume("roll", _now)
		var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		var cam_yaw := camera_rig.yaw if camera_rig != null else 0.0
		_start_roll(PlayerRules.cam_relative(input, cam_yaw) if input.length() > 0.2 else _forward())
		return
	if state_time >= float(sp.get("cast", 0.3)) + float(sp.get("recover", 0.2)):
		_set_state(State.MOVE)


func _release_spell(sp: Dictionary) -> void:
	match spell_id:
		"fire":
			var f := Fireball.new()
			get_parent().add_child(f)
			var from := global_position + Vector3.UP * 1.25 + _cast_dir * 0.7
			# герой вплотную к стене: рука не должна «просунуть» огонь сквозь неё
			var chest_at := global_position + Vector3.UP * 1.25
			var q := PhysicsRayQueryParameters3D.create(chest_at, from + _cast_dir * 0.2, LAYER_WORLD)
			var wall := get_world_3d().direct_space_state.intersect_ray(q)
			if not wall.is_empty():
				from = (wall["position"] as Vector3) - _cast_dir * 0.15
			f.launch(self, from, _fire_dir(from, sp), sp)
		"wind":
			WindGust.cast(self, global_position, _cast_dir, sp)
			Fx.shake(0.15)
		"ward":
			ward_left = int(sp.get("charges", 3))
			ward_until = _now + float(sp.get("duration", 7.0))
			Audio.play_at("ward", global_position, -1.0)
			Fx.spark(get_parent(), global_position + Vector3.UP, "parry")
		"golem":
			_summon_golem(sp)
		"potion":
			if Game.use_item("potion"):
				hp = mini(max_hp, hp + int(sp.get("heal", 6)))
				hp_changed.emit(hp, max_hp)
				Fx.heal_burst(get_parent(), global_position + Vector3.UP * 0.9)
				Audio.play_at("heal", global_position, -2.0, 1.15)
		"heal":
			var was := hp
			hp = SpellRules.heal(hp, max_hp, int(sp.get("amount", 3)))
			hp_changed.emit(hp, max_hp)
			Fx.heal_burst(get_parent(), global_position + Vector3.UP * 0.9)
			Audio.play_at("heal", global_position, -2.0)
			Trace.line("player heal %d -> %d" % [was, hp])


var golem: Golem


## Каменный голем: встаёт из земли перед героем; если уже стоит — время заново.
func _summon_golem(sp: Dictionary) -> void:
	if golem != null and is_instance_valid(golem):
		golem.refresh()
		return
	golem = Golem.new()
	get_parent().add_child(golem)
	golem.setup(self, sp)
	var at := global_position + _forward() * 2.2
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.0, at + Vector3.UP * 1.0, LAYER_WORLD)
	var wall := get_world_3d().direct_space_state.intersect_ray(q)
	if not wall.is_empty():
		at = global_position + _forward() * 0.6
	golem.appear(at + Vector3.UP * 0.2, facing_yaw)
	Trace.line("player golem")


## Куда летит огонь: в захваченную цель, иначе в ближайшего к прицелу врага или незажжённый факел, иначе прямо.
func _fire_dir(from: Vector3, sp: Dictionary) -> Vector3:
	if lock_target != null:
		return (lock_point(lock_target) - from).normalized()
	var pts: Array = []
	for n in get_tree().get_nodes_in_group("hurtable"):
		var node := n as Node3D
		if node == null or not node.has_method("hurtbox") or (node.has_method("is_dead") and node.call("is_dead")):
			continue
		var hb: Dictionary = node.call("hurtbox")
		pts.append(hb["base"] + Vector3.UP * float(hb["height"]) * 0.6)
	for n in get_tree().get_nodes_in_group("flammable"):
		var t := n as Torch
		if t != null and not t.lit:
			pts.append(t.global_position + Vector3.UP * 1.3)
	var i := SpellRules.best_aim(from, _cast_dir, pts, float(sp.get("aim_range", 14.0)), float(sp.get("aim_assist", 10.0)))
	return (pts[i] - from).normalized() if i >= 0 else _cast_dir


## Потянуться к предмету: лицом к нему, короткое движение, посередине — само действие.
func _start_use(it: Interactable) -> void:
	var to := it.global_position - global_position
	to.y = 0.0
	if to.length() > 0.05:
		facing_yaw = PlayerRules.yaw_of(to)
	if it.use_time <= 0.0:
		it.interact(self)
		return
	_use_target = it
	_use_fired = false
	_set_state(State.USE)
	view.play_from("Interact", 0.1, 1.5, 0.08)


func _use(dt: float) -> void:
	var v := Vector3(velocity.x, 0.0, velocity.z).move_toward(Vector3.ZERO, 30.0 * dt)
	velocity.x = v.x
	velocity.z = v.z
	var total := _use_target.use_time if is_instance_valid(_use_target) else 0.0
	if not _use_fired and state_time >= total * 0.5:
		_use_fired = true
		if is_instance_valid(_use_target) and _use_target.can_interact(self):
			_use_target.interact(self)
	if state_time >= total:
		_set_state(State.MOVE)


## Ближайший предмет, с которым можно взаимодействовать (E): впереди и рядом.
func _update_interact() -> void:
	if talking:
		nearest = null
		return
	var best: Interactable = null
	var best_d := INF
	for n in get_tree().get_nodes_in_group("interactable"):
		var it := n as Interactable
		if it == null or not it.can_interact(self):
			continue
		var to := it.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d > it.reach or (d > 0.6 and _forward().angle_to(to.normalized()) > deg_to_rad(75.0)):
			continue
		if d < best_d:
			best_d = d
			best = it
	nearest = best


func heal(n: int) -> void:
	hp = mini(max_hp, hp + n)
	hp_changed.emit(hp, max_hp)


# ---------------------------------------------------------------- захват и бросок

func _try_grab() -> void:
	var g: Dictionary = ccfg.get("grab", {})
	var best: Node3D = null
	var best_d := INF
	for n in get_tree().get_nodes_in_group("hurtable"):
		var node := n as Node3D
		if node == null or not node.has_method("can_be_grabbed") or not node.call("can_be_grabbed"):
			continue
		var to := node.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d > float(g.get("range", 1.8)) or d < 0.01:
			continue
		if _forward().angle_to(to.normalized()) > deg_to_rad(float(g.get("cone_deg", 70.0))) * 0.5:
			continue
		if d < best_d:
			best_d = d
			best = node
	if best == null:
		return
	grabbed = best
	grabbed.call("on_grabbed", self)
	_set_state(State.GRAB)
	view.play_from(str(g.get("hold_clip", "Push")), float(g.get("hold_from", 0.0)), 0.0, 0.1)
	Audio.play_at("push", global_position, -4.0)
	Trace.line("player grab " + str(best.name))
	combat_event.emit("grab")


## Где держать пойманного: перед грудью.
func hold_point() -> Vector3:
	return global_position + _forward() * 0.85 + Vector3.UP * 1.0


func _grab(dt: float, input: Vector2, wish: Vector3) -> void:
	var g: Dictionary = ccfg.get("grab", {})
	if not is_instance_valid(grabbed):
		_set_state(State.MOVE)
		return
	_steer(dt, input, wish, float(g.get("carry_speed_mul", 0.55)), false)
	if buffer.consume("grab", _now) or buffer.consume("attack", _now):
		_set_state(State.THROW)
		view.play_from(str(g.get("throw_clip", "Punch_Cross")), float(g.get("throw_from", 0.05)), 1.4, 0.04)
		return
	if state_time >= float(g.get("hold_max", 3.0)):
		_release_grab(true)
		_set_state(State.MOVE)


func _throw(_dt: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	if state_time >= 0.12 and is_instance_valid(grabbed):
		var g: Dictionary = ccfg.get("grab", {})
		var v := _forward() * float(g.get("throw_speed", 9.0)) + Vector3.UP * float(g.get("throw_up", 3.5))
		grabbed.call("on_thrown", self, v, int(g.get("throw_damage", 2)))
		Audio.play_at("whoosh", global_position, -2.0, 0.8)
		Trace.line("player throw " + str(grabbed.name))
		combat_event.emit("throw")
		grabbed = null
	if state_time >= 0.4:
		_set_state(State.MOVE)


## Отпустить пойманного (break_free — он вырвался сам).
func _release_grab(break_free: bool) -> void:
	if is_instance_valid(grabbed):
		grabbed.call("on_released", break_free)
	grabbed = null


# ---------------------------------------------------------------- езда верхом (этап 5)

var mount: Node3D            # лошадь, на которой сидит герой (null — пешком)


## Сесть на лошадь: дальше положение и поворот героя задаёт она.
func start_ride(m: Node3D) -> void:
	mount = m
	velocity = Vector3.ZERO
	_set_state(State.RIDE)
	if view != null:
		view.play("Sit_Chair_Idle" if view.has_clip("Sit_Chair_Idle") else "Idle", 0.2)


## Слезть: встать в точку at лицом по yaw. Нажатие E, которым слезли, не считается новым нажатием.
func end_ride(at: Vector3, yaw: float) -> void:
	mount = null
	global_position = at
	velocity = Vector3.ZERO
	facing_yaw = yaw
	rotation.y = yaw
	_was_pressed["interact"] = true
	_set_state(State.MOVE)
	if view != null:
		view.play("Idle", 0.2)


# ---------------------------------------------------------------- общее

func _set_state(s: State) -> void:
	if s == state and s != State.ROLL and s != State.ATTACK and s != State.AIR:
		return
	if state == State.ROLL or state == State.DASH:
		invulnerable = false
	state = s
	state_time = 0.0
	state_changed.emit(STATE_NAMES[s])


func _forward() -> Vector3:
	return Vector3(-sin(facing_yaw), 0.0, -cos(facing_yaw))


func _nearest_hurtable(max_d: float, cone_deg: float) -> Node3D:
	var best: Node3D = null
	var best_d := INF
	for n in get_tree().get_nodes_in_group("hurtable"):
		var node := n as Node3D
		if node == null or (node.has_method("is_dead") and node.call("is_dead")):
			continue
		var to := node.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d > max_d or d < 0.01:
			continue
		if _forward().angle_to(to.normalized()) > deg_to_rad(cone_deg) * 0.5:
			continue
		if d < best_d:
			best_d = d
			best = node
	return best


# ---------------------------------------------------------------- захват цели

func _toggle_lock() -> void:
	if lock_target != null:
		_set_lock(null)
		return
	var cands := _candidates()
	var cam := camera_rig.camera if camera_rig != null else null
	var cam_pos := cam.global_position if cam != null else global_position + Vector3(0, 2, 4)
	var cam_fwd := -cam.global_transform.basis.z if cam != null else _forward()
	var i := LockRules.pick(cam_pos, cam_fwd, global_position, cands, cfg.get("lock", {}))
	if i >= 0:
		_set_lock(cands[i]["node"])
	elif camera_rig != null:
		camera_rig.recenter(facing_yaw)   # некого брать — камера встаёт за спину


func switch_lock(side: int) -> void:
	if lock_target == null:
		return
	var cands := _candidates()
	var i := LockRules.switch_to(global_position, lock_target.global_position, cands, side, cfg.get("lock", {}))
	if i >= 0:
		_set_lock(cands[i]["node"])


func _set_lock(t: Node3D) -> void:
	if t == lock_target:
		return
	lock_target = t
	_unseen = 0.0
	lock_changed.emit(t)
	Trace.line("player lock " + (str(t.name) if t != null else "off"))


func _update_lock(dt: float) -> void:
	if lock_target == null:
		return
	if not is_instance_valid(lock_target) or not lock_target.is_inside_tree() or not lock_target.is_in_group("lock_target"):
		_set_lock(null)
		return
	_unseen = 0.0 if _visible(lock_point(lock_target)) else _unseen + dt
	if LockRules.should_break(global_position, lock_target.global_position, _unseen, cfg.get("lock", {})):
		_set_lock(null)


var _away := 0.0


## Убегаем от захваченной цели — отпускаем её, камера разворачивается за спину.
func _flee_check(dt: float, wish: Vector3, input: Vector2) -> void:
	if lock_target == null or state != State.MOVE:
		_away = 0.0
		return
	var to := lock_target.global_position - global_position
	_away = _away + dt if LockRules.is_away(to, wish) else 0.0
	if LockRules.should_flee(_away, Input.is_action_pressed("sprint"), Vector2(to.x, to.z).length(), cfg.get("lock", {})):
		_away = 0.0
		_set_lock(null)
		if camera_rig != null:
			camera_rig.swing_behind(PlayerRules.yaw_of(wish), input)


## Замедлить на sec секунд (чернила, ледяной заряд): скорость ×mul. Сильнее и дольше — побеждает.
## Вытягивание здоровья (каст вампиризма, COMBAT_AND_AI.md §5.4): без оглушения и отброса — герой может бежать
## и бросать кинжалы, но каждую тику теряет n. Щит и перекат не спасают — спасает только сорвать каст.
func drain(n: int, by: Node3D = null) -> void:
	if state == State.DEAD or n <= 0:
		return
	hp = maxi(0, hp - n)
	hp_changed.emit(hp, max_hp)
	view.flash(Color(0.9, 0.1, 0.2), 0.2)
	Fx.spark(get_parent(), global_position + Vector3.UP * 1.2, "blood")
	Audio.play_at("hit_water", global_position, -6.0, 0.6)
	combat_event.emit("drained")
	Trace.line("player drained %d by %s" % [n, str(by.name) if is_instance_valid(by) else "?"])
	if hp <= 0:
		_die()


func slow(mul: float, sec: float) -> void:
	if _now >= _slow_until or mul < _slow_mul:
		_slow_mul = mul
	if _now + sec > _slow_until and _now >= _slow_until:
		view.flash(Color(0.4, 0.6, 1.0), 0.25)
	_slow_until = maxf(_slow_until, _now + sec)


func _candidates() -> Array:
	var out: Array = []
	for n in get_tree().get_nodes_in_group("lock_target"):
		var node := n as Node3D
		if node == null or not node.is_inside_tree():
			continue
		var p := lock_point(node)
		out.append({"id": str(node.name), "pos": p, "visible": _visible(p), "node": node})
	return out


static func lock_point(n: Node3D) -> Vector3:
	if n.has_method("lock_point"):
		return n.call("lock_point")
	return n.global_position + Vector3.UP * 1.2


## Видна ли точка с уровня глаз героя (стены и рельеф мешают).
func _visible(p: Vector3) -> bool:
	var from := global_position + Vector3.UP * 1.5
	var q := PhysicsRayQueryParameters3D.create(from, p, LAYER_WORLD)
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Состояние для сценариев и журнала.
func debug_state() -> Dictionary:
	return {
		"state": STATE_NAMES[state],
		"pos": [snappedf(global_position.x, 0.01), snappedf(global_position.y, 0.01), snappedf(global_position.z, 0.01)],
		"speed": snappedf(Vector2(velocity.x, velocity.z).length(), 0.01),
		"vy": snappedf(velocity.y, 0.01),
		"on_floor": is_on_floor(),
		"locked": lock_target != null,
		"lock": str(lock_target.name) if lock_target != null else "",
		"invulnerable": invulnerable,
		"clip": view.current if view != null else "",
		"yaw": snappedf(rad_to_deg(facing_yaw), 0.1),
		"pelvis_h": snappedf(_bone_height("pelvis"), 0.01),
		"head_h": snappedf(_bone_height("head"), 0.01),
		"low_h": snappedf(_lowest_bone_height(), 0.01),
		"hp": hp,
		"attack": attack_id,
		"defense": last_defense,
		"hit_info": last_hit_info,
		"hits": hits_landed,
		"grabbed": str(grabbed.name) if is_instance_valid(grabbed) else "",
		"counter_ready": _counter_until >= _now,
		"mana": snappedf(mana, 0.1),
		"spell": spell_id if state == State.CAST else "",
		"ward": ward_left if _now < ward_until else 0,
		"prompt": nearest.prompt if nearest != null else "",
		"keys": Game.item_count("key"),
		"jump": last_jump,
		"land": last_land,
		"steps": step_count,
		"air_jumps": _air_jumps_used,
		"squash": juice.state()["squash"] if juice != null else 0.0,
		"flip": juice.flipping() if juice != null else false,
		"daggers": daggers,
		"aiming": aiming,
		"aim_bounces": maxi(0, aim_path.size() - 2),
		"throws": throws,
		"ricochet_hits": ricochet_hits,
		"slams": slams,
		"arc_checks": arc_checks,
		"cam_dist": snappedf(camera_rig._dist, 0.01) if camera_rig != null else 0.0,
		"cam_fov": snappedf(camera_rig.camera.fov, 0.1) if camera_rig != null and camera_rig.camera != null else 0.0,
		"cam_threat": snappedf(float(camera_rig.last_want.get("threat", 0.0)), 0.01) if camera_rig != null else 0.0,
		"cam_boss": camera_rig._boss_near if camera_rig != null else false,
		"soft": str(camera_rig.last_want.get("soft", "")) if camera_rig != null else "",
		"cam_kick": snappedf(camera_rig._kick.length(), 0.001) if camera_rig != null else 0.0,
	}


## Высота кости над подошвой героя (для проверки, что тело не уходит в землю).
func _bone_height(bone: String) -> float:
	if view == null or view.skeleton == null:
		return 0.0
	var i := view.skeleton.find_bone(bone)
	if i < 0 and bone == "pelvis":
		i = view.skeleton.find_bone("hips")
	if i < 0:
		return 0.0
	return (view.skeleton.global_transform * view.skeleton.get_bone_global_pose(i)).origin.y - global_position.y


func _lowest_bone_height() -> float:
	if view == null or view.skeleton == null:
		return 0.0
	var lo := INF
	var sk := view.skeleton
	for i in sk.get_bone_count():
		var nm := sk.get_bone_name(i)
		if nm.begins_with("weapon") or nm.begins_with("handslot") or "IK" in nm or "control" in nm or nm == "root":
			continue
		lo = minf(lo, (sk.global_transform * sk.get_bone_global_pose(i)).origin.y - global_position.y)
	return lo

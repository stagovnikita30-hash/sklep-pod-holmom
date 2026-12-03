class_name Companion
extends CharacterBody3D
## Спутник героя (data/companions.json): наёмник из гильдии или рыцарь барона. Пока стоит флаг with_<id>, идёт за героем
## по всем уровням (Level.add_player ставит его рядом), сам бьёт врагов, что заметили героя. Враги спутника не трогают —
## бой про героя, спутник помогает. Говорит короткими репликами по поводам (голос — как у разговоров, VoiceLines).

const DATA := "res://data/companions.json"
const SPEED := 5.6
const SEEK_RADIUS := 12.0
const HIT_RANGE := 1.9
const BARK_GAP := 7.0

var id := ""
var cfg := {}
var hero: Player
var view: ActorView
var target: Enemy
var _cd := 0.5
var _atk := -1.0
var _hit_done := false
var _yaw := 0.0
var _bark_cd := 0.0
var _calm := 99.0          # сколько секунд не было боя
var _low_cd := 0.0
var _stuck := 0.0
var _voice: AudioStreamPlayer


static func data() -> Dictionary:
	return Content.load_json(DATA)


static func active_ids() -> Array:
	var out: Array = []
	for cid in data():
		if not str(cid).begins_with("_") and Game.has_flag("with_" + str(cid)):
			out.append(str(cid))
	return out


## Поставить на уровень всех спутников героя (рядом с ним). event — с какой реплики начать ("" — молча).
static func spawn_all(lvl: Level, event: String = "") -> void:
	if lvl.player == null or not Game.trial.is_empty():
		return
	for cid in active_ids():
		spawn_one(lvl, cid, event)


static func spawn_one(lvl: Level, cid: String, event: String = "") -> Companion:
	var c := Companion.new()
	lvl.add_child(c)
	c.setup(lvl.player, cid)
	var side := float(c.cfg.get("side", 1))
	var p := lvl.player
	var at := p.global_position + Vector3(cos(p.facing_yaw), 0, -sin(p.facing_yaw)) * 1.6 * side \
		+ Vector3(sin(p.facing_yaw), 0, cos(p.facing_yaw)) * 1.2
	c.global_position = at + Vector3.UP * 0.2
	c._yaw = p.facing_yaw
	c.rotation.y = c._yaw
	c.reset_physics_interpolation()
	if event != "":
		c.get_tree().create_timer(1.2, false).timeout.connect(func() -> void:
			if is_instance_valid(c):
				c.bark(event))
	return c


func setup(p: Player, cid: String) -> Companion:
	hero = p
	id = cid
	cfg = data().get(cid, {})
	name = str(cfg.get("name", cid))
	collision_layer = 0                       # не толкается с героем и врагами, плиты и ловушки его не замечают
	collision_mask = Player.LAYER_WORLD
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	col.shape = cap
	col.position.y = 0.9
	add_child(col)
	view = ActorView.new()
	add_child(view)
	var look := Enemy.look_of(cfg) if str(cfg.get("look", "")) != "" else {}
	view.setup(str(look.get("base", cfg.get("model", ""))), float(cfg.get("height", 2.0)), 180.0)
	if not look.is_empty():
		view.apply_look(look)
	elif view.scene_mode:
		view.show_items(cfg.get("items", []))
		view.set_proportions(ActorView.body_scales(str(cfg.get("body", ActorView.default_npc_body()))))
	view.play("Idle", 0.0)
	_voice = AudioStreamPlayer.new()
	_voice.bus = "Dialogue" if AudioServer.get_bus_index("Dialogue") >= 0 else "Master"
	add_child(_voice)
	add_to_group("ally")
	add_to_group("companion")
	return self


## Короткая реплика по поводу: голос (если записан) и подпись внизу экрана.
func bark(event: String, force: bool = false) -> void:
	if _bark_cd > 0.0 and not force:
		return
	var lines: Array = cfg.get("barks", {}).get(event, [])
	if lines.is_empty():
		return
	var text := str(lines[randi() % lines.size()])
	_bark_cd = BARK_GAP
	var lvl := get_parent() as Level
	if lvl == null or lvl.hud == null or (lvl.dialogue != null and lvl.dialogue.talking):
		return
	var dur := VoiceLines.say(self, name, text, _voice)
	lvl.hud.subtitle(name + ": " + text, maxf(2.2, dur + 0.4))


func _physics_process(dt: float) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	_bark_cd = maxf(0.0, _bark_cd - dt)
	_low_cd = maxf(0.0, _low_cd - dt)
	if not is_on_floor():
		velocity.y -= 24.0 * dt
	else:
		velocity.y = -0.5
	_cd = maxf(0.0, _cd - dt)
	if hero.hp <= 2 and hero.hp > 0 and _low_cd <= 0.0:
		_low_cd = 30.0
		bark("low", true)
	if _atk >= 0.0:
		_attack(dt)
		move_and_slide()
		return
	_pick_target()
	var want := Vector3.ZERO
	if target != null:
		if _calm > 10.0:
			bark("fight")
		_calm = 0.0
		var to := target.global_position - global_position
		to.y = 0.0
		if to.length() <= HIT_RANGE and _cd <= 0.0:
			_start_attack()
		elif to.length() > HIT_RANGE * 0.8:
			want = to.normalized() * SPEED
		_face(to, dt)
	else:
		_calm += dt
		# рядом с героем: чуть позади и сбоку (у каждого спутника своя сторона)
		var side := float(cfg.get("side", 1))
		var spot := hero.global_position + Vector3(sin(hero.facing_yaw), 0, cos(hero.facing_yaw)) * 1.8 \
			+ Vector3(cos(hero.facing_yaw), 0, -sin(hero.facing_yaw)) * 1.4 * side
		var to := spot - global_position
		to.y = 0.0
		if to.length() > 0.7:
			want = to.normalized() * SPEED * clampf(to.length() / 3.0, 0.35, 1.35)
			_face(to, dt)
	velocity.x = lerpf(velocity.x, want.x, minf(1.0, 10.0 * dt))
	velocity.z = lerpf(velocity.z, want.z, minf(1.0, 10.0 * dt))
	var hv := Vector2(velocity.x, velocity.z).length()
	view.play("Jog_Fwd" if hv > 3.4 else ("Walk" if hv > 0.5 else "Idle"), 0.2, clampf(hv / 3.0, 0.7, 1.3))
	var before := global_position
	move_and_slide()
	# застрял (стена, дверь) или отстал — догнать героя: появиться у него за спиной
	_stuck = _stuck + dt if want.length() > 1.0 and before.distance_to(global_position) < want.length() * dt * 0.2 else 0.0
	if global_position.distance_to(hero.global_position) > 16.0 or _stuck > 2.5:
		_catch_up()


func _catch_up() -> void:
	_stuck = 0.0
	var side := float(cfg.get("side", 1))
	global_position = hero.global_position + Vector3(sin(hero.facing_yaw), 0, cos(hero.facing_yaw)) * 1.6 \
		+ Vector3(cos(hero.facing_yaw), 0, -sin(hero.facing_yaw)) * 1.2 * side + Vector3.UP * 0.3
	velocity = Vector3.ZERO
	reset_physics_interpolation()
	Fx.dust_ring(get_parent(), global_position, 0.9)


func _face(dir: Vector3, dt: float) -> void:
	if dir.length() < 0.05:
		return
	_yaw = PlayerRules.turn_toward(_yaw, PlayerRules.yaw_of(dir), 7.0, dt)
	rotation.y = _yaw


## Ближайший враг, что заметил героя и стоит недалеко от него (спящих хозяев залов не трогаем).
func _pick_target() -> void:
	if target != null and (not is_instance_valid(target) or target.is_dead() or target.dormant):
		if target != null and is_instance_valid(target) and target.is_dead() and randf() < 0.6:
			bark("kill")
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
	view.restart(str(cfg.get("attack", "1H_Melee_Attack_Slice_Diagonal")), 0.08, 1.0)


func _attack(dt: float) -> void:
	_atk += dt
	velocity.x = 0.0
	velocity.z = 0.0
	if not _hit_done and _atk >= 0.4:
		_hit_done = true
		var fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
		var at := global_position + fwd * 1.1
		for n in get_tree().get_nodes_in_group("enemy"):
			var e := n as Enemy
			if e == null or e.is_dead():
				continue
			if Vector2(e.global_position.x - at.x, e.global_position.z - at.z).length() <= 1.5:
				var boss := e is Boss
				e.take_hit({"source": self, "damage": int(cfg.get("damage", 1)), "poise": 0.0 if boss else 1.5,
					"knockback": 0.0 if boss else 2.0, "kind": "ally", "pos": e.global_position + Vector3.UP * 1.0})
				break
	if _atk >= 0.85:
		_atk = -1.0
		_cd = float(cfg.get("rest", 1.4))


func debug_state() -> Dictionary:
	return {"name": str(name), "target": str(target.name) if target != null else "", "attacking": _atk >= 0.0,
		"pos": [snappedf(global_position.x, 0.01), snappedf(global_position.y, 0.01), snappedf(global_position.z, 0.01)]}

class_name Autoplay
extends Node
## Бот-игрок: проходит игру ТОЛЬКО нажатиями, как человек — идёт по точкам, дерётся, решает головоломки, говорит.
## Ничего не телепортирует и не убивает скриптом. Реакция человеческая: удар врага «замечает» через 0,16–0,30 с,
## щит поднимает с разбросом — может ошибиться, как живой игрок.
## Запуск: `godot --path . [--headless --fixed-fps 60] -- --autoplay=res://tests/autoplay/<имя>.json [--out=папка] [--seed=N]`
## (с --headless --fixed-fps игра идёт быстрее реального времени, без окна; снимки — только в окне).
##
## Задачи по порядку (у каждой timeout, с):
##   {"do": "goto", "path": [[x, z], …], "tol": 0.9}      — дойти; по дороге отбиваться от напавших (fight: false — не драться)
##   {"do": "fight", "names": ["Громила"]}                — драться, пока названные не падут (без names — все рядом)
##   {"do": "use", "name": "Сундук-А", "path": [...]}     — подойти и нажать E (уже открытое — пропуск)
##   {"do": "cast", "spell": 1, "at": "Факел-1" | [x, z], "from": [x, z]} — подойти, повернуться, колдовать
##   {"do": "push", "block": "Ящик-Б", "to": [x, z], "axis": "z"} — толкать ящик вдоль оси до точки
##   {"do": "talk", "name": "Староста", "choices": [1]}   — поговорить, выбирая варианты по порядку
##   {"do": "wait", "sec": 1} · {"do": "wait_level", "id": "crypt"} · {"do": "checkpoint"} — сюда вернуться после гибели
##   {"do": "expect", "flag": {…}, "game": {…}, "hero": {…}} · {"do": "shot", "name": "…"} · {"do": "end"}
## Итог: <out>/autoplay.jsonl, <out>/summary.json, строка «AUTOPLAY PASS/FAIL» и код выхода.

signal finished(passed: bool)

const MOVES := ["move_left", "move_right", "move_forward", "move_back"]
const MAX_DEATHS := 4
const DEADZONE := 0.2       # как у действий движения (InputSetup)

var level: Level
var tasks: Array = []
var out_dir := ""
var name_ := ""
var rng := RandomNumberGenerator.new()
var clock := 0.0
var _i := 0
var _tt := 0.0                # время в текущей задаче
var _wp := 0                  # точка пути
var _sub := {}                # состояние задачи
var _tap: Array = []
var _checkpoint := 0
var _done := false
var _log: FileAccess
var _next_log := 0.0
var _fails: Array = []
var _notes: Array = []
# бой
var _seen := {}               # id врага → {state, since, react, plan}
var _block_until := 0.0
var _roll_at := -1.0
var _atk_next := 0.0
var _last_hp := 0
var _stuck_t := 0.0
var _best_d := INF
var _was_dead := false
var stats := {"deaths": 0, "damage_taken": 0, "parries": 0, "blocks": 0, "dodged": 0, "hits_taken": 0, "kills": 0,
	"boss_attacks": [], "boss_time": 0.0, "boss_won": false, "stuck": 0, "time": 0.0, "enemy_idle": {}}
var _idle_t := {}            # враг → сколько стоит столбом, заметив героя
var _idle_noted := {}
var _boss_start := -1.0
var _last_defense := ""
## Мастерство 0..1: 1 — знаток (реакция 0,16–0,30 с, почти не ошибается), 0,6 — обычный игрок
## (реакция медленнее, иногда не узнаёт замах или жадно бьёт крупного врага в лоб). Из файла ("skill") или --skill=.
var skill := 1.0


func load_file(path: String, out: String, seed_: int) -> bool:
	var d := Content.load_json(path)
	if d.is_empty():
		push_error("Нет задач бота: " + path)
		return false
	tasks = d.get("tasks", [])
	skill = clampf(float(d.get("skill", 1.0)), 0.0, 1.0)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--skill="):
			skill = clampf(a.trim_prefix("--skill=").to_float(), 0.0, 1.0)
	name_ = path.get_file().get_basename()
	out_dir = out if out != "" else ProjectSettings.globalize_path("user://autoplay/" + name_)
	DirAccess.make_dir_recursive_absolute(out_dir)
	_log = FileAccess.open(out_dir.path_join("autoplay.jsonl"), FileAccess.WRITE)
	rng.seed = seed_
	seed(seed_)
	process_physics_priority = -10
	return true


var _max_dt := 0.0


func _process(delta: float) -> void:
	_max_dt = maxf(_max_dt, delta)


func _physics_process(dt: float) -> void:
	if _done:
		return
	if level == null or not is_instance_valid(level):
		# уровень выгружен (вернулись в меню после испытания)
		if str(_task().get("do", "")) == "wait_menu":
			_next()
		if _i >= tasks.size() or str(_task().get("do", "")) == "end":
			_finish()
		return
	if level.player == null or not is_instance_valid(level.player):
		return
	for a in _tap:
		Input.action_release(a)
	_tap.clear()
	clock += dt
	_tt += dt
	var p := level.player
	_track_hits(p)
	if p.state == Player.State.DEAD:
		_release_all()
		if not _was_dead:
			_was_dead = true
			stats["deaths"] = int(stats["deaths"]) + 1
			_note("погиб в задаче %d (%s) у %s" % [_i, str(_task().get("do", "")), _pos_str(p.global_position)])
			if int(stats["deaths"]) >= MAX_DEATHS:
				_fail("погиб %d раза — дальше не идём" % MAX_DEATHS)
				_finish()
		return
	if _was_dead:
		_was_dead = false
		_i = _checkpoint                          # после гибели — с последнего места отдыха
		_start_task()
		return
	if _i >= tasks.size():
		_finish()
		return
	var t := _task()
	if _tt > float(t.get("timeout", 60.0)):
		_fail("задача %d (%s) не уложилась в %s с у %s" % [_i, str(t.get("do", "")), str(t.get("timeout", 60.0)), _pos_str(p.global_position)])
		_next()
		return
	if _run(t, p, dt):
		_next()
	_watch_enemies(dt)
	if clock >= _next_log:
		_next_log = clock + 0.25
		_write({"t": snappedf(clock, 0.01), "task": _i, "do": str(t.get("do", "")), "level": str(level.id),
			"hp": p.hp, "mana": snappedf(p.mana, 0.1), "pos": [snappedf(p.global_position.x, 0.1), snappedf(p.global_position.z, 0.1)],
			"state": Player.STATE_NAMES[p.state], "fps": Engine.get_frames_per_second(), "max_ms": snappedf(_max_dt * 1000.0, 0.1),
			"cam": roundi(rad_to_deg(level.camera_rig.yaw)) if level.camera_rig != null else 0, "face": roundi(rad_to_deg(p.facing_yaw)),
			"vel": [snappedf(p.velocity.x, 0.1), snappedf(p.velocity.z, 0.1)],
			"lock": str(p.lock_target.name) if p.lock_target != null else "",
			"music": str(Audio.get("_base_theme")) + ("/boss" if bool(Audio.get("_boss")) else ""),
			"hold": level.camera_rig != null and not is_nan(level.camera_rig.get("_hold_yaw")),
			"foes": _foes(p, 6.5, true).map(func(e): return str(e.name)),
			"in": [snappedf(Input.get_axis("move_left", "move_right"), 0.01), snappedf(Input.get_axis("move_forward", "move_back"), 0.01)]})
		_max_dt = 0.0
		if t.has("names") and not (t["names"] as Array).is_empty():
			var fe := level.enemy_named(str(t["names"][0]))
			if fe != null and is_instance_valid(fe):
				_write({"t": snappedf(clock, 0.01), "foe": str(fe.name), "foe_hp": fe.hp, "foe_state": Enemy.NAMES[fe.state],
					"foe_pos": [snappedf(fe.global_position.x, 0.1), snappedf(fe.global_position.y, 0.1), snappedf(fe.global_position.z, 0.1)]})
		if t.has("block"):
			var bn := _node(str(t["block"])) as Node3D
			if bn != null:
				_write({"t": snappedf(clock, 0.01), "block_pos": [snappedf(bn.global_position.x, 0.01), snappedf(bn.global_position.z, 0.01)], "busy": bn.get("busy")})


func _task() -> Dictionary:
	return tasks[_i] if _i < tasks.size() else {}


func _next() -> void:
	_release_all()
	_i += 1
	_start_task()


func _start_task() -> void:
	_tt = 0.0
	_wp = 0
	_sub = {}
	_stuck_t = 0.0
	_best_d = INF
	if _i < tasks.size():
		_write({"t": snappedf(clock, 0.01), "start": _i, "task": tasks[_i]})


# ---------------------------------------------------------------- задачи

## true — задача выполнена.
func _run(t: Dictionary, p: Player, dt: float) -> bool:
	match str(t.get("do", "")):
		"checkpoint":
			_checkpoint = _i
			return true
		"wait":
			_steer(p, Vector3.ZERO)
			_combat(p, dt, [], 6.0, false)
			return _tt >= float(t.get("sec", 1.0))
		"wait_level":
			return str(level.id) == str(t.get("id", ""))
		"wait_menu":
			return false                              # закончится, когда уровень выгрузят
		"goto":
			return _goto(t, p, dt)
		"fight":
			return _fight(t, p, dt)
		"use":
			return _use(t, p, dt)
		"cast":
			return _cast(t, p, dt)
		"push":
			return _push(t, p, dt)
		"talk":
			return _talk(t, p, dt)
		"expect":
			_expect(t, p)
			return true
		"grant":
			# выдать заклинания и предметы (маршрут с середины игры: в пещеры герой приходит с ветром)
			for sp in t.get("spells", []):
				Game.learn(str(sp))
			for it in t.get("items", {}):
				Game.add_item(str(it), int(t["items"][it]))
			for q in t.get("quests", {}):                 # задания на нужном этапе (заказы гильдии — монстры появятся на этажах)
				Game.set_quest(str(q), int(t["quests"][q]))
			for cid in t.get("companions", []):          # спутники героя: идут с ним с этого места
				if not Game.has_flag("with_" + str(cid)):
					Game.set_flag("with_" + str(cid))
					Companion.spawn_one(level, str(cid))
			return true
		"clear_enemies":
			# убрать всех врагов уровня (арена: смотр без помех от лагеря)
			for e in level.enemies:
				if is_instance_valid(e):
					e.queue_free()
			level.enemies.clear()
			if "waves" in level:
				level.set("waves", false)
			return true
		"spawn":
			# появить врага (арена: смотр новых типов) {"kind", "name", "at": [x, y, z]}
			var at: Array = t.get("at", [0, 1, 0])
			var gy := level.ground_at(float(at[0]), float(at[2]), float(at[1])) + 0.1
			level.spawn_enemy(str(t["kind"]), str(t.get("name", t["kind"])), Vector3(float(at[0]), gy, float(at[2])))
			return true
		"shot":
			if not _sub.has("asked"):
				_sub["asked"] = true
				_shot(str(t.get("name", "кадр")))
			return _sub.has("shot_done") or DisplayServer.get_name() == "headless"
		"end":
			_finish()
			return false
	_fail("неизвестная задача: " + str(t))
	return true


func _goto(t: Dictionary, p: Player, dt: float) -> bool:
	var path: Array = t.get("path", [])
	if _wp >= path.size():
		_steer(p, Vector3.ZERO)
		return true
	# по дороге: отбиться от тех, кто напал (если не запрещено)
	if bool(t.get("fight", true)):
		var foes := _foes(p, 6.5, true)
		if not foes.is_empty():
			_combat(p, dt, foes, 6.5, true)
			_stuck_t = 0.0
			_best_d = INF          # после драки расстояние до точки другое — не считать это «застрял»
			_sub.erase("dodge_until")
			_sub["dodges"] = 0
			return false
	_combat(p, dt, [], 0.0, false)           # только защита (стрелы, удары)
	if _block_until > clock or _roll_at > 0.0:
		return false
	var to := _xz(path[_wp])
	var d := _flat(to - p.global_position).length()
	# перед шипами: дождаться, когда они только что спрятались (spikes: [имена] у задачи), и сразу идти
	if _wp == 0 and t.has("spikes") and not _sub.has("spikes_ok"):
		var sp := _node(str(t["spikes"][0]))
		var st := str((sp.call("debug_state") as Dictionary).get("state", "")) if sp != null else "down"
		var was := str(_sub.get("spike_prev", "down" if sp == null else "?"))
		_sub["spike_prev"] = st
		if sp == null or (st == "down" and was != "down"):
			_sub["spikes_ok"] = true
		else:
			_steer(p, Vector3.ZERO)
			return false
	var tol := float(t.get("tol", 0.9)) if _wp == path.size() - 1 else 1.2
	if d <= tol:
		_wp += 1
		_best_d = INF
		_stuck_t = 0.0
		return _wp >= path.size()
	_steer(p, _flat(to - p.global_position).normalized(), bool(t.get("run", false)) and d > 4.0)
	_unstick(p, d, dt)
	return false


func _fight(t: Dictionary, p: Player, dt: float) -> bool:
	var names: Array = t.get("names", [])
	var foes: Array = []
	if names.is_empty():
		foes = _foes(p, float(t.get("radius", 14.0)), false)
	else:
		for n in names:
			var e := level.enemy_named(str(n))
			if e != null and is_instance_valid(e) and not e.is_dead():
				foes.append(e)
	if foes.is_empty():
		_steer(p, Vector3.ZERO)
		return true
	_combat(p, dt, foes, 40.0, true)
	return false


func _use(t: Dictionary, p: Player, dt: float) -> bool:
	if not _sub.has("walked") and t.has("path"):
		if not _goto(t, p, dt):
			return false
		_sub["walked"] = true
	var n := _node(str(t.get("name", "")))
	if n == null:
		return true                                # уже исчез (трава сорвана) — дальше
	if n.has_method("debug_state") and not _sub.has("pressed"):
		var st: Dictionary = n.call("debug_state")
		if bool(st.get("open", false)) or bool(st.get("used", false)):
			return true                            # уже было открыто до нас
	_combat(p, dt, [], 0.0, false)
	if _unlock(p):
		return false
	var to := _flat(n.global_position - p.global_position)
	var reach := float(n.get("reach")) if "reach" in n else 1.9
	if p.nearest == n:
		_steer(p, Vector3.ZERO)
		if not _sub.has("pressed"):
			if p.state != Player.State.MOVE:
				# щит поднят (замах врага где-то рядом) — нажатие «действие» в щите пропадёт: сперва опустить
				Input.action_release("block")
				_block_until = clock
				return false
			_sub["pressed"] = clock
			_tap_action("interact")
		elif clock - float(_sub["pressed"]) > float(t.get("wait", 1.2)):
			# место отдыха не зажглось — нажатие не дошло (щит, удар): ещё раз, не больше трёх
			if n.has_method("debug_state") and (n.call("debug_state") as Dictionary).get("lit", true) == false 					and int(_sub.get("tries", 0)) < 3:
				_sub["tries"] = int(_sub.get("tries", 0)) + 1
				_sub.erase("pressed")
				return false
			return true
		return false
	if _sub.has("pressed") and clock - float(_sub["pressed"]) > float(t.get("wait", 1.2)):
		return true                                # нажали, предмет перестал предлагать действие — готово
	if to.length() > reach - 0.35:
		_steer(p, to.normalized())
		_unstick(p, to.length(), dt)
	else:
		_steer(p, to.normalized() * 0.35)          # повернуться лицом
	return false


func _cast(t: Dictionary, p: Player, dt: float) -> bool:
	var target: Vector3
	var tn: Node3D = null
	if t.get("at") is String:
		tn = _node(str(t["at"]))
		if tn == null or (tn is Enemy and (tn as Enemy).is_dead()):
			return true
		if tn.has_method("debug_state") and bool((tn.call("debug_state") as Dictionary).get("lit", false)) and int(t.get("spell", 1)) == 1:
			return true                            # факел уже горит
		target = tn.global_position
	else:
		target = _xz(t["at"])
	if t.has("from") and not _sub.has("there"):
		var from := _xz(t["from"])
		var d := _flat(from - p.global_position).length()
		if d > 0.6:
			_combat(p, dt, [], 0.0, false)
			_steer(p, _flat(from - p.global_position).normalized())
			_unstick(p, d, dt)
			return false
		_sub["there"] = true
	var dir := _flat(target - p.global_position).normalized()
	if _unlock(p):
		return false
	if not _sub.has("faced"):
		# прицел — камерой (заклинание летит туда, куда она смотрит): довернуть «мышью», стоя на месте
		_sub["face_t"] = float(_sub.get("face_t", 0.0)) + dt
		_steer(p, Vector3.ZERO)
		if (_aim(dir, dt) and p.velocity.length() < 0.6) or float(_sub["face_t"]) > 1.5:
			_sub["faced"] = true
		return false
	_steer(p, Vector3.ZERO)
	var spell_cost := {1: 1.0, 2: 2.0, 3: 3.0, 4: 4.0}
	if not _sub.has("cast"):
		if p.mana < float(spell_cost.get(int(t.get("spell", 1)), 1.0)):
			return false                           # ждём, пока мана набежит
		_sub["cast"] = clock
		_tap_action("spell_%d" % int(t.get("spell", 1)))
		return false
	if clock - float(_sub["cast"]) <= float(t.get("wait", 1.2)):
		return false
	# огонь по факелу: не зажёгся — промах, ещё раз (как живой игрок), до трёх попыток
	if tn is Torch and int(t.get("spell", 1)) == 1 and not (tn as Torch).lit:
		var tries := int(_sub.get("tries", 0)) + 1
		if tries < 3:
			_note("огонь мимо %s — ещё раз" % str(t["at"]))
			_sub = {"tries": tries, "there": true}
			return false
	return true


func _push(t: Dictionary, p: Player, dt: float) -> bool:
	var b := _node(str(t.get("block", ""))) as PushBlock
	if b == null:
		_fail("нет ящика " + str(t.get("block", "")))
		return true
	var to := _xz(t["to"])
	var axis := str(t.get("axis", "z"))
	var bp := b.global_position
	var left := (to.z - bp.z) if axis == "z" else (to.x - bp.x)
	if absf(left) < 0.1 and not b.busy:
		_steer(p, Vector3.ZERO)
		return true
	if b.busy:
		return false
	if _unlock(p):
		return false
	var dir := Vector3(0, 0, signf(left)) if axis == "z" else Vector3(signf(left), 0, 0)
	_aim(dir, dt)                 # как человек: сначала мышью развернуть взгляд вдоль толчка
	var behind := bp - dir * 0.95
	var d := _flat(behind - p.global_position)
	if d.length() > 0.35 and not _sub.get("touch", false):
		# герой впереди ящика (после драки) — обойти сбоку, иначе по дороге назад толкнёт ящик не туда
		var rel := _flat(p.global_position - bp)
		var side := Vector3(-dir.z, 0.0, dir.x)
		if rel.dot(dir) > -0.6 and absf(rel.dot(side)) < 1.5:
			if rel.dot(side) < 0.0:
				side = -side
			var around := _flat(bp + side * 1.9 - dir * 0.4 - p.global_position)
			_steer(p, around.normalized())
			_unstick(p, around.length(), dt)
			return false
		_steer(p, d.normalized() * (1.0 if d.length() > 0.8 else 0.5))
		_unstick(p, d.length(), dt)
		return false
	_sub["touch"] = true
	# прижаться к ящику и давить вдоль оси; ровно держим линию ящика
	var side := (bp - p.global_position)
	side = side - dir * side.dot(dir)
	_steer(p, (dir + _flat(side) * 1.5).normalized())
	if _flat(bp - p.global_position).length() > 1.6:
		_sub["touch"] = false
	return false


func _talk(t: Dictionary, p: Player, dt: float) -> bool:
	var dlg := level.dialogue
	if not _sub.has("open"):
		if dlg.talking:
			_sub["open"] = true
			_sub["c"] = 0
			_sub["next"] = clock + 0.3
			return false
		var res := _use({"name": t.get("name", ""), "path": t.get("path", []), "wait": 0.6}, p, dt)
		if res and not dlg.talking:
			_fail("разговор с %s не открылся" % str(t.get("name", "")))
			return true
		return false
	if not dlg.talking:
		return true
	_steer(p, Vector3.ZERO)
	if clock < float(_sub["next"]):
		return false
	_sub["next"] = clock + 0.3 + rng.randf() * 0.15
	if not dlg.options.is_empty():
		var choices: Array = t.get("choices", [])
		var c := int(_sub["c"])
		var pick := int(choices[c]) if c < choices.size() else 1
		_sub["c"] = c + 1
		_tap_action("spell_%d" % clampi(pick, 1, 4))
	else:
		_tap_action("interact")
	return false


# ---------------------------------------------------------------- бой

## Враги рядом: живые, (если only_alerted) — заметившие героя, и до которых можно дойти (лучник за барьером — нет).
func _foes(p: Player, radius: float, only_alerted: bool) -> Array:
	var out: Array = []
	for e in level.enemies:
		if not is_instance_valid(e) or e.is_dead():
			continue
		if only_alerted and not e.alerted:
			continue
		if _flat(e.global_position - p.global_position).length() > radius:
			continue
		if e.ranged and _flat(e.global_position - p.global_position).length() > 4.0:
			continue                               # лучник: бьём, только если он рядом
		if not Sight.clear(p.get_world_3d(), p.global_position + Vector3.UP * 1.0, e.global_position + Vector3.UP * 1.0, [p, e]):
			continue                               # за стеной — не наш
		out.append(e)
	out.sort_custom(func(a, b): return _flat(a.global_position - p.global_position).length() < _flat(b.global_position - p.global_position).length())
	return out


## Каждый кадр боя: защита (щит / парирование / перекат / стрелы), потом нападение на первую цель из foes.
func _combat(p: Player, dt: float, foes: Array, radius: float, attack: bool) -> void:
	var guard := false
	var now := clock
	for e in level.enemies:
		if not is_instance_valid(e) or e.is_dead():
			continue
		var id: int = e.get_instance_id()
		var rec: Dictionary = _seen.get(id, {"state": -1, "since": 0.0})
		if int(rec["state"]) != e.state:
			var slow := 1.0 - skill
			rec = {"state": e.state, "since": now, "react": rng.randf_range(0.16 + slow * 0.14, 0.30 + slow * 0.2),
				"jit": rng.randf_range(-0.07 - slow * 0.15, 0.07 + slow * 0.15), "miss": rng.randf() < slow * 0.6}
			_seen[id] = rec
			if e.state == Enemy.S.TELEGRAPH and (e is Boss or e.d.has("attacks")):
				(stats["boss_attacks"] as Array).append(e.atk_id)
		if e.state != Enemy.S.TELEGRAPH and e.state != Enemy.S.ATTACK:
			continue
		var dist: float = _flat(e.global_position - p.global_position).length()
		var atk: Dictionary = e.atk_data()
		var noticed := now - float(rec["since"]) >= float(rec["react"])
		if not noticed or dist > float(atk.get("range", 2.0)) + float(atk.get("lunge", 3.0)) + 2.5:
			if str(atk.get("type", "")) != "slam":
				continue
		if not noticed or bool(rec.get("miss", false)):
			continue                                # не заметил или не узнал замах — как живой игрок
		var tele := float(atk.get("telegraph", 0.5))
		var left: float = (tele - float(e.state_time)) if e.state == Enemy.S.TELEGRAPH else 0.0
		if str(atk.get("type", "")) == "slam" or bool(atk.get("unblockable", false)):
			_plan_roll(p, e, atk, left)
		elif bool(atk.get("unparryable", false)):
			guard = true
		elif e.ranged:
			guard = true
		elif left <= 0.16 + float(rec["jit"]) or e.state == Enemy.S.ATTACK:
			guard = true                            # щит за ~0,16 с до удара — окно парирования 0,3 с
	# стрелы в полёте к герою
	for n in level.get_children():
		if n is Arrow and is_instance_valid(n) and not bool(n.get("_stuck")):
			var ar := n as Arrow
			var rel := p.global_position - ar.global_position
			if rel.length() < 9.0 and ar.velocity.normalized().dot(rel.normalized()) > 0.85:
				guard = true
	# перекат по плану (кольцо оземь)
	if _roll_at > 0.0 and clock >= _roll_at:
		_roll_at = -1.0
		_tap_action("roll")
		_block_until = clock + 0.45
	if guard:
		_block_until = maxf(_block_until, clock + 0.12)
		Input.action_press("block")
	elif clock >= _block_until:
		Input.action_release("block")
	if not attack or foes.is_empty():
		return
	var tgt: Enemy = foes[0]
	var to := _flat(tgt.global_position - p.global_position)
	var dist2 := to.length()
	if p.lock_target != tgt and dist2 < 12.0 and _sub.get("lock_at", -9.0) + 0.6 < clock:
		_sub["lock_at"] = clock
		_tap_action("lock")
	if guard or clock < _block_until or _roll_at > 0.0:
		_steer(p, to.normalized() * 0.15)
		return
	# лечение, если плохо и рядом никто не замахивается
	if p.hp <= 3 and p.mana >= 4.0 and Game.knows("heal") and _sub.get("heal_at", -9.0) + 3.0 < clock:
		_sub["heal_at"] = clock
		_tap_action("spell_4")
		return
	# лучник держит дистанцию: захватить и бить огнём издалека (огонь летит в захваченную цель)
	if tgt.ranged and dist2 > 4.5 and p.mana >= 2.0 and Game.knows("fire"):
		if dist2 > 10.5 or p.lock_target != tgt:
			_steer(p, to.normalized())                 # ближе — чтобы захватить
			_unstick(p, dist2, dt)                     # лучник за палаткой — обойти, а не упираться
			return
		_steer(p, Vector3.ZERO)
		if p.lock_target == tgt and clock >= float(_sub.get("fire_at", -9.0)) + 1.3:
			_sub["fire_at"] = clock
			_tap_action("spell_1")
		return
	var big := tgt is Boss or str(tgt.kind) == "brute"
	var greedy := rng.randf() < (1.0 - skill) * 0.02          # обычный игрок иногда лезет бить крупного врага в лоб
	var open := tgt.state in [Enemy.S.STUNNED, Enemy.S.RECOVER, Enemy.S.HIT, Enemy.S.THROWN] 		or ((not big or greedy) and tgt.state in [Enemy.S.IDLE, Enemy.S.CHASE, Enemy.S.CIRCLE])
	var counter: bool = bool(p.debug_state().get("counter_ready", false))
	var want := 1.7 if open or counter else (2.8 if big else 2.2)
	if counter and clock >= _atk_next:
		_atk_next = clock + 0.3
		_tap_action("attack")
		return
	if dist2 > want + 0.3:
		_steer(p, to.normalized())
		_unstick(p, dist2, dt)                         # враг за палаткой или колонной — обойти
	elif dist2 < want - 0.6 and not open:
		_steer(p, -to.normalized() * 0.6)
	else:
		_steer(p, to.normalized() * 0.2)
	if open and dist2 <= 2.4 and clock >= _atk_next:
		_atk_next = clock + rng.randf_range(0.28, 0.4)
		_tap_action("attack")


## Удар оземь: кольцо от точки перед боссом растёт со скоростью wave_speed. Перекат сквозь кольцо (неуязвимость 0,03–0,43 с).
func _plan_roll(p: Player, e: Enemy, atk: Dictionary, left: float) -> void:
	if _roll_at > 0.0:
		return
	var center := e.global_position + e._forward() * float(atk.get("reach", 1.8))
	var d := _flat(p.global_position - center).length()
	var spd := float(atk.get("wave_speed", 8.5))
	if d > float(atk.get("wave_range", 8.5)) + 0.6:
		return
	var hit_in := maxf(0.0, left) + maxf(0.0, d - 0.55) / spd
	_roll_at = clock + maxf(0.0, hit_in - 0.17 + rng.randf_range(-0.05, 0.05))
	# катиться к центру кольца — сквозь волну
	_sub["roll_dir"] = _flat(center - p.global_position).normalized()


func _track_hits(p: Player) -> void:
	if p.hp < _last_hp:
		stats["damage_taken"] = int(stats["damage_taken"]) + (_last_hp - p.hp)
		stats["hits_taken"] = int(stats["hits_taken"]) + 1
	_last_hp = p.hp
	var ld := str(p.last_defense)
	if ld != _last_defense:
		_last_defense = ld
		match ld:
			"parry":
				stats["parries"] = int(stats["parries"]) + 1
			"block":
				stats["blocks"] = int(stats["blocks"]) + 1
			"dodged":
				stats["dodged"] = int(stats["dodged"]) + 1
	for e in level.enemies:
		if is_instance_valid(e) and (e is Boss or (Game.trial.size() > 0 and e.d.has("attacks"))):
			if e.alerted and _boss_start < 0.0:
				_boss_start = clock
			if e.is_dead() and not bool(stats["boss_won"]):
				stats["boss_won"] = true
				stats["boss_time"] = snappedf(clock - _boss_start, 0.1)


# ---------------------------------------------------------------- движение

## Мировое направление → нажатия WASD с силой (как стик). run — зажать бег.
func _steer(p: Player, wish: Vector3, run: bool = false) -> void:
	if _roll_at < 0.0 and _sub.has("roll_dir") and clock < _block_until:
		wish = _sub["roll_dir"]
	elif wish.length() > 0.3 and clock < float(_sub.get("dodge_until", -9.0)):
		wish = (_sub["dodge_dir"] as Vector3).normalized()      # обходим препятствие
	var yaw := level.camera_rig.control_yaw() if level.camera_rig != null else 0.0
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	# мёртвая зона ввода (0,2) срезает слабый наклон «стика»: сила нажатия = 0,2 + 0,8·нужная доля
	var m := minf(wish.length(), 1.0)
	var raw := wish.normalized() * (DEADZONE + (1.0 - DEADZONE) * m) if m > 0.02 else Vector3.ZERO
	var x := raw.dot(right)
	var y := -raw.dot(fwd)
	_axis("move_right", "move_left", x)
	_axis("move_back", "move_forward", y)
	if run:
		Input.action_press("sprint")
	else:
		Input.action_release("sprint")


func _axis(pos_a: String, neg_a: String, v: float) -> void:
	if v > 0.005:
		Input.action_press(pos_a, clampf(v, 0.0, 1.0))
		Input.action_release(neg_a)
	elif v < -0.005:
		Input.action_press(neg_a, clampf(-v, 0.0, 1.0))
		Input.action_release(pos_a)
	else:
		Input.action_release(pos_a)
		Input.action_release(neg_a)


## Застрял: 1,2 с без приближения — обойти: полсекунды вбок (по очереди влево и вправо) и снова к цели;
## 10 с — записать находку.
func _unstick(p: Player, d: float, dt: float) -> void:
	if d < _best_d - 0.25:
		_best_d = d
		_stuck_t = 0.0
		return
	_stuck_t += dt
	if _stuck_t > 1.2 and clock >= float(_sub.get("dodge_until", -9.0)) + 0.4:
		var side := 1.0 if int(_sub.get("dodges", 0)) % 2 == 0 else -1.0
		_sub["dodges"] = int(_sub.get("dodges", 0)) + 1
		var fwd := _flat(p.velocity).normalized() if p.velocity.length() > 0.1 else -p.global_transform.basis.z
		_sub["dodge_dir"] = Vector3(-fwd.z, 0.0, fwd.x) * side + (-fwd * 0.3)
		_sub["dodge_until"] = clock + 0.55 + 0.15 * int(_sub["dodges"])
		_best_d = INF
	if _stuck_t > 10.0 and not _sub.has("stuck_noted"):
		_sub["stuck_noted"] = true
		stats["stuck"] = int(stats["stuck"]) + 1
		_note("застрял у %s (задача %d)" % [_pos_str(p.global_position), _i])


## Повернуть камеру к направлению dir движением «мыши» (до 7 рад/с, как быстрый поворот руки). true — уже смотрит.
func _aim(dir: Vector3, dt: float) -> bool:
	var rig := level.camera_rig
	if rig == null:
		return true
	var delta := wrapf(PlayerRules.yaw_of(dir) - rig.yaw, -PI, PI)
	if absf(delta) < 0.025:
		return true
	var step := clampf(delta, -7.0 * dt, 7.0 * dt)
	rig.look(-step / float(rig.cfg.get("sens", 0.0026)), 0.0)
	return false


## Снять захват цели (иначе герой смотрит на врага, а не на факел или сундук). true — нажали, ждём кадр.
func _unlock(p: Player) -> bool:
	if p.lock_target == null:
		return false
	if clock >= float(_sub.get("unlock_at", -9.0)) + 0.3:
		_sub["unlock_at"] = clock
		_tap_action("lock")
	return true


func _tap_action(a: String) -> void:
	Input.action_press(a)
	_tap.append(a)


func _release_all() -> void:
	for a in MOVES + ["sprint", "block", "attack", "interact", "roll", "lock", "spell_1", "spell_2", "spell_3", "spell_4", "spell_5"]:
		if Input.is_action_pressed(a):
			Input.action_release(a)


# ---------------------------------------------------------------- проверки, журнал

func _expect(t: Dictionary, p: Player) -> void:
	for k in (t.get("flag", {}) as Dictionary).keys():
		if Game.has_flag(str(k)) != bool(t["flag"][k]):
			_fail("флаг %s ожидался %s" % [str(k), str(t["flag"][k])])
	for k in (t.get("game", {}) as Dictionary).keys():
		var key := str(k)
		var have = null
		if key == "level":
			have = str(level.id)
		elif key.begins_with("quest_"):
			have = Game.quest(key.trim_prefix("quest_"))
		elif key.begins_with("item_"):
			have = Game.item_count(key.trim_prefix("item_"))
		elif key.begins_with("spell_"):
			have = Game.knows(key.trim_prefix("spell_"))
		var want = t["game"][k]
		var same := str(have) == str(want)
		if (have is int or have is float) and (want is int or want is float):
			same = is_equal_approx(float(have), float(want))
		if not same:
			_fail("%s ожидалось %s, есть %s" % [key, str(t["game"][k]), str(have)])
	for nm in (t.get("node", {}) as Dictionary).keys():
		var nd := _node(str(nm))
		if nd == null or not nd.has_method("debug_state"):
			_fail("нет %s" % str(nm))
			continue
		var ds: Dictionary = nd.call("debug_state")
		var pos: Array = ds.get("pos", [nd.global_position.x, nd.global_position.y, nd.global_position.z])
		ds["x"] = pos[0]
		ds["z"] = pos[2]
		for k in (t["node"][nm] as Dictionary).keys():
			var want = t["node"][nm][k]
			var have = ds.get(str(k))
			var same := str(have) == str(want)
			if (have is int or have is float) and (want is int or want is float):
				same = absf(float(have) - float(want)) < 0.15
			if not same:
				_fail("%s.%s ожидалось %s, есть %s" % [str(nm), str(k), str(want), str(have)])
	var st := p.debug_state()
	for k in (t.get("hero", {}) as Dictionary).keys():
		var key := str(k)
		if key.ends_with("_min") and float(st.get(key.trim_suffix("_min"), 0)) < float(t["hero"][k]):
			_fail("%s ниже %s" % [key, str(t["hero"][k])])


func _shot(nm: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(nm + ".png"))
	_sub["shot_done"] = true


func _node(nm: String) -> Node3D:
	if level == null:
		return null
	for n in level.get_children():
		if str(n.name) == nm:
			return n as Node3D
	return level.find_child(nm, true, false) as Node3D


func _xz(a) -> Vector3:
	var x := float(a[0])
	var z := float(a[1])
	return Vector3(x, level.player.global_position.y, z)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


static func _pos_str(v: Vector3) -> String:
	return "(%.1f, %.1f)" % [v.x, v.z]


func _note(s: String) -> void:
	_notes.append(s)
	_write({"t": snappedf(clock, 0.01), "note": s})
	print("AUTOPLAY NOTE ", s)


func _fail(s: String) -> void:
	_fails.append(s)
	_write({"t": snappedf(clock, 0.01), "fail": s})
	printerr("AUTOPLAY FAIL ", s)


func _write(d: Dictionary) -> void:
	if _log != null:
		_log.store_line(JSON.stringify(d))


## «Тупизм»: враг заметил героя, не бьёт и не стреляет, не двигается дольше 2 с, хотя герой не рядом.
## Пишется в stats.enemy_idle: «тип@уровень»: сколько раз, и заметка с местом.
func _watch_enemies(dt: float) -> void:
	var p := level.player if level != null else null
	if p == null:
		return
	for e in level.enemies:
		if not is_instance_valid(e) or e.is_dead() or e.dormant or e.frozen or not e.alerted:
			continue
		var id: int = e.get_instance_id()
		var moving := Vector2(e.velocity.x, e.velocity.z).length() > 0.25
		var busy: bool = e.state in [Enemy.S.TELEGRAPH, Enemy.S.ATTACK, Enemy.S.RECOVER, Enemy.S.DRAW, Enemy.S.STUNNED,
			Enemy.S.HIT, Enemy.S.GRABBED, Enemy.S.THROWN]
		var d := _flat(e.global_position - p.global_position).length()
		if moving or busy or d < 2.8 or d > 30.0 or p.state == Player.State.DEAD:
			_idle_t[id] = 0.0
			continue
		_idle_t[id] = float(_idle_t.get(id, 0.0)) + dt
		if float(_idle_t[id]) > 2.0 and clock > float(_idle_noted.get(id, -99.0)) + 10.0:
			_idle_noted[id] = clock
			var key := "%s@%s" % [e.kind, str(level.id)]
			stats["enemy_idle"][key] = int(stats["enemy_idle"].get(key, 0)) + 1
			_write({"t": snappedf(clock, 0.01), "enemy_idle": str(e.name), "kind": e.kind, "state": Enemy.NAMES[e.state],
				"dist": snappedf(d, 0.1), "pos": [snappedf(e.global_position.x, 0.1), snappedf(e.global_position.z, 0.1)]})


func _finish() -> void:
	if _done:
		return
	_done = true
	_release_all()
	stats["time"] = snappedf(clock, 0.1)
	if level != null and is_instance_valid(level) and level.has_method("trial_state") and not Game.trial.is_empty():
		var ts: Dictionary = level.call("trial_state")
		var tr: Dictionary = Content.load_json("res://data/trials.json").get(str(Game.trial["id"]), {})
		stats["trial"] = {"sec": snappedf(float(ts["t"]), 0.1), "damage": ts["damage"], "deaths": ts["deaths"],
			"grade": TrialRules.grade(float(ts["t"]), int(ts["damage"]), int(ts["deaths"]), float(tr.get("par", 60)))}
	var passed := _fails.is_empty()
	var summary := {"name": name_, "skill": skill, "passed": passed, "fails": _fails, "notes": _notes, "stats": stats, "tasks_done": _i}
	var f := FileAccess.open(out_dir.path_join("summary.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(summary, "  "))
		f.close()
	_write({"t": snappedf(clock, 0.01), "result": "pass" if passed else "fail", "stats": stats})
	if _log != null:
		_log.close()
	print("AUTOPLAY %s %s %s" % ["PASS" if passed else "FAIL", name_, JSON.stringify(stats)])
	finished.emit(passed)

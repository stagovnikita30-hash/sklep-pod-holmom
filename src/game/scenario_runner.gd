class_name ScenarioRunner
extends Node
## Сценарий нажатий для проверки без рук: `-- --scenario=tests/scenarios/<имя>.json [--out=папка]`.
## Шаги по времени (секунды от старта уровня):
##   {"at": 1.0, "hold": ["move_forward", "sprint"]}   — зажать действия
##   {"at": 2.0, "release": ["sprint"]}                 — отпустить
##   {"at": 2.1, "press": "roll"}                       — нажать и отпустить через кадр
##   {"at": 2.5, "look": [300, 0]}                      — мышь (пиксели)
##   {"at": 2.55, "wheel": 1}                           — колесо мыши (1 — вниз/вправо, -1 — вверх/влево)
##   {"at": 2.56, "camera_yaw_to": [x, z]}              — повернуть камеру на точку (бросок кинжала по прицелу)
## Проверки expect: ключ — равенство, <ключ>_min/_max — границы, <ключ>_not — неравенство; x, y, z — координаты.
## Камера в сценарии не слушает настоящую мышь, курсор не захватывается; на время снимка игра на паузе.
##   {"at": 2.6, "teleport": [x, y, z], "yaw": 90}      — поставить героя
##   {"at": 3.0, "shot": "имя"}                         — снимок <out>/<имя>.png (только в окне)
##   {"at": 3.1, "expect": {"state": "roll", "locked": true, "speed_min": 4, "y_min": 1.0}}
##   {"at": 5.0, "end": true}
##   {"at": 4.0, "enemy": {"name": "Гоблин", "freeze": true, "teleport": [x, y, z], "face_player": true, "do": "attack"}}
##                                                       — управление врагом: замереть (ИИ не решает сам), поставить, ударить сейчас
##   {"at": 4.5, "expect_enemy": {"name": "Гоблин", "state": "stunned", "hp_max": 1}} — проверка врага или манекена
##   {"at": 4.5, "expect_gone": "Бочка-5"}              — предмет должен исчезнуть
##   верхний уровень файла: "level": "crypt" и "spawn" — где начать; "enemy": {"name", "hp": 1} — поправить, {"kill": true} — убить
##   {"at": 4.6, "player": {"hp": 1}}                    — поправить героя (здоровье, mana, keys, unlock: [узлы веток])
##   {"at": 1.0, "camera": {"from": [x,y,z], "to": [x,y,z], "fov": 60}} — обзорная камера для снимков; "camera": "hero" — назад
##   {"at": 0.3, "spawn": {"kind": "goblin", "name": "Гоблин-1", "at": [0, 0.2, -6]}} — появить врага из combat.json
##   {"at": 0.2, "freeze_all": true}                     — заморозить всех врагов
##   {"at": 5.0, "expect_flag": {"clear_M": true}}       — флаги Game; "set_flag": {"shard": true} — поставить
##   {"set_quest": {"bell": 1}} — этап задания; в expect_game: "story_text" (сюжетный субтитр), "story_notice" (отметка задания)
##   {"at": 5.0, "expect_game": {"level": "crypt", "item_key": 1, "spell_wind": true, "hp_bonus": 2, "quest_bell": 1,
##                                "talking": true, "speaker": "Староста", "line": "…", "options": 2}} — разговор и задания;
##                                у уровня с debug_level_state() — и его ключи (верхний мир: fol_instances, fol_trample…)
##   у врага "attack": "slam" — каким ударом бить по "do": "attack" (босс)
##   {"at": 0.1, "photo": {"hud": false, "scale": 1.5}} — фоторежим: без интерфейса, картинка чётче
##   {"at": 0.1, "time": 21.0, "weather": "storm"} — час суток и погода (иначе в сценариях полдень и ясно)
##   {"at": 0.1, "quality": "low"} — качество картинки на этот прогон (настройки игрока не сохраняются)
## Журнал состояния героя — <out>/trace.jsonl (каждые 0,1 с и на шагах). В конце «SCENARIO PASS/FAIL» и код выхода.

signal finished(passed: bool)

var arena: Level
var steps: Array = []
var out_dir := ""
var name_ := ""
var _t := 0.0
var _i := 0
var _fails: Array = []
var _log: FileAccess
var _next_log := 0.0
var _tap: Array = []
var _done := false


func load_file(path: String, out: String) -> bool:
	var d := Content.load_json(path)
	if d.is_empty():
		push_error("Сценарий не прочитан: " + path)
		return false
	steps = d.get("steps", [])
	steps.sort_custom(func(a, b): return float(a.get("at", 0)) < float(b.get("at", 0)))
	name_ = path.get_file().get_basename()
	out_dir = out if out != "" else ProjectSettings.globalize_path("user://scenarios/" + name_)
	DirAccess.make_dir_recursive_absolute(out_dir)
	_log = FileAccess.open(out_dir.path_join("trace.jsonl"), FileAccess.WRITE)
	process_physics_priority = -10   # раньше героя: нажатия видны в том же кадре
	seed(int(d.get("seed", 12345)))  # повторяемый разброс стрел и поведения
	check_one_melee = bool(d.get("check_one_melee", false))
	return true


var _busy := false   # ждём снимок — новые кадры физики шаги не трогают
## Каждый кадр: одновременно замахивается или бьёт не больше одного врага ближнего боя (очередь атак).
var check_one_melee := false
var _melee_fail := false


func _physics_process(dt: float) -> void:
	if _done or _busy or arena == null or arena.player == null:
		return
	for a in _tap:
		Input.action_release(a)
	_tap.clear()
	_t += dt
	while _i < steps.size() and float(steps[_i].get("at", 0.0)) <= _t:
		var s: Dictionary = steps[_i]
		_i += 1
		_busy = true
		await _run(s)
		_busy = false
		if _done:
			return
	if check_one_melee and not _melee_fail:
		var n := 0
		for e in arena.get_tree().get_nodes_in_group("enemy"):
			if e is Enemy and (e as Enemy).kind == "swordsman" and (e as Enemy).state in [Enemy.S.TELEGRAPH, Enemy.S.ATTACK]:
				n += 1
		if n > 1:
			_melee_fail = true
			_fails.append("t=%.2f: бьют сразу %d врага ближнего боя" % [_t, n])
	if _t >= _next_log:
		_next_log = _t + 0.1
		var row := {"t": snappedf(_t, 0.01), "fps": Engine.get_frames_per_second()}.merged(arena.player.debug_state())
		row.merge(_perf_row())
		if arena.has_method("debug_level_state"):
			row.merge(arena.call("debug_level_state"))
		_write(row)


func _run(s: Dictionary) -> void:
	var p := arena.player
	for a in _as_list(s.get("hold", [])):
		Input.action_press(a)
	for a in _as_list(s.get("release", [])):
		Input.action_release(a)
	for a in _as_list(s.get("press", [])):
		Input.action_press(a)
		_tap.append(a)
	if s.has("look") and arena.camera_rig != null:
		var l: Array = s["look"]
		arena.camera_rig.look(float(l[0]), float(l[1]))
	if s.has("camera_yaw_to") and arena.camera_rig != null:     # повернуть камеру на точку [x, z] (прицел кинжала)
		var cy: Array = s["camera_yaw_to"]
		arena.camera_rig.yaw = PlayerRules.yaw_of(Vector3(float(cy[0]), 0.0, float(cy[1])) - p.global_position)
	if s.has("wheel") and arena.camera_rig != null:
		arena.camera_rig.wheel(int(s["wheel"]))
	if s.has("teleport"):
		var tp: Array = s["teleport"]
		var at := Vector3(float(tp[0]), float(tp[1]), float(tp[2]))
		var lvl := p.get_parent()
		if lvl != null and lvl.has_method("ground_y"):
			at.y = maxf(at.y, float(lvl.ground_y(at.x, at.z)) + 0.1)    # рельеф поменялся — не под землю
		p.global_position = at
		p.velocity = Vector3.ZERO
		if s.has("yaw"):
			p.facing_yaw = deg_to_rad(float(s["yaw"]))
			p.rotation.y = p.facing_yaw
			if arena.camera_rig != null:
				arena.camera_rig.yaw = p.facing_yaw
		p.reset_physics_interpolation()
		if arena.camera_rig != null:
			arena.camera_rig.snap()
	if s.has("chest_put"):
		for it in s["chest_put"]:
			Game.to_chest(str(it), int(s["chest_put"][it]))      # как кнопка «Положить» в окне сундука
	if s.has("time"):
		Game.clock = float(s["time"])                    # час суток для снимков: 6 — рассвет, 21 — ночь
	if s.has("weather"):
		Game.weather_force = str(s["weather"])           # clear, cloudy, windy, rain, storm
	if s.has("quality"):
		# качество картинки на время прогона (low, medium, high): Prefs.v без записи в prefs.cfg игрока
		Prefs.v["quality"] = str(s["quality"])
		Prefs.apply()
	if s.has("photo"):
		# фоторежим: без интерфейса (окно разговора остаётся), картинка считается крупнее и сжимается — чётче
		var ph: Dictionary = s["photo"]
		if arena.hud != null:
			arena.hud.visible = bool(ph.get("hud", false))
		var vp := get_viewport()
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = float(ph.get("scale", 1.0))
	if s.has("camera"):
		_camera_step(s["camera"])
	if bool(s.get("freeze_all", false)):
		for e in arena.get_tree().get_nodes_in_group("enemy"):
			if "frozen" in e:
				e.set("frozen", true)
	if s.has("spawn"):
		var sp: Dictionary = s["spawn"]
		var at: Array = sp.get("at", [0, 0, 0])
		var gy := arena.ground_at(float(at[0]), float(at[2]), float(at[1])) + 0.1
		arena.spawn_enemy(str(sp["kind"]), str(sp.get("name", sp["kind"])), Vector3(float(at[0]), gy, float(at[2])), deg_to_rad(float(sp.get("yaw", 0.0))))
	if s.has("enemy"):
		_enemy_step(s["enemy"])
	if s.has("player"):
		var pl: Dictionary = s["player"]
		if pl.has("hp"):
			p.hp = int(pl["hp"])
			p.hp_changed.emit(p.hp, p.max_hp)
		if pl.has("items"):
			for it in pl["items"]:
				Game.items[str(it)] = int(pl["items"][it])
			Game.changed.emit()
		if pl.has("mana"):
			p.mana = float(pl["mana"])
			p.mana_changed.emit(p.mana, p.max_mana)
		if pl.has("keys"):
			Game.add_item("key", int(pl["keys"]) - Game.item_count("key"))
		if pl.has("unlock"):                       # ветки развития: открыть узлы (опыта даётся сколько нужно)
			Game.progress = {"xp": 99999, "unlocked": (pl["unlock"] as Array).duplicate()}
			Game.changed.emit()
	if s.has("expect"):
		_check(s["expect"], p.debug_state())
	if s.has("expect_enemy"):
		var ee: Dictionary = (s["expect_enemy"] as Dictionary).duplicate()
		var node := _actor(str(ee.get("name", "")))
		ee.erase("name")
		if node == null or not node.has_method("debug_state"):
			_fails.append("t=%.2f: нет врага %s" % [_t, str(s["expect_enemy"].get("name", ""))])
		else:
			_check(ee, node.call("debug_state"))
	if s.has("set_flag"):
		var sf: Dictionary = s["set_flag"]
		for k in sf.keys():
			Game.set_flag(str(k), bool(sf[k]))
	if s.has("set_quest"):         # {"set_quest": {"bell": 1}} — этап задания (сюжетные триггеры)
		var sq: Dictionary = s["set_quest"]
		for k in sq.keys():
			Game.set_quest(str(k), int(sq[k]))
	if s.has("expect_flag"):
		var ef: Dictionary = s["expect_flag"]
		for k in ef.keys():
			if Game.has_flag(str(k)) != bool(ef[k]):
				_fails.append("t=%.2f: флаг %s ожидался %s" % [_t, str(k), str(ef[k])])
				printerr("SCENARIO FAIL флаг " + str(k))
	if s.has("expect_game"):
		var eg: Dictionary = s["expect_game"]
		var st := {"level": str(arena.id), "hp_bonus": Game.hp_bonus,
			"intro": arena.has_method("intro_playing") and bool(arena.call("intro_playing")),
			"day": Game.day, "hour": Game.clock, "house_level": Game.house_level, "fed": Game.fed,
			"hp": arena.player.hp if arena.player != null else 0, "xp": int(Game.progress.get("xp", 0))}
		for it in Game.chest.keys():
			st["chest_" + str(it)] = Game.chest[it]
		for it in Game.items.keys():
			st["item_" + str(it)] = Game.items[it]
		for sp in ["fire", "wind", "ward", "heal", "golem"]:
			st["spell_" + sp] = Game.knows(sp)
		for k in eg.keys():
			var base := str(k).trim_suffix("_min").trim_suffix("_max").trim_suffix("_not")
			if base.begins_with("quest_"):
				st[base] = Game.quest(base.trim_prefix("quest_"))
			elif base.begins_with("item_") and not st.has(base):
				st[base] = 0
			elif base.begins_with("flag_"):
				st[base] = Game.has_flag(base.trim_prefix("flag_"))
		if arena.dialogue != null:
			var ds := arena.dialogue.debug_state()
			st["talking"] = ds["open"]
			st["speaker"] = ds["speaker"]
			st["line"] = ds["line"]
			st["options"] = ds["options"]
			st["voice"] = ds.get("voice", false)
		if arena.story != null:       # сюжетные субтитры: текст на экране и последняя отметка задания
			st["story_text"] = arena.story.subs.current_text()
			st["story_notice"] = arena.story.subs.notice_text()
		var chains := arena.get_tree().get_nodes_in_group(SwingingChain.GROUP)   # цепи в любом уровне (склеп, пещеры)
		if not chains.is_empty():
			var hits := 0
			for ch in chains:
				hits += (ch as SwingingChain).hits
			st["chains"] = chains.size()
			st["chain_hits"] = hits
		if arena.has_method("debug_level_state"):   # своё состояние уровня (трава верхнего мира: fol_*)
			st.merge(arena.call("debug_level_state"), true)
		_check(eg, st)
	if s.has("expect_gone") and _actor(str(s["expect_gone"])) != null:
		_fails.append("t=%.2f: %s должен был исчезнуть" % [_t, str(s["expect_gone"])])
	_write({"t": snappedf(_t, 0.01), "step": s}.merged(p.debug_state()))
	if s.has("shot"):
		await _shot(str(s["shot"]))
	if bool(s.get("end", false)):
		_finish()


var _cam: Camera3D


## Обзорная камера для снимков: {"from": [x,y,z], "to": [x,y,z], "fov": 60}; "hero" — снова камера героя.
func _camera_step(c) -> void:
	if c is Dictionary:
		if _cam == null:
			_cam = Camera3D.new()
			_cam.far = 600.0
			_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			arena.add_child(_cam)
		var f: Array = c["from"]
		var t: Array = c["to"]
		_cam.fov = float(c.get("fov", 60.0))
		_cam.look_at_from_position(Vector3(float(f[0]), float(f[1]), float(f[2])), Vector3(float(t[0]), float(t[1]), float(t[2])))
		_cam.make_current()
		arena.set_overview(bool(c.get("overview", true)))     # false — потолок склепа на месте (красивые кадры)
	elif arena.camera_rig != null:
		arena.camera_rig.camera.make_current()
		arena.set_overview(false)


func _actor(nm: String) -> Node:
	for n in arena.get_children():
		if str(n.name) == nm:
			return n
	return null


func _enemy_step(e: Dictionary) -> void:
	var node := _actor(str(e.get("name", "")))
	if node == null:
		_fails.append("t=%.2f: нет врага %s" % [_t, str(e.get("name", ""))])
		return
	if e.has("freeze") and "frozen" in node:
		node.set("frozen", bool(e["freeze"]))
	if e.has("teleport"):
		var tp: Array = e["teleport"]
		(node as Node3D).global_position = Vector3(float(tp[0]), float(tp[1]), float(tp[2]))
		if node is CharacterBody3D:
			(node as CharacterBody3D).velocity = Vector3.ZERO
		(node as Node3D).reset_physics_interpolation()
	if e.has("hp") and "hp" in node:
		node.set("hp", int(e["hp"]))
	if bool(e.get("kill", false)) and node.has_method("take_hit"):
		node.call("take_hit", {"source": arena.player, "damage": 9999, "poise": 0, "knockback": 0.0, "kind": "script", "pos": (node as Node3D).global_position + Vector3.UP})
	if bool(e.get("face_player", false)) and "facing_yaw" in node:
		node.set("facing_yaw", PlayerRules.yaw_of(arena.player.global_position - (node as Node3D).global_position))
	if e.has("attack") and "atk_id" in node:
		node.set("atk_id", str(e["attack"]))
	match str(e.get("do", "")):
		"attack":
			node.call("start_attack_now")


## Проверка состояния: ключ как есть — равенство; <ключ>_min / _max — числовые границы; <ключ>_not — неравенство.
## x, y, z — координаты героя (из pos).
func _check(exp: Dictionary, st: Dictionary) -> void:
	var s := st.duplicate()
	var pos: Array = st.get("pos", [0, 0, 0])
	s["x"] = pos[0]
	s["y"] = pos[1]
	s["z"] = pos[2]
	for k in exp.keys():
		var want = exp[k]
		var key := str(k)
		var good := true
		var base := key
		if key.ends_with("_min") or key.ends_with("_max"):
			base = key.substr(0, key.length() - 4)
			if not s.has(base):
				good = false
			elif key.ends_with("_min"):
				good = float(s[base]) >= float(want)
			else:
				good = float(s[base]) <= float(want)
		elif key.ends_with("_not"):
			base = key.substr(0, key.length() - 4)
			good = s.has(base) and str(s[base]) != str(want)
		else:
			good = s.has(key) and _same(s[key], want)
		if not good:
			var msg := "t=%.2f: %s ожидалось %s, есть %s" % [_t, key, str(want), str(s.get(base, s))]
			_fails.append(msg)
			printerr("SCENARIO FAIL " + msg)


## Снимок: на время снимка игра стоит на паузе, чтобы шаги сценария не сдвигались по времени.
func _same(a, b) -> bool:
	var num := [TYPE_INT, TYPE_FLOAT]
	if typeof(a) in num and typeof(b) in num:
		return is_equal_approx(float(a), float(b))
	return str(a) == str(b)


func _shot(nm: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := get_tree()
	var was := tree.paused
	tree.paused = true
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := out_dir.path_join(nm + ".png")
	img.save_png(path)
	tree.paused = was
	_skip_frames = 3    # кадры с сохранением снимка в замер не идут
	print("снимок: ", path)


func _finish() -> void:
	_done = true
	for a in InputMap.get_actions():
		if Input.is_action_pressed(a):
			Input.action_release(a)
	var passed := _fails.is_empty()
	_write({"t": snappedf(_t, 0.01), "result": "pass" if passed else "fail", "fails": _fails})
	if _log != null:
		_log.close()
	print("SCENARIO %s %s (%d проверок не прошло)" % ["PASS" if passed else "FAIL", name_, _fails.size()])
	finished.emit(passed)


## Замер кадров (INTEGRATION_AND_PLAYTEST §7): среднее и худшее время кадра с прошлой строки (мс), вызовы отрисовки,
## видеопамять (МБ); в первой строке — время от запуска движка до игры (мс).
var _frame_sum := 0.0
var _frame_n := 0
var _frame_max := 0.0
var _load_logged := false
var _skip_frames := 0


func _process(dt: float) -> void:
	if _skip_frames > 0:
		_skip_frames = maxi(0, _skip_frames - 1)
		return
	_frame_sum += dt
	_frame_n += 1
	_frame_max = maxf(_frame_max, dt)


func _perf_row() -> Dictionary:
	var row := {
		"ms": snappedf(1000.0 * _frame_sum / maxi(1, _frame_n), 0.01),
		"ms_max": snappedf(1000.0 * _frame_max, 0.01),
		"draw": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"vram_mb": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1),
	}
	if not _load_logged:
		_load_logged = true
		row["load_ms"] = Time.get_ticks_msec()
	_frame_sum = 0.0
	_frame_n = 0
	_frame_max = 0.0
	return row


func _write(d: Dictionary) -> void:
	if _log != null:
		_log.store_line(JSON.stringify(d))
		_log.flush()


static func _as_list(v) -> Array:
	if v is Array:
		return v
	if str(v) == "":
		return []
	return [str(v)]

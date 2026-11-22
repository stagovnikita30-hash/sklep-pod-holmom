extends Node
## Тесты правил без окна: tools/check.bat запускает эту сцену с --headless.
## Каждый тест возвращает true в конце; если тест упал с ошибкой скрипта — он считается проваленным.
## Новый тест — функция test_* и строка в TESTS.

var passed := 0
var failed := 0
var _current := ""

const TESTS := [
	"test_scripts_compile", "test_content_loads", "test_secret_words_hook", "test_dialogue_queue", "test_audio_rules",
	"test_audio_data", "test_trace_crash",
	"test_input_setup", "test_player_rules", "test_lock_rules", "test_input_buffer", "test_player_data",
	"test_actor_view_anim",
]


func _ready() -> void:
	print("Приключение: тесты правил")
	for t in TESTS:
		_current = t
		var before := failed
		var r = call(t)
		if r != true:
			failed += 1
			printerr("FAIL %s: тест не дошёл до конца (ошибка скрипта)" % t)
		elif failed == before:
			print("  ok  ", t)
	print("Итого: %d проверок прошло, %d упало" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)


func ok(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		printerr("FAIL %s: %s" % [_current, msg])


func eq(a, b, msg: String) -> void:
	ok(a == b, "%s (ожидалось %s, получено %s)" % [msg, str(b), str(a)])


## Каждый скрипт в src/ компилируется (с автозагрузками — в отличие от --check-only).
func test_scripts_compile() -> bool:
	var files: Array = []
	_collect_gd("res://src", files)
	ok(files.size() >= 15, "найдены скрипты в src/ (%d)" % files.size())
	for path in files:
		var s := load(path) as GDScript
		ok(s != null and s.can_instantiate(), "скрипт компилируется: " + str(path))
	return true


func _collect_gd(dir: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		_collect_gd(dir + "/" + d, out)


## Все файлы data/ читаются без ошибок.
func test_content_loads() -> bool:
	Content.reload()
	ok(Content.errors.is_empty(), "ошибки контента: " + "; ".join(PackedStringArray(Content.errors)))
	ok(not Content.audio_cfg.is_empty(), "профили звуков загружены")
	ok((Content.secret_words.get("words", []) as Array).size() >= 5, "в секретных словах не меньше 5 мест")
	return true


## Секретное слово переименовывает врага или предмет, пустые записи ничего не меняют.
func test_secret_words_hook() -> bool:
	var keep_words = Content.secret_words.duplicate(true)
	var keep_enemies = Content.enemies.duplicate(true)
	var enemy_id := ""
	for id in Content.enemies.keys():
		if typeof(Content.enemies[id]) == TYPE_DICTIONARY:
			enemy_id = id
			break
	ok(enemy_id != "", "есть хотя бы один враг в данных")
	eq(Content.secret_list().size(), 0, "пустые слова не считаются")
	Content.secret_words = {"words": [{"word": "маяк", "enemy": enemy_id, "name": "Маячник"}]}
	Content._apply_secret_words()
	eq(Content.secret_list().size(), 1, "заполненное слово видно")
	eq(str(Content.enemies[enemy_id].get("name", "")), "Маячник", "слово переименовало врага")
	Content.secret_words = keep_words
	Content.enemies = keep_enemies
	return true


func test_dialogue_queue() -> bool:
	var q := DialogueQueue.new()
	var a := {"speaker": "npc", "text": "Раз", "duration": 1.0, "priority": "normal"}
	var b := {"speaker": "npc", "text": "Два", "duration": 1.0, "priority": "normal"}
	var fon := {"speaker": "npc", "text": "Ай", "priority": "ambient"}
	ok(q.push(a), "первая принята")
	ok(q.push(b), "вторая ждёт")
	ok(not q.push(fon), "фон не встаёт в очередь")
	var ev := q.tick(0.1)
	ok(ev.size() == 1 and ev[0]["type"] == "start", "старт первой")
	ev = q.tick(1.0)
	ok(ev.size() == 1 and ev[0]["type"] == "start" and ev[0]["line"]["text"] == "Два", "вторая без паузы")
	ev = q.tick(1.1)
	ok(ev.size() == 1 and ev[0]["type"] == "idle" and q.is_idle(), "после последней — idle")
	q.push(a)
	q.tick(0.1)
	var story := {"speaker": "npc", "text": "Сюжет", "duration": 2.0, "priority": "story"}
	ok(q.push(story), "сюжетная принята")
	ok(q.current["text"] == "Сюжет", "сюжетная прервала обычную")
	q.clear()
	ok(q.is_idle(), "clear")
	return true


func test_audio_rules() -> bool:
	var cfg := Content.audio_cfg
	ok(int(AudioRules.profile(cfg, "nonexistent_sound")["priority"]) == 1, "неизвестный звук — defaults")
	for n in [2, 3, 5]:
		for last in range(n):
			var seen := {}
			for k in 100:
				var v := AudioRules.pick_variant(n, last, k / 100.0)
				ok(v != last and v >= 0 and v < n, "вариант %d из %d после %d" % [v, n, last])
				seen[v] = true
			ok(seen.size() == n - 1, "достижимы все варианты кроме прошлого (%d, %d)" % [n, last])
	var pr := {"pitch": [0.9, 1.1], "vol": [-3.0, 0.0]}
	var lo := AudioRules.jitter(pr, 0.0, 0.0)
	var hi := AudioRules.jitter(pr, 1.0, 1.0)
	ok(is_equal_approx(lo["pitch"], 0.9) and is_equal_approx(hi["pitch"], 1.1), "разброс высоты в границах")
	return true


func test_audio_data() -> bool:
	var cfg := Content.audio_cfg
	ok(int(cfg.get("pool", 0)) >= 8, "в пуле не меньше 8 каналов")
	for ev in cfg.get("events", {}).keys():
		var found := false
		for ext in Audio.EXTS:
			found = found or ResourceLoader.exists("res://audio/sfx/%s.%s" % [ev, ext])
		ok(found, "для события %s есть файл в audio/sfx" % ev)
	return true


## Все действия ввода созданы, WASD — по физическим клавишам, повторная установка не дублирует.
func test_input_setup() -> bool:
	InputSetup.install()
	InputSetup.install()
	for a in ["move_forward", "move_back", "move_left", "move_right", "sprint", "roll", "lock", "attack", "block", "grab", "interact", "spell_1", "spell_4"]:
		ok(InputMap.has_action(a), "есть действие " + a)
	var w := InputEventKey.new()
	w.physical_keycode = KEY_W
	ok(InputMap.event_is_action(w, "move_forward", true), "W (физическая) — вперёд")
	var n := 0
	for e in InputMap.action_get_events("move_forward"):
		if e is InputEventKey and (e as InputEventKey).physical_keycode == KEY_W:
			n += 1
	eq(n, 1, "W не продублировано при повторной установке")
	return true


func test_player_rules() -> bool:
	var cfg := {"walk_speed": 2.0, "run_speed": 5.0, "sprint_speed": 7.5, "walk_input": 0.5, "accel": 10.0, "decel": 20.0,
		"air_accel": 3.0, "turn_rate": 14.0, "roll_iframes": [0.05, 0.4], "roll_time": 0.5, "roll_speed": 8.0, "roll_end_speed": 3.0,
		"auto_jump_min_speed": 3.0, "anim_speeds": {"Walk": 2.0, "Jog_Fwd": 5.0, "Sprint": 7.5}}
	# сглаживание не зависит от FPS: 60 шагов по 1/60 = 30 шагов по 1/30
	var a := 0.0
	for i in 60:
		a = lerpf(a, 1.0, PlayerRules.smooth(5.0, 1.0 / 60.0))
	var b := 0.0
	for i in 30:
		b = lerpf(b, 1.0, PlayerRules.smooth(5.0, 1.0 / 30.0))
	ok(absf(a - b) < 0.001, "сглаживание одинаково при 60 и 30 к/с (%.4f / %.4f)" % [a, b])
	eq(PlayerRules.target_speed(0.0, false, cfg), 0.0, "без ввода стоим")
	eq(PlayerRules.target_speed(0.3, true, cfg), 2.0, "слабый наклон — шаг даже со спринтом")
	eq(PlayerRules.target_speed(1.0, false, cfg), 5.0, "полный наклон — бег")
	eq(PlayerRules.target_speed(1.0, true, cfg), 7.5, "спринт")
	# камера смотрит на -Z (yaw 0): «вперёд» — это -Z, «вправо» — +X
	ok(PlayerRules.cam_relative(Vector2(0, -1), 0.0).distance_to(Vector3(0, 0, -1)) < 0.001, "вперёд от камеры с yaw 0 — это -Z")
	ok(PlayerRules.cam_relative(Vector2(1, 0), 0.0).distance_to(Vector3(1, 0, 0)) < 0.001, "вправо — +X")
	ok(PlayerRules.cam_relative(Vector2(0, -1), PI * 0.5).distance_to(Vector3(-1, 0, 0)) < 0.001, "камера повернулась влево — вперёд стало -X")
	eq(snappedf(PlayerRules.yaw_of(Vector3(0, 0, -1)), 0.001), 0.0, "yaw взгляда на -Z — 0")
	# разгон и разворот: разворот на 90° почти не теряет скорость
	var v := Vector3(5, 0, 0)
	for i in 20:
		v = PlayerRules.approach(v, Vector3(0, 0, -5), 1.0 / 60.0, cfg, true)
	ok(v.length() > 4.5 and v.normalized().dot(Vector3(0, 0, -1)) > 0.9, "разворот на 90° за треть секунды без потери скорости: " + str(v))
	var s := Vector3(5, 0, 0)
	for i in 6:
		s = PlayerRules.approach(s, Vector3.ZERO, 1.0 / 60.0, cfg, true)
	ok(s.length() < 5.0 and s.length() > 2.5 and s.normalized().dot(Vector3.RIGHT) > 0.99, "торможение по прямой")
	var air := PlayerRules.approach(Vector3.ZERO, Vector3(5, 0, 0), 0.1, cfg, false)
	ok(absf(air.length() - 0.3) < 0.001, "в воздухе разгон слабый")
	ok(not PlayerRules.roll_invulnerable(0.0, cfg) and PlayerRules.roll_invulnerable(0.2, cfg) and not PlayerRules.roll_invulnerable(0.45, cfg), "окно неуязвимости переката")
	ok(PlayerRules.roll_speed_at(0.0, cfg) == 8.0 and absf(PlayerRules.roll_speed_at(0.5, cfg) - 3.0) < 0.001, "скорость переката спадает")
	ok(PlayerRules.should_auto_jump(true, false, 5.0, 0.0, cfg), "сбежал с края на бегу — прыжок")
	ok(not PlayerRules.should_auto_jump(true, false, 1.0, 0.0, cfg), "сошёл шагом — просто падает")
	ok(not PlayerRules.should_auto_jump(false, false, 5.0, 0.0, cfg), "уже в воздухе — без второго прыжка")
	eq(PlayerRules.locomotion_clip(0.0, cfg)[0], "Idle", "стоя — стойка")
	eq(PlayerRules.locomotion_clip(2.0, cfg)[0], "Walk", "шаг")
	eq(PlayerRules.locomotion_clip(5.0, cfg)[0], "Jog_Fwd", "бег")
	eq(PlayerRules.locomotion_clip(7.5, cfg)[0], "Sprint", "спринт")
	ok(absf(float(PlayerRules.locomotion_clip(5.0, cfg)[1]) - 1.0) < 0.001, "бег на родной скорости клипа — без ускорения")
	return true


func test_lock_rules() -> bool:
	var cfg := {"range": 15.0, "cone_deg": 60.0, "break_dist": 20.0, "lost_sight_sec": 1.0}
	var cam := Vector3(0, 2, 4)
	var fwd := Vector3(0, 0, -1)
	var me := Vector3.ZERO
	var c := [
		{"id": "behind", "pos": Vector3(0, 1, 6), "visible": true},
		{"id": "far", "pos": Vector3(0, 1, -30), "visible": true},
		{"id": "side", "pos": Vector3(4, 1, -5), "visible": true},
		{"id": "center", "pos": Vector3(0.3, 1, -8), "visible": true},
		{"id": "hidden", "pos": Vector3(0, 1, -3), "visible": false},
	]
	eq(LockRules.pick(cam, fwd, me, c, cfg), 3, "берём ближайшего к центру взгляда, а не позади, не за пределом и не скрытого")
	var only_side := [c[0], c[2]]
	eq(LockRules.pick(cam, fwd, me, only_side, cfg), 1, "в конусе 60° только боковой — берём его")
	eq(LockRules.pick(cam, fwd, me, [c[0], c[1], c[4]], cfg), -1, "нет подходящих — никого")
	ok(not LockRules.should_break(me, Vector3(0, 0, -10), 0.0, cfg), "10 м и виден — держим")
	ok(LockRules.should_break(me, Vector3(0, 0, -21), 0.0, cfg), "дальше 20 м — отпускаем")
	ok(LockRules.should_break(me, Vector3(0, 0, -5), 1.2, cfg), "не виден дольше секунды — отпускаем")
	var row := [
		{"id": "left", "pos": Vector3(-4, 1, -8), "visible": true},
		{"id": "mid", "pos": Vector3(0, 1, -8), "visible": true},
		{"id": "right", "pos": Vector3(4, 1, -8), "visible": true},
		{"id": "far_right", "pos": Vector3(8, 1, -8), "visible": true},
	]
	eq(LockRules.switch_to(me, row[1]["pos"], row, 1, cfg), 2, "вправо — ближайший справа")
	eq(LockRules.switch_to(me, row[1]["pos"], row, -1, cfg), 0, "влево — левый")
	eq(LockRules.switch_to(me, row[0]["pos"], [row[0]], 1, cfg), -1, "некуда переключаться")
	return true


func test_input_buffer() -> bool:
	var b := InputBuffer.new(0.15)
	b.push("roll", 1.0)
	ok(not b.consume("attack", 1.05), "чужое действие не срабатывает")
	ok(b.consume("roll", 1.1), "перекат в пределах окна срабатывает")
	ok(not b.consume("roll", 1.12), "второй раз — нет (буфер очищен)")
	b.push("roll", 2.0)
	ok(not b.consume("roll", 2.2), "через 0,2 с нажатие забыто")
	b.push("roll", 3.0)
	b.push("attack", 3.05)
	ok(not b.consume("roll", 3.06) and b.consume("attack", 3.07), "последнее нажатие вытесняет прежнее")
	return true


## data/player.json на месте, модель героя есть, клипы для движения есть в библиотеке анимаций.
func test_player_data() -> bool:
	var cfg := Content.load_json("res://data/player.json")
	ok(not cfg.is_empty(), "data/player.json читается")
	ok(ResourceLoader.exists(str(cfg.get("model", ""))), "модель героя есть: " + str(cfg.get("model", "")))
	var lib := AnimLib.get_lib()
	ok(lib.ok, "библиотека движений UAL загружена")
	for clip in ["Idle", "Walk", "Jog_Fwd", "Sprint", "Roll", "Jump_Start", "Jump", "Jump_Land"]:
		ok(lib.anims.has(clip), "клип есть: " + clip)
	ok(float(cfg.get("sprint_speed", 0)) > float(cfg.get("run_speed", 0)) and float(cfg.get("run_speed", 0)) > float(cfg.get("walk_speed", 0)), "шаг < бег < спринт")
	var w: Array = cfg.get("roll_iframes", [])
	ok(w.size() == 2 and float(w[1]) - float(w[0]) >= 0.3 and float(w[1]) - float(w[0]) <= 0.45, "неуязвимость переката 300–450 мс")
	return true


## Запечённые клипы находят кости модели и двигают их (не Т-поза).
func test_actor_view_anim() -> bool:
	var v := ActorView.new()
	add_child(v)
	ok(v.setup("res://art/models/student.glb", 1.75), "модель героя загружена")
	ok(v.skeleton != null and v.player != null, "есть скелет и проигрыватель")
	if v.player == null:
		v.queue_free()
		return true
	for clip in ["Idle", "Walk", "Jog_Fwd", "Roll"]:
		ok(v.has_clip(clip), "клип запечён: " + clip)
	var anim := v.player.get_animation("Walk")
	var root := v.model
	var bad := 0
	for t in anim.get_track_count():
		var path := anim.track_get_path(t)
		var node := root.get_node_or_null(NodePath(str(path).get_slice(":", 0)))
		var bone := str(path).get_slice(":", 1)
		if node == null or not (node is Skeleton3D) or (node as Skeleton3D).find_bone(bone) < 0:
			bad += 1
			if bad < 3:
				printerr("  дорожка не находит кость: ", path, " от ", root.name)
	eq(bad, 0, "все дорожки клипа находят кости")
	var sk := v.skeleton
	var thigh := sk.find_bone("thigh_l")
	v.play("Walk", 0.0)
	v.player.seek(0.25, true)
	var q1 := sk.get_bone_pose_rotation(thigh)
	v.player.seek(0.6, true)
	var q2 := sk.get_bone_pose_rotation(thigh)
	ok(q1.angle_to(q2) > 0.1, "нога в шаге двигается (%.3f рад)" % q1.angle_to(q2))
	var arm := sk.find_bone("upperarm_l")
	v.play("Idle", 0.0)
	v.player.seek(0.5, true)
	var g := sk.get_bone_global_pose(arm)
	var lower := sk.get_bone_global_pose(sk.find_bone("lowerarm_l"))
	var dir := (lower.origin - g.origin).normalized()
	ok(dir.y < -0.5, "в стойке рука опущена, а не в стороны (направление %s)" % str(dir))
	v.queue_free()
	return true


## «Чёрный ящик»: след без отметки выхода сохраняется как след падения, с отметкой — нет; копий не больше пяти.
func test_trace_crash() -> bool:
	var dir := "user://test_trace"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(dir + "/" + f))
	var path := dir + "/trace.log"
	var f1 := FileAccess.open(path, FileAccess.WRITE)
	f1.store_line("ev start")
	f1.store_line(Trace.EXIT_MARK)
	f1.close()
	eq(Trace.keep_crash(path, dir), "", "нормальный выход — копии нет")
	for i in 7:
		var f2 := FileAccess.open(path, FileAccess.WRITE)
		f2.store_line("ev start %d" % i)
		f2.close()
		ok(Trace.keep_crash(path, dir) != "", "без отметки выхода — копия следа падения")
	var n := 0
	for f in DirAccess.get_files_at(dir):
		if f.begins_with("trace_crash_"):
			n += 1
	eq(n, Trace.MAX_CRASH, "хранится не больше %d следов падения" % Trace.MAX_CRASH)
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(dir + "/" + f))
	return true

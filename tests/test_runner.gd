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
	"test_element_rules", "test_enemy_kinds", "test_input_setup", "test_player_rules", "test_lock_rules", "test_input_buffer", "test_player_data",
	"test_actor_view_anim",
	"test_combat_phases", "test_combat_defend", "test_combat_misc", "test_attack_tokens", "test_combat_data", "test_hitstop",
	"test_kaykit_view", "test_impact",
	"test_spell_rules", "test_spell_data", "test_game_state", "test_yard", "test_crypt_rules", "test_boss_rules",
	"test_dtl", "test_dialogue_files", "test_trials", "test_world_traps", "test_world_bounds", "test_contract_rooms", "test_save_roundtrip",
	"test_render_rules", "test_render_look", "test_water_presets", "test_bodies",
	"test_story_rules", "test_quest_rules", "test_story_data", "test_story_director",
	"test_char_rig", "test_custom_bodies", "test_char_bodies_proportions", "test_progression", "test_heir", "test_jump_dash_data", "test_npc_cart_collision",
	"test_worldgen_seed", "test_worldgen_relief", "test_worldgen_roads", "test_worldgen_landmarks", "test_worldgen_houses",
	"test_worldgen_bridges", "test_horse_rules",
	"test_foliage_data", "test_foliage_rules", "test_foliage_meshes", "test_foliage_trample", "test_foliage_masks",
	"test_foliage_meadow", "test_foliage_clear",
	"test_living_data", "test_death_sound_rules", "test_spawn_rules", "test_spawn_director", "test_door_curve", "test_cave_vestibule",
	"test_model_overrides",
	"test_custom_models_fit",
	"test_camera_rules", "test_sword_arc", "test_ricochet_rules", "test_vampire_rules", "test_archetype_rules",
	"test_spawn_push_out", "test_explosion_falloff", "test_death_fx_style", "test_death_voice_class", "test_combat_lab_data",
	"test_dungeon_puzzles", "test_victim_rules", "test_cave_sdf", "test_cave_mesher", "test_dungeon_data",
	"test_light_budget_rules", "test_dungeon_props", "test_cave_pbr_look", "test_dress_rules", "test_drip_plate_rules",
	"test_dark_door_rules",
]


func _ready() -> void:
	print("Приключение: тесты правил")
	for t in TESTS:
		_current = t
		var before := failed
		var r = await call(t)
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
	for a in ["move_forward", "move_back", "move_left", "move_right", "sprint", "roll", "lock", "attack", "block", "grab", "interact", "spell_1", "spell_4", "feed", "throw"]:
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
		"auto_jump_min_speed": 3.0, "anim_speeds": {"Walk": 0.6, "Jog_Slow": 1.9, "Jog_Fwd": 3.5, "walk_max": 1.2, "jog_max": 3.4}}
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
	eq(PlayerRules.locomotion_clip(1.0, cfg)[0], "Walk", "шаг")
	eq(PlayerRules.locomotion_clip(2.0, cfg)[0], "Jog_Slow", "трусца")
	eq(PlayerRules.locomotion_clip(5.0, cfg)[0], "Jog_Fwd", "бег")
	eq(PlayerRules.locomotion_clip(7.5, cfg)[0], "Jog_Fwd", "спринт — быстрый бег")
	ok(absf(float(PlayerRules.locomotion_clip(3.5, cfg)[1]) - 1.0) < 0.001, "бег на родной скорости клипа — без ускорения")
	return true


func test_element_rules() -> bool:
	eq(ElementRules.element_of("fire"), "fire", "огонь — огонь")
	eq(ElementRules.element_of("light3"), "blade", "удар мечом — меч")
	eq(ElementRules.element_of("counter"), "blade", "контратака — меч")
	eq(ElementRules.element_of("script"), "", "служебный удар — без стихии")
	var gob := {"weak": ["fire"], "resist": ["blade"], "immune": ["wind"]}
	eq(ElementRules.scale("fire", gob), 2.0, "слабость — вдвое")
	eq(ElementRules.scale("blade", gob), 0.5, "стойкость — вполовину")
	eq(ElementRules.scale("wind", gob), 0.0, "неуязвимость — ноль")
	eq(ElementRules.scale("blade", {}), 1.0, "без особенностей — как есть")
	var a := ElementRules.apply(1, 0.5, 0.0)
	eq(int(a["damage"]), 0, "первый удар мечом по стойкому — не проходит")
	var b := ElementRules.apply(1, 0.5, float(a["frac"]))
	eq(int(b["damage"]), 1, "второй — проходит (дробь накопилась)")
	ok(float(b["frac"]) < 0.01, "дробь обнулилась")
	eq(int(ElementRules.apply(2, 2.0, 0.0)["damage"]), 4, "огонь по слабому — 4")
	ok(Hazard.inside(Vector3.ZERO, 1.8, Vector3(1.0, 0.1, 1.0)), "в луже")
	ok(not Hazard.inside(Vector3.ZERO, 1.8, Vector3(2.0, 0.0, 0.5)), "мимо лужи")
	ok(not Hazard.inside(Vector3.ZERO, 1.8, Vector3(0.0, 2.0, 0.0)), "над лужей (прыжок с уступа) — не жжёт")
	return true


## Модель есть: путь .glb или тело капитана «char:<id>» (этап 9: профиль и его .glb).
func _model_exists(path: String) -> bool:
	if path.begins_with("char:"):
		path = str(CharRig.profile(path.trim_prefix("char:")).get("glb", ""))
	return path != "" and ResourceLoader.exists(path)


## Каждый тип врага: модель есть, все клипы из его данных находятся в модели (иначе удар молча не играется).
func test_enemy_kinds() -> bool:
	var defs: Dictionary = Content.load_json("res://data/combat.json").get("enemies", {})
	var views := {}
	for kind in defs:
		var d: Dictionary = defs[kind]
		var look := Enemy.look_of(d)
		var path := str(look.get("base", d.get("model", "")))
		ok(_model_exists(path), "%s: модель %s" % [kind, path])
		if not views.has(path):
			var v := ActorView.new()
			add_child(v)
			v.setup(path, 1.8, 180.0)
			views[path] = v
		var view: ActorView = views[path]
		var clips := ["Idle", "Walk", "Jog_Fwd", "Hit_Chest", "Hit_Head", "Death01", "Sword_Idle"]
		if bool(d.get("boss", false)):
			clips.append(str(d.get("taunt_clip", "Taunt_Longer")))
			clips.append("2H_Melee_Idle")
		var atks: Array = []
		if d.has("attack"):
			atks.append(d["attack"])
		for k in d.get("attacks", {}):
			atks.append(d["attacks"][k])
		if d.has("shoot"):
			atks.append(d["shoot"])
		for a in atks:
			for key in ["clip", "hold_clip", "release_clip", "parry_clip", "throw_clip"]:
				if (a as Dictionary).has(key):
					clips.append(str(a[key]))
		for c in clips:
			ok(view.has_clip(c), "%s: клип %s есть в модели" % [kind, c])
		if not look.is_empty():
			ok(float(look.get("height", 0.0)) > 0.0, "%s: облик %s с ростом" % [kind, str(d["look"])])
	for v in views.values():
		(v as Node).queue_free()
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
	ok(LockRules.is_away(Vector3(0, 0, -5), Vector3(0, 0, 1)), "давим назад от цели — убегаем")
	ok(not LockRules.is_away(Vector3(0, 0, -5), Vector3(1, 0, 0)), "вбок от цели — не убегаем (кружим)")
	ok(not LockRules.is_away(Vector3(0, 0, -5), Vector3.ZERO), "стоим — не убегаем")
	ok(LockRules.should_flee(0.2, true, 3.0, cfg), "Shift от цели — сразу отпускаем")
	ok(not LockRules.should_flee(0.5, false, 5.0, cfg), "пятимся близко без бега — держим (отход в бою)")
	ok(LockRules.should_flee(1.1, false, 9.0, cfg), "пятимся дальше 8 м больше секунды — отпускаем")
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
	var hero_model := str(cfg.get("model", ""))
	if hero_model.begins_with("char:"):
		hero_model = str(CharRig.profile(hero_model.trim_prefix("char:")).get("glb", ""))
	ok(ResourceLoader.exists(hero_model), "модель героя есть: " + hero_model)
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
	ok(v.setup("res://tests/fixtures/student.glb", 1.75), "модель героя загружена")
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


func test_combat_phases() -> bool:
	var atk := {"startup": 0.14, "active": 0.1, "recovery": 0.3, "chain_from": 0.35}
	ok(absf(CombatRules.total(atk) - 0.54) < 0.0001, "длительность удара")
	eq(CombatRules.phase(0.0, atk), "startup", "начало — замах")
	eq(CombatRules.phase(0.15, atk), "active", "удар")
	eq(CombatRules.phase(0.3, atk), "recovery", "восстановление")
	eq(CombatRules.phase(0.6, atk), "done", "конец")
	ok(not CombatRules.can_chain(0.3, atk), "в начале восстановления связки нет")
	ok(CombatRules.can_chain(0.36, atk), "с 35% восстановления — можно следующий удар")
	var attacks := {"light1": {"next": "light2"}, "light2": {"next": "light3"}, "light3": {"next": ""}, "heavy": {}}
	eq(CombatRules.next_attack("", 0.1, attacks, 0.32), "light1", "короткое нажатие — первый удар")
	eq(CombatRules.next_attack("", 0.4, attacks, 0.32), "heavy", "держал кнопку — сильный")
	eq(CombatRules.next_attack("light1", 0.0, attacks, 0.32), "light2", "связка 1 → 2")
	eq(CombatRules.next_attack("light3", 0.0, attacks, 0.32), "", "после третьего — пауза")
	return true


func test_combat_defend() -> bool:
	var blk := {"parry_window": 0.22, "parry_spam_window": 0.117, "spam_gap": 0.5}
	# щит поднят за 0,1 с до удара — парирование; за 0,5 с — блок; без щита — попадание
	eq(CombatRules.defend(10.0, true, 9.9, 0.0, true, blk), "parry", "щит только что поднят — парирование")
	eq(CombatRules.defend(10.0, true, 9.5, 0.0, true, blk), "block", "щит держат давно — блок")
	eq(CombatRules.defend(10.0, false, 9.9, 0.0, true, blk), "hit", "без щита — попадание")
	eq(CombatRules.defend(10.0, true, 9.9, 0.0, false, blk), "hit", "удар сзади щит не держит")
	# частое нажатие: окно 117 мс вместо 220
	eq(CombatRules.defend(10.0, true, 9.85, 9.6, true, blk), "block", "дёргал щит — 150 мс уже блок, не парирование")
	eq(CombatRules.defend(10.0, true, 9.92, 9.6, true, blk), "parry", "дёргал щит — 80 мс ещё парирование")
	ok(CombatRules.in_guard_arc(Vector3.ZERO, Vector3(0, 0, -1), Vector3(0.5, 0, -2), 120.0), "спереди-сбоку в дуге щита")
	ok(not CombatRules.in_guard_arc(Vector3.ZERO, Vector3(0, 0, -1), Vector3(0, 0, 2), 120.0), "сзади — вне дуги")
	ok(not CombatRules.in_guard_arc(Vector3.ZERO, Vector3(0, 0, -1), Vector3(2, 0, 0.2), 120.0), "сбоку под 95° — вне дуги 120°")
	return true


func test_combat_misc() -> bool:
	var p := CombatRules.poise_hit(3.0, 1.0, 3.0)
	ok(not p["broken"] and p["left"] == 2.0, "равновесие уменьшается")
	p = CombatRules.poise_hit(1.0, 2.0, 3.0)
	ok(p["broken"] and p["left"] == 3.0, "равновесие сбито — ошеломлён, шкала заново")
	var kb := CombatRules.knockback(Vector3.ZERO, Vector3(0, 5, -3), 4.0)
	ok(absf(kb.length() - 4.0) < 0.001 and kb.y == 0.0 and kb.z < 0.0, "отброс горизонтальный, от атакующего")
	ok(CombatRules.sphere_hits_capsule(Vector3(0, 1, -1.0), 0.9, Vector3(0, 0, -1.6), 1.7, 0.35), "сфера удара задевает капсулу рядом")
	ok(not CombatRules.sphere_hits_capsule(Vector3(0, 1, -1.0), 0.9, Vector3(0, 0, -3.5), 1.7, 0.35), "далёкую — нет")
	ok(not CombatRules.sphere_hits_capsule(Vector3(0, 1, -1.0), 0.5, Vector3(0, 3.0, -1.0), 1.7, 0.35), "над головой — нет")
	return true


func test_attack_tokens() -> bool:
	var t := AttackTokens.new({"melee": 1, "ranged": 2})
	ok(t.request(1, "melee"), "первый ближний получает жетон")
	ok(not t.request(2, "melee"), "второй ближний ждёт")
	ok(t.request(1, "melee"), "повторный запрос держателя — да")
	ok(t.request(3, "ranged") and t.request(4, "ranged") and not t.request(5, "ranged"), "дальних — двое")
	t.release(1)
	ok(t.request(2, "melee"), "отдал — следующий получил")
	eq(t.count("ranged"), 2, "счёт дальних")
	return true


## Все удары и враги в data/combat.json заданы полностью и клипы есть в библиотеке.
func test_combat_data() -> bool:
	var c := Content.load_json("res://data/combat.json")
	ok(not c.is_empty(), "data/combat.json читается")
	var v := ActorView.new()
	add_child(v)
	v.setup(str(Content.load_json("res://data/player.json").get("model", "")), 1.8, 180.0)
	var attacks: Dictionary = c.get("player", {}).get("attacks", {})
	for id in ["light1", "light2", "light3", "heavy", "counter"]:
		ok(attacks.has(id), "есть удар " + id)
		var a: Dictionary = attacks.get(id, {})
		for k in ["clip", "startup", "active", "recovery", "damage", "reach", "radius", "hitstop"]:
			ok(a.has(k), "%s.%s задано" % [id, k])
		ok(v.has_clip(str(a.get("clip", ""))), "клип удара %s есть у модели героя: %s" % [id, a.get("clip", "")])
		ok(float(a.get("startup", 0)) + float(a.get("active", 0)) <= CombatRules.total(a), "удар %s: тайминги сходятся" % id)
		ok(float(a.get("hitstop", 0)) <= 0.15, "%s: стоп-кадр не дольше 0,15 с" % id)
	var blk: Dictionary = c["player"]["block"]
	ok(float(blk["parry_window"]) >= 0.2 and float(blk["parry_window"]) <= 0.35, "окно парирования 200–350 мс")
	for k in ["clip", "parry_clip"]:
		ok(v.has_clip(str(blk.get(k, ""))), "клип щита %s есть: %s" % [k, blk.get(k, "")])
	v.queue_free()
	for e in c.get("enemies", {}).keys():
		var d: Dictionary = c["enemies"][e]
		if bool(d.get("boss", false)) or d.has("attacks"):
			continue          # враги с несколькими ударами (босс, громила) — test_boss_rules
		ok(_model_exists(str(Enemy.look_of(d).get("base", d.get("model", "")))), "модель врага %s есть" % e)
		var ev := ActorView.new()
		add_child(ev)
		ok(ev.setup(str(Enemy.look_of(d).get("base", d.get("model", ""))), float(d.get("height", 1.7)), 180.0), "модель врага %s загружается" % e)
		for it in d.get("items", []):
			ok(ResourceLoader.exists(str(it[1])), "предмет врага %s есть: %s" % [e, it[1]])
		var acts: Array = [str(d.get("attack", d.get("shoot", {})).get("clip", ""))] + ([str(d["shoot"].get("release_clip", ""))] if d.has("shoot") else [])
		for nm in acts:
			ok(ev.has_clip(nm), "%s: клип %s есть" % [e, nm])
		ev.queue_free()
		var tele := float(d.get("attack", d.get("shoot", {})).get("telegraph", d.get("shoot", {}).get("draw", 0.0)))
		ok(tele >= 0.34, "%s: замах не короче 340 мс (%.2f)" % [e, tele])
	return true


## Стоп-кадр: два подряд через 30 мс — время возвращается к 1 после более позднего.
func test_hitstop() -> bool:
	Fx.hitstop(0.08)
	await get_tree().create_timer(0.03, true, false, true).timeout
	Fx.hitstop(0.1)   # кончится на 0,13 с — позже первого (0,08)
	ok(Engine.time_scale < 0.5, "во время стоп-кадра время замедлено")
	await get_tree().create_timer(0.065, true, false, true).timeout
	ok(Engine.time_scale < 0.5, "первый таймер не вернул время раньше второго")
	await get_tree().create_timer(0.08, true, false, true).timeout
	ok(is_equal_approx(Engine.time_scale, 1.0), "после последнего стоп-кадра время нормальное")
	Fx.reset()
	return true


## Готовая модель KayKit: видно только нужное оружие, логические имена клипов переводятся, удары и щит на месте.
func test_kaykit_view() -> bool:
	var v := ActorView.new()
	add_child(v)
	ok(v.setup("res://assets/kaykit/adventurers/characters/Knight.glb", 1.8, 180.0), "рыцарь загружен")
	ok(v.scene_mode, "рыцарь — готовая модель с клипами (%d)" % v.player.get_animation_list().size())
	for clip in ["Idle", "Walk", "Jog_Fwd", "Sprint", "Strafe_L", "Strafe_R", "Walk_Back", "Dodge_F", "Dodge_B", "Dodge_L", "Dodge_R",
			"Jump_Start", "Jump", "Jump_Land", "Hit_Chest", "Death01", "Blocking", "Block_Attack", "2H_Melee_Attack_Spin", "Throw"]:
		ok(v.has_clip(clip), "клип рыцаря: " + clip)
	ok(v.player.get_animation(v.resolve("Idle")).loop_mode == Animation.LOOP_LINEAR, "стойка зациклена")
	ok(v.player.get_animation(v.resolve("1H_Melee_Attack_Chop")).loop_mode == Animation.LOOP_NONE, "удар не зациклен")
	ok(absf(v.native_height - 2.5) < 0.6, "высота модели без оружия: %.2f" % v.native_height)
	v.show_items(["1H_Sword", "Badge_Shield"])
	var shown := 0
	for m in ActorView._meshes(v.model):
		if (m as Node).get_parent() is BoneAttachment3D and str((m as Node).get_parent().name).begins_with("handslot") and (m as MeshInstance3D).visible:
			shown += 1
	eq(shown, 2, "в руках только меч и щит")
	v.queue_free()
	return true


## Удар с замедлением: стоп-кадр → замедление → обычное время.
func test_impact() -> bool:
	Fx.impact(0.05, 0.4, 0.06)
	ok(Engine.time_scale < 0.1, "сначала стоп-кадр")
	await get_tree().create_timer(0.08, true, false, true).timeout
	ok(absf(Engine.time_scale - 0.4) < 0.01, "затем замедление (%.2f)" % Engine.time_scale)
	await get_tree().create_timer(0.12, true, false, true).timeout
	ok(is_equal_approx(Engine.time_scale, 1.0), "время вернулось")
	Fx.reset()
	return true


func test_spell_rules() -> bool:
	var m := {"max": 10.0, "regen": 0.5, "regen_delay": 1.5}
	ok(SpellRules.can_cast(2.0, 2.0) and not SpellRules.can_cast(1.9, 2.0), "хватает маны ровно на заклинание")
	ok(SpellRules.regen(3.0, 1.0, 1.0, m) == 3.0, "сразу после заклинания мана не растёт")
	ok(absf(SpellRules.regen(3.0, 1.0, 2.0, m) - 3.5) < 0.001, "через задержку — 0,5 в секунду")
	ok(SpellRules.regen(9.9, 5.0, 5.0, m) == 10.0, "не выше максимума")
	ok(SpellRules.in_cone(Vector3.ZERO, Vector3(0, 0, -1), Vector3(0.5, 0, -4), 6.5, 38.0), "впереди в конусе")
	ok(not SpellRules.in_cone(Vector3.ZERO, Vector3(0, 0, -1), Vector3(4, 0, -1), 6.5, 38.0), "сбоку — вне конуса")
	ok(not SpellRules.in_cone(Vector3.ZERO, Vector3(0, 0, -1), Vector3(0, 0, -8), 6.5, 38.0), "дальше дистанции — вне")
	var a := SpellRules.absorb(2)
	ok(a["absorbed"] and a["left"] == 1, "оберег поглотил, остался один заряд")
	ok(not SpellRules.absorb(0)["absorbed"], "без зарядов не поглощает")
	eq(SpellRules.heal(8, 10, 3), 10, "лечение не выше максимума")
	eq(SpellRules.heal(2, 10, 3), 5, "лечение на 3")
	eq(SpellRules.snap_axis(Vector3(0.3, 0, -0.9)), Vector3(0, 0, -1), "толчок по ближайшей оси")
	var pts := [Vector3(1.0, 0, -6), Vector3(0.2, 0, -8), Vector3(0, 0, -30)]
	eq(SpellRules.best_aim(Vector3.ZERO, Vector3(0, 0, -1), pts, 14.0, 10.0), 1, "наведение: ближе к прицелу, а не к герою")
	eq(SpellRules.best_aim(Vector3.ZERO, Vector3(0, 0, 1), pts, 14.0, 10.0), -1, "наведение: сзади никого")
	return true


## Склеп: карта связна, данные без ошибок, пройти можно и застрять нельзя ни в каком порядке.
func test_crypt_rules() -> bool:
	# имена сундуков, дверей и решёток — в общих флагах игры: между этажами не повторяются
	var names_seen := {}
	for lv in ["crypt", "caves"]:
		var dl := Content.load_json("res://data/%s.json" % lv)
		for o in dl["objects"]:
			ok(not names_seen.has(str(o["name"])), "%s: имя %s не повторяет другой этаж" % [lv, str(o["name"])])
			names_seen[str(o["name"])] = lv
		for l in dl["links"]:
			ok(not names_seen.has(str(l["id"])), "%s: проход %s не повторяет другой этаж" % [lv, str(l["id"])])
			names_seen[str(l["id"])] = lv
	for lv in ["caves"]:
		var dd := Content.load_json("res://data/%s.json" % lv)
		var bb := DungeonRules.problems(dd)
		ok(bb.is_empty(), "данные %s: %s" % [lv, "; ".join(PackedStringArray(bb))])
		var ss := DungeonRules.solve(dd)
		ok(ss["ok"], "%s: до конца можно дойти: %s" % [lv, str(ss["why"])])
		ok(not ss["stuck"], "%s: застрять нельзя: %s" % [lv, str(ss["why"])])
		var kinds: Dictionary = Content.load_json("res://data/combat.json").get("enemies", {})
		for o in dd["objects"]:
			if str(o["type"]) == "enemy":
				ok(kinds.has(str(o["kind"])), "%s: враг %s известного типа %s" % [lv, str(o["name"]), str(o["kind"])])
		for sp in dd["spawns"]:
			var at: Array = dd["spawns"][sp]["at"]
			ok(DungeonRules.cell(dd["map"], int(round(float(at[0]))), int(round(float(at[1])))) != " ", "%s: точка %s в комнате" % [lv, sp])
	var d := Content.load_json("res://data/crypt.json")
	var bad := DungeonRules.problems(d)
	ok(bad.is_empty(), "данные склепа: " + "; ".join(PackedStringArray(bad)))
	var s := DungeonRules.solve(d)
	ok(s["ok"], "до конца можно дойти: " + str(s["why"]))
	ok(not s["stuck"], "застрять нельзя: " + str(s["why"]))
	var letters := {}
	for row in d["map"]:
		for ch in str(row):
			if ch != " ":
				letters[ch] = true
	eq((s["rooms"] as Array).size(), letters.size(), "достижима каждая комната")
	# решатель видит поломку: убрали ключ — не пройти; убрали свиток — не пройти
	for item in ["key", "spell:wind", "boss_key"]:
		var broken := d.duplicate(true)
		broken["objects"] = (broken["objects"] as Array).filter(func(o): return not (str(o["type"]) == "chest" and str(o["item"]) == item))
		ok(not DungeonRules.solve(broken)["ok"], "без «%s» решатель говорит «нельзя»" % item)
	# второй замок, доступный сразу, — ловушка: решатель находит порядок, где игрок застрянет
	var trap := d.duplicate(true)
	for l in trap["links"]:
		if str(l["id"]) == "Арка-3":
			l["kind"] = "key"
			l["item"] = "key"
	ok(DungeonRules.solve(trap)["stuck"], "лишний замок у зала — решатель замечает тупик")
	var walls := DungeonRules.walls(d)
	ok(walls.size() > 80, "стены построены (%d)" % walls.size())
	var seen := {}
	for w in walls:
		ok(not seen.has(w["pos"]), "стена не дважды на одном краю")
		seen[w["pos"]] = true
	return true


## Босс и ловушки: выбор удара, особые удары против щита, счёт парирований, кольцо, шипы; у врагов есть все клипы.
func test_boss_rules() -> bool:
	var wl: Dictionary = Content.load_json("res://data/combat.json")["enemies"]["warlord"]
	var A: Dictionary = wl["attacks"]
	var bands: Dictionary = wl["bands"]
	var behind := AttackPick.weights(A, 2.0, 1, [], true, {}, bands)
	ok(behind.has("spin") and float(behind["spin"]) > float(behind.get("chop", 0.0)), "со спины чаще всего — круговой")
	ok(not AttackPick.weights(A, 2.0, 1, ["spin"], false, {}, bands).has("spin"), "круговой не дважды подряд")
	ok(AttackPick.weights(A, 2.0, 1, ["chop"], false, {}, bands).has("chop"), "рубящий можно дважды")
	ok(not AttackPick.weights(A, 2.0, 1, ["chop", "chop"], false, {}, bands).has("chop"), "рубящий не трижды")
	var far := AttackPick.weights(A, 10.0, 1, [], false, {}, bands)
	ok(far.has("leap") and not far.has("chop"), "издалека — прыжок, не рубящий")
	eq(AttackPick.choose(A, 20.0, 1, [], false, 0.5, {}, bands), "", "слишком далеко — подходит")
	eq(AttackPick.choose(A, 2.0, 1, [], false, 0.5, {}, bands), AttackPick.choose(A, 2.0, 1, [], false, 0.5, {}, bands), "один roll — один удар")
	ok(AttackPick.chain(A, "slam", 1, 0.0) == "", "двойной удар оземь — только во второй фазе")
	eq(AttackPick.chain(A, "slam", 2, 0.0), "slam", "во второй фазе — двойной удар оземь")
	eq(AttackPick.chain(A, "chop", 1, 0.99), "", "связка не всегда")
	# характер: разные броски — разные веса; одинаковые — одинаковые
	var m1 := AttackPick.make_mood(A.keys(), [0.1, 0.9, 0.5, 0.3, 0.7, 0.2, 0.8, 0.4, 0.6])
	var m2 := AttackPick.make_mood(A.keys(), [0.1, 0.9, 0.5, 0.3, 0.7, 0.2, 0.8, 0.4, 0.6])
	eq(m1, m2, "характер повторяем при тех же бросках")
	ok(float(m1["chop"]) >= 0.6 and float(m1["chop"]) <= 1.6, "характер в границах")
	# разнообразие: за 400 выборов вблизи встречаются все ближние удары, ни один не больше 60 %
	var seen := {}
	var hist: Array = []
	var r := RandomNumberGenerator.new()
	r.seed = 7
	for i in 400:
		var id := AttackPick.choose(A, 2.5, 2, hist, false, r.randf(), {}, bands)
		seen[id] = int(seen.get(id, 0)) + 1
		hist.append(id)
	for id in ["chop", "spin", "slice", "thrust"]:
		ok(seen.has(id), "вблизи бывает " + id)
	for id in seen:
		ok(int(seen[id]) < 240, "%s не забивает остальные (%d из 400)" % [id, int(seen[id])])
	# честность: каждый удар воеводы и громилы — с замахом не короче 0,6 с; связка не короче chain_min и блика
	for kind in ["warlord", "brute"]:
		var dd: Dictionary = Content.load_json("res://data/combat.json")["enemies"][kind]
		ok(float(dd.get("chain_min", 0.6)) >= 0.6, kind + ": замах связки не короче 0,6 с")
		for id in dd["attacks"]:
			var a: Dictionary = dd["attacks"][id]
			ok(float(a["telegraph"]) >= 0.6, "%s.%s: замах не короче 0,6 с" % [kind, id])
			for c in a.get("chain", []):
				ok((dd["attacks"] as Dictionary).has(str(c["to"])), "%s.%s: связка ведёт в существующий удар" % [kind, id])
	eq(CombatRules.limit_defense("parry", {"unparryable": true}), "block", "красный удар парировать нельзя — только блок")
	eq(CombatRules.limit_defense("block", {"unblockable": true}), "hit", "кольцо щит не держит")
	eq(CombatRules.limit_defense("parry", {}), "parry", "обычный удар парируется")
	eq(CombatRules.parry_count(0, 99.0, 9.0), 1, "первое парирование")
	eq(CombatRules.parry_count(1, 4.0, 9.0), 2, "второе подряд")
	eq(CombatRules.parry_count(1, 12.0, 9.0), 1, "слишком поздно — счёт заново")
	ok(RingWave.hits(5.0, 0.5, 5.3, 0.0) and not RingWave.hits(5.0, 0.5, 6.0, 0.0), "кольцо бьёт только на своём радиусе")
	eq(SpikeTrap.phase_at(0.5, 1.7, 0.5, 0.9), "down", "шипы спрятаны")
	eq(SpikeTrap.phase_at(1.9, 1.7, 0.5, 0.9), "warn", "шипы предупреждают")
	eq(SpikeTrap.phase_at(2.5, 1.7, 0.5, 0.9), "up", "шипы торчат")
	eq(SpikeTrap.phase_at(3.2, 1.7, 0.5, 0.9), "down", "круг шипов")
	var defs: Dictionary = Content.load_json("res://data/combat.json")["enemies"]
	for kind in defs:
		var d: Dictionary = defs[kind]
		var mp := str(Enemy.look_of(d).get("base", d.get("model", "")))
		ok(_model_exists(mp), kind + ": модель на месте")
		var v := ActorView.new()
		add_child(v)
		v.setup(mp, float(d["height"]), 180.0)
		var atks: Array = (d.get("attacks", {}) as Dictionary).values() if d.has("attacks") else ([d["attack"]] if d.has("attack") else [])
		for a in atks:
			ok(v.has_clip(str(a["clip"])), "%s: есть клип %s" % [kind, str(a["clip"])])
			ok(float(a["telegraph"]) >= 0.34, "%s: замах не короче 0,34 с" % kind)
		v.queue_free()
	ok(float(defs["warlord"]["attacks"]["chop"]["telegraph"]) >= 0.6, "замах босса не короче 0,6 с")
	return true


## Двор головоломок: ровная площадка, всё стоит на ней, трава не растёт на камне, ящик ходит по прямой до плиты.
func test_yard() -> bool:
	var t := TerrainGen.new()
	for k in PuzzleYard.PENS:
		var c: Vector2 = PuzzleYard.PENS[k]
		ok(absf(t.height(c.x, c.y)) < 0.001, "загон %s стоит на ровном" % k)
		ok(TerrainGen.yard_distance(c.x, c.y) == 0.0, "загон %s внутри двора" % k)
		ok(PuzzleYard.paved(c.x, c.y + 1.8) and not t.grass_ok(c.x, c.y + 1.8), "в загоне %s нет травы" % k)
	ok(not PuzzleYard.paved(0.0, 0.0), "середина арены не замощена")
	ok(TerrainGen.yard_distance(-20.0, 8.0) > 2.0, "лагерь врагов вне двора")
	return true


func test_spell_data() -> bool:
	var d := Content.load_json("res://data/spells.json")
	ok(not d.is_empty(), "data/spells.json читается")
	var keys := {}
	for id in ["fire", "wind", "ward", "heal", "golem"]:
		ok(d["spells"].has(id), "есть заклинание " + id)
		var s: Dictionary = d["spells"][id]
		ok(float(s["cost"]) <= float(d["mana"]["max"]), id + ": стоит не дороже всей маны")
		keys[int(s["key"])] = true
	ok(keys.has(1) and keys.has(2) and keys.has(3) and keys.has(4) and keys.has(5), "клавиши 1–5 заняты по одной")
	ok(InputMap.has_action("spell_5"), "клавиша 5 — голем")
	var v := ActorView.new()
	add_child(v)
	v.setup("res://assets/kaykit/adventurers/characters/Knight.glb", 1.8, 180.0)
	for id in d["spells"].keys():
		ok(v.has_clip(str(d["spells"][id]["clip"])), "%s: клип %s есть" % [id, d["spells"][id]["clip"]])
	v.queue_free()
	return true


func test_game_state() -> bool:
	Game.reset()
	ok(Game.item_count("key") == 0 and not Game.use_item("key"), "ключа нет — не потратить")
	Game.add_item("key", 2)
	ok(Game.use_item("key"), "ключ потрачен")
	eq(Game.item_count("key"), 1, "остался один ключ")
	Game.set_flag("chest_1")
	ok(Game.has_flag("chest_1") and not Game.has_flag("chest_2"), "флаги сундуков")
	Game.reset()
	ok(not Game.has_flag("chest_1"), "сброс состояния")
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


## Разговоры .dtl: разбор реплик, выбора, веток, set, сигналов, меток; проигрывание с переменными.
func test_dtl() -> bool:
	var src := "join Староста center
# комментарий
Староста (calm): Здравствуй, путник.
\"Старый страж\": Тихо тут.
Просто ветер.
" 		+ "if {quest.bell} == 0:
	Староста: Помоги нам.
	- Помогу
		set {quest.bell} = 1
		[signal arg=\"took\"]
" 		+ "	- Потом | [if {flag.brave} == false]
		Староста: Жаль.
		jump bye
" 		+ "elif {quest.bell} == 1:
	Староста: Иди в склеп.
else:
	Староста: Спасибо!
" 		+ "set {item.herb} += 2
Староста: Трав: {item.herb}.
label bye
Староста: Прощай.
[end_timeline]
Староста: не видно
"
	var nodes := Dtl.parse(src)
	eq(str(nodes[0]["t"]), "say", "join пропущен, первая — реплика")
	eq(str(nodes[0]["who"]), "Староста", "имя говорящего")
	eq(str(nodes[0]["emotion"]), "calm", "эмоция в скобках")
	eq(str(nodes[1]["who"]), "Старый страж", "имя в кавычках")
	eq(str(nodes[2]["who"]), "", "строка без имени — рассказчик")
	eq(str(nodes[3]["t"]), "if", "ветка")
	eq((nodes[3]["branches"] as Array).size(), 3, "if, elif, else")
	var ch: Dictionary = nodes[3]["branches"][0]["body"][1]
	eq(str(ch["t"]), "choice", "выбор внутри ветки")
	eq((ch["options"] as Array).size(), 2, "два варианта")
	eq(str(ch["options"][1]["text"]), "Потом", "текст варианта без условия")
	eq(str(ch["options"][1]["cond"]), "{flag.brave} == false", "условие варианта")
	var vars := {"quest.bell": 0, "flag.brave": false, "item.herb": 1}
	var sig: Array = []
	var run := DtlRunner.new()
	run.get_var = func(n: String): return vars.get(n, 0)
	run.set_var = func(n: String, v): vars[n] = v
	run.on_signal = func(a: String): sig.append(a)
	run.start(nodes)
	eq(str(run.next()["text"]), "Здравствуй, путник.", "первая реплика")
	run.next()
	run.next()
	eq(str(run.next()["text"]), "Помоги нам.", "ветка quest.bell == 0")
	var c := run.next()
	eq(str(c["t"]), "choice", "выбор")
	eq((c["options"] as Array).size(), 2, "оба варианта видны")
	run.choose(0)
	var after := run.next()
	eq(int(vars["quest.bell"]), 1, "set выполнен")
	eq(sig, ["took"], "сигнал отправлен")
	eq(str(after["text"]), "Трав: 3.", "+= и подстановка переменной в текст")
	eq(str(run.next()["text"]), "Прощай.", "метка не мешает")
	eq(str(run.next()["t"]), "end", "end_timeline")
	# второй разговор: теперь ветка elif; выбор «Потом» прыгает к метке
	run.start(nodes)
	for i in 3:
		run.next()
	eq(str(run.next()["text"]), "Иди в склеп.", "ветка elif")
	vars["quest.bell"] = 0
	vars["flag.brave"] = true
	run.start(nodes)
	for i in 4:
		run.next()
	var c2 := run.next()
	eq((c2["options"] as Array).size(), 1, "вариант с ложным условием скрыт")
	vars["flag.brave"] = false
	run.start(nodes)
	for i in 4:
		run.next()
	run.next()
	run.choose(1)
	eq(str(run.next()["text"]), "Жаль.", "второй вариант")
	eq(str(run.next()["text"]), "Прощай.", "jump к метке")
	ok(Dtl.check("{a} >= 3 and not {b}", func(n): return {"a": 3, "b": false}[n]), "условие с and/not")
	ok(not Dtl.check("{a} >=", func(n): return 1), "сломанное условие — ложь, без падения")
	return true


## Файлы разговоров читаются, у каждого жителя из world.json есть свой файл и в нём хотя бы одна реплика.
func test_dialogue_files() -> bool:
	var w := Content.load_json("res://data/world.json")
	for npc in w.get("npcs", []):
		var path := str(npc["dialogue"])
		ok(FileAccess.file_exists(path), "есть файл разговора " + path)
		var nodes := Dtl.load_file(path)
		ok(not nodes.is_empty(), "разговор не пустой: " + path)
	return true


## Испытания: оценка, рекорд, данные указывают на существующие точку, комнату и босса.
func test_trials() -> bool:
	eq(TrialRules.grade(50.0, 0, 0, 60.0), "S", "без урона и быстрее нормы — S")
	eq(TrialRules.grade(70.0, 0, 0, 60.0), "A", "без урона, но медленнее — A")
	eq(TrialRules.grade(50.0, 3, 0, 60.0), "A", "урон 3 — A")
	eq(TrialRules.grade(50.0, 5, 0, 60.0), "B", "урон 5 — B")
	eq(TrialRules.grade(30.0, 0, 1, 60.0), "C", "с гибелью — C")
	eq(TrialRules.clock(75.4), "1:15", "часы")
	ok(TrialRules.better({"grade": "A", "sec": 80}, {"grade": "B", "sec": 40}), "оценка выше важнее времени")
	ok(TrialRules.better({"grade": "A", "sec": 40}, {"grade": "A", "sec": 50}), "при равной оценке — быстрее")
	ok(not TrialRules.better({"grade": "B", "sec": 10}, {"grade": "A", "sec": 90}), "хуже — не рекорд")
	var t := Content.load_json("res://data/trials.json")
	var crypt := Content.load_json("res://data/crypt.json")
	for id in t["order"]:
		var tr: Dictionary = t[id]
		ok((crypt["spawns"] as Dictionary).has(str(tr["spawn"])), "%s: точка старта есть" % id)
		var found := false
		for l in crypt["locks"]:
			if str(l["room"]) == str(tr["room"]) and str(tr["boss"]) in l["enemies"]:
				found = true
		ok(found, "%s: комната запирается на этого босса" % id)
	return true


## Мир: ни одной ямы, куда можно спуститься от старта, но откуда не подняться обратно (отзыв капитана: обрыв у холма).
func test_world_traps() -> bool:
	var d := Content.load_json("res://data/world.json")
	var wt := WorldTerrain.new(d)
	wt.bake()
	var st: Array = d["spawns"]["start"]["at"]
	var t := wt.traps(Vector2(float(st[0]), float(st[1])), 0.95)
	ok(t.is_empty(), "в мире нет ловушек рельефа (%d клеток, первая %s)" % [t.size(), str(t[0]) if not t.is_empty() else "-"])
	return true


## Мир (отзыв 27.11): ни на горы, ни на скалы края не забраться — герой (подъём до 50°) держится внизу и в пределах карты;
## при этом до двери склепа, ворот замка и моста дойти можно.
func test_world_bounds() -> bool:
	var d := Content.load_json("res://data/world.json")
	var wt := WorldTerrain.new(d)
	wt.bake()
	var st: Array = d["spawns"]["start"]["at"]
	var mark := wt.reachable_walk(Vector2(float(st[0]), float(st[1])), 1.25)
	var n := wt.size + 1
	var half := wt.size * 0.5
	var far := 0.0
	var top := -INF
	var top_at := Vector2.ZERO
	for i in n * n:
		if mark[i] != 1:
			continue
		var x := float(i % n) - half
		var z := float(i / n) - half
		far = maxf(far, WorldTerrain.edge_metric(x, z))
		if wt.grid()[i] > top:
			top = wt.grid()[i]
			top_at = Vector2(x, z)
	ok(far < wt.edge + wt.edge_noise + 4.0, "к краю карты не подойти: дальше всего %.1f м (край %.0f)" % [far, wt.edge])
	ok(top < 16.0, "на горы не забраться: выше всего %.1f м в %s" % [top, str(top_at)])
	var cd: Array = d["crypt_door"]["at"]
	for p in [Vector2(float(cd[0]), float(cd[1]) + 3.0), Vector2(0.0, -46.0), Vector2(40.0, 37.0)]:
		var gi := clampi(int(round(p.y + half)), 0, wt.size) * n + clampi(int(round(p.x + half)), 0, wt.size)
		ok(mark[gi] == 1, "дойти можно до %s" % str(p))
	return true


## Заказы гильдии: именной монстр стоит в комнате без головоломок (плиты, ящики, огни, барьеры, шипы) — не ломает их.
func test_contract_rooms() -> bool:
	var g := Content.load_json("res://data/guild.json")
	var q := Content.load_json("res://data/quests.json")
	for id in g.get("contracts", {}):
		var c: Dictionary = g["contracts"][id]
		var lvl := Content.load_json("res://data/%s.json" % str(c["level"]))
		ok(not DungeonRules.room_cells(lvl["map"], str(c["room"])).size.x == 0, "%s: комната %s есть на этаже %s" % [id, c["room"], c["level"]])
		for o in lvl.get("objects", []):
			if str(o.get("room", "")) == str(c["room"]):
				ok(not str(o.get("type", "")) in ["plate", "block", "torch", "barrier", "spikes", "lever"],
					"%s: в комнате %s нет головоломки (%s)" % [id, c["room"], o.get("type", "")])
		ok(q.has(id), "%s: есть в quests.json" % id)
	return true


## Сохранение (сон в кровати): всё, что важно, переживает запись и загрузку — вещи, сундук, задания, время, дом.
func test_save_roundtrip() -> bool:
	Game.reset()
	Game.add_item("coin", 17)
	Game.add_item("bread", 2)
	Game.to_chest("bread", 1)
	Game.set_quest("c_goblin", 2)
	Game.set_flag("castle_open")
	Game.learn("wind")
	Game.clock = 21.5
	Game.day = 4
	Game.house_level = 3
	var snap: Dictionary = JSON.parse_string(JSON.stringify(Game.snapshot()))    # как в файле
	Game.reset()
	Game.restore(snap)
	ok(Game.item_count("coin") == 17 and Game.item_count("bread") == 1, "вещи после загрузки")
	ok(int(Game.chest.get("bread", 0)) == 1, "сундук после загрузки")
	ok(Game.quest("c_goblin") == 2 and Game.has_flag("castle_open") and Game.knows("wind"), "задания, флаги, заклинания")
	ok(is_equal_approx(Game.clock, 21.5) and Game.day == 4 and Game.house_level == 3, "время и дом")
	Game.reset()
	return true


## Шейдерный слой: флаги качества совпадают с прежним поведением (low — без теней и SSAO, high — всё).
func test_render_rules() -> bool:
	var lo := RenderRules.flags("low")
	var mid := RenderRules.flags("medium")
	var hi := RenderRules.flags("high")
	for k in lo.keys():
		ok(not lo[k], "low: %s выключено" % k)
	eq([mid["ssao"], mid["sun_shadow"], mid["gi"], mid["volumetric_fog"], mid["lamp_shadow"]], [true, true, false, false, false], "medium: только SSAO и тень солнца")
	ok(mid["photo_stone"], "medium: фото-камень подземелий есть")
	eq([mid["glow"], mid["water_fx"], mid["ssr"], mid["outdoor_vfog"], mid["soft_shadows"]], [true, true, false, false, false],
		"medium: свечение и живая вода есть, отражений экрана, тумана снаружи и полутени нет")
	for k in hi.keys():
		ok(hi[k], "high: %s включено" % k)
	eq(RenderRules.flags("что-то"), hi, "неизвестный уровень — как high")
	return true


## Шейдерный слой: data/render.json полон (качества, места, вода), виды мест сливаются с базой, кривые цвета
## монотонны, солнце деревни не выше заданного угла (SHADERS_AND_POLISH.md).
func test_render_look() -> bool:
	var d := Content.load_json(RenderRules.DATA)
	for q in RenderRules.LEVELS:
		var qn := RenderRules.quality_numbers(q, d)
		for k in ["shadow_filter", "pos_shadow_filter", "dir_shadow", "pos_shadow", "vfog", "ssao", "ssr_rough", "sun_far_k", "water"]:
			ok(qn.has(k), "качество %s: есть %s" % [q, k])
	ok(int(RenderRules.quality_numbers("low", d)["shadow_filter"]) < int(RenderRules.quality_numbers("high", d)["shadow_filter"]), "low: фильтр теней проще, чем high")
	eq(float(RenderRules.quality_numbers("low", d)["water"]), 0.0, "low: простая вода")
	eq(RenderRules.quality_numbers("что-то", d), RenderRules.quality_numbers("high", d), "неизвестное качество — как high")
	var base := RenderRules.look("нет-такого-места", d)
	eq(str(base["tonemap"]), "aces", "база: ACES")
	ok(not base.has("_comment"), "в виде нет комментария")
	for place in ["village", "arena", "overworld", "cave", "crypt", "caves", "home", "combat_lab", "char_lab"]:
		ok((d["places"] as Dictionary).has(place), "есть вид места %s" % place)
		var lk := RenderRules.look(place, d)
		ok(lk.has("glow") and lk.has("grade") and lk.has("sun"), "%s: свечение, цвет и тени — из базы или своего" % place)
		ok(float((lk["glow"] as Dictionary)["threshold"]) >= 0.8, "%s: порог свечения не ниже 0,8 — светится только яркое" % place)
		ok(float(lk.get("white", 0.0)) > 1.0, "%s: точка белого выше 1 — небо не выгорает" % place)
	var ow := RenderRules.look("overworld", d)
	eq(float(ow["sun"]["pitch"]), -24.0, "Дальние земли: солнце под острым углом −24°")
	eq(float(ow["sun"]["blur"]), 1.4, "Дальние земли: своё размытие теней")
	eq(float(ow["glow"]["intensity"]), float(d["base"]["glow"]["intensity"]), "Дальние земли: свечение из базы")
	eq(str(ow["fog"]["mode"]), "depth", "Дальние земли: дымка по глубине")
	ok(float(ow["fog"]["depth"][2]) < 1.0, "Дальние земли: дымка зажата — дальние горы видны")
	var cave := RenderRules.look("cave", d)
	eq(float(cave["glow"]["intensity"]), 0.7, "подземелье: своё свечение")
	eq(float(cave["glow"]["strength"]), float(d["base"]["glow"]["strength"]), "подземелье: прочее свечение — из базы")
	# кривые цвета: концы и монотонность каждого канала у каждого места
	eq(RenderRules.grade_channel(0.5, 0, {}), 0.5, "пустые кривые — без изменений")
	for place in (d["places"] as Dictionary).keys():
		if str(place) == "_comment":
			continue
		var gr: Dictionary = RenderRules.look(str(place), d)["grade"]
		for ch in 3:
			var prev := -1.0
			for i in 33:
				var v := RenderRules.grade_channel(i / 32.0, ch, gr)
				ok(v >= prev - 0.0001, "%s, канал %d: кривая не убывает" % [place, ch])
				prev = v
			ok(RenderRules.grade_channel(0.0, ch, gr) < 0.05, "%s, канал %d: чёрное остаётся тёмным" % [place, ch])
			ok(RenderRules.grade_channel(1.0, ch, gr) > 0.9, "%s, канал %d: белое остаётся светлым" % [place, ch])
	# солнце деревни: не выше пика, азимут тот же, ночь не трогаем
	var peak := float(d["places"]["village"]["sun_peak"])
	var hi_el := 0.0
	for i in 141:
		var to_sun := RenderRules.sun_arc(6.0 + i * 0.1)
		var f := RenderRules.flatten_sun(to_sun, peak)
		hi_el = maxf(hi_el, rad_to_deg(asin(f.y)))
		if to_sun.y > 0.05:
			ok(absf(Vector2(f.x, f.z).angle_to(Vector2(to_sun.x, to_sun.z))) < 0.001, "солнце деревни: азимут прежний")
	ok(absf(hi_el - peak) < 0.6, "солнце деревни: пик %.1f° ≈ %.1f°" % [hi_el, peak])
	var night := Vector3(0.3, -0.4, 0.5).normalized()
	ok(RenderRules.flatten_sun(night, peak).is_equal_approx(night), "под горизонтом солнце не трогаем")
	return true


## Вода: каждый пресет задаёт цвета, глубину, волны, пену, блики и френель; материал берёт числа пресета.
func test_water_presets() -> bool:
	var w: Dictionary = Content.load_json(RenderRules.DATA)["water"]
	for p in ["river", "lake", "pond", "cave"]:
		ok(w.has(p), "есть пресет воды %s" % p)
		var pr: Dictionary = w[p]
		for k in ["shallow", "deep", "depth_fade", "absorb", "wave", "wave_len", "ripple", "refract", "fresnel", "edge", "foam", "glint"]:
			ok(pr.has(k), "%s: есть %s" % [p, k])
		var fr: Array = pr["fresnel"]
		ok(float(fr[0]) < float(fr[1]) and float(fr[1]) <= 1.0, "%s: отражение в упор меньше, чем по касательной" % p)
		ok(float(pr["glint"]["max"]) <= 8.0, "%s: потолок бликов — свечение не расплывается" % p)
	ok(float(w["cave"]["wave"]) < float(w["river"]["wave"]) * 0.25, "подземные лужи почти неподвижны")
	ok(float(w["cave"]["caustics"]) == 0.0, "под землёй нет солнечной сетки на дне")
	var m := WaterLook.material("lake")
	eq(str(m.get_meta("water_preset")), "lake", "материал помнит пресет")
	ok(absf(float(m.get_shader_parameter("wave_len")) - float(w["lake"]["wave_len"])) < 0.001, "длина волны — из пресета")
	ok((m.get_shader_parameter("fresnel") as Vector3).is_equal_approx(Vector3(float(w["lake"]["fresnel"][0]), float(w["lake"]["fresnel"][1]), float(w["lake"]["fresnel"][2]))), "френель — из пресета")
	ok(m.get_shader_parameter("ripple_a") != null and m.get_shader_parameter("ripple_b") != null, "у воды две ряби")
	var unknown := WaterLook.material("нет-такого")
	ok(absf(float(unknown.get_shader_parameter("wave_len")) - float(w["river"]["wave_len"])) < 0.001, "неизвестный пресет — как река")
	return true


## Телосложения (GAME_BIBLE §3.1): герой худой, тяжёлые архетипы широкие, пропорции облика поверх тела.
func test_bodies() -> bool:
	var slim := ActorView.body_scales("slim")
	ok(slim.has("chest") and slim["chest"] is Array, "slim: грудь сужается масштабом [x, y, z]")
	ok(float(slim["chest"][0]) <= 0.7, "slim: грудь уже на 30 % и больше (ширина корпуса ≈ 0,44 роста до шеи)")
	var lean := ActorView.body_scales("lean")
	ok(float(lean["chest"][0]) > float(slim["chest"][0]), "lean шире slim")
	var hero: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/player.json"))
	eq(str(hero.get("body", "")), "slim", "герой — slim")
	var merged := ActorView.body_scales("slim", {"head": 0.85, "chest": 1.2})
	eq(merged["head"], 0.85, "пропорции облика добавляются к телу")
	eq(merged["chest"], 1.2, "пропорции облика перекрывают тело")
	eq(ActorView.body_scales("", {"head": 1.1}), {"head": 1.1}, "без тела — только пропорции")
	ok(ActorView.default_npc_body() in ["slim", "lean"], "жители без облика получают телосложение")
	var looks: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/looks.json"))
	for heavy in ["ogre", "ogre_chief", "bull", "golem", "gnome", "dark_knight"]:
		ok(not (looks[heavy] as Dictionary).has("body"), "%s — тяжёлый, без худого тела" % heavy)
	for id in looks.keys():
		if str(id).begins_with("_"):
			continue
		var b := str((looks[id] as Dictionary).get("body", ""))
		ok(b == "" or not ActorView.body_scales(b).is_empty(), "%s: телосложение %s есть в bodies.json" % [id, b])
	return true


## Сюжетные триггеры: повод, однократность, пауза, шанс, условие, выбор варианта, голос реплики.
func test_story_rules() -> bool:
	var area := {"id": "a", "on": "area", "at": [0, -58], "radius": 9}
	ok(StoryRules.matches(area, {"on": "area", "pos": Vector2(3, -60)}), "внутри круга — срабатывает")
	ok(not StoryRules.matches(area, {"on": "area", "pos": Vector2(20, -58)}), "вне круга — нет")
	ok(not StoryRules.matches(area, {"on": "room", "room": "E"}), "другой повод — нет")
	ok(StoryRules.matches({"on": "room", "room": "E"}, {"on": "room", "room": "E"}), "комната совпала")
	var died := {"on": "enemy_died", "name": "Воевода"}
	ok(StoryRules.matches(died, {"on": "enemy_died", "kind": "warlord", "name": "Воевода"}), "враг по имени")
	ok(not StoryRules.matches(died, {"on": "enemy_died", "kind": "warlord", "name": "Громила"}), "другой враг — нет")
	var q := {"on": "quest", "quest": "bell", "stage": 1}
	ok(StoryRules.matches(q, {"on": "quest", "quest": "bell", "stage": 1}), "этап задания")
	ok(not StoryRules.matches(q, {"on": "quest", "quest": "bell", "stage": 2}), "другой этап — нет")
	q["or_more"] = true
	ok(StoryRules.matches(q, {"on": "quest", "quest": "bell", "stage": 2}), "или выше")
	ok(StoryRules.matches({"on": "boss_phase", "name": "Воевода", "phase": 2}, {"on": "boss_phase", "name": "Воевода", "phase": 2}), "фаза босса")
	ok(StoryRules.matches({"on": "combat", "what": "parry"}, {"on": "combat", "what": "parry"}), "парирование")
	var vars := {"quest.q_road": 1, "flag.with_ratibor": false}
	var gv := func(n: String): return vars.get(n, 0)
	var never := func(_id: String): return false
	var always := func(_id: String): return true
	var t := {"id": "t", "level": "world", "if": "{quest.q_road} == 1"}
	ok(StoryRules.can_fire(t, "world", 0.0, never, {}, 0.5, gv), "условие выполнено — можно")
	ok(not StoryRules.can_fire(t, "crypt", 0.0, never, {}, 0.5, gv), "другой уровень — нельзя")
	ok(not StoryRules.can_fire(t, "world", 0.0, always, {}, 0.5, gv), "уже было (once) — нельзя")
	vars["quest.q_road"] = 2
	ok(not StoryRules.can_fire(t, "world", 0.0, never, {}, 0.5, gv), "условие не выполнено — нельзя")
	var rep := {"id": "r", "once": false, "cooldown": 30, "chance": 0.5}
	ok(StoryRules.can_fire(rep, "world", 100.0, always, {"r": 60.0}, 0.2, gv), "повторяемый: пауза прошла, шанс выпал")
	ok(not StoryRules.can_fire(rep, "world", 80.0, always, {"r": 60.0}, 0.2, gv), "пауза не прошла")
	ok(not StoryRules.can_fire(rep, "world", 100.0, always, {"r": 60.0}, 0.9, gv), "шанс не выпал")
	ok(not StoryRules.can_fire({"id": "c", "if": "{flag.with_ratibor}"}, "", 0.0, never, {}, 0.0, gv), "без спутника — молчит")
	eq(StoryRules.pick(["a", "b"], "a", 0.0), "b", "вариант не повторяется подряд")
	eq(StoryRules.pick(["a"], "a", 0.9), "a", "единственный вариант")
	var lines := {"x": {"speaker": "Староста", "text": "Здравствуй, путник."}, "y": {"speaker": "Староста", "text": "Т", "voice": "res://a.wav"}}
	var l := StoryRules.line(lines, "x")
	eq(str(l["voice"]), VoiceLines.line_path("Староста", "Здравствуй, путник."), "голос — по формуле записей")
	eq(str(StoryRules.line(lines, "y")["voice"]), "res://a.wav", "явный путь голоса важнее формулы")
	ok(StoryRules.line(lines, "нет").is_empty(), "нет реплики — пусто")
	ok(StoryRules.hold_sec(10, 6.0) >= 6.4, "строка держится не меньше записи голоса")
	return true


## Задания: только вперёд, события начато/обновлено/выполнено, журнал.
func test_quest_rules() -> bool:
	var data := {"a": {"title": "А", "stages": {"1": "раз", "2": "два"}, "done": 2, "on_stage": {"2": ["l1"]}},
		"b": {"title": "Б", "stages": {"1": "раз", "2": "два", "3": "три"}, "done": 3}}
	ok(QuestRules.can_set(1, 2), "вперёд — можно")
	ok(not QuestRules.can_set(2, 1) and not QuestRules.can_set(2, 2), "назад и на месте — нельзя")
	var ev := QuestRules.events({"a": 1}, {"a": 2, "b": 1}, data)
	eq(ev.size(), 2, "два события")
	eq(str(ev[0]["kind"]), "done", "а дошло до конца — выполнено")
	eq(str(ev[1]["kind"]), "start", "б — начато")
	eq(str(QuestRules.events({"b": 1}, {"b": 2}, data)[0]["kind"]), "update", "б 1→2 — обновлено")
	ok(QuestRules.events({"a": 1}, {"a": 1}, data).is_empty(), "без изменений — без событий")
	eq(QuestRules.notice({"quest": "b", "kind": "start"}, data), "Новое задание: Б", "надпись о начале")
	eq(QuestRules.stage_lines(data, "a", 2), ["l1"], "реплики этапа")
	var j := QuestRules.journal(data, {"a": 2, "b": 1})
	eq(str(j[0]["id"]), "b", "незавершённые выше")
	ok(bool(j[1]["done"]), "завершённое ниже")
	return true


## Данные сюжета сходятся: триггеры → реплики → голоса, задания и этапы, комнаты подземелий, подсказки.
## Плюс: старые задания не потеряли этапы, а у каждого говорящего разговоров есть голос.
func test_story_data() -> bool:
	var trig := Content.load_json("res://data/story/triggers.json")
	var lines := Content.load_json("res://data/dialogue/lines.json")
	var voices := Content.load_json("res://data/voices.json")
	var quests := Content.load_json("res://data/quests.json")
	var tips := Content.load_json("res://data/tips.json")
	var rooms := {}
	for lv in ["crypt", "caves"]:
		var d := Content.load_json("res://data/%s.json" % lv)
		rooms[lv] = "".join(PackedStringArray(d.get("map", [])))
	var dg_rooms := PackedStringArray()             # подземелье «Инкубатор»: залы по id (data/dungeon.json)
	for r in Content.load_json("res://data/dungeon.json").get("rooms", []):
		dg_rooms.append("|%s|" % str(r["id"]))
	rooms["dungeon"] = "".join(dg_rooms)
	var errs := StoryRules.validate(trig.get("triggers", []), lines, voices.get("speakers", {}), quests, tips, rooms)
	for e in errs:
		ok(false, str(e))
	ok(errs.is_empty(), "данные сюжета без ошибок")
	ok((trig.get("triggers", []) as Array).size() >= 20, "триггеров хватает на мир, склеп и пещеры")
	for id in ["bell", "herbs", "bounty", "castle", "q_nails", "q_flour", "q_doll", "q_road"]:
		ok(quests.has(id) and quests[id].has("stages") and quests[id].has("done"), "задание %s на месте" % id)
	eq(int(quests["bell"]["done"]), 2, "главное задание не изменилось")
	var lv := {}
	for t in trig.get("triggers", []):
		lv[str(t.get("level", "*"))] = true
	ok(lv.has("world") and lv.has("crypt") and lv.has("caves"), "сюжет есть в мире, склепе и пещерах")
	return true


## Режиссёр на живом уровне без окна: событие → реплика в субтитрах, этап задания, однократность.
func test_story_director() -> bool:
	Game.reset()
	var lv := Level.new()
	lv.id = "world"
	add_child(lv)
	var d := StoryDirector.attach(lv)
	await get_tree().process_frame
	ok(d.subs != null, "субтитры созданы")
	Game.set_quest("bell", 1)
	ok(d.subs.notice_text().begins_with("Новое задание"), "отметка о новом задании")
	for i in 3:
		await get_tree().create_timer(0.7).timeout
	eq(Game.quest("q_road"), 1, "старт главного задания открыл «Дорогу к склепу»")
	ok("narr.road.start" in d.subs.shown_lines, "сказительница заговорила")
	d.event({"on": "area", "pos": Vector2(0, -58), "_only": "road_bridge"})
	eq(Game.quest("q_road"), 2, "мост — этап 2")
	ok(Game.has_flag("story_road_bridge"), "однократность помечена флагом")
	Game.set_quest("q_road", 1)
	d.event({"on": "area", "pos": Vector2(0, -58), "_only": "road_bridge"})
	eq(Game.quest("q_road"), 1, "второй раз мост не срабатывает")
	d.event({"on": "combat", "what": "parry"})
	ok(not ("rat.parry.1" in d.subs.shown_lines or "rat.parry.2" in d.subs.shown_lines), "без спутника нет его реплик")
	# ручная точка в сцене: StoryTrigger собирает действия и отдаёт их режиссёру
	var st := StoryTrigger.new()
	st.name = "Проба"
	st.lines = PackedStringArray(["narr.mill"])
	st.quest = "q_road"
	st.quest_stage = 3
	st.flag = "probe_flag"
	st.radius = 5.0
	lv.add_child(st)
	var cs := st.get_node_or_null("Shape") as CollisionShape3D
	ok(cs != null and is_equal_approx((cs.shape as SphereShape3D).radius, 5.0), "у точки есть объём нужного радиуса")
	eq(st.actions().size(), 3, "реплика, этап и флаг")
	d.run({"id": st.key(), "do": st.actions()})
	eq(Game.quest("q_road"), 3, "точка двигает задание вперёд")
	ok(Game.has_flag("probe_flag"), "точка ставит флаг")
	await get_tree().create_timer(0.2).timeout
	ok("narr.mill" in d.subs.shown_lines or d.subs.queue.pending.size() > 0 or not d.subs.is_idle(), "реплика точки ушла в субтитры")
	lv.queue_free()
	await get_tree().process_frame
	Game.reset()
	return true


# ---------------------------------------------------------------- тела своего конвейера (CHARACTER_PIPELINE.md)

## Тело «char:hero»: скелет с осями KayKit и своими длинами, клипы KayKit перенесены и двигают кости, кожа следует.
## Тела капитана (этап 9, CHARACTER_PIPELINE.md §13): у каждого c_* есть .glb, скелет KayKit, клипы и оружие в своих
## руках (CharRig._attach_items молча пропускает предмет, если источника, кости или узла нет — проверяем здесь).
func test_custom_bodies() -> bool:
	var n := 0
	for id in CharRig.profiles().keys():
		if not str(id).begins_with("c_"):
			continue
		n += 1
		var pr := CharRig.profile(id)
		ok(ResourceLoader.exists(str(pr.get("glb", ""))), "%s: .glb есть" % id)
		var body := CharRig.instantiate(id)
		ok(body != null, "%s: тело собирается" % id)
		if body == null:
			continue
		var sk := ActorView._find_skeleton(body)
		ok(sk != null and sk.find_bone("hips") >= 0 and sk.find_bone("handslot.r") >= 0, "%s: скелет KayKit" % id)
		var ap := body.find_child("AnimationPlayer", true, false) as AnimationPlayer
		ok(ap != null and ap.has_animation("Idle") and ap.has_animation("Walking_A"), "%s: клипы Idle и Walking_A" % id)
		for it in pr.get("items", []):
			var d: Dictionary = it
			var want := str(d.get("node", ""))
			if want == "":
				want = str(d.get("src", "")).get_file().get_basename()
			var att := sk.get_node_or_null(str(d.get("slot", "handslot.r")).replace(".", "_")) if sk != null else null
			ok(att != null and att.get_node_or_null(NodePath(want)) != null, "%s: «%s» в %s" % [id, want, d.get("slot", "handslot.r")])
		body.free()
	ok(n >= 33, "тел капитана не меньше 33 (%d)" % n)
	return true


func test_char_rig() -> bool:
	var ref := CharRig.ref_rest()
	ok(ref.has("hips") and ref.has("upperarm.l"), "скелет-образец KayKit читается")
	for id in ["hero", "grunt", "brute"]:
		var pr := CharRig.profile(id)
		ok(not pr.is_empty(), "профиль %s есть" % id)
		ok(ResourceLoader.exists(str(pr.get("glb", ""))), "%s: .glb собран (tools/build_characters.ps1)" % id)
		var j := CharRig.joints(pr.get("skeleton", {}), ref)
		for b in CharRig.BONES:
			ok(j.has(b), "%s: сустав %s" % [id, b])
		var hip_y: float = (j["upperleg.l"]["global"] as Transform3D).origin.y
		var head_y: float = (j["head"]["global"] as Transform3D).origin.y
		ok(hip_y > 0.3 and head_y > hip_y, "%s: таз ниже головы и выше колен" % id)
		# оси костей — как у образца (иначе клипы KayKit крутили бы суставы не туда)
		for b in ["upperarm.l", "lowerleg.r", "spine"]:
			ok((j[b]["local"] as Transform3D).basis.is_equal_approx((ref[b]["rest"] as Transform3D).basis), "%s: оси %s как у KayKit" % [id, b])
	var v := ActorView.new()
	add_child(v)
	ok(v.setup("char:hero", 1.74, 180.0), "ActorView грузит char:hero")
	ok(v.char_rig and v.scene_mode, "тело в режиме готовых клипов")
	for clip in ["Idle", "Sword_Idle", "Jog_Fwd", "Jump_Start", "Jump", "Jump_Land", "Dodge_F", "Hit_Chest", "Death01"]:
		ok(v.has_clip(clip), "клип на новом теле: " + clip)
	for clip in ["1H_Melee_Attack_Chop", "1H_Melee_Attack_Slice_Diagonal", "Blocking", "Block_Hit"]:
		ok(v.has_clip(clip), "клип боя на новом теле: " + clip)
	ok(v.skeleton.find_bone("handslot.r") >= 0 and v.skeleton.find_bone("handslot.l") >= 0, "слоты меча и щита")
	var sword := v.model.find_child("1H_Sword", true, false)
	ok(sword != null, "меч в правой руке")
	await get_tree().process_frame
	await get_tree().process_frame
	var sk := v.skeleton
	var hand := sk.find_bone("hand.r")
	var rest_pos := sk.get_bone_global_rest(hand).origin
	v.play("1H_Melee_Attack_Chop", 0.0)
	for _i in 12:
		await get_tree().process_frame
	var pose_pos := sk.get_bone_global_pose(hand).origin
	ok(pose_pos.distance_to(rest_pos) > 0.1, "удар двигает руку (не Т-поза): %.2f м" % pose_pos.distance_to(rest_pos))
	var hips := sk.find_bone("hips")
	ok(absf(sk.get_bone_pose_position(hips).y - 0.5) < 0.15, "таз в клипе — на высоте нашего тела, не KayKit")
	v.set_proportions({"head": 2.0})
	ok(v.skeleton.get_node_or_null("Proportions") == null, "масштаб костей к своему телу не применяется")
	v.queue_free()
	return true


## Мера грузности (GAME_BIBLE §3.1) на собранных мешах: герой и лёгкий враг — лёгкие, громила — широкий намеренно.
func test_char_bodies_proportions() -> bool:
	var want := {"hero": [0.38, 0.5], "grunt": [0.34, 0.5], "brute": [0.55, 0.9]}
	for id in want.keys():
		var m := CharRig.instantiate(id)
		ok(m != null, "%s собирается" % id)
		if m == null:
			continue
		var r := CharRig.torso_ratio(m)
		var lim: Array = want[id]
		ok(r >= float(lim[0]) and r <= float(lim[1]), "%s: ширина корпуса / рост до шеи = %.2f (цель %.2f–%.2f)" % [id, r, lim[0], lim[1]])
		var pr := CharRig.profile(id)
		var heads := float(pr["height"]) / float(pr["shape"]["head"][1])
		if id != "brute":
			ok(heads >= 2.6 and heads <= 3.3, "%s: крупная голова — %.1f головы в росте" % [id, heads])
		m.free()
	var kay := load("res://assets/kaykit/adventurers/characters/Knight.glb").instantiate() as Node3D
	var hero := CharRig.instantiate("hero")
	ok(CharRig.torso_ratio(hero) < 0.75 * 0.65, "герой заметно легче прежнего KayKit (0,65)")
	kay.free()
	hero.free()
	return true


## Ветки развития: уровни по опыту, очки, порядок узлов, итоговые числа.
func test_progression() -> bool:
	var d := ProgressionRules.data()
	ok((d.get("branches", []) as Array).size() == 4, "четыре ветки: клинок, щит, ловкость, наследие")
	eq(ProgressionRules.level_for_xp(d, 0), 1, "без опыта — уровень 1")
	eq(ProgressionRules.level_for_xp(d, 60), 2, "порог 60 — уровень 2")
	var pg := {"xp": 0, "unlocked": []}
	eq(ProgressionRules.can_unlock(d, pg, "agile_1"), "no_points", "без очков не открыть")
	pg["xp"] = 150
	eq(ProgressionRules.free_points(d, pg), 2, "150 опыта — два очка")
	eq(ProgressionRules.can_unlock(d, pg, "agile_2"), "locked", "второй узел — только после первого")
	ok(ProgressionRules.unlock(d, pg, "agile_1"), "открыт «Лёгкий шаг»")
	ok(ProgressionRules.unlock(d, pg, "agile_2"), "открыт «Второй прыжок»")
	eq(ProgressionRules.can_unlock(d, pg, "agile_3"), "no_points", "очки кончились")
	var st := ProgressionRules.stats(d, pg["unlocked"])
	eq(int(st["air_jumps"]), 1, "второй прыжок даёт air_jumps 1")
	ok(absf(float(st["jump_mul"]) - 1.08) < 0.001, "прыжок выше на 8 %")
	eq(int(ProgressionRules.stats(d, [])["heir_rank"]), 1, "Наследник с рождения — первый круг")
	eq(int(ProgressionRules.stats(d, ["heir_1", "heir_2", "heir_3", "heir_4"])["heir_rank"]), 3, "вся ветка «Наследие» — третий круг")
	for br in d["branches"]:
		for n in br["nodes"]:
			var req := str(n.get("requires", ""))
			ok(req == "" or not ProgressionRules.node(d, req).is_empty(), "%s: предыдущий узел существует" % n["id"])
			for k in (n.get("effects", {}) as Dictionary).keys():
				ok((d["base"] as Dictionary).has(k), "%s: число %s есть в base" % [n["id"], k])
	eq(ProgressionRules.xp_for_enemy(d, {"hp": 5}), 30, "опыт за врага — по здоровью")
	Game.reset()
	Game.add_xp(70)
	var snap := Game.snapshot()
	Game.reset()
	Game.restore(snap)
	eq(int(Game.progress["xp"]), 70, "опыт сохраняется в записи игры")
	Game.restore({"flags": {}})
	eq(int(Game.progress["xp"]), 0, "старая запись без веток читается")
	Game.reset()
	return true


## Наследник архитектора: механизмы отвечают по кругу, знаки читаются по одному, ветка ускоряет чтение.
func test_heir() -> bool:
	var d := ProgressionRules.data()
	var base := ProgressionRules.stats(d, [])
	var altar := {"tier": 1, "glyphs": 4}
	var seal := {"tier": 2, "glyphs": 6}
	ok(HeirRules.can_operate(altar, base), "алтарь первого круга отвечает сразу")
	ok(not HeirRules.can_operate(seal, base), "печать второго круга — ещё нет")
	ok(HeirRules.refusal(seal, base, d).contains("Наследие"), "подсказка, что открыть")
	var fast := ProgressionRules.stats(d, ["heir_1", "heir_2"])
	ok(HeirRules.can_operate(seal, fast), "«Голос камня» открывает второй круг")
	var t0 := HeirRules.decode_time(altar, base, d)
	ok(absf(t0 - 2.2) < 0.01, "4 знака по 0,55 с = 2,2 с")
	ok(HeirRules.decode_time(altar, fast, d) < t0, "«Чтение знаков» ускоряет")
	eq(HeirRules.glyphs_lit(0.0, altar, base, d), 0, "в начале — ни одного")
	eq(HeirRules.glyphs_lit(1.1, altar, base, d), 2, "на половине — два из четырёх")
	eq(HeirRules.glyphs_lit(9.0, altar, base, d), 4, "в конце — все")
	return true


## Числа прыжка и рывка в данных, действия ввода есть.
func test_jump_dash_data() -> bool:
	var cfg := Content.load_json("res://data/player.json")
	var jc: Dictionary = cfg.get("jump", {})
	var g := float(cfg.get("gravity", 24.0))
	var h := pow(float(jc.get("speed", 0.0)), 2) / (2.0 * g)
	ok(h > 0.9 and h < 1.6, "прыжок 0,9–1,6 м (сейчас %.2f)" % h)
	ok(float(jc.get("coyote", 0.0)) >= 0.05 and float(jc.get("coyote", 0.0)) <= 0.15, "прыжок с края 50–150 мс")
	var dc: Dictionary = cfg.get("dash", {})
	ok(absf(float(dc.get("time", 0)) - 0.35) < 0.001 and absf(float(dc.get("iframes", 0)) - 0.2) < 0.001, "рывок 0,35 с, неуязвимость 0,2 с (GAME_BIBLE §5.2)")
	InputSetup.install()
	ok(InputMap.has_action("jump") and InputMap.has_action("dash"), "действия jump и dash")
	ok(InputMap.has_action("roll"), "перекат остался")
	return true


## Тележка жителя — твёрдая: у тела жителя есть форма под тележкой.
func test_npc_cart_collision() -> bool:
	var npc := Npc.new()
	add_child(npc)
	npc.setup({"id": "t", "name": "Тест", "dialogue": "res://dialogue/carter.dtl", "cart": "goods", "model": "res://assets/kaykit/adventurers/characters/Barbarian.glb"})
	var shapes := npc.find_children("*", "CollisionShape3D", false, false)
	var cart_shape: CollisionShape3D = null
	for c in shapes:
		if str(c.name) == "ТележкаФорма":
			cart_shape = c
	ok(cart_shape != null, "у тележки есть форма столкновения")
	if cart_shape != null:
		ok(cart_shape.position.z < -0.8, "форма тележки — впереди жителя")
	npc.queue_free()
	return true


# ---------------------------------------------------------------- этап 5: генератор верхнего мира, лошадь (WORLD_GEN_PLAN.md)

var _wg: WorldGen


## Мир по зерну 7 на грубой сетке 4 м (быстро; рельеф и раскладка те же, что в игре при клетке 2 м).
func _world() -> WorldGen:
	if _wg == null:
		_wg = WorldGen.generate(Content.load_json("res://data/overworld.json"), 7, 0, 4.0)
	return _wg


func test_worldgen_seed() -> bool:
	var data := Content.load_json("res://data/overworld.json")
	var a := _world()
	var b := WorldGen.generate(data, 7, 0, 4.0)
	eq(b.t.checksum(), a.t.checksum(), "то же зерно — тот же рельеф")
	eq(b.houses.size(), a.houses.size(), "то же зерно — те же дома")
	eq(b.bridges.size(), a.bridges.size(), "то же зерно — те же мосты")
	eq(b.trees.size(), a.trees.size(), "то же зерно — те же деревья")
	var c := WorldGen.generate(data, 3, 0, 4.0)
	ok(c.t.checksum() != a.t.checksum(), "другое зерно — другой рельеф")
	ok(c.settlements.size() == 2 and c.landmarks.size() >= 5, "другое зерно — те же поселения и ориентиры, но на других местах")
	ok(c.spawn.distance_to(a.spawn) > 20.0, "другое зерно — другое место появления")
	return true


## Рельеф не плоский: горы, долины, крутые места; по краю — стена гор.
func test_worldgen_relief() -> bool:
	var g := _world()
	var lo := INF
	var hi := -INF
	var steep := 0
	var n := 0
	var z := -g.play
	while z <= g.play:
		var x := -g.play
		while x <= g.play:
			if Vector2(x, z).length() <= g.play:
				var h := g.t.height(x, z)
				lo = minf(lo, h)
				hi = maxf(hi, h)
				if g.t.slope(x, z) > 0.6:
					steep += 1
				n += 1
			x += 16.0
		z += 16.0
	ok(hi - lo > 60.0, "перепад высот в играбельной области > 60 м (%.0f)" % (hi - lo))
	ok(lo < 3.0, "есть низины у воды (%.1f)" % lo)
	var share := float(steep) / maxf(1.0, n)
	ok(share > 0.08 and share < 0.45, "крутых мест 8–45 %% (%.0f %%)" % (share * 100.0))
	var ring := 0.0
	for k in 32:
		var a := TAU * k / 32.0
		ring += g.t.height(cos(a) * 500.0, sin(a) * 500.0)
	ok(ring / 32.0 > 35.0, "по краю карты — горы (средняя высота на 500 м: %.0f)" % (ring / 32.0))
	ok(g.river.size() > 0 and g.gorge.size() > 0 and g.lakes.size() > 0, "есть река, разлом и озеро")
	ok(g.pockets.size() >= 2, "есть скрытые карманы")
	ok(g.caves.size() >= 2, "есть входы в пещеры (%d)" % g.caves.size())
	return true


## Дороги связывают все поселения, ориентиры и пещеры; земля под дорогой не круче 0,45 (кроме мостов).
func test_worldgen_roads() -> bool:
	var g := _world()
	var parent := {}
	var find := func(x: String) -> String:
		var r := x
		while parent.has(r) and parent[r] != r:
			r = parent[r]
		return r
	for r in g.roads:
		var ra: String = find.call(str(r["a"]))
		var rb: String = find.call(str(r["b"]))
		parent[ra] = ra
		parent[rb] = ra if ra != rb else ra
		if ra != rb:
			parent[rb] = ra
	var root: String = find.call("town")
	for s in g.settlements:
		eq(find.call(str(s["id"])), root, "поселение связано дорогой: " + str(s["id"]))
	for lm in g.landmarks:
		var lid := str(lm["id"])
		if lid == "bell":
			continue                                     # колокольня стоит в Подхолмье
		eq(find.call(lid), root, "ориентир связан дорогой: " + lid)
	for cv in g.caves:
		eq(find.call(str(cv["id"])), root, "пещера связана дорогой: " + str(cv["id"]))
	var worst := 0.0
	for r in g.roads:
		var pts: PackedVector3Array = r["pts"]
		var fixed: PackedByteArray = r["fixed"]
		for i in range(1, pts.size()):
			if fixed[i] == 2 or fixed[i - 1] == 2:
				continue
			var d := Vector2(pts[i].x - pts[i - 1].x, pts[i].z - pts[i - 1].z).length()
			worst = maxf(worst, absf(g.t.height(pts[i].x, pts[i].z) - g.t.height(pts[i - 1].x, pts[i - 1].z)) / maxf(d, 0.01))
	ok(worst <= 0.45, "земля под дорогами не круче 0,45 (%.2f)" % worst)
	return true


## С места появления видно не меньше двух ориентиров (горизонт читается).
func test_worldgen_landmarks() -> bool:
	var g := _world()
	var seen: Array = g.visible_landmarks(g.spawn)
	ok(seen.size() >= 2, "с места появления видно ≥ 2 ориентиров (%s)" % str(seen))
	var kinds := {}
	for lm in g.landmarks:
		kinds[str(lm["kind"])] = true
	for k in ["church", "watchtower", "keep", "windmill"]:
		ok(kinds.has(k), "есть ориентир: " + k)
	return true


## Дома стоят на цоколе: пол выше земли под всеми углами, цоколь уходит в землю, к высокому порогу — ступени.
func test_worldgen_houses() -> bool:
	var cfg: Dictionary = Content.load_json("res://data/overworld.json").get("houses", {})
	var st := BuildingRules.seat([0.0, 0.5, 1.2], cfg)
	ok(absf(float(st["floor_y"]) - 1.5) < 0.001, "пол = самая высокая точка + plinth_min")
	ok(absf(float(st["base_y"]) + 0.6) < 0.001, "низ цоколя = самая низкая точка − plinth_sink")
	eq(BuildingRules.door_steps(0.3, 0.0, cfg), 0, "порог 0,3 м — без ступеней")
	eq(BuildingRules.door_steps(1.5, 0.0, cfg), 9, "порог 1,5 м — 9 ступеней по 0,17 м")
	ok(BuildingRules.overlap({"c": Vector2.ZERO, "w": 8.0, "d": 6.0, "yaw": 0.0}, {"c": Vector2(9.0, 0), "w": 8.0, "d": 6.0, "yaw": 0.0}, 2.5), "дома ближе отступа — пересекаются")
	ok(not BuildingRules.overlap({"c": Vector2.ZERO, "w": 8.0, "d": 6.0, "yaw": 0.0}, {"c": Vector2(12.0, 0), "w": 8.0, "d": 6.0, "yaw": 0.4}, 2.5), "далеко — не пересекаются")
	var g := _world()
	ok(g.houses.size() >= 12, "домов в поселениях ≥ 12 (%d)" % g.houses.size())
	var kinds := {}
	for i in g.houses.size():
		var h: Dictionary = g.houses[i]
		kinds[str(h["kind"])] = true
		var node := BuildingKit.build_house(h, g.t, cfg)
		var seat: Dictionary = node.get_meta("seat")
		var floor_y := node.position.y
		var bad := 0
		for p in BuildingRules.footprint_points(h["c"], float(h["w"]), float(h["d"]), float(h["yaw"])):
			var gy := g.t.height(p.x, p.y)
			if gy > floor_y - 0.29 or gy < float(seat["base_y"]) + 0.59:
				bad += 1
		eq(bad, 0, "дом %d (%s) не висит и не тонет" % [i, h["kind"]])
		var dp := BuildingRules.door_point(h["c"], float(h["d"]), float(h["yaw"]), 1.2)
		var rise := floor_y - g.t.height(dp.x, dp.y)
		var steps := int(node.get_meta("steps"))
		if rise > float(cfg.get("step_max", 0.38)):
			ok(steps > 0 and rise / steps <= float(cfg.get("step_h", 0.18)) + 0.001, "дом %d: порог %.2f м — ступени" % [i, rise])
		var shapes := 0
		for c in node.get_children():
			if c is CollisionShape3D:
				shapes += 1
		ok(shapes >= 2, "дом %d: есть формы столкновений" % i)
		ok(g.t.water_kind(h["c"].x, h["c"].y) == 0 and not g.t.is_gorge(h["c"].x, h["c"].y), "дом %d не в воде и не в разломе" % i)
		for j in range(i + 1, g.houses.size()):
			var o: Dictionary = g.houses[j]
			ok(not BuildingRules.overlap(h, o, 0.5), "дома %d и %d не пересекаются" % [i, j])
		node.free()
	for k in ["church", "stable", "house"]:
		ok(kinds.has(k), "есть постройка: " + k)
	return true


## Мосты: концы на сухом берегу вровень с дорогой, уклон настила в пределе, над разломом — подвесной; настил твёрдый.
func test_worldgen_bridges() -> bool:
	var data := Content.load_json("res://data/overworld.json")
	var bc: Dictionary = data.get("bridges", {})
	var g := _world()
	ok(g.bridges.size() >= 2, "мостов ≥ 2 (%d)" % g.bridges.size())
	var over := {}
	for br in g.bridges:
		var a: Vector3 = br["a"]
		var b: Vector3 = br["b"]
		over[str(br["over"])] = true
		var tag := "мост %s %s" % [br["kind"], br["road"]]
		ok(g.t.water_kind(a.x, a.z) == 0 and g.t.water_kind(b.x, b.z) == 0, tag + ": концы не в воде")
		ok(not g.t.is_gorge(a.x, a.z) and not g.t.is_gorge(b.x, b.z), tag + ": концы не в разломе")
		ok(absf(a.y - g.t.height(a.x, a.z)) < 0.7 and absf(b.y - g.t.height(b.x, b.z)) < 0.7, tag + ": концы вровень с землёй дороги")
		ok(absf(a.y - b.y) <= float(bc.get("max_deck_grade", 0.18)) * float(br["span"]) + 0.01, tag + ": уклон настила в пределе")
		eq(str(br["kind"]) == "rope", str(br["over"]) == "gorge", tag + ": подвесной — только над разломом")
		var node := BridgeKit.build(br, g.t, bc)
		var deck := node.get_node_or_null("Настил") as CollisionShape3D
		ok(deck != null and (deck.shape as ConcavePolygonShape3D).get_faces().size() > 12, tag + ": настил с формой столкновения")
		if deck != null:
			var faces := (deck.shape as ConcavePolygonShape3D).get_faces()
			for e: int in [0, faces.size() - 2]:            # края ленты настила на обоих берегах
				var wp := node.position + faces[e]
				ok(absf(wp.y - g.t.height(wp.x, wp.z)) < 0.25, tag + ": край настила вровень с берегом (%.2f)" % (wp.y - g.t.height(wp.x, wp.z)))
		var rails := 0
		for c in node.get_children():
			if c is CollisionShape3D and c != deck:
				rails += 1
		ok(rails >= 4, tag + ": перила/парапеты твёрдые (%d)" % rails)
		node.free()
	ok(over.has("river") and over.has("gorge"), "мосты и через реку, и через разлом")
	return true


## Лошадь: покупка, овёс, ×2 ровно на 60 с, пока сыта — овёс не тратится.
func test_horse_rules() -> bool:
	var cfg: Dictionary = Content.load_json("res://data/overworld.json").get("horse", {})
	var r := HorseRules.buy(100, false, cfg)
	ok(not r["ok"] and int(r["coins"]) == 100, "100 монет — лошадь не купить, ничего не списано")
	r = HorseRules.buy(400, false, cfg)
	ok(r["ok"] and int(r["coins"]) == 280, "400 монет — купили, осталось 280")
	ok(not HorseRules.buy(400, true, cfg)["ok"], "вторую не купить")
	ok(int(cfg.get("feed_price", 0)) >= 40, "овёс не дешевле улучшения дома (40)")
	r = HorseRules.buy_feed(44, 0, cfg)
	ok(not r["ok"] and int(r["coins"]) == 44, "44 монеты — овса не купить")
	r = HorseRules.buy_feed(45, 0, cfg)
	ok(r["ok"] and int(r["coins"]) == 0 and int(r["carried"]) == 1, "45 монет — мера овса")
	ok(HorseRules.buy_feed(500, 3, cfg)["reason"] == "full", "больше 3 мер не унести")
	ok(HorseRules.feed(0, 0.0, cfg)["reason"] == "empty", "нет овса — не покормить")
	r = HorseRules.feed(2, 0.0, cfg)
	ok(r["ok"] and int(r["carried"]) == 1 and float(r["boost_left"]) == 60.0, "покормили: мера съедена, 60 с ускорения")
	r = HorseRules.feed(1, 30.0, cfg)
	ok(not r["ok"] and int(r["carried"]) == 1 and float(r["boost_left"]) == 30.0, "сыта — овёс не тратится и не продлевает")
	var gallop := float(cfg.get("gallop_speed", 13.0))
	var b := 60.0
	var dt := 1.0 / 60.0
	for i in 3594:                                   # 59,9 с
		b = HorseRules.tick(b, dt)
	ok(absf(HorseRules.speed(HorseRules.Gait.GALLOP, b, cfg) - gallop * 2.0) < 0.001, "на 59,9 с — скорость ×2")
	for i in 6:                                      # 60,0 с
		b = HorseRules.tick(b, dt)
	eq(b, 0.0, "на 60,0 с ускорение кончилось")
	ok(absf(HorseRules.speed(HorseRules.Gait.GALLOP, b, cfg) - gallop) < 0.001, "на 60,0 с — обычная скорость")
	ok(HorseRules.feed(1, b, cfg)["ok"], "после конца ускорения можно кормить снова")
	eq(HorseRules.gait_for(0.0, false), HorseRules.Gait.STAND, "без ввода — стоит")
	eq(HorseRules.gait_for(1.0, false), HorseRules.Gait.TROT, "вперёд — рысь")
	eq(HorseRules.gait_for(1.0, true), HorseRules.Gait.GALLOP, "с Shift — галоп")
	ok(not HorseRules.can_step(20.0, 10.0, -INF, cfg), "обрыв 10 м — не шагнуть")
	ok(HorseRules.can_step(20.0, 18.0, -INF, cfg), "спуск 2 м — можно")
	ok(not HorseRules.can_step(2.0, 0.0, 1.5, cfg), "вода 1,5 м — глубоко")
	ok(HorseRules.can_step(2.0, 1.0, 1.5, cfg), "брод 0,5 м — можно")
	ok(HorseRules.can_step(4.0, 4.0, 1.2, cfg), "мост над водой — можно (опора выше воды)")
	ok(not HorseRules.can_step(4.0, NAN, -INF, cfg), "нет опоры — не шагнуть")
	return true


# ---------------------------------------------------------------- растительность: трава и жизнь (FOLIAGE_AND_AMBIENCE.md)

func test_foliage_data() -> bool:
	var fs := load("res://data/foliage.tres") as FoliageSettings
	ok(fs != null, "data/foliage.tres читается как FoliageSettings")
	if fs == null:
		return true
	ok(fs.density > 0.0 and fs.max_height > fs.base_height and fs.reed_height > fs.max_height, "высоты: обычная < высокая < камыш")
	ok(fs.near_dist < fs.mid_dist and fs.fade_band > 0.0, "зоны дальности: ближняя < средняя")
	ok(fs.recover_sec > 1.0 and fs.max_bend_deg <= 85.0, "трава поднимается за секунды и не ложится плашмя")
	return true


func test_foliage_rules() -> bool:
	var s := FoliageSettings.new()
	eq(FoliageRules.hero_push("ride", 5.0, s)["s"], 0.0, "верхом герой не приминает (приминает лошадь)")
	eq(FoliageRules.hero_push("swim", 2.0, s)["s"], 0.0, "в воде — нет")
	var walk := FoliageRules.hero_push("move", 2.0, s)
	var run := FoliageRules.hero_push("move", 6.5, s)
	var dash := FoliageRules.hero_push("dash", 12.0, s)
	ok(float(run["r"]) > float(walk["r"]) and float(dash["r"]) > float(run["r"]), "пятно: шаг < бег < рывок")
	ok(float(FoliageRules.hero_push("move", 0.0, s)["s"]) < float(walk["s"]), "стоя — слабее, чем на ходу")
	eq(FoliageRules.landing_push(s.land_min_fall - 0.5, s)["s"], 0.0, "мягкое приземление — без всплеска")
	var land := FoliageRules.landing_push(s.land_min_fall + 6.0, s)
	ok(float(land["r"]) >= s.land_radius and float(land["s"]) > 1.0, "жёсткое приземление — широкое кольцо")
	var hw := FoliageRules.horse_push(1, s)
	var hg := FoliageRules.horse_push(3, s)
	ok(float(hg["r"]) > float(hw["r"]) and float(hg["s"]) > float(hw["s"]), "галоп приминает шире и сильнее шага")
	ok(float(hg["r"]) > float(dash["r"]), "лошадь в галопе — шире героя в рывке")
	var gp := FoliageRules.generic_push(0.6, 1.0, 0.0)
	ok(float(gp["s"]) < float(FoliageRules.generic_push(0.6, 1.0, 4.0)["s"]), "тележка стоя приминает слабее, чем на ходу")
	eq(FoliageRules.height_fade(0.0, s.pusher_max_height), 1.0, "на земле — полная сила")
	eq(FoliageRules.height_fade(s.pusher_max_height + 0.1, s.pusher_max_height), 0.0, "в прыжке над травой — ничего")
	eq(FoliageRules.kernel(0.0, 1.0, 1.0), 1.0, "в центре пятна — полная сила")
	eq(FoliageRules.kernel(1.0, 1.0, 1.0), 0.0, "на краю пятна — ноль")
	ok(FoliageRules.decay(1.0, 0.05 * s.recover_sec, s.recover_sec) > 0.99, "сразу после — лежит")
	ok(FoliageRules.decay(1.0, 0.6 * s.recover_sec, s.recover_sec) < 0.6, "через полсрока — поднимается")
	eq(FoliageRules.decay(1.0, s.recover_sec, s.recover_sec), 0.0, "через recover_sec — стоит")
	ok(FoliageRules.bend_angle(5.0, s.max_bend_deg) <= deg_to_rad(s.max_bend_deg) + 1e-5, "наклон не больше max_bend_deg")
	return true


## Пучки — объёмные: изогнутые травинки из нескольких отрезков, у дальнего вида — меньше треугольников.
func test_foliage_meshes() -> bool:
	for k in FoliageField.LAYERS:
		var m0 := FoliageMeshes.clump(k, 0)
		var m1 := FoliageMeshes.clump(k, 1)
		var t0 := FoliageMeshes.tri_count(m0)
		var t1 := FoliageMeshes.tri_count(m1)
		ok(t0 >= 40, "%s: в пучке ≥ 40 треугольников (%d)" % [k, t0])
		ok(t1 < t0, "%s: дальний вид проще (%d < %d)" % [k, t1, t0])
		ok(t0 <= 400, "%s: пучок не тяжелее 400 треугольников (%d)" % [k, t0])
		var ab := m0.get_aabb()
		ok(ab.size.y > 0.5 and ab.size.y < 1.4, "%s: высота пучка около 1 (масштаб = высота, %.2f)" % [k, ab.size.y])
		ok(ab.size.x > 0.15 and ab.size.z > 0.15, "%s: пучок объёмный, не плоский крест" % k)
	return true


func test_foliage_trample() -> bool:
	var s := FoliageSettings.new()
	var tr := FoliageTrample.new().setup(s)
	var p := Vector3(10.0, 0.0, -20.0)
	tr.stamp(p, {"r": 1.0, "s": 1.0}, Vector2(1, 0))
	ok(tr.strength_at(p.x, p.z) > 0.9, "под ногой трава легла")
	ok(tr.strength_at(p.x + 3.0, p.z) < 0.01, "в трёх метрах — стоит")
	tr.stamp(p, {"r": 1.0, "s": 0.3})
	ok(tr.strength_at(p.x, p.z) > 0.9, "слабый толчок не поднимает лежащую траву")
	tr.update(s.recover_sec * 0.5)
	var mid := tr.strength_at(p.x, p.z)
	ok(mid > 0.05 and mid < 0.95, "через полсрока поднимается (%.2f)" % mid)
	tr.update(s.recover_sec * 0.5 + 0.6)
	ok(tr.strength_at(p.x, p.z) < 0.01, "через recover_sec — поднялась")
	ok(tr.active_count() == 0, "старые следы стёрты с карты")
	# карта по кругу: след в 2 картах от первого — то же место карты, старый не мешает
	var far := p + Vector3(s.trample_map_m * 2.0, 0, 0)
	tr.stamp(far, {"r": 1.0, "s": 1.0})
	ok(tr.strength_at(far.x, far.z) > 0.9, "карта по кругу работает вдали от начала")
	return true


## Строгие маски: ни одного пучка на дорогах, в домах, на крыльце, на мостах, у входа в пещеру и в воде (зёрна 7 и 3).
func test_foliage_masks() -> bool:
	var data := Content.load_json("res://data/overworld.json")
	var s := FoliageSettings.new()
	for sd in [7, 3]:
		var g := _world() if sd == 7 else WorldGen.generate(data, 3, 0, 4.0)
		var sum0 := g.t.checksum()
		var nt := g.trees.size()
		var f := FoliageField.build(g, data, s)
		eq(g.t.checksum(), sum0, "зерно %d: поле травы не меняет рельеф" % sd)
		eq(g.trees.size(), nt, "зерно %d: поле травы не меняет деревья" % sd)
		var keys := {}
		for h in g.houses:
			_fol_keys(keys, h["c"], s.chunk)
		for br in g.bridges:
			var a: Vector3 = br["a"]
			var b: Vector3 = br["b"]
			_fol_keys(keys, Vector2(a.x, a.z), s.chunk)
			_fol_keys(keys, Vector2(b.x, b.z), s.chunk)
		for cv in g.caves:
			var cp: Vector3 = cv["pos"]
			_fol_keys(keys, Vector2(cp.x, cp.z), s.chunk)
		for r in g.roads:
			var pts: PackedVector3Array = r["pts"]
			for i in range(0, pts.size(), 40):
				_fol_keys(keys, Vector2(pts[i].x, pts[i].z), s.chunk)
		var bad := {"house": 0, "door": 0, "road": 0, "bridge": 0, "cave": 0, "water": 0}
		var n := 0
		var first := {}
		for k in keys:
			var res := f.scatter_chunk(k, s.chunk)
			var c: Vector3 = res["center"]
			for ln in FoliageField.LAYERS:
				var L: Dictionary = res["layers"][ln]
				var buf: PackedFloat32Array = L["buf"]
				for i in int(L["count"]):
					var o := i * FoliageField.STRIDE
					var p := Vector2(c.x + buf[o + 3], c.z + buf[o + 11])
					var y := c.y + buf[o + 7]
					n += 1
					var why := _fol_violation(g, f, p, y, ln)
					if why != "":
						bad[why] += 1
						if not first.has(why):
							first[why] = "%s %s %.2f край дороги %.2f до фигур %.2f" % [ln, str(p), y, f.road_edge(p.x, p.y), f.hard_sd(p)]
		ok(n > 5000, "зерно %d: у построек и дорог трава есть (%d пучков)" % [sd, n])
		for k in bad:
			eq(bad[k], 0, "зерно %d: пучков в запретной зоне «%s» (первый: %s)" % [sd, k, first.get(k, "-")])
		var bb := 0
		var bwhy := ""
		for bu in f.bushes():
			var bp: Vector3 = bu["p"]
			var w := _fol_violation(g, f, Vector2(bp.x, bp.z), bp.y + 0.1, "bush")
			if w != "":
				bb += 1
				bwhy = "%s %s" % [w, str(bp)]
		eq(bb, 0, "зерно %d: кусты не на дорогах, не в домах и не в воде (%s)" % [sd, bwhy])
	return true


func _fol_keys(keys: Dictionary, p: Vector2, ch: float) -> void:
	var k := Vector2i(int(floor(p.x / ch)), int(floor(p.y / ch)))
	for dz in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			keys[k + Vector2i(dx, dz)] = true


## Нарушение маски в точке — независимой от поля травы геометрией (дом по размеру, дорога по ломаной, мост по оси).
func _fol_violation(g: WorldGen, f: FoliageField, p: Vector2, y: float, ln: String) -> String:
	for h in g.houses:
		var hc: Vector2 = h["c"]
		var yaw := float(h["yaw"])
		var dlt := p - hc
		var lx := dlt.dot(Vector2(cos(yaw), -sin(yaw)))
		var lz := dlt.dot(Vector2(sin(yaw), cos(yaw)))
		if absf(lx) < float(h["w"]) * 0.5 + 0.2 and absf(lz) < float(h["d"]) * 0.5 + 0.2:
			return "house"
		if p.distance_to(BuildingRules.door_point(hc, float(h["d"]), yaw, 1.2)) < 1.6:
			return "door"
	for br in g.bridges:
		var a: Vector3 = br["a"]
		var b: Vector3 = br["b"]
		if Geometry2D.get_closest_point_to_segment(p, Vector2(a.x, a.z), Vector2(b.x, b.z)).distance_to(p) < float(br.get("width", 4.0)) * 0.5:
			return "bridge"
	for cv in g.caves:
		var cp: Vector3 = cv["pos"]
		if p.distance_to(Vector2(cp.x, cp.z)) < 3.5:
			return "cave"
	for r in g.roads:
		var pts: PackedVector3Array = r["pts"]
		for i in pts.size() - 1:
			var a2 := Vector2(pts[i].x, pts[i].z)
			if a2.distance_to(p) > 12.0:
				continue
			if Geometry2D.get_closest_point_to_segment(p, a2, Vector2(pts[i + 1].x, pts[i + 1].z)).distance_to(p) < f.road_half:
				return "road"
	if ln != "reed" and (g.t.water_kind(p.x, p.y) != 0 or y < g.t.water_y):
		return "water"
	if ln == "reed" and g.t.water_y - g.t.height(p.x, p.y) > 0.6:
		return "water"
	return ""


## Дикий луг: трава густая и высокая (по колено — по пояс герою 1,74 м), у воды — камыш, всё одинаково по зерну.
func test_foliage_meadow() -> bool:
	var data := Content.load_json("res://data/overworld.json")
	var s := FoliageSettings.new()
	var g := _world()
	var f := FoliageField.build(g, data, s)
	var sp := f.find_spot("meadow", Vector2(g.spawn.x, g.spawn.z))
	ok(sp != Vector3.INF, "дикий луг нашёлся")
	if sp == Vector3.INF:
		return true
	var key := Vector2i(int(floor(sp.x / s.chunk)), int(floor(sp.z / s.chunk)))
	var a := f.scatter_chunk(key, s.chunk)
	var b := f.scatter_chunk(key, s.chunk)
	var same := true
	for ln in FoliageField.LAYERS:
		same = same and (a["layers"][ln]["buf"] as PackedFloat32Array) == (b["layers"][ln]["buf"] as PackedFloat32Array)
	ok(same, "кусок травы одинаков при повторной раскладке")
	var blades := 0.0
	var per := {"grass": 10.0, "tall": 8.0, "reed": 7.0, "flower": 3.0, "fern": 7.0}
	var tall_h: Array = []
	var grass_h: Array = []
	for ln in FoliageField.LAYERS:
		var L: Dictionary = a["layers"][ln]
		# спрайты капитана (этап 9): в одной карточке много травинок, пучков меньше в sprite_density раз
		var dens := float(s.sprite_density.get(ln, 1.0)) if s.sprites else 1.0
		blades += int(L["count"]) * float(per[ln]) / maxf(0.05, dens)
		var top := FoliageMeshes.clump(ln, 0).get_aabb().end.y
		var buf: PackedFloat32Array = L["buf"]
		for i in int(L["count"]):
			var h := buf[i * FoliageField.STRIDE + 5] * top
			if ln == "tall":
				tall_h.append(h)
			elif ln == "grass":
				grass_h.append(h)
	var bpm := blades / (s.chunk * s.chunk)
	ok(bpm >= 25.0, "на лугу ≥ 25 травинок на м² (было 5; сейчас %.0f)" % bpm)
	tall_h.sort()
	grass_h.sort()
	ok(tall_h.size() > 200, "на лугу много высокой травы (%d пучков)" % tall_h.size())
	if tall_h.size() > 0 and grass_h.size() > 0:
		var tm: float = tall_h[tall_h.size() / 2]
		var gm: float = grass_h[grass_h.size() / 2]
		ok(tm >= 0.75 and tm <= 1.25, "высокая трава — от колена до пояса (медиана %.2f м)" % tm)
		ok(gm >= 0.4 and gm <= 0.95, "обычная трава на лугу — до колена и выше (медиана %.2f м)" % gm)
		ok(float(tall_h[int(tall_h.size() * 0.9)]) >= 0.95, "десятая часть — по пояс (%.2f м)" % float(tall_h[int(tall_h.size() * 0.9)]))
	# у дороги трава ниже, чем в поле (маска уменьшает высоту, а не только густоту)
	var near := 0.0
	var far := 0.0
	var cnt := 0
	for r in g.roads:
		var pts: PackedVector3Array = r["pts"]
		for i in range(10, pts.size() - 10, 25):
			var dv := Vector2(pts[i + 1].x - pts[i].x, pts[i + 1].z - pts[i].z).normalized()
			var side := Vector2(-dv.y, dv.x)
			var q1 := Vector2(pts[i].x, pts[i].z) + side * (f.road_half + s.road_pad + 0.6)
			var q2 := Vector2(pts[i].x, pts[i].z) + side * (f.road_half + s.road_pad + s.road_short + 3.0)
			var s1 := f.site(q1.x, q1.y)
			var s2 := f.site(q2.x, q2.y)
			if bool(s1["ok"]) and bool(s2["ok"]) and float(s2["sd"]) > 5.0 and float(s1["sd"]) > 5.0:
				near += float(s1["h_mul"])
				far += float(s2["h_mul"])
				cnt += 1
	ok(cnt > 10 and near < far * 0.75, "у края дороги трава ниже (%.2f против %.2f, точек %d)" % [near / maxi(cnt, 1), far / maxi(cnt, 1), cnt])
	var shore := f.find_spot("shore", Vector2(g.spawn.x, g.spawn.z))
	ok(shore != Vector3.INF, "берег с камышом нашёлся")
	if shore != Vector3.INF:
		var sk := f.scatter_chunk(Vector2i(int(floor(shore.x / s.chunk)), int(floor(shore.z / s.chunk))), s.chunk)
		ok(int(sk["layers"]["reed"]["count"]) > 30, "у воды растёт камыш (%d)" % int(sk["layers"]["reed"]["count"]))
	return true


## Очистка на ходу (открылся вход в пещеру): в круге нет травы, круг переживает пересборку поля системой.
func test_foliage_clear() -> bool:
	var data := Content.load_json("res://data/overworld.json")
	var s := FoliageSettings.new()
	var g := _world()
	var f := FoliageField.build(g, data, s)
	var sp := f.find_spot("meadow", Vector2(g.spawn.x, g.spawn.z))
	ok(sp != Vector3.INF, "луг для очистки нашёлся")
	if sp == Vector3.INF:
		return true
	var c := Vector2(sp.x, sp.z)
	ok(bool(f.site(c.x, c.y)["ok"]), "до очистки трава растёт")
	f.clear_area(c, 4.0)
	ok(not bool(f.site(c.x, c.y)["ok"]), "после очистки в центре круга не растёт")
	var key := Vector2i(int(floor(c.x / s.chunk)), int(floor(c.y / s.chunk)))
	var inside := 0
	for dz in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var res := f.scatter_chunk(key + Vector2i(dx, dz), s.chunk)
			var cc: Vector3 = res["center"]
			for ln in FoliageField.LAYERS:
				var L: Dictionary = res["layers"][ln]
				var buf: PackedFloat32Array = L["buf"]
				for i in int(L["count"]):
					var o := i * FoliageField.STRIDE
					if Vector2(cc.x + buf[o + 3], cc.z + buf[o + 11]).distance_to(c) < 4.0:
						inside += 1
	eq(inside, 0, "в очищенном круге ни одного пучка")
	var sys := FoliageSystem.new().setup(f, s, g, data)
	sys.clear_area(sp, 4.0)
	sys.rebuild()
	ok(sys.field != f and not bool(sys.field.site(c.x, c.y)["ok"]), "после пересборки поля круг остался чистым")
	sys.free()
	return true


# ---------------------------------------------------------------- задание 6, часть 2: живой мир (FOLIAGE_AND_AMBIENCE.md §10–14)

## Конфиг живого мира читается, у всех разделов есть ключевые числа; свои звуки есть на диске.
func test_living_data() -> bool:
	var c := ModelOverrides.cfg()
	for k in ["doors", "caves", "chains", "spawn", "death_sounds", "models"]:
		ok(c.has(k), "в living_world.json есть раздел %s" % k)
	ok(float(c["doors"]["open_deg"]) > 45.0 and float(c["doors"]["open_sec"]) > 0.2, "дверь открывается заметно и не мгновенно")
	ok(float(c["spawn"]["safe_spawn_r"]) >= 30.0, "у точки появления широкая зона без врагов")
	ok(int(c["chains"]["links"]) >= 4, "в цепи есть звенья")
	for ev in ["death_hero", "death_light", "death_brute", "door_open", "door_close", "door_rattle", "chain_clink", "chain_creak"]:
		ok(SfxBank.variants(ev).size() >= 1, "есть звук %s" % ev)
	for ev in ["death_hero", "death_light", "death_brute"]:
		ok(SfxBank.variants(ev).size() >= 3, "у %s несколько вариантов" % ev)
	ok(ModelOverrides.instance("horse") == null or ModelOverrides.has("horse"), "без своего файла подмены нет")
	ok(not ModelOverrides.has("__нет_такой_модели__"), "несуществующей подмены нет")
	return true


## Звуки смерти: герой, лёгкий враг и громила — разные события.
func test_death_sound_rules() -> bool:
	var c := DeathSoundRules.cfg()
	eq(DeathSoundRules.event("hero", c), "death_hero", "событие героя")
	eq(DeathSoundRules.klass("goblin", {"hp": 3}, c), "light", "гоблин — лёгкий")
	eq(DeathSoundRules.klass("ow_brute", {"hp": 5}, c), "brute", "громила по списку")
	eq(DeathSoundRules.klass("x", {"hp": 40}, c), "brute", "много здоровья — громила")
	eq(DeathSoundRules.klass("x", {"hp": 3, "boss": true}, c), "brute", "босс — громила")
	eq(DeathSoundRules.klass("x", {"hp": 3, "height": 2.6}, c), "brute", "высокий — громила")
	eq(DeathSoundRules.event("light", c), "death_light", "событие лёгкого")
	eq(DeathSoundRules.event("brute", c), "death_brute", "событие громилы")
	ok(DeathSoundRules.keep_material_cry("cry_bones", c), "стук костей остаётся")
	ok(not DeathSoundRules.keep_material_cry("cry_goblin", c), "голосовой крик не дублируется")
	var combat := Content.load_json("res://data/combat.json")
	var kinds := {}
	for k in combat.get("enemies", {}):
		kinds[DeathSoundRules.klass(k, combat["enemies"][k], c)] = true
	ok(kinds.has("light") and kinds.has("brute"), "среди боевых видов есть и лёгкие, и громилы")
	return true


## Умный спавн: зоны, выбор лагерей (вне зон, с промежутком, по зерну), пробуждение, перенос у входа в подземелье.
func test_spawn_rules() -> bool:
	var cfg: Dictionary = ModelOverrides.cfg()["spawn"]
	var zones := [{"c": Vector2.ZERO, "r": 60.0, "kind": "spawn"}, {"c": Vector2(200, 0), "r": 22.0, "kind": "entrance"}]
	eq(SpawnRules.in_zone(Vector2(10, 10), zones), "spawn", "у точки появления — зона")
	eq(SpawnRules.in_zone(Vector2(210, 0), zones), "entrance", "у входа — зона")
	ok(SpawnRules.is_safe(Vector2(120, 0), zones), "между ними — можно")
	var cands: Array = []
	for i in 60:
		var a := i * 0.7
		cands.append({"c": Vector2(cos(a), sin(a)) * (20.0 + i * 6.0), "site": ["ruin", "bridge", "road", "forest"][i % 4], "score": 1.0})
	var camps := SpawnRules.pick_camps(cands, zones, cfg, 7)
	ok(camps.size() >= 2 and camps.size() <= int(cfg["camp_count"]), "лагерей сколько надо (%d)" % camps.size())
	var sr := float(cfg["squad_radius"])
	for c in camps:
		var cc: Vector2 = c["c"]
		for z in zones:
			ok(cc.distance_to(z["c"]) >= float(z["r"]) + sr, "лагерь %s не задевает зону %s" % [c["id"], z["kind"]])
		for m in c["members"]:
			ok(SpawnRules.is_safe(cc + (m["off"] as Vector2), zones), "боец лагеря вне зоны")
		ok(c["members"].size() >= int(cfg["squad_min"]) and c["members"].size() <= int(cfg["squad_max"]), "размер отряда в пределах")
		for o in camps:
			if o != c:
				ok(cc.distance_to(o["c"]) >= float(cfg["camp_spacing"]), "лагеря не слиплись")
	var again := SpawnRules.pick_camps(cands, zones, cfg, 7)
	eq(again.size(), camps.size(), "то же зерно — столько же лагерей")
	ok(again.size() > 0 and (again[0]["c"] as Vector2) == (camps[0]["c"] as Vector2), "то же зерно — те же места")
	# пробуждение
	ok(not SpawnRules.should_wake(5.0, true, true, cfg), "под носом у героя не появляются")
	ok(SpawnRules.should_wake(float(cfg["near_dist"]) - 1.0, false, false, cfg), "рядом — просыпаются всегда")
	ok(SpawnRules.should_wake(40.0, true, false, cfg), "видно с 40 м — просыпаются")
	ok(not SpawnRules.should_wake(40.0, false, false, cfg), "не видно и триггер не пройден — спят")
	ok(SpawnRules.should_wake(40.0, false, true, cfg), "прошёл триггер на дороге — просыпаются")
	ok(not SpawnRules.should_wake(500.0, true, true, cfg), "очень далеко — спят")
	ok(SpawnRules.should_sleep(200.0, false, cfg) and not SpawnRules.should_sleep(200.0, true, cfg), "засыпают далеко и не в бою")
	ok(not SpawnRules.should_respawn(9999.0, 999.0, cfg) or float(cfg["respawn_sec"]) > 0.0, "убитые не возвращаются при respawn_sec 0")
	# подземелье: враг у входа переносится внутри своей комнаты за зону
	var pts: Array = []
	for x in range(8, 13):
		for z in range(11, 16):
			pts.append(Vector2(x, z))
	var moved := SpawnRules.relocate(Vector2(10, 13.2), Vector2(10, 14.3), 1.5, pts)
	ok(moved.distance_to(Vector2(10, 14.3)) >= 1.5, "перенесён за зону входа (%s)" % str(moved))
	ok(moved in pts, "перенесён в точку своей комнаты")
	eq(SpawnRules.relocate(Vector2(10, 8), Vector2(10, 14.3), 1.5, pts), Vector2(10, 8), "дальний враг остаётся на месте")
	return true


## Режиссёр на мире по зерну: лагеря есть, ни один отряд не стоит в зоне; кандидаты не на воде и не на склоне.
func test_spawn_director() -> bool:
	var g := _world()
	var cfg: Dictionary = ModelOverrides.cfg()["spawn"]
	var zones := SpawnDirector.build_zones(g, cfg)
	ok(zones.size() >= 1 + g.caves.size() + g.settlements.size(), "зоны: появление, входы, поселения")
	var cands := SpawnDirector.candidates(g, cfg)
	ok(cands.size() >= 5, "мест под лагеря хватает (%d)" % cands.size())
	var camps := SpawnRules.pick_camps(cands, zones, cfg, g.seed_value)
	ok(camps.size() >= 3, "лагерей в мире хватает (%d)" % camps.size())
	var bad := 0
	for c in camps:
		for m in c["members"]:
			if not SpawnRules.is_safe((c["c"] as Vector2) + (m["off"] as Vector2), zones):
				bad += 1
	eq(bad, 0, "ни одного бойца в зоне безопасности")
	var sp := Vector2(g.spawn.x, g.spawn.z)
	for c in camps:
		ok((c["c"] as Vector2).distance_to(sp) >= float(cfg["safe_spawn_r"]), "лагерь далеко от точки появления")
	return true


## Ход двери: начало и конец точные, ход монотонный до перехлёста, перехлёст небольшой.
func test_door_curve() -> bool:
	ok(is_zero_approx(HingedDoor.curve(0.0, 0.07)), "начало хода — закрыта")
	ok(is_equal_approx(HingedDoor.curve(1.0, 0.07), 1.0), "конец хода — ровно открыта")
	var mx := 0.0
	for i in 101:
		mx = maxf(mx, HingedDoor.curve(i / 100.0, 0.07))
	ok(mx > 1.0 and mx < 1.06, "перехлёст есть и небольшой (%.3f)" % mx)
	ok(HingedDoor.curve(0.5, 0.0) == 0.5, "без перехлёста — середина в середине")
	var d := HingedDoor.new().setup("Проба", ModelOverrides.cfg()["doors"])
	add_child(d)
	ok(d.get_child_count() > 0, "у двери есть створки")
	d.set_open_now(true)
	ok(d.is_open and d.amount >= 0.99, "сразу открытая — открыта")
	d.set_locked(true)
	ok(d.locked, "запирается")
	d.queue_free()
	return true


## Сени пещеры: на площади нет травы, деревьев и камней; очистка не трогает рельеф и раскладку по зерну.
func test_cave_vestibule() -> bool:
	var g := _world()
	if g.caves.is_empty():
		ok(false, "в мире есть пещеры")
		return true
	var data := Content.load_json("res://data/overworld.json")
	var s := FoliageSettings.new()
	var f := FoliageField.build(g, data, s)
	var bad_grass := 0
	var bad_trees := 0
	for cv in g.caves:
		var fp := CaveVestibule.footprint(cv)
		var cc: Vector2 = fp["c"]
		var yaw := float(fp["yaw"])
		for i in 5:
			for j in 5:
				var lx := (i / 4.0 - 0.5) * float(fp["hw"]) * 1.6
				var lz := (j / 4.0 - 0.5) * float(fp["hd"]) * 1.6
				var p := cc + Vector2(cos(yaw), -sin(yaw)) * lx + Vector2(sin(yaw), cos(yaw)) * lz
				if bool(f.site(p.x, p.y).get("ok", false)):
					bad_grass += 1
		for tr in g.trees:
			if Vector2((tr["p"] as Vector3).x, (tr["p"] as Vector3).z).distance_to(cc) < minf(float(fp["hw"]), float(fp["hd"])):
				bad_trees += 1
	eq(bad_grass, 0, "в сенях трава не растёт")
	eq(bad_trees, 0, "в сенях нет деревьев")
	var root := CaveVestibule.build(g.caves[0], g.t)
	add_child(root)
	var doors := root.find_children("*", "HingedDoor", true, false)
	eq(doors.size(), 1, "у сеней есть ворота")
	ok(root.find_children("*", "SwingingChain", true, false).size() >= 1, "в сенях висят цепи")
	ok(root.find_children("*", "CollisionShape3D", true, false).size() >= 6, "у сеней есть стены, пол и свод с коллизией")
	root.queue_free()
	return true


## Подмена моделей: настоящий .glb в user://custom/ ставится вместо процедурной створки и звена; без файла — процедурные.
## Свои файлы пользователя тест не трогает: если такой уже лежит — проверка пропускается.
func test_model_overrides() -> bool:
	var dir := str(ModelOverrides.cfg()["models"].get("user_dir", "user://custom/"))
	var ids := ["door_house", "chain_link"]
	for id in ids:
		if FileAccess.file_exists(dir + id + ".glb") or ResourceLoader.exists("res://art/custom/%s.glb" % id):
			ok(true, "у пользователя своя %s — проверка пропущена" % id)
			return true
	DirAccess.make_dir_recursive_absolute(dir)
	for id in ids:
		var root := Node3D.new()
		root.name = id
		var mi := MeshInstance3D.new()
		mi.name = "Сетка"
		var bm := BoxMesh.new()
		bm.size = Vector3(0.3, 0.2, 0.05)
		mi.mesh = bm
		root.add_child(mi)
		mi.owner = root
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		eq(doc.append_from_scene(root, st), OK, "сцена %s собрана в glTF" % id)
		eq(doc.write_to_filesystem(st, dir + id + ".glb"), OK, "файл %s.glb записан" % id)
		root.free()
	ModelOverrides.reset()
	ok(ModelOverrides.has("door_house") and ModelOverrides.path_for("door_house").begins_with("user://"), "файл найден в user://custom/")
	var inst := ModelOverrides.instance("door_house")
	ok(inst != null and str(inst.name) == "Модель_door_house", "модель из файла создаётся")
	if inst != null:
		inst.free()
	var d := HingedDoor.new().setup("Проба-glb", ModelOverrides.cfg()["doors"])
	add_child(d)
	ok(d.find_children("Модель_door_house", "", true, false).size() >= 1, "створка двери — из файла")
	d.queue_free()
	var ch := SwingingChain.new()
	ch.links = 6
	add_child(ch)
	var mmis := ch.find_children("*", "MultiMeshInstance3D", true, false)
	ok(mmis.size() == 1 and (mmis[0] as MultiMeshInstance3D).multimesh.mesh != null, "звенья цепи есть")
	var mesh_aabb := (mmis[0] as MultiMeshInstance3D).multimesh.mesh.get_aabb() if mmis.size() == 1 else AABB()
	ok(mesh_aabb.size.is_equal_approx(Vector3(0.3, 0.2, 0.05)), "звено цепи — сетка из файла (%s)" % str(mesh_aabb.size))
	ch.queue_free()
	for id in ids:
		DirAccess.remove_absolute(dir + id + ".glb")
	ModelOverrides.reset()
	ok(not ModelOverrides.has("door_house") and ModelOverrides.instance("chain_link") == null, "файлы убраны — снова процедурные модели")
	await get_tree().process_frame
	return true


## Свои модели капитана в art/custom/: размеры совпадают с проёмом/лошадью, правая створка ворот — своя половина.
## Нет файла — проверка этой модели пропускается (процедурные модели проверяет test_model_overrides).
func test_custom_models_fit() -> bool:
	var want := {"door_house": Vector3(1.36, 2.38, 0.12), "door_cave_gate": Vector3(1.75, 3.7, 0.16),
		"door_cave_gate_r": Vector3(1.75, 3.7, 0.16)}
	for id: String in want:
		if not ResourceLoader.exists("res://art/custom/%s.glb" % id):
			continue
		var inst := ModelOverrides.instance(id)
		ok(inst != null, "%s создаётся" % id)
		if inst == null:
			continue
		var bb := _mesh_aabb(inst, Transform3D.IDENTITY)
		var sz: Vector3 = want[id]
		ok(absf(bb.size.x - sz.x) < 0.03 and absf(bb.size.y - sz.y) < 0.03 and absf(bb.size.z - sz.z) < 0.03,
			"%s по размеру проёма (%s)" % [id, str(bb.size)])
		ok(absf(bb.position.y) < 0.02 and absf(bb.get_center().x) < 0.02, "%s: низ на y=0, по центру X" % id)
		inst.free()
	if ResourceLoader.exists("res://art/custom/horse.glb"):
		var h := ModelOverrides.instance("horse")
		var hb := _mesh_aabb(h, Transform3D.IDENTITY)
		ok(hb.size.y > 2.0 and hb.size.y < 2.6 and hb.size.z > hb.size.x * 1.8, "лошадь: рост 2–2,6 м, длинная вдоль Z (%s)" % str(hb.size))
		ok(absf(hb.position.y) < 0.02, "лошадь стоит на y=0")
		h.free()
	if ResourceLoader.exists("res://art/custom/door_cave_gate_r.glb"):
		var g := HingedDoor.new()
		g.leaves = 2
		g.width = 3.5
		g.height = 3.7
		g.style = "cave_gate"
		g.setup("Проба-ворота", ModelOverrides.cfg()["doors"])
		add_child(g)
		ok(g.get_node("Створка0").find_children("Модель_door_cave_gate", "", true, false).size() == 1, "левая створка — левая половина")
		ok(g.get_node("Створка1").find_children("Модель_door_cave_gate_r", "", true, false).size() == 1, "правая створка — правая половина")
		g.queue_free()
		await get_tree().process_frame
	ModelOverrides.reset()                      # не держать загруженные модели до выхода
	return true


func _mesh_aabb(n: Node, xf: Transform3D) -> AABB:
	var out := AABB()
	var first := true
	var here := xf * ((n as Node3D).transform if n is Node3D else Transform3D.IDENTITY)
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		out = here * (n as MeshInstance3D).mesh.get_aabb()
		first = false
	for c in n.get_children():
		var cb := _mesh_aabb(c, here)
		if cb.size == Vector3.ZERO:
			continue
		out = cb if first else out.merge(cb)
		first = false
	return out


# --- этап 7: бой, камера, ИИ (COMBAT_AND_AI.md) ---

## Живая камера: бой — дальше, босс — ещё дальше и выше, рывок — шире FOV; упреждение по ходу; толчок затухает.
func test_camera_rules() -> bool:
	var cfg: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string("res://data/player.json")) as Dictionary)["camera"]
	var calm := CameraRules.want({}, cfg)
	eq(calm["dist"], float(cfg["distance"]), "спокойно — обычная дистанция")
	var fight := CameraRules.want({"threat": 1.0}, cfg)
	ok(float(fight["dist"]) > float(calm["dist"]), "в бою камера отъезжает")
	var boss := CameraRules.want({"boss": true}, cfg)
	ok(float(boss["dist"]) >= float(cfg["boss_distance"]) and float(boss["height"]) > float(calm["height"]), "босс — дальше и выше")
	var dash := CameraRules.want({"dash": true}, cfg)
	ok(float(dash["fov"]) > float(calm["fov"]), "рывок расширяет FOV")
	eq(CameraRules.want({}, {})["dist"], 4.3, "без ключей — прежняя камера")
	eq(CameraRules.lead(Vector3.ZERO, cfg), Vector3.ZERO, "стоим — без упреждения")
	var ld := CameraRules.lead(Vector3(0, 0, -7.6), cfg)
	ok(ld.z < -0.5 and absf(ld.y) < 0.001, "упреждение вперёд по ходу")
	eq(CameraRules.threat([], 10.0), 0.0, "никого — угрозы нет")
	ok(CameraRules.threat([2.0, 3.0, 4.0], 10.0) >= 0.99, "трое рядом — угроза полная")
	var cands := [{"pos": Vector3(0, 0, -4), "alive": true, "alerted": true}, {"pos": Vector3(0, 0, 4), "alive": true, "alerted": true},
		{"pos": Vector3(0.2, 0, -2), "alive": false, "alerted": true}]
	eq(CameraRules.soft_pick(Vector3.ZERO, Vector3(0, 0, -1), cands, {"soft_range": 8.0}), 0, "мягкий захват — живой враг перед камерой")
	eq(CameraRules.soft_pick(Vector3.ZERO, Vector3(0, 0, -1), cands, {}), -1, "без soft_range захвата нет")
	var y := CameraRules.soft_yaw(0.0, Vector3.ZERO, Vector3(20, 0, 0), {"soft_max_deg": 30.0})
	ok(absf(absf(y) - deg_to_rad(30.0)) < 0.001, "доворот камеры ограничен soft_max_deg")
	var st := [Vector3(0.3, 0, 0), Vector3.ZERO]
	for i in 240:
		st = CameraRules.spring_step(st[0], st[1], 1.0 / 60.0, 120.0, 2.0 * sqrt(120.0))
	ok((st[0] as Vector3).length() < 0.001, "толчок затухает за 4 с")
	eq(CameraRules.impulse_falloff(1.0, 0.0, 10.0), 1.0, "вплотную — полный толчок")
	eq(CameraRules.impulse_falloff(1.0, 10.0, 10.0), 0.0, "на радиусе — ноль")
	return true


## Дуга меча: пусто вне активных кадров; лезвие идёт по дуге; цель сбоку задевается, сзади — нет.
func test_sword_arc() -> bool:
	var atk := {"startup": 0.1, "active": 0.1, "arc": {"from": -80.0, "to": 80.0, "r0": 0.3, "r1": 2.1, "h": 0.9, "step_deg": 10.0}}
	eq(SwordArc.progress(0.05, atk), -1.0, "в замахе дуги нет")
	eq(SwordArc.progress(0.25, atk), -1.0, "в откате дуги нет")
	ok(absf(SwordArc.progress(0.15, atk) - 0.5) < 0.001, "середина активных кадров — полдуги")
	eq(SwordArc.blades(atk["arc"], -1.0, 0.5, Vector3.ZERO, 0.0).size(), 0, "вне кадров — ни одного лезвия")
	var bl := SwordArc.blades(atk["arc"], 0.0, 1.0, Vector3.ZERO, 0.0)
	ok(bl.size() >= 17, "дуга 160° шагом 10° — не меньше 17 лезвий")
	var hit_side := false
	var hit_back := false
	for seg in bl:
		if SwordArc.blade_hits_capsule(seg[0], seg[1], 0.24, Vector3(-1.5, 0, -0.3), 1.0, 0.3):
			hit_side = true
		if SwordArc.blade_hits_capsule(seg[0], seg[1], 0.24, Vector3(0, 0, 1.5), 1.0, 0.3):
			hit_back = true
	ok(hit_side, "дуга задевает цель сбоку-спереди")
	ok(not hit_back, "цель за спиной не задета")
	ok(not SwordArc.blade_hits_capsule(Vector3(0, 0.9, -0.3), Vector3(0, 0.9, -2.1), 0.24, Vector3(0, 0, -1.2), 0.3, 0.2), "низкий предмет под высоким лезвием не задет")
	ok(SwordArc.has_arc(atk) and not SwordArc.has_arc({}), "has_arc")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/combat.json"))
	for id in ["light1", "light2", "light3", "heavy", "counter"]:
		ok(SwordArc.has_arc(data["player"]["attacks"][id]), "у удара %s есть дуга" % id)
	return true


## Рикошет: зеркальный отскок, пол не отражает, спина — по направлению, путь трассы через подменённую стену.
func test_ricochet_rules() -> bool:
	var r := RicochetRules.reflect(Vector3(1, 0, 0), Vector3(-1, 0, 0), 0.8)
	ok(r.is_equal_approx(Vector3(-0.8, 0, 0)), "отскок от стены — назад с потерей скорости")
	ok(RicochetRules.can_bounce(0, Vector3(1, 0, 0), {}), "стена отражает")
	ok(not RicochetRules.can_bounce(0, Vector3(0, 1, 0), {}), "пол не отражает")
	ok(not RicochetRules.can_bounce(3, Vector3(1, 0, 0), {"max_bounces": 3}), "запас отскоков кончился")
	ok(RicochetRules.from_behind(Vector3(0, 0, -1), Vector3(0, 0, -1), 70.0), "летит туда же, куда смотрит цель — в спину")
	ok(not RicochetRules.from_behind(Vector3(0, 0, 1), Vector3(0, 0, -1), 70.0), "в лицо — не спина")
	eq(RicochetRules.damage(2, 2, {"bonus_per_bounce": 0.5}), 3, "бонус за отскоки")
	# стена x = 5 с нормалью −X: летим вправо, отскакиваем влево
	var wall := func(a: Vector3, b: Vector3) -> Dictionary:
		if a.x < 5.0 and b.x >= 5.0:
			var k := (5.0 - a.x) / (b.x - a.x)
			return {"position": a.lerp(b, k), "normal": Vector3(-1, 0, 0)}
		return {}
	var pts := RicochetRules.trace(Vector3(0, 1, 0), Vector3(20, 0, -5), {"keep": 0.85, "max_bounces": 2}, wall, 0.8)
	ok(pts.size() == 3, "путь: начало, отскок, конец (получено %d)" % pts.size())
	ok(absf((pts[1] as Vector3).x - 5.0) < 0.01, "точка отскока на стене")
	ok((pts[2] as Vector3).x < 5.0, "после отскока летит назад")
	return true


## Вампиризм: срывает только рикошет в спину; лечение и сток по тикам; нить рвётся вне дальности.
func test_vampire_rules() -> bool:
	var atk := {"need_ricochet": true, "min_bounces": 1, "heal_per_sec": 3.0, "drain_tick": 1.25, "drain": 1, "drain_range": 10.0}
	ok(not VampireRules.interrupts({"from_behind": false, "bounces": 2}, atk), "в лицо — не срывает")
	ok(not VampireRules.interrupts({"from_behind": true, "bounces": 0}, atk), "в спину без отскока — не срывает")
	ok(VampireRules.interrupts({"from_behind": true, "bounces": 1}, atk), "рикошет в спину — срывает")
	ok(VampireRules.shield_absorbs({"from_behind": false}, atk), "щит гасит прямое попадание")
	var t := VampireRules.tick(0.0, 2.5, atk, true)
	ok(absf(float(t["heal"]) - 7.5) < 0.001, "лечение 3/с × 2,5 с")
	eq(t["drain"], 2, "за 2,5 с — 2 тика стока")
	eq(VampireRules.tick(0.0, 2.5, atk, false)["drain"], 0, "герой вне нити — стока нет")
	ok(VampireRules.in_range(8.0, true, atk) and not VampireRules.in_range(12.0, true, atk), "дальность нити")
	ok(not VampireRules.in_range(5.0, false, atk), "нить нужна видимость")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/combat.json"))
	var v: Dictionary = data["enemies"]["vampire_lord"]["attacks"]["vampire"]
	ok(float(v["cast_sec"]) >= 3.0, "каст долгий — есть время на рикошет")
	return true


## Архетипы: маг выбирает приём по дистанции, телепорт не в зону безопасности, укрытие — назад; фазы и серии.
func test_archetype_rules() -> bool:
	var m := {"panic_dist": 3.2, "zone_min": 3.0, "zone_max": 12.0, "orbs_max": 16.0}
	eq(ArchetypeRules.mage_action(2.0, {}, false, m), "teleport", "вплотную — телепорт")
	eq(ArchetypeRules.mage_action(2.0, {"teleport": 3.0}, false, m), "shield", "телепорт на перезарядке — щит")
	eq(ArchetypeRules.mage_action(6.0, {}, false, m), "zone", "средняя дистанция — круг")
	eq(ArchetypeRules.mage_action(14.0, {}, false, m), "orbs", "далеко — сферы")
	eq(ArchetypeRules.mage_action(14.0, {"orbs": 1.0}, false, m), "keep", "ничего не готово — держать дистанцию")
	var zones := [{"c": Vector2(10, 0), "r": 3.0}]
	var spot := ArchetypeRules.teleport_spot([Vector3(10, 0, 0), Vector3(0, 0, 9)], Vector3.ZERO, zones, {})
	ok(spot.is_equal_approx(Vector3(0, 0, 9)), "телепорт не в зону безопасности")
	eq(ArchetypeRules.teleport_spot([Vector3(1, 0, 0)], Vector3.ZERO, [], {}), Vector3.INF, "нет места — INF")
	var cv := ArchetypeRules.cover_spot([Vector3(0, 0, 3), Vector3(0, 0, 12)], Vector3(0, 0, 9), Vector3.ZERO, 6.0, 16.0)
	ok(cv.is_equal_approx(Vector3(0, 0, 12)), "укрытие — дальше от героя, а не навстречу")
	eq(ArchetypeRules.phase_for(1.0, [0.66, 0.33]), 1, "полное здоровье — фаза 1")
	eq(ArchetypeRules.phase_for(0.5, [0.66, 0.33]), 2, "половина — фаза 2")
	eq(ArchetypeRules.phase_for(0.2, [0.66, 0.33]), 3, "мало — фаза 3")
	eq(ArchetypeRules.hit_streak(3, 0.5, 1.6, 5)["count"], 4, "серия растёт")
	eq(ArchetypeRules.hit_streak(3, 2.0, 1.6, 5)["count"], 1, "пауза — серия заново")
	ok(ArchetypeRules.hit_streak(4, 0.5, 1.6, 5)["broken"], "пятый подряд — открылся")
	eq(ArchetypeRules.guard_after_block(2, 2), "guard_break", "после двух отбитых — пролом")
	eq(ArchetypeRules.guard_after_block(1, 2), "recoil", "первый отбитый — отшатнулся")
	return true


## Умное появление: точку из зоны безопасности выносит за край (с запасом), точку снаружи не трогает.
func test_spawn_push_out() -> bool:
	var zones := [{"c": Vector2(0, 50), "r": 11.0}, {"c": Vector2(0, -35.5), "r": 4.0}]
	var p := SpawnRules.push_out(Vector2(2, 48), zones, 1.5)
	ok(SpawnRules.in_zone(p, zones) == "", "вынесено из зоны")
	ok(absf(p.distance_to(Vector2(0, 50)) - 12.5) < 0.01, "на краю зоны + запас")
	eq(SpawnRules.push_out(Vector2(30, 0), zones, 1.5), Vector2(30, 0), "снаружи — без изменений")
	ok(SpawnRules.in_zone(SpawnRules.push_out(Vector2(0, 50), zones, 1.0), zones) == "", "центр зоны тоже выносится")
	return true


## Взрыв: полный урон в ядре, ноль на радиусе; у бочек в лаборатории радиус больше ядра.
func test_explosion_falloff() -> bool:
	eq(Explosion.falloff(0.5, 1.4, 3.6), 1.0, "в ядре — полный")
	eq(Explosion.falloff(3.6, 1.4, 3.6), 0.0, "на радиусе — ноль")
	ok(absf(Explosion.falloff(2.5, 1.4, 3.6) - 0.5) < 0.001, "посередине — половина")
	var lab: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/combat_lab.json"))
	ok(float(lab["keg"]["blast"]["radius"]) > float(lab["keg"]["blast"]["inner"]), "у бочки радиус больше ядра")
	return true


## Распад: поле death_fx важнее; босс → boss; скелет → ash; громила → brute; остальные — light. Стили есть в данных.
func test_death_fx_style() -> bool:
	eq(DeathFx.style_for("x", {"death_fx": "mage"}), "mage", "death_fx в данных важнее")
	eq(DeathFx.style_for("x", {"boss": true}), "boss", "босс")
	eq(DeathFx.style_for("x", {"model": "res://a/Skeleton_Minion.glb"}), "ash", "скелет — пепел")
	eq(DeathFx.style_for("goblin", {"hp": 3}), "light", "мелочь — лёгкий")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/combat.json"))
	var styles: Dictionary = data["death_fx"]
	for k in data["enemies"]:
		var st := DeathFx.style_for(k, data["enemies"][k])
		ok(styles.has(st), "у врага %s стиль распада %s описан" % [k, st])
	return true


## Голос смерти: death_sound важнее, босс — boss_class, иначе light/brute; у каждого класса есть звук.
func test_death_voice_class() -> bool:
	var c := {"light_kinds": ["goblin"], "brute_kinds": ["golem"], "boss_class": "boss"}
	eq(DeathSoundRules.voice_class("warlock", {"death_sound": "mage"}, c), "mage", "death_sound важнее")
	eq(DeathSoundRules.voice_class("lord", {"boss": true}, c), "boss", "босс — свой рёв")
	eq(DeathSoundRules.voice_class("lord", {"boss": true}, {}), "brute", "без boss_class — как раньше")
	eq(DeathSoundRules.voice_class("goblin", {}, c), "light", "мелочь")
	var cfg := DeathSoundRules.cfg()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/combat.json"))
	for k in data["enemies"]:
		var ev := DeathSoundRules.event(DeathSoundRules.voice_class(k, data["enemies"][k], cfg), cfg)
		var found := FileAccess.file_exists("res://audio/sfx/%s.wav" % ev) or FileAccess.file_exists("res://audio/sfx/%s_1.wav" % ev)
		ok(found, "у врага %s есть звук смерти %s" % [k, ev])
	return true


## Лаборатория боя: все виды врагов есть, тактические точки и отряды — вне зон безопасности, триггеры заданы.
func test_combat_lab_data() -> bool:
	var lab: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/combat_lab.json"))
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/combat.json"))
	var zones: Array = []
	for z in lab["safe_zones"]:
		zones.append({"c": Vector2(z["c"][0], z["c"][1]), "r": float(z["r"])})
	ok(SpawnRules.in_zone(Vector2(lab["spawn"][0], lab["spawn"][1]), zones) != "", "старт героя — в зоне безопасности")
	var kinds := {}
	for e in lab["encounters"]:
		ok(["distance", "trigger", "zone"].has(str(e["wake"])), "%s: способ пробуждения известен" % e["id"])
		if str(e["wake"]) == "trigger":
			ok(e.has("trigger") and float(e.get("trigger_r", 0)) > 0.0, "%s: задан круг-триггер" % e["id"])
		if str(e["wake"]) == "zone":
			ok(e.has("zone"), "%s: задана зона" % e["id"])
		for mbr in e["members"]:
			kinds[str(mbr["kind"])] = true
			ok(data["enemies"].has(str(mbr["kind"])), "%s: вид %s есть в combat.json" % [e["id"], mbr["kind"]])
			var p := Vector2(e["at"][0] + mbr["off"][0], e["at"][1] + mbr["off"][1])
			ok(SpawnRules.in_zone(p, zones) == "", "%s: %s стоит вне зоны безопасности" % [e["id"], mbr["kind"]])
	for k in ["guard", "crossbowman", "warlock", "headsman", "vampire_lord"]:
		ok(kinds.has(k), "в лаборатории есть %s" % k)
	return true


func _dungeon() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/dungeon.json"))


## Подземелье (DUNGEONS_AND_PUZZLES.md §5): порядок огней, пустая стена, дешифровка — правила и решатели.
func test_dungeon_puzzles() -> bool:
	var order := ["eye", "sun", "key", "moon"]
	var st := {"n": 0}
	st = PuzzleRules.fire_step(st, "eye", order)
	eq(st["result"], "progress", "первый верный — шаг вперёд")
	st = PuzzleRules.fire_step(st, "moon", order)
	eq(st["result"], "wrong", "неверный — сброс")
	eq(st["n"], 0, "после ошибки — с начала")
	for g in PuzzleRules.fire_solve(order):
		st = PuzzleRules.fire_step(st, g, order)
	eq(st["result"], "solved", "решатель проходит порядок")
	eq(PuzzleRules.fire_step(st, "sun", order)["result"], "ignored", "после решения — не сбивается")
	ok(PuzzleRules.fire_valid(order, ["sun", "moon", "eye", "key"]), "порядок — из знаков жаровен")
	ok(not PuzzleRules.fire_valid(["eye", "eye"], ["eye", "sun"]), "повтор знака — ошибка данных")
	ok(not PuzzleRules.fire_valid(["wave"], ["eye", "sun"]), "знака нет среди жаровен — ошибка данных")
	var cfg := {"hollow_hits": 3, "draft_r": 6.0}
	var w := PuzzleRules.wall_hit(false, 0, cfg)
	ok(w["sound"] == "solid" and not w["crumble"], "сплошная кладка — сухой звук, не рушится")
	w = PuzzleRules.wall_hit(true, 0, cfg)
	ok(w["sound"] == "hollow" and not w["crumble"], "пустая — гулко, с одного удара не рушится")
	w = PuzzleRules.wall_hit(true, 2, cfg)
	ok(w["crumble"], "третий удар — обвал")
	ok(PuzzleRules.wall_hit(true, 0, cfg, true)["crumble"], "взрыв рушит сразу")
	ok(PuzzleRules.draft(0.5, cfg) > PuzzleRules.draft(4.0, cfg), "ближе к пустой стене — сквозняк сильнее")
	eq(PuzzleRules.draft(9.0, cfg), 0.0, "далеко — пламя ровное")
	var answer := [5, 3, 4]
	eq(PuzzleRules.decode([5, 3, 4], answer, [true, true, false])["reason"], "unread", "знак не прочитан — дверь молчит")
	eq(PuzzleRules.decode([5, 3, 0], answer, [true, true, true])["reason"], "wrong", "неверное кольцо")
	ok(PuzzleRules.decode([5, 3, 4], answer, [true, true, true])["opens"], "всё верно и прочитано — открыто")
	eq(PuzzleRules.decode([5, 0, 4], answer, [true, true, true])["resonant"], [true, false, true], "кольца отзываются по одному")
	var dials := [2, 4, 0]
	var turns := PuzzleRules.decode_solve(dials, answer, 6)
	for k in 3:
		for i in int(turns[k]):
			dials[k] = PuzzleRules.dial_next(int(dials[k]), 6)
	eq(dials, answer, "решатель доводит кольца до ответа")
	eq(PuzzleRules.dial_next(5, 6), 0, "кольцо идёт по кругу")
	return true


## «Жертва» (DUNGEONS_AND_PUZZLES.md §6): порог выбора, утечка, грейс, итоги, коконы; данные босса.
func test_victim_rules() -> bool:
	var cfg := {"bleed_per_sec": 0.5, "choice_at": 0.1, "grace": 0.8}
	eq(VictimRules.choice_floor(80, cfg), 8, "порог — 10 % от 80")
	var d := VictimRules.apply_damage(10, 5, 80, cfg)
	ok(d["hp"] == 8 and d["reached"], "урон не проходит ниже порога")
	ok(not VictimRules.apply_damage(40, 5, 80, cfg)["reached"], "выше порога — бой идёт")
	ok(absf(VictimRules.bleed(20.0, 2.0, 80, cfg, false) - 19.0) < 0.001, "утечка 0,5/с")
	eq(VictimRules.bleed(8.2, 2.0, 80, cfg, false), 8.0, "утечка не ниже порога")
	eq(VictimRules.bleed(20.0, 2.0, 80, cfg, true), 20.0, "во время выбора кровь не течёт")
	eq(VictimRules.healed(8.0, 9, 9, 80), 8.0, "на пороге без каста кровь не возвращается (регресс: пленник не падал на колени)")
	eq(VictimRules.healed(8.4, 10, 9, 80), 9.4, "каст прибавил 1 — дробное здоровье растёт на 1")
	eq(VictimRules.healed(79.5, 82, 80, 80), 80.0, "лечение не выше максимума")
	var hf := 9.0
	var seen := 9
	for i in 300:                       # 5 с утечки без каста — доходит до порога
		hf = VictimRules.healed(hf, seen, seen, 80)
		hf = VictimRules.bleed(hf, 1.0 / 60.0, 80, cfg, false)
		seen = ceili(hf)
	eq(seen, 8, "кровь сама дотекает до порога 10 %")
	ok(not VictimRules.kill_counts(0.3, cfg), "удар сразу после падения не решает за игрока")
	ok(VictimRules.kill_counts(0.9, cfg), "после грейса удар — добить")
	var ends := {"endings": {"kill": {"id": "ash"}, "spare": {"id": "dawn"}}, "quest_done_stage": 4}
	var k := VictimRules.outcome("kill", ends)
	ok(k["flag"] == "victim_killed" and k["ending"] == "ash" and k["quest_stage"] == 4, "добить — «Пепел»")
	var sp := VictimRules.outcome("spare", ends)
	ok(sp["flag"] == "victim_spared" and sp["ending"] == "dawn" and sp["signal"] == "dg_victim_spared", "пощадить — «Рассвет»")
	eq(VictimRules.pods_fill(80.0, 80, cfg), 0.0, "в начале боя коконы пусты")
	eq(VictimRules.pods_fill(8.0, 80, cfg), 1.0, "на пороге коконы полны")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/combat.json"))
	var v: Dictionary = data["enemies"]["victim"]
	ok(v["attacks"]["vampire"]["need_ricochet"] == true, "каст срывает только рикошет в спину (правило этапа 7)")
	ok(str(v.get("death_sound", "")) == "victim" and data["enemies"]["brood"].get("death_sound", "") == "brood", "свои звуки смерти")
	ok(FileAccess.file_exists("res://audio/sfx/death_victim.wav") and FileAccess.file_exists("res://audio/sfx/death_brood.wav"), "звуки смерти сгенерированы")
	var dg := _dungeon()
	var e: Dictionary = dg["finale"]["endings"]
	ok(e.has("kill") and e.has("spare") and e["kill"]["id"] != e["spare"]["id"], "две разные концовки")
	return true


## Форма пещеры: у каждой точки появления — воздух над полом, пол там, где он задан; камень за пределами плана.
func test_cave_sdf() -> bool:
	var dg := _dungeon()
	var sdf := CaveSdf.new().setup(dg)
	for id in dg["spawns"].keys():
		var at := CaveSdf.v3(dg["spawns"][id]["at"])
		ok(sdf.is_air(at + Vector3.UP * 1.0, 0.3), "%s: над точкой появления — воздух" % id)
		var fy := sdf.floor_at(at.x, at.z, at.y + 1.0)
		ok(not is_nan(fy) and absf(fy - at.y) < 0.6, "%s: пол на месте (%.2f против %.2f)" % [id, fy, at.y])
	for r in dg["rooms"]:
		ok(sdf.is_air(CaveSdf.v3(r["c"]) + Vector3.UP * 1.5), "зал %s — воздух в центре" % r["id"])
	for t in dg["tunnels"]:
		var pts: Array = t["pts"]
		for i in pts.size() - 1:
			for f in [0.25, 0.5, 0.75]:
				var p := CaveSdf.v3(pts[i]).lerp(CaveSdf.v3(pts[i + 1]), f) + Vector3.UP * 1.2
				ok(sdf.is_air(p), "галерея %s проходима (%.0f %%)" % [t["id"], f * 100.0])
	ok(not sdf.is_air(Vector3(60.0, -2.4, 30.0)), "вне плана — камень")
	var ex := CaveSdf.v3(dg["exits"]["up"]["at"])
	ok(sdf.is_air(ex + Vector3.UP * 0.8), "у выхода наверх — воздух")
	return true


## Сетка пещеры: маленький зал строится в треугольники (ловит пустую сетку — ошибку копий упакованных массивов).
func test_cave_mesher() -> bool:
	var sdf := CaveSdf.new().setup({"seed": 3, "rooms": [{"id": "a", "c": [0, 0, 0], "r": [3.0, 3.0], "ceil": 3.0}],
		"tunnels": [{"id": "t", "pts": [[0, 0, 2.5], [0, 0, 7.0]], "w": 2.4, "h": 2.6}]})
	var m := CaveMesher.new(sdf, 0.8, 16.0)
	var parts := m.build()
	ok(parts.size() >= 1, "есть куски сетки")
	ok(int(m.stats["tris"]) > 200, "треугольников достаточно (%d)" % int(m.stats["tris"]))
	var faces := 0
	for pt in parts:
		faces += (pt["faces"] as PackedVector3Array).size()
	eq(faces / 3, int(m.stats["tris"]), "грани для столкновений совпадают с сеткой")
	return true


## Данные подземелья: умный спавн (враги и триггеры — вне безопасных кругов, точки появления не будят отряды),
## находки — знаки из общего круга, кольца двери не стоят на ответе с начала, задание и выход на месте.
func test_dungeon_data() -> bool:
	var dg := _dungeon()
	var zones: Array = []
	for z in dg["spawn_cfg"]["safe"]:
		zones.append({"c": Vector2(z["c"][0], z["c"][1]), "r": float(z["r"]), "kind": str(z["kind"])})
	ok(SpawnRules.in_zone(Vector2(dg["spawns"]["entrance"]["at"][0], dg["spawns"]["entrance"]["at"][2]), zones) == "entrance", "вход — в безопасном круге")
	for e in dg["encounters"]:
		var tr := Vector2(e["trigger"][0], e["trigger"][1])
		ok(SpawnRules.in_zone(tr, zones) == "", "%s: триггер вне безопасных кругов" % e["id"])
		for id in dg["spawns"].keys():
			var sp := Vector2(dg["spawns"][id]["at"][0], dg["spawns"][id]["at"][2])
			ok(sp.distance_to(tr) >= float(e["trigger_r"]), "%s: точка появления %s не будит отряд" % [e["id"], id])
		for mbr in e["members"]:
			var p := SpawnRules.push_out(Vector2(e["at"][0] + mbr["off"][0], e["at"][1] + mbr["off"][1]), zones, 1.0)
			ok(SpawnRules.in_zone(p, zones) == "", "%s: %s — вне безопасных кругов" % [e["id"], mbr["name"]])
	var pz: Dictionary = dg["puzzles"]
	var fo: Dictionary = pz["fire_order"]
	var glyphs: Array = []
	for b in fo["braziers"]:
		glyphs.append(str(b["glyph"]))
	ok(PuzzleRules.fire_valid(fo["order"], glyphs), "порядок огней — из знаков жаровен")
	var answer: Array = []
	for key in ["fire_order", "hollow", "plaque"]:
		var g := str(pz[key]["clue"]["glyph"])
		ok(GlyphArt.ORDER.has(g), "находка %s — знак из круга" % key)
		answer.append(GlyphArt.ORDER.find(g))
	ok(not PuzzleRules.decode(pz["decode"]["start"], answer, [true, true, true])["opens"], "дверь не открыта с начала")
	var q: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/quests.json"))
	ok(str(q).contains("q_incubator"), "задание «Инкубатор» есть")
	ok(str(dg["exits"]["up"]["spawn"]) == "cave_exit", "выход ведёт к пещере в мире")
	return true


## Бюджет теней (DUNGEONS_AND_PUZZLES.md §3.5): тень — у n ближайших горящих огней не дальше max_d; у кого тень уже
## была, тот «ближе» на hold м (на границе тени не мигают).
func test_light_budget_rules() -> bool:
	var pos := PackedVector3Array([Vector3(0, 0, 0), Vector3(5, 0, 0), Vector3(10, 0, 0), Vector3(20, 0, 0), Vector3(2, 0, 0)])
	var on := PackedByteArray([1, 1, 1, 1, 0])
	eq(Array(LightBudgetRules.pick(pos, on, Vector3.ZERO, 2, 14.0)), [0, 1], "две ближайшие горящие, потухшая не в счёт")
	eq(Array(LightBudgetRules.pick(pos, on, Vector3.ZERO, 5, 14.0)), [0, 1, 2], "дальше 14 м тени нет")
	eq(Array(LightBudgetRules.pick(pos, on, Vector3.ZERO, 0, 14.0)), [], "n = 0 — теней нет")
	# камера на 7,8: до огня 2 — 2,2 м, до огня 1 — 2,8 м; у огня 1 тень уже была — держится (2,8 − 1,5 < 2,2)
	var from := Vector3(7.8, 0, 0)
	eq(Array(LightBudgetRules.pick(pos, on, from, 1, 14.0)), [2], "без памяти — ближайший")
	eq(Array(LightBudgetRules.pick(pos, on, from, 1, 14.0, PackedInt32Array([1]), 1.5)), [1], "прежняя тень держится")
	eq(Array(LightBudgetRules.pick(pos, on, Vector3(9.5, 0, 0), 1, 14.0, PackedInt32Array([1]), 1.5)), [2],
		"ушёл далеко — тень переходит")
	var dg := _dungeon()
	var fc: Dictionary = dg.get("fire", {})
	ok(int(fc.get("shadows_near", 0)) >= 2 and int(fc.get("shadows_near", 0)) <= 4, "подземелье: теней 2–4 (Ghost of a Tale)")
	ok(float(fc.get("sconce", {}).get("range", 0.0)) >= 4.0 and float(fc.get("sconce", {}).get("range", 0.0)) <= 8.0,
		"факел светит на 4–8 м")
	return true


## Каталог реквизита (DUNGEONS_AND_PUZZLES.md §10): у каждого предмета есть файл или своя форма; все строятся,
## твёрдые получают тело; партии собираются в MultiMesh.
func test_dungeon_props() -> bool:
	var cat := DungeonProps.cat()
	ok(not cat.get("props", {}).is_empty(), "каталог читается")
	var root := Node3D.new()
	add_child(root)
	var kit := DungeonProps.new(root, 3)
	var solid := 0
	var x := 0.0
	for id in cat["props"].keys():
		var sp: Dictionary = cat["props"][id]
		var src := str(sp.get("src", ""))
		if src.begins_with("ph:"):
			var p := "res://assets/polyhaven/models/%s/%s_1k.gltf" % [src.substr(3), src.substr(3)]
			ok(ResourceLoader.exists(p), "%s: модель на месте (%s)" % [id, p])
		elif src.begins_with("kk:"):
			ok(ResourceLoader.exists("res://assets/kaykit/%s.gltf" % src.substr(3)), "%s: модель KayKit на месте" % id)
		else:
			ok(src.begins_with("proc:"), "%s: источник ph:/kk:/proc:" % id)
		if bool(sp.get("solid", false)):
			solid += 1
			ok(sp.has("col"), "%s: у твёрдого есть форма столкновения" % id)
		kit.add(str(id), Transform3D(Basis.IDENTITY, Vector3(x, 0, 0)))
		if not src.begins_with("proc:"):
			ok(not DungeonProps._load_src(src, sp).is_empty(), "%s: сетка загружается" % id)
		x += 3.0
	kit.commit()
	ok(kit.body.get_child_count() >= solid, "у твёрдых есть тела (%d из %d)" % [kit.body.get_child_count(), solid])
	ok(root.find_children("*", "MultiMeshInstance3D", true, false).size() > 0, "партии собраны в MultiMesh")
	var webs := root.find_children("*", "Cobweb", true, false)
	ok(webs.size() == 1 and (webs[0] as Node).is_in_group("flammable"), "паутина горит (группа flammable)")
	ok(root.find_children("Клетка*", "Node3D", true, false).size() == 2, "две клетки — висячая и напольная")
	eq(int(kit.stats()["props"]) >= cat["props"].size(), true, "всё поставлено")
	root.free()
	return true


## Фото-камень (art/shaders/cave_pbr.gdshader, CaveLook.pbr): текстуры на месте, материал строится и берёт числа
## из данных; при пустых данных — запасной процедурный камень.
func test_cave_pbr_look() -> bool:
	var dg := _dungeon()
	var pb: Dictionary = dg["look"]["pbr"]
	ok(CaveLook.pbr_ready([str(pb["a"]), str(pb["floor"])]), "текстуры пород и пола на месте")
	ok(ResourceLoader.exists(CaveLook.tex_path(str(pb["b"]), "diff")), "порода B на месте")
	var m := CaveLook.pbr(pb, "high")
	ok(m is ShaderMaterial, "материал строится")
	ok(CaveLook.pbr(pb, "low") == null, "низкое качество — процедурный камень (легче)")
	if m is ShaderMaterial:
		ok(absf(float((m as ShaderMaterial).get_shader_parameter("gain_b")) - float(pb["gain_b"])) < 0.001, "числа из данных")
		CaveLook.set_drips(m, [Vector3(1, 2, 3)], 1.1)
		eq(int((m as ShaderMaterial).get_shader_parameter("drip_count")), 1, "капель передаётся в материал")
	ok(CaveLook.pbr({"a": "нет_такой", "floor": "нет_такой"}) == null, "нет файлов — запасной камень")
	ok(not CaveLook.pbr_ready(["нет_такой"]), "проверка файлов честная")
	return true


## Реквизит склепа и пещер (DressRules, DUNGEONS_AND_PUZZLES.md §10.3): раскладка повторяется; твёрдое — не у проходов,
## предметов, точек появления, не в комнатах с блоками/плитами/шипами/боссом и не на маршрутах сценариев и бота
## (собираются здесь же из tests/scenarios и tests/autoplay — новый маршрут: python -I -X utf8 tools/gen_dress_keep.py);
## всё — внутри своей комнаты; у факела нет паутины.
func test_dress_rules() -> bool:
	# маленькая проверка на выдуманной карте: комната 3×3, проход на восток
	var toy := {"cell": 4.0, "origin": [0, 0], "map": ["AAAB", "AAAB", "AAAB"],
		"links": [{"id": "д", "a": [2, 1], "b": [3, 1]}], "objects": [], "spawns": {}, "torches": [[0, 0, "n"]]}
	var slots := DressRules.wall_slots(toy)
	var corners := 0
	for s in slots:
		if str(s["room"]) == "A" and bool(s["corner"]):
			corners += 1
		ok(not (s["cell"] == Vector2i(2, 1) and s["out"] == Vector2i(1, 0)), "у прохода места нет")
	eq(corners, 4, "у комнаты 3×3 четыре угла")
	var lay := DressRules.layout(toy, {"per_room": {"barrel": {"per_cell": 1.0, "max": 3, "at": "corner"},
		"cobweb": {"per_cell": 1.0, "max": 4, "at": "ceil"}}, "solid": ["barrel"]})
	for it in lay:
		var outv: Vector2 = it["out"]
		var face := Vector2(sin(float(it["yaw"])), cos(float(it["yaw"])))
		ok(face.dot(outv) < 0.0, "%s смотрит от стены в комнату" % it["id"])
		if str(it["id"]) == "barrel":
			ok(Vector2(float(it["x"]), float(it["z"])).distance_to(Vector2(10, 4)) >= 2.8, "бочка не у прохода")
	var webs := lay.filter(func(it): return str(it["id"]) == "cobweb")
	for w in webs:
		ok(Vector2(float(w["x"]), float(w["z"])).distance_to(Vector2(0, -1.8)) >= 1.2, "паутина не на факеле")
	for lvl in ["crypt", "caves"]:
		var d := Content.load_json("res://data/%s.json" % lvl)
		var dc: Dictionary = d.get("dress", {})
		ok(not dc.is_empty(), "%s: есть dress" % lvl)
		var a := DressRules.layout(d, dc)
		var b := DressRules.layout(d, dc)
		eq(a.size(), b.size(), "%s: раскладка повторяется" % lvl)
		ok(a.size() >= 20, "%s: реквизита достаточно (%d)" % [lvl, a.size()])
		var cell := float(d["cell"])
		var org := Vector2(float(d["origin"][0]), float(d["origin"][1]))
		var solid_ids: Array = dc.get("solid", [])
		var open := DressRules.open_rooms(d)
		var routes := _dress_routes(lvl)
		ok(routes.size() > 5, "%s: маршруты сценариев и бота найдены (%d)" % [lvl, routes.size()])
		var r_route := float(dc.get("clear", {}).get("route", 1.3))
		var bad_room := 0
		var bad_route := 0
		var bad_near := 0
		for it in a:
			var m := Vector2(float(it["x"]), float(it["z"]))
			var cc := Vector2i(int(round(m.x / cell + org.x)), int(round(m.y / cell + org.y)))
			if DungeonRules.cell(d["map"], cc.x, cc.y) != str(it["room"]):
				bad_room += 1
			if not (str(it["id"]) in solid_ids):
				continue
			ok(not open.has(str(it["room"])), "%s: %s не в комнате-головоломке %s" % [lvl, it["id"], it["room"]])
			for k in routes:
				if DressRules.seg_dist(m, k) < r_route - 0.01:
					bad_route += 1
					break
			for bl in DressRules.blockers(d):
				var bm: Vector2 = ((bl["at"] as Vector2) - org) * cell
				var lim := 2.8 if bl["kind"] == "link" else (2.0 if bl["kind"] == "obj" else (2.4 if bl["kind"] == "spawn" else 0.0))
				if m.distance_to(bm) < lim - 0.01:
					bad_near += 1
		eq(bad_room, 0, "%s: всё внутри своих комнат" % lvl)
		eq(bad_route, 0, "%s: твёрдое не на маршрутах" % lvl)
		eq(bad_near, 0, "%s: твёрдое не у проходов, предметов и точек появления" % lvl)
	return true


## Маршруты героя по уровню: телепорты сценариев и пути бота (точки и отрезки, м) — как tools/gen_dress_keep.py.
func _dress_routes(level: String) -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at("res://tests/scenarios"):
		if not f.ends_with(".json"):
			continue
		var d = JSON.parse_string(FileAccess.get_file_as_string("res://tests/scenarios/" + f))
		if not (d is Dictionary):
			continue
		var lv := str(d.get("level", "arena"))
		for st in d.get("steps", []):
			if not (st is Dictionary):
				continue
			if st.get("level") is String:
				lv = str(st["level"])
			if lv == level and st.get("teleport") is Array and (st["teleport"] as Array).size() >= 3:
				out.append(Vector2(float(st["teleport"][0]), float(st["teleport"][2])))
	for f in DirAccess.get_files_at("res://tests/autoplay"):
		if not f.ends_with(".json"):
			continue
		var d = JSON.parse_string(FileAccess.get_file_as_string("res://tests/autoplay/" + f))
		if not (d is Dictionary):
			continue
		var lv := str(d.get("level", "world"))
		var prev = null
		for t in d.get("tasks", []):
			if not (t is Dictionary):
				continue
			if str(t.get("do", "")) == "wait_level":
				lv = str(t.get("id", lv))
				prev = null
				continue
			if lv != level:
				continue
			var pts: Array = []
			if t.get("path") is Array:
				for p in t["path"]:
					if p is Array and (p as Array).size() >= 2:
						pts.append(Vector2(float(p[0]), float(p[1])))
			if t.get("from") is Array:
				pts.append(Vector2(float(t["from"][0]), float(t["from"][1])))
			for p in pts:
				if prev != null and prev != p:
					out.append([prev, p])
				else:
					out.append(p)
				prev = p
	return out


## «Капельная плита» (DUNGEONS_AND_PUZZLES.md §5.5): где герой, переходы, безопасный путь в данных; поле, заслонка и
## сундук — в воздухе пещеры.
func test_drip_plate_rules() -> bool:
	var dg := _dungeon()
	var dp: Dictionary = dg.get("puzzles", {}).get("drip_plates", {})
	ok(not dp.is_empty(), "головоломка есть в данных")
	var rows := int(dp["rows"])
	var lanes := int(dp["lanes"])
	var plate := float(dp["plate"])
	var traps: Array = dp["traps"]
	var path := DripPlateRules.safe_path(rows, lanes, traps)
	ok(not path.is_empty(), "безопасный путь есть")
	ok(DripPlateRules.lanes_blocked(rows, lanes, traps), "по прямой полосе не пройти — надо смотреть, куда капает")
	ok(path.size() > rows, "путь петляет (длиннее прямого)")
	# где герой
	eq(str(DripPlateRules.locate(Vector2(0, -0.5), rows, lanes, plate, 1.8, 1.4)["where"]), "entry", "перед полем — вход")
	eq(str(DripPlateRules.locate(Vector2(0, -2.0), rows, lanes, plate, 1.8, 1.4)["where"]), "out", "дальше входа — вне")
	eq(str(DripPlateRules.locate(Vector2(0, rows * plate + 0.5), rows, lanes, plate, 1.8, 1.4)["where"]), "exit", "за полем — выход")
	eq(str(DripPlateRules.locate(Vector2(2.0, 1.0), rows, lanes, plate, 1.8, 1.4)["where"]), "out", "сбоку — вне")
	eq(DripPlateRules.locate(Vector2(-1.0, 0.1), rows, lanes, plate, 1.8, 1.4)["cell"], Vector2i(0, 0), "левая плита ряда 0")
	eq(DripPlateRules.locate(Vector2(1.7, 0.1), rows, lanes, plate, 1.8, 1.4)["cell"], Vector2i(0, lanes - 1), "у стены — крайняя полоса")
	# переходы
	var safe := Vector2i(-1, -1)
	for r in rows:
		for l in lanes:
			if safe.x < 0 and not DripPlateRules.is_trap(Vector2i(r, l), traps):
				safe = Vector2i(r, l)
	var trap := Vector2i(int(traps[0][0]), int(traps[0][1]))
	eq(DripPlateRules.step("idle", "field", safe, traps)["state"], "idle", "в поле не со входа — попытка не идёт")
	eq(DripPlateRules.step("idle", "exit", Vector2i(-1, -1), traps)["state"], "idle", "мимо поля решения нет")
	eq(DripPlateRules.step("idle", "entry", Vector2i(-1, -1), traps), {"state": "ready", "event": "arm"}, "встал на вход — готов")
	eq(DripPlateRules.step("ready", "field", safe, traps)["state"], "run", "пошёл по полю")
	eq(DripPlateRules.step("run", "field", trap, traps), {"state": "fail", "event": "trap"}, "ловушка")
	eq(DripPlateRules.step("fail", "field", safe, traps)["state"], "fail", "после ловушки поле не засчитывается")
	eq(DripPlateRules.step("fail", "exit", Vector2i(-1, -1), traps)["state"], "fail", "после ловушки выход не засчитывается")
	eq(DripPlateRules.step("fail", "entry", Vector2i(-1, -1), traps)["state"], "ready", "снова со входа")
	eq(DripPlateRules.step("run", "exit", Vector2i(-1, -1), traps), {"state": "solved", "event": "solved"}, "дошёл чисто")
	eq(DripPlateRules.step("solved", "field", trap, traps)["state"], "solved", "решённое поле больше не бьёт")
	# пройти путь шагами по 0,1 м (как идёт герой: от центра плиты к центру соседней)
	var pts: Array = [Vector2(0, -1.0)]
	for c: Vector2i in path:
		pts.append(Vector2((c.y + 0.5) * plate - lanes * plate * 0.5, (c.x + 0.5) * plate))
	pts.append(Vector2(pts[pts.size() - 1].x, rows * plate + 0.7))
	var st := "idle"
	var where := ""
	var cur := Vector2i(-2, -2)
	var trapped := 0
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var k := int(ceil(a.distance_to(b) / 0.1))
		for j in k + 1:
			var loc := DripPlateRules.locate(a.lerp(b, float(j) / maxf(1.0, k)), rows, lanes, plate, 1.8, 1.4)
			if str(loc["where"]) == where and loc["cell"] == cur:
				continue
			where = str(loc["where"])
			cur = loc["cell"]
			var r := DripPlateRules.step(st, where, cur, traps)
			st = str(r["state"])
			trapped += 1 if str(r["event"]) == "trap" else 0
	eq(st, "solved", "безопасный путь шагами — решено")
	eq(trapped, 0, "ни одной ловушки по пути")
	# место в пещере: плиты, заслонка, сундук — в воздухе
	var sdf := CaveSdf.new().setup(dg)
	var o := CaveSdf.v3(dp["at"])
	var yaw := deg_to_rad(float(dp["yaw"]))
	var bs := Basis(Vector3.UP, yaw)
	var bad := 0
	for r in rows:
		for l in lanes:
			var lc := Vector3((l + 0.5) * plate - lanes * plate * 0.5, 0.0, (r + 0.5) * plate)
			if not sdf.is_air(o + bs * lc + Vector3.UP * 0.6, 0.2):
				bad += 1
	eq(bad, 0, "все плиты в галерее")
	for side: float in [-1.0, 1.0]:
		var edge := o + bs * Vector3(side * (lanes * plate * 0.5 + 0.45), 0.0, rows * plate * 0.5) + Vector3.UP * 0.6
		ok(not sdf.is_air(edge, 0.0), "сбоку от поля — стена (обойти плиты нельзя), сторона %d" % int(side))
	ok(sdf.is_air(CaveSdf.v3(dp["door"]["at"]) + Vector3.UP * 1.2, 0.2), "заслонка в проходе")
	ok(sdf.is_air(CaveSdf.v3(dp["chest"]["at"]) + Vector3.UP * 0.5, 0.2), "сундук в келье")
	return true


## «Тёмная дверь» (DUNGEONS_AND_PUZZLES.md §5.4): свечи вспыхивают сами; один порыв ветра гасит все только с верного
## расстояния — решатель находит места, у двери и у входа не выходит.
func test_dark_door_rules() -> bool:
	ok(DarkDoorRules.is_dark([false, false, false]), "все погасли — темно")
	ok(not DarkDoorRules.is_dark([false, true, false]), "горит одна — не темно")
	var out := [-1.0, 0.0, 0.0]
	eq(DarkDoorRules.tick(out, 1.0, 3.0), [], "за секунду не вспыхнули")
	out[2] = -1.0
	eq(DarkDoorRules.tick(out, 2.5, 3.0), [1], "через 3 с вспыхнула сама")
	eq(float(out[1]), -1.0, "горит снова")
	var dg := _dungeon()
	var dd: Dictionary = dg.get("puzzles", {}).get("dark_door", {})
	ok(not dd.is_empty(), "головоломка есть в данных")
	var sp: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/spells.json"))
	var wind: Dictionary = sp.get("spells", sp).get("wind", {})
	var reach := float(wind.get("range", 6.5))
	var half := float(wind.get("half_angle", 38.0))
	var pts: Array = []
	for a in dd["candles"]:
		pts.append(Vector2(float(a[0]), float(a[2])))
	var room: Dictionary = {}
	for r in dg["rooms"]:
		if str(r["id"]) == "side":
			room = r
	ok(not room.is_empty(), "келья в данных")
	var c := Vector2(float(room["c"][0]), float(room["c"][2]))
	var rr := Vector2(float(room["r"][0]) - 0.5, float(room["r"][1]) - 0.5)
	var res := DarkDoorRules.solve(pts, reach, half, c, rr)
	ok(bool(res["ok"]), "есть место, откуда один порыв гасит все свечи")
	var frac := float(res["spots"]) / maxf(1.0, float(res["total"]))
	ok(frac > 0.03 and frac < 0.4, "мест не много и не мало (%.0f %% кельи)" % (frac * 100.0))
	var door := CaveSdf.v3(dd["door"]["at"])
	var west := Vector2(-1, 0)
	ok(DarkDoorRules.gust_hits(Vector2(door.x + 1.6, door.z), west, pts, reach, half).size() < pts.size(), "у двери — свечи шире конуса")
	ok(DarkDoorRules.gust_hits(Vector2(-12.8, door.z), west, pts, reach, half).size() < pts.size(), "от входа — не достаёт")
	# место сценария (dungeon_dark_door.json) и запас ±0,4 м
	for dx: float in [-0.4, 0.0, 0.4]:
		eq(DarkDoorRules.gust_hits(Vector2(-14.05 + dx, door.z), west, pts, reach, half).size(), pts.size(),
			"с %.2f м на запад — все свечи" % (-14.05 + dx))
	var sdf := CaveSdf.new().setup(dg)
	for i in pts.size():
		ok(sdf.is_air(Vector3(pts[i].x, -2.4 + 0.3, pts[i].y), 0.15), "свеча %d в воздухе" % i)
	ok(sdf.is_air(door + Vector3(-0.3, 1.2, 0), 0.2), "проём двери в воздухе")
	ok(sdf.is_air(CaveSdf.v3(dd["chest"]["at"]) + Vector3.UP * 0.5, 0.2), "сундук в нише")
	return true

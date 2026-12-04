extends Node
## Точка входа: главное меню, пауза, настройки, сохранения и текущий уровень.
## Уровни: arena (тренировка), crypt (склеп), world (мир). Переход — сигнал Level.leave.
##
## Служебные флаги (после «--»):
##   --arena                 сразу на арену, без меню
##   --level=<crypt|world|arena> [--spawn=<точка>]   сразу на уровень
##   --shot=<путь.png>       снимок экрана через --shot-at секунд (по умолчанию 1.5), затем выход
##   --fps                   счётчик кадров в углу
##   --scenario=<файл.json>  сценарий нажатий (ScenarioRunner), --out=<папка> для снимков и журнала; затем выход
##   --ui-smoke              прогон меню: арена → пауза → настройки → продолжить → пауза → главное меню; затем выход

var screens: Screens
var options: OptionsPanel
var saves: SavesPanel
var level: Level
var _fade: ColorRect
var _traveling := false
var scenario: ScenarioRunner
var autoplay: Autoplay
var _instant_text := false   # сценарий: текст разговоров сразу (бот — печатается, как у игрока)
var _scripted := false   # идёт сценарий: курсор не захватываем, камера не слушает мышь
var _fps_label: Label
var _show_fps := false
## Уровень сразу при запуске сцены (F6 на scenes/test/*.tscn); пусто — главное меню. Флаги командной строки важнее.
@export var boot_level := ""


func _ready() -> void:
	Trace.line("start " + ProjectSettings.get_setting("application/config/name"))
	# через подписанный Godot (ярлык, tools/make_shortcut.ps1) окно подписано «(DEBUG)» — пугает; имя игры без приписки
	# (Window.title дописывает приписку сам в отладочной программе и переставляет заголовок при старте —
	# ставим заголовок окна системы напрямую, чуть позже)
	get_tree().create_timer(0.8, true).timeout.connect(func() -> void:
		DisplayServer.window_set_title(str(ProjectSettings.get_setting("application/config/name"))))
	InputSetup.install()
	process_mode = Node.PROCESS_MODE_ALWAYS   # меню и Esc работают и на паузе; уровень — PAUSABLE
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiKit.make_theme()
	layer.add_child(root)
	screens = Screens.new()
	screens.set_anchors_preset(Control.PRESET_FULL_RECT)
	screens.action.connect(_on_action)
	root.add_child(screens)
	options = OptionsPanel.new()
	options.set_anchors_preset(Control.PRESET_CENTER)
	options.closed.connect(_back_to_screen)
	root.add_child(options)
	saves = SavesPanel.new()
	saves.set_anchors_preset(Control.PRESET_CENTER)
	saves.closed.connect(_back_to_screen)
	root.add_child(saves)
	_fps_label = UiKit.label("", 18, UiKit.DIM)
	_fps_label.position = Vector2(16, 12)
	_fps_label.visible = false
	root.add_child(_fps_label)

	_fade = ColorRect.new()
	_fade.color = Color(0.02, 0.015, 0.02, 0.0)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_fade)

	var args := OS.get_cmdline_user_args()
	_show_fps = args.has("--fps")
	_fps_label.visible = _show_fps
	var scen := ""
	var auto := ""
	var seed_ := 1
	var out := ""
	var lvl := ""
	var spawn := ""
	for a in args:
		if a.begins_with("--level="):
			lvl = a.trim_prefix("--level=")
		elif a.begins_with("--spawn="):
			spawn = a.trim_prefix("--spawn=")
		elif a.begins_with("--scenario="):
			scen = a.trim_prefix("--scenario=")
		elif a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--autoplay="):
			auto = a.trim_prefix("--autoplay=")
		elif a.begins_with("--seed="):
			seed_ = a.trim_prefix("--seed=").to_int()
	_scripted = scen != "" or auto != ""
	Game.dev_run = _scripted
	_instant_text = scen != ""
	if scen != "" or auto != "":
		var sd := Content.load_json(scen if scen != "" else auto)
		lvl = str(sd.get("level", "arena"))
		spawn = str(sd.get("spawn", ""))
	elif args.has("--arena"):
		lvl = "arena"
	elif lvl == "" and boot_level != "":
		lvl = boot_level                     # сцена-обёртка (scenes/test/character_lab.tscn, F6) задаёт уровень сама
	var trial_id := ""
	if scen != "" or auto != "":
		trial_id = str(Content.load_json(scen if scen != "" else auto).get("trial", ""))
	if trial_id != "":
		start_trial(trial_id, bool(Content.load_json(scen if scen != "" else auto).get("nightmare", false)))
	elif lvl != "":
		Game.reset()
		_start_level(lvl, spawn)
	else:
		screens.show_menu()
	if scen != "":
		_start_scenario(scen, out)
	if auto != "":
		autoplay = Autoplay.new()
		autoplay.process_mode = Node.PROCESS_MODE_PAUSABLE
		if not autoplay.load_file(auto, out, seed_):
			_quit_code(2)
		else:
			autoplay.level = level
			autoplay.finished.connect(func(passed: bool): _quit_code(0 if passed else 1))
			add_child(autoplay)
	if args.has("--ui-smoke"):
		_ui_smoke()
	_dev_shot(args)


func _process(_dt: float) -> void:
	if _show_fps:
		_fps_label.text = "%d к/с" % Engine.get_frames_per_second()


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and level != null and not _scripted and not screens.is_open() \
			and not options.visible and not saves.visible and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED   # вернулись в окно — щелчок снова ловит мышь
		return
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if options.visible:
			options.close_panel()
		elif saves.visible:
			saves.close_panel()
		elif screens.is_open():
			if screens.current == "pause":
				_resume()
			elif not screens.back() and level != null and screens.current != "menu":
				_resume()
		elif level != null:
			_pause()


func _on_action(id: String) -> void:
	match id:
		"start_run":
			Game.reset()
			_start_level("world")
		"continue":
			# сохранение — после сна в кровати (Game.save_game); нет его — новая игра
			Game.reset()
			var sv := Game.load_save()
			if sv.is_empty():
				_start_level("world")
			else:
				Game.restore(sv)
				_start_level(str(sv.get("level", "home")), str(sv.get("spawn", "bed")))
		"sandbox":
			_start_level("arena")
		_ when id.begins_with("trial:"):
			start_trial(id.trim_prefix("trial:"))
		"resume":
			_resume()
		"saves":
			screens.hide_all()
			saves.open_panel()
		"settings":
			screens.hide_all()
			options.open_panel()
		"menu":
			_clear_level()
			get_tree().paused = false
			Fx.reset()
			Audio.music("menu")
			screens.show_menu()
		"quit":
			_quit()


## Испытание: новая игра, всё до боя считается сделанным, старт у двери боя (data/trials.json).
func start_trial(id: String, nightmare: bool = bool(Prefs.get_value("trial_nightmare"))) -> void:
	var t: Dictionary = Content.load_json("res://data/trials.json").get(id, {})
	if t.is_empty():
		return
	Game.reset(true)
	Game.trial = {"id": id, "nightmare": nightmare}
	for f in t.get("flags", []):
		Game.set_flag(str(f))
	_start_level(str(t.get("level", "crypt")), str(t.get("spawn", "")))


func _back_to_screen() -> void:
	if level == null:
		screens.show_menu()
	else:
		screens.show_pause()


func _pause() -> void:
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	screens.show_pause()


func _resume() -> void:
	screens.hide_all()
	get_tree().paused = false
	if level != null and not _scripted:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _clear_level() -> void:
	if level != null:
		level.queue_free()
		level = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _make_level(id: String) -> Level:
	match id:
		"crypt", "caves", "sanctum":
			return Crypt.new(id)
		"world":
			return World.new()
		"home":
			return Home.new()
		"lab":
			return CharacterLab.new()       # лаборатория персонажа (CHARACTER_PIPELINE.md §9)
		"overworld":
			return OverworldLab.new()       # верхний мир из генератора (этап 5, WORLD_GEN_PLAN.md)
		"combat_lab":
			return CombatLab.new()          # боевая арена этапа 7 (COMBAT_AND_AI.md §8)
		"dungeon":
			return DungeonLevel.new(false)  # подземелье «Инкубатор» (DUNGEONS_AND_PUZZLES.md)
		"dungeon_lab":
			return DungeonLevel.new(true)   # то же, тестовая сцена: всё с начала, F-клавиши
	return TestArena.new()


func _start_level(id: String, spawn: String = "") -> void:
	_clear_level()
	screens.hide_all()
	get_tree().paused = false
	level = _make_level(id)
	level.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(level)
	level.build_level(spawn)
	level.leave.connect(_travel)
	if scenario != null:
		scenario.arena = level
	if autoplay != null:
		autoplay.level = level
	if _scripted:
		level.camera_rig.scripted = true
		level.dialogue.instant = _instant_text
	elif DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Trace.line("level %s spawn %s" % [id, spawn])


## Переход: затемнение, новый уровень, проявление. Герой несёт с собой здоровье и ману.
func _travel(to: String, spawn: String) -> void:
	if _traveling or level == null:
		return
	if to == "menu":
		_on_action("menu")
		return
	_traveling = true
	Game.store_hero(level.player)
	Fx.reset()
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.35)
	await tw.finished
	if level != null:          # могли уйти в меню
		_start_level(to, spawn)
	var tw2 := create_tween()
	tw2.tween_interval(0.15)
	tw2.tween_property(_fade, "color:a", 0.0, 0.45)
	await tw2.finished
	_traveling = false


func _start_scenario(path: String, out: String) -> void:
	scenario = ScenarioRunner.new()
	scenario.process_mode = Node.PROCESS_MODE_PAUSABLE
	if not scenario.load_file(path, out):
		_quit_code(2)
		return
	scenario.arena = level
	scenario.finished.connect(func(passed: bool): _quit_code(0 if passed else 1))
	add_child(scenario)


func _dev_shot(args: PackedStringArray) -> void:
	var shot := ""
	var at := 1.5
	for a in args:
		if a.begins_with("--shot="):
			shot = a.trim_prefix("--shot=")
		elif a.begins_with("--shot-at="):
			at = a.trim_prefix("--shot-at=").to_float()
	if shot == "":
		return
	await get_tree().create_timer(at).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(shot)
	print("снимок: ", shot)
	_quit()


## Прогон меню без рук через те же действия, что и кнопки. Печатает UI SMOKE PASS/FAIL.
func _ui_smoke() -> void:
	var fails: Array = []
	var step := func(what: String, cond: bool) -> void:
		if not cond:
			fails.append(what)
			printerr("UI SMOKE FAIL: " + what)
	await get_tree().process_frame
	step.call("меню открыто", screens.current == "menu")
	_on_action("sandbox")
	await get_tree().create_timer(0.5).timeout
	step.call("арена запущена", level != null and not screens.is_open())
	_pause()
	step.call("пауза: дерево стоит, меню паузы", get_tree().paused and screens.current == "pause")
	step.call("пауза: курсор свободен", Input.mouse_mode == Input.MOUSE_MODE_VISIBLE)
	_on_action("settings")
	await get_tree().process_frame
	step.call("настройки открыты", options.visible and not screens.is_open())
	var was_quality = Prefs.get_value("quality")
	Prefs.set_value("quality", "medium")
	var arena := level as TestArena
	step.call("качество применилось сразу (без объёмного тумана)", arena != null and not arena.env.volumetric_fog_enabled)
	Prefs.set_value("quality", "high")
	step.call("качество вернулось", arena != null and arena.env.volumetric_fog_enabled)
	Prefs.set_value("quality", was_quality)
	options.close_panel()
	await get_tree().process_frame
	step.call("после настроек — снова пауза", screens.current == "pause")
	_on_action("resume")
	step.call("продолжить: игра идёт", not get_tree().paused and not screens.is_open())
	_pause()
	_on_action("menu")
	await get_tree().process_frame
	step.call("главное меню: уровня нет, пауза снята", level == null and not get_tree().paused and screens.current == "menu")
	step.call("главное меню: курсор свободен", Input.mouse_mode == Input.MOUSE_MODE_VISIBLE)
	print("UI SMOKE %s (%d ошибок)" % ["PASS" if fails.is_empty() else "FAIL", fails.size()])
	_quit_code(0 if fails.is_empty() else 1)


func _quit() -> void:
	_quit_code(0)


func _quit_code(code: int) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Trace.close()
	get_tree().quit(code)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		Trace.close()

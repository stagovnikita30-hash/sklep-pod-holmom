extends Node
## Точка входа: главное меню, пауза, настройки, сохранения и текущий уровень.
## Этап 1: уровень — тестовая арена с героем (TestArena).
##
## Служебные флаги (после «--»):
##   --arena                 сразу на арену, без меню
##   --shot=<путь.png>       снимок экрана через --shot-at секунд (по умолчанию 1.5), затем выход
##   --fps                   счётчик кадров в углу
##   --scenario=<файл.json>  сценарий нажатий (ScenarioRunner), --out=<папка> для снимков и журнала; затем выход
##   --ui-smoke              прогон меню: арена → пауза → настройки → продолжить → пауза → главное меню; затем выход

var screens: Screens
var options: OptionsPanel
var saves: SavesPanel
var level: Node3D
var scenario: ScenarioRunner
var _scripted := false   # идёт сценарий: курсор не захватываем, камера не слушает мышь
var _fps_label: Label
var _show_fps := false


func _ready() -> void:
	Trace.line("start " + ProjectSettings.get_setting("application/config/name"))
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

	var args := OS.get_cmdline_user_args()
	_show_fps = args.has("--fps")
	_fps_label.visible = _show_fps
	var scen := ""
	var out := ""
	for a in args:
		if a.begins_with("--scenario="):
			scen = a.trim_prefix("--scenario=")
		elif a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	_scripted = scen != ""
	if args.has("--arena") or scen != "":
		_start_arena()
	else:
		screens.show_menu()
	if scen != "":
		_start_scenario(scen, out)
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
		"start_run", "sandbox", "continue":
			_start_arena()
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


func _start_arena() -> void:
	_clear_level()
	screens.hide_all()
	get_tree().paused = false
	var arena := TestArena.new()
	arena.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(arena)
	arena.build()
	level = arena
	if _scripted:
		arena.camera_rig.scripted = true
	elif DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Trace.line("level test_arena")


func _start_scenario(path: String, out: String) -> void:
	scenario = ScenarioRunner.new()
	scenario.process_mode = Node.PROCESS_MODE_PAUSABLE
	if not scenario.load_file(path, out):
		_quit_code(2)
		return
	scenario.arena = level as TestArena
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

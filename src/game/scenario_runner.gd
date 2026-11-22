class_name ScenarioRunner
extends Node
## Сценарий нажатий для проверки без рук: `-- --scenario=tests/scenarios/<имя>.json [--out=папка]`.
## Шаги по времени (секунды от старта уровня):
##   {"at": 1.0, "hold": ["move_forward", "sprint"]}   — зажать действия
##   {"at": 2.0, "release": ["sprint"]}                 — отпустить
##   {"at": 2.1, "press": "roll"}                       — нажать и отпустить через кадр
##   {"at": 2.5, "look": [300, 0]}                      — мышь (пиксели)
##   {"at": 2.55, "wheel": 1}                           — колесо мыши (1 — вниз/вправо, -1 — вверх/влево)
##   {"at": 2.6, "teleport": [x, y, z], "yaw": 90}      — поставить героя
##   {"at": 3.0, "shot": "имя"}                         — снимок <out>/<имя>.png (только в окне)
##   {"at": 3.1, "expect": {"state": "roll", "locked": true, "speed_min": 4, "y_min": 1.0}}
##   {"at": 5.0, "end": true}
## Журнал состояния героя — <out>/trace.jsonl (каждые 0,1 с и на шагах). В конце «SCENARIO PASS/FAIL» и код выхода.

signal finished(passed: bool)

var arena: TestArena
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
	return true


var _busy := false   # ждём снимок — новые кадры физики шаги не трогают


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
	if _t >= _next_log:
		_next_log = _t + 0.1
		_write({"t": snappedf(_t, 0.01), "fps": Engine.get_frames_per_second()}.merged(arena.player.debug_state()))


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
	if s.has("wheel") and arena.camera_rig != null:
		var wb := InputEventMouseButton.new()
		wb.pressed = true
		wb.button_index = MOUSE_BUTTON_WHEEL_DOWN if int(s["wheel"]) > 0 else MOUSE_BUTTON_WHEEL_UP
		arena.camera_rig._unhandled_input(wb)
	if s.has("teleport"):
		var tp: Array = s["teleport"]
		p.global_position = Vector3(float(tp[0]), float(tp[1]), float(tp[2]))
		p.velocity = Vector3.ZERO
		if s.has("yaw"):
			p.facing_yaw = deg_to_rad(float(s["yaw"]))
			if arena.camera_rig != null:
				arena.camera_rig.yaw = p.facing_yaw
	if s.has("expect"):
		_check(s["expect"], p.debug_state())
	_write({"t": snappedf(_t, 0.01), "step": s}.merged(p.debug_state()))
	if s.has("shot"):
		await _shot(str(s["shot"]))
	if bool(s.get("end", false)):
		_finish()


func _check(exp: Dictionary, st: Dictionary) -> void:
	for k in exp.keys():
		var want = exp[k]
		var good := true
		match k:
			"speed_min":
				good = float(st["speed"]) >= float(want)
			"speed_max":
				good = float(st["speed"]) <= float(want)
			"y_min":
				good = float(st["pos"][1]) >= float(want)
			"y_max":
				good = float(st["pos"][1]) <= float(want)
			"x_min":
				good = float(st["pos"][0]) >= float(want)
			"vy_min":
				good = float(st["vy"]) >= float(want)
			"z_max":
				good = float(st["pos"][2]) <= float(want)
			_:
				good = st.has(k) and str(st[k]) == str(want)
		if not good:
			var msg := "t=%.2f: %s ожидалось %s, есть %s" % [_t, k, str(want), str(st.get(k, st))]
			_fails.append(msg)
			printerr("SCENARIO FAIL " + msg)


func _shot(nm: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := out_dir.path_join(nm + ".png")
	img.save_png(path)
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

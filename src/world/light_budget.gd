class_name LightBudget
extends Node
## Бюджет теней уровня (LightBudgetRules): каждые interval с тени получают n ближайших к камере горящих огней.
## Огни регистрируются уровнем (склеп, пещеры, подземелье) — OmniLight3D или CaveFire. Качество без теней ламп
## (RenderRules lamp_shadow = false) — теней нет совсем. Счётчики для проверок — debug_state().

var n := 3
var max_d := 22.0
var interval := 0.25
var hold := 1.5
var _lights: Array = []          # {light: OmniLight3D, fire: CaveFire или null}
var _prev := PackedInt32Array()
var _t := 0.0
var _allowed := true
var picks := 0


func setup(cfg: Dictionary) -> LightBudget:
	name = "БюджетТеней"
	n = int(cfg.get("shadows_near", 3))
	max_d = float(cfg.get("shadow_max_d", 22.0))
	interval = float(cfg.get("interval", 0.25))
	hold = float(cfg.get("hold", 1.5))
	_allowed = bool(RenderRules.flags(str(Prefs.get_value("quality"))).get("lamp_shadow", false))
	return self


func add_light(l: OmniLight3D) -> void:
	if l == null:
		return
	l.shadow_enabled = false
	_lights.append({"light": l, "fire": null})


func add_fire(f: CaveFire) -> void:
	if f == null:
		return
	f.set_shadow(false)
	_lights.append({"light": f.light(), "fire": f})


func count() -> int:
	return _lights.size()


func _process(dt: float) -> void:
	_t -= dt
	if _t > 0.0:
		return
	_t = interval
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var pos := PackedVector3Array()
	var on := PackedByteArray()
	for e in _lights:
		var l := e["light"] as OmniLight3D
		var alive := is_instance_valid(l) and l.is_inside_tree()
		pos.append(l.global_position if alive else Vector3(1e6, 1e6, 1e6))
		on.append(1 if alive and l.is_visible_in_tree() and l.light_energy > 0.05 else 0)
	var pick := LightBudgetRules.pick(pos, on, cam.global_position, n if _allowed else 0, max_d, _prev, hold)
	if pick == _prev:
		return
	picks += 1
	for i in _lights.size():
		var want := pick.has(i)
		if want == _prev.has(i):
			continue
		var e: Dictionary = _lights[i]
		if e["fire"] != null and is_instance_valid(e["fire"]):
			(e["fire"] as CaveFire).set_shadow(want)
		elif is_instance_valid(e["light"]):
			_shadow(e["light"] as OmniLight3D, want)
	_prev = pick


static func _shadow(l: OmniLight3D, on: bool) -> void:
	l.shadow_enabled = on
	if on:
		l.shadow_bias = 0.06
		l.shadow_normal_bias = 1.2
		l.shadow_blur = 1.4
		l.omni_shadow_mode = OmniLight3D.SHADOW_CUBE


func debug_state() -> Dictionary:
	var with := 0
	for e in _lights:
		if is_instance_valid(e["light"]) and (e["light"] as OmniLight3D).shadow_enabled:
			with += 1
	return {"lights": _lights.size(), "shadowed": with, "limit": n if _allowed else 0, "picks": picks}

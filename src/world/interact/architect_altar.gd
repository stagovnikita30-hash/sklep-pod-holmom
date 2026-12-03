class_name ArchitectAltar
extends Interactable
## Алтарь архитектора темницы (рамка «Наследника», CHARACTER_PIPELINE.md §8; правила — HeirRules).
## E — герой кладёт руку на камень, знаки по кругу загораются по одному (дешифровка), пока он рядом.
## Отошёл дальше reach + 1 м — чтение сбивается и начинается заново. Все знаки — механизм срабатывает:
## флаг Game (flag), сигнал opened, событие сюжета {"on": "heir_mechanism", "id"} (StoryDirector — реплики добавит капитан),
## дверь-печать door (если задана) уходит в пол.
## Механизм чужого круга молчит и говорит, какой узел «Наследия» нужен.

signal opened(id: String)

var mech := {"id": "altar", "tier": 1, "glyphs": 4, "kind": "altar", "flag": ""}
var door: Node3D
var reading := false
var read_t := 0.0
var done := false
var _hero: Player
var _glyphs: Array = []
var _core: MeshInstance3D
var _lit_mat: StandardMaterial3D
var _dim_mat: StandardMaterial3D
var _door_from := 0.0
var _door_t := -1.0


func setup(m: Dictionary) -> ArchitectAltar:
	for k in m.keys():
		mech[k] = m[k]
	name = "Алтарь_" + str(mech["id"])
	prompt = "Прочесть знаки (круг %d)" % int(mech.get("tier", 1))
	reach = 2.2
	use_time = 0.6
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.46, 0.44, 0.42)
	stone.roughness = 0.95
	_dim_mat = StandardMaterial3D.new()
	_dim_mat.albedo_color = Color(0.25, 0.27, 0.3)
	_dim_mat.roughness = 0.6
	_lit_mat = StandardMaterial3D.new()
	_lit_mat.albedo_color = Color(0.55, 0.85, 1.0)
	_lit_mat.emission_enabled = true
	_lit_mat.emission = Color(0.45, 0.8, 1.0)
	_lit_mat.emission_energy_multiplier = 3.0
	_add_mesh(_cyl(0.75, 0.9, 0.35), Vector3(0, 0.175, 0), stone)
	_add_mesh(_cyl(0.42, 0.5, 0.75), Vector3(0, 0.72, 0), stone)
	_add_mesh(_cyl(0.6, 0.48, 0.12), Vector3(0, 1.15, 0), stone)
	var n := int(mech.get("glyphs", 4))
	for i in n:
		var a := TAU * i / n
		var g := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.14, 0.03, 0.22)
		g.mesh = bm
		g.material_override = _dim_mat
		g.position = Vector3(cos(a) * 0.45, 1.22, sin(a) * 0.45)
		g.rotation.y = -a
		add_child(g)
		_glyphs.append(g)
	_core = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.13
	sm.height = 0.26
	_core.mesh = sm
	_core.material_override = _dim_mat
	_core.position = Vector3(0, 1.36, 0)
	add_child(_core)
	add_child(Prop.box_shape(Vector3(1.2, 1.3, 1.2)))
	return self


func _add_mesh(m: Mesh, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	add_child(mi)


static func _cyl(top: float, bottom: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = 8
	return c


func can_interact(_p: Player) -> bool:
	return not done and not reading


func interact(p: Player) -> void:
	var lvl := get_parent() as Level
	if not HeirRules.can_operate(mech, p.stats):
		if lvl != null and lvl.hud != null:
			lvl.hud.show_tip(HeirRules.refusal(mech, p.stats, ProgressionRules.data()))
		Trace.line("altar %s refuses (tier %d)" % [mech["id"], int(mech["tier"])])
		_pulse(Color(1.0, 0.4, 0.3))
		return
	_hero = p
	reading = true
	read_t = 0.0
	Trace.line("altar %s decoding" % mech["id"])


func _physics_process(dt: float) -> void:
	if _door_t >= 0.0 and door != null:
		_door_t = minf(1.0, _door_t + dt / 1.2)
		door.position.y = _door_from - 2.6 * (_door_t * _door_t * (3.0 - 2.0 * _door_t))
		if _door_t >= 1.0:
			_door_t = -1.0
	if not reading:
		return
	if not is_instance_valid(_hero) or _hero.global_position.distance_to(global_position) > reach + 1.0:
		reading = false            # отошёл — чтение сбилось
		_light(0)
		return
	read_t += dt
	var d := ProgressionRules.data()
	_light(HeirRules.glyphs_lit(read_t, mech, _hero.stats, d))
	if read_t >= HeirRules.decode_time(mech, _hero.stats, d):
		_finish()


func _light(n: int) -> void:
	for i in _glyphs.size():
		(_glyphs[i] as MeshInstance3D).material_override = _lit_mat if i < n else _dim_mat


func _finish() -> void:
	reading = false
	done = true
	_light(_glyphs.size())
	_core.material_override = _lit_mat
	prompt = ""
	var flag := str(mech.get("flag", ""))
	if flag != "":
		Game.set_flag(flag)
	if door != null:
		_door_from = door.position.y
		_door_t = 0.0
	var lvl := get_parent() as Level
	if lvl != null and lvl.story != null:
		lvl.story.event({"on": "heir_mechanism", "id": str(mech["id"]), "tier": int(mech["tier"])})
	Audio.play_at("ward", global_position, -4.0, 0.7)
	opened.emit(str(mech["id"]))
	Trace.line("altar %s opened" % mech["id"])


func _pulse(c: Color) -> void:
	var m := _lit_mat.duplicate() as StandardMaterial3D
	m.emission = c
	m.albedo_color = c
	_core.material_override = m
	get_tree().create_timer(0.6).timeout.connect(func() -> void:
		if not done:
			_core.material_override = _dim_mat)


func debug_state() -> Dictionary:
	return {"name": str(name), "reading": reading, "done": done, "read_t": snappedf(read_t, 0.01)}

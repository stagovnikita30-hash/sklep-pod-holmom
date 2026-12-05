class_name DeathFx
extends Node3D
## Распад побеждённого (COMBAT_AND_AI.md §4.1, приём из Mini Ninjas: враг не лежит трупом — после короткого падения
## вспышка, частицы, и его нет). Виды — data/combat.json → death_fx:
##   light — растворение сверху вниз с огненной каймой и искрами-«светлячками» вверх, клубок дыма;
##   brute — то же медленнее, тяжёлое облако пыли у земли;
##   ash   — скелеты: тает снизу вверх серым пеплом;
##   mage  — схлопывается в точку (вытягивается и сжимается), вспышка света и кольцо;
##   boss  — долгое растворение кровавой каймой, столб частиц, ударное кольцо и вспышка.
## Узел врага не удаляется раньше прежнего (Enemy._die держит его ~5,5 с для проверок и подсчёта комнаты) — модель лишь
## скрывается, когда распад закончился. Сам DeathFx и все его частицы удаляют себя (без захламления сцены).

const SHADER := "res://art/shaders/vfx_dissolve.gdshader"
static var _shader: Shader

var target: Node3D          # модель (ActorView), которую растворяем
var style := "light"
var c := {}
var height := 1.8
var _t := 0.0
var _mats: Array = []
var _started := false
var _done := false
var _base_scale := Vector3.ONE


## Вид распада для типа врага: поле death_fx в данных, иначе босс → boss, скелет → ash, громила → brute, иначе light.
static func style_for(kind: String, def: Dictionary) -> String:
	if def.has("death_fx"):
		return str(def["death_fx"])
	if bool(def.get("boss", false)):
		return "boss"
	# скелеты: модели KayKit «Skeleton_*» и тела капитана «char:c_skel*» / «char:c_skeleton»
	if str(def.get("model", "")).to_lower().find("skel") >= 0 or str(def.get("look", "")).begins_with("skeleton"):
		return "ash"
	if DeathSoundRules.klass(kind, def, DeathSoundRules.cfg()) == "brute":
		return "brute"
	return "light"


## Запустить распад модели view врага высотой h, стоящего в pos. parent — уровень.
static func play(parent: Node, view: Node3D, pos: Vector3, h: float, style_: String, cfg_all: Dictionary) -> DeathFx:
	if parent == null or not parent.is_inside_tree() or view == null:
		return null
	var fx := DeathFx.new()
	fx.name = "Распад"
	fx.target = view
	fx.style = style_
	fx.c = cfg_all.get(style_, cfg_all.get("light", {}))
	fx.height = h
	parent.add_child(fx)
	fx.global_position = pos
	return fx


func _process(dt: float) -> void:
	_t += dt
	var delay := float(c.get("delay", 0.55))
	var dur := maxf(0.05, float(c.get("dur", 0.9)))
	if not _started and _t >= delay:
		_started = true
		_begin()
	if not _started or _done:
		return
	var k := clampf((_t - delay) / dur, 0.0, 1.0)
	if bool(c.get("implode", false)):
		_implode(k)
	else:
		for m in _mats:
			(m as ShaderMaterial).set_shader_parameter("progress", k * k * (3.0 - 2.0 * k))
	if k >= 1.0:
		_done = true
		if is_instance_valid(target):
			target.visible = false
		var tw := create_tween()
		tw.tween_interval(2.5)                 # дождаться, пока догорят частицы
		tw.tween_callback(queue_free)


func _begin() -> void:
	var col := Color(str(c.get("edge", "#ffb050")))
	var top := global_position + Vector3.UP * height
	if bool(c.get("implode", false)):
		if is_instance_valid(target):
			_base_scale = target.scale
	else:
		_swap_materials(col)
	var motes := Color(str(c.get("motes", "#ffd890")))
	var n := int(c.get("motes_n", 24))
	if n > 0:
		_motes(motes, n)
	if float(c.get("smoke", 0.0)) > 0.0:
		var s := float(c.get("smoke", 0.6))
		var p := Fx._burst(get_parent(), global_position + Vector3.UP * height * 0.45, int(14 * s), 1.6, 1.2, 1.0,
			Color(0.42, 0.4, 0.38, 0.55), Color(0.3, 0.3, 0.3, 0.0), 0.9 * s, false)
		p.gravity = Vector3(0, 0.9, 0)
		p.damping_min = 1.5
		p.damping_max = 3.0
	if float(c.get("dust", 0.0)) > 0.0:
		Fx.dust_ring(get_parent(), global_position + Vector3.UP * 0.05, float(c.get("dust", 2.0)))
	if float(c.get("flash", 0.0)) > 0.0:
		_flash(col, float(c.get("flash", 1.0)), top - Vector3.UP * height * 0.4)
	if bool(c.get("ring", false)):
		Explosion.ring(get_parent(), global_position + Vector3.UP * 0.1, float(c.get("ring_r", 6.0)), col, 0.6)
		Fx.impulse(global_position, float(c.get("impulse", 0.6)), 18.0)
	var snd := str(c.get("sound", "death_poof"))
	if snd != "":
		Audio.play_at(snd, global_position + Vector3.UP, float(c.get("sound_db", -4.0)), float(c.get("sound_pitch", 1.0)))


## Подменить материалы сеток модели на растворение, сохранив цвет и текстуру (KayKit-атлас, цвет вершин своих тел).
func _swap_materials(edge: Color) -> void:
	if not is_instance_valid(target):
		return
	if _shader == null:
		_shader = load(SHADER) as Shader
	var cache := {}
	var y0 := global_position.y - 0.05
	for mi_n in ActorView._meshes(target):
		var mi := mi_n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		mi.material_overlay = null            # вспышка попадания не спорит с растворением
		if mi.material_override != null:
			mi.material_override = _dissolve_of(mi.material_override, edge, y0, cache)
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i)
			mi.set_surface_override_material(i, _dissolve_of(src, edge, y0, cache))


func _dissolve_of(src: Material, edge: Color, y0: float, cache: Dictionary) -> ShaderMaterial:
	var key := src.get_instance_id() if src != null else 0
	if cache.has(key):
		return cache[key]
	var m := ShaderMaterial.new()
	m.shader = _shader
	var col := Color.WHITE
	var tex: Texture2D = null
	var vcol := src == null
	if src is BaseMaterial3D:
		var b := src as BaseMaterial3D
		col = b.albedo_color
		tex = b.albedo_texture
		vcol = b.vertex_color_use_as_albedo
	elif src is ShaderMaterial:
		var t = (src as ShaderMaterial).get_shader_parameter("tex")
		if t is Texture2D:
			tex = t
		else:
			col = Color(0.6, 0.6, 0.62)
	m.set_shader_parameter("albedo", col)
	m.set_shader_parameter("use_tex", tex != null)
	if tex != null:
		m.set_shader_parameter("albedo_tex", tex)
	m.set_shader_parameter("use_vcol", vcol)
	m.set_shader_parameter("edge_color", edge)
	m.set_shader_parameter("char_tint", Color(str(c.get("char", "#1a0e08"))))
	m.set_shader_parameter("edge_energy", float(c.get("edge_energy", 5.0)))
	m.set_shader_parameter("noise_scale", float(c.get("noise", 3.2)))
	m.set_shader_parameter("height_bias", float(c.get("height_bias", 0.55)))
	m.set_shader_parameter("dir", float(c.get("dir", 1.0)))
	m.set_shader_parameter("y0", y0)
	m.set_shader_parameter("y1", y0 + height + 0.1)
	m.set_shader_parameter("progress", 0.0)
	_mats.append(m)
	cache[key] = m
	return m


## Маг: вытягивается вверх и схлопывается в точку, крутясь.
func _implode(k: float) -> void:
	if not is_instance_valid(target):
		return
	var w := 1.0 - k * k
	var hh := 1.0 + sin(k * PI) * 0.6 - k * k * 0.95
	target.scale = Vector3(_base_scale.x * maxf(0.02, w), _base_scale.y * maxf(0.02, hh), _base_scale.z * maxf(0.02, w))
	target.rotation.y += 0.35 * k


## Искры-«светлячки»: поднимаются от тела и гаснут.
func _motes(col: Color, n: int) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.15
	p.lifetime = float(c.get("motes_life", 1.6))
	p.amount = n
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.35, height * 0.5, 0.35)
	p.direction = Vector3.UP
	p.spread = 25.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = float(c.get("motes_speed", 2.2))
	p.gravity = Vector3(0, float(c.get("motes_rise", 1.2)), 0)
	p.damping_min = 0.5
	p.damping_max = 1.2
	p.scale_amount_min = 0.04
	p.scale_amount_max = 0.09
	p.color_ramp = Fx._ramp(Color(col, 1.0), Color(col.lightened(0.3), 0.0))
	p.mesh = Fx._quad(col)
	Fx._place(get_parent(), p)
	p.global_position = global_position + Vector3.UP * height * 0.5
	get_tree().create_timer(p.lifetime + 1.0, false).timeout.connect(p.queue_free)


func _flash(col: Color, k: float, at: Vector3) -> void:
	var l := OmniLight3D.new()
	l.light_bake_mode = Light3D.BAKE_DISABLED
	l.light_color = col.lightened(0.3)
	l.light_energy = 6.0 * k
	l.omni_range = 5.0 + 3.0 * k
	get_parent().add_child(l)
	l.global_position = at
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, 0.22)      # ~0,12–0,2 с: вспышка, как свет в распаде у референса
	tw.tween_callback(l.queue_free)

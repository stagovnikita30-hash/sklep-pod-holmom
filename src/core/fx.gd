extends Node
## Отклик ударов («сочность»): стоп-кадр, тряска камеры, искры.
## Стоп-кадр замедляет время и возвращает его по реальным часам; при наложении возвращает только последний вызов.
## Тряску ведёт камера (CameraRig.add_trauma) — здесь только рассылка.

signal trauma_added(amount: float)
## Толчок камеры из точки (взрыв, сильный удар, парирование): CameraRig.impulse.
signal impulse_added(pos: Vector3, strength: float, radius: float)

const SLOW := 0.05
var _stop_id := 0
var stopping := false
var shake_strength := 1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## Искры летят по настоящим часам: во время стоп-кадра мир замер, а брызги от удара видны сразу.
var _live: Array = []

func _process(_dt: float) -> void:
	if _live.is_empty():
		return
	var k := 1.0 / clampf(Engine.time_scale, 0.02, 1.0)
	for i in range(_live.size() - 1, -1, -1):
		if not is_instance_valid(_live[i]):
			_live.remove_at(i)
			continue
		(_live[i] as CPUParticles3D).speed_scale = k


func hitstop(duration: float) -> void:
	if duration <= 0.0:
		return
	_stop_id += 1
	var my_id := _stop_id
	stopping = true
	Engine.time_scale = SLOW
	await get_tree().create_timer(duration, true, false, true).timeout
	if my_id == _stop_id:
		Engine.time_scale = 1.0
		stopping = false


## Удар-парирование: сперва стоп-кадр, затем замедление, затем обычное время. Миг «вау».
func impact(stop: float, slow_scale: float, slow_sec: float) -> void:
	_stop_id += 1
	var my_id := _stop_id
	stopping = true
	Engine.time_scale = SLOW
	await get_tree().create_timer(stop, true, false, true).timeout
	if my_id != _stop_id:
		return
	Engine.time_scale = slow_scale
	await get_tree().create_timer(slow_sec, true, false, true).timeout
	if my_id == _stop_id:
		Engine.time_scale = 1.0
		stopping = false


## Немедленно вернуть нормальное время (смерть героя, выход в меню).
func reset() -> void:
	_stop_id += 1
	Engine.time_scale = 1.0
	stopping = false


## Прогрев: по искре каждого вида глубоко под землёй при загрузке уровня — шейдеры частиц
## компилируются заранее, первый удар не подтормаживает.
func prewarm(parent: Node) -> void:
	for k in ["hit", "block", "parry", "blood", "tell"]:
		spark(parent, Vector3(0, -60, 0), k)
	fire_burst(parent, Vector3(0, -60, 0), 1.0)
	gust(parent, Vector3(0, -60, 0), 0.0, 5.0)
	heal_burst(parent, Vector3(0, -60, 0))
	slash(parent, Vector3(0, -60, 0), 0.0, 0.0)
	slash(parent, Vector3(0, -60, 0), 0.0, 0.0, true)


static var _dot: GradientTexture2D


## Круглая мягкая точка для искр.
static func _dot_texture() -> GradientTexture2D:
	if _dot == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.35, Color(1, 1, 1, 0.9))
		_dot = GradientTexture2D.new()
		_dot.gradient = g
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(0.5, 0.0)
		_dot.width = 64
		_dot.height = 64
	return _dot


## След меча: светящаяся дуга перед героем, расширяется и гаснет за ~0,18 с.
## yaw — куда смотрит герой, tilt — наклон дуги в градусах (0 — горизонтальный взмах, 80 — почти сверху вниз), full — круг.
func slash(parent: Node, origin: Vector3, yaw: float, tilt_deg: float, full: bool = false, col: Color = Color(1.0, 0.93, 0.72)) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var mi := MeshInstance3D.new()
	mi.mesh = _arc_mesh(TAU * 0.98 if full else 2.2)
	var mat := ShaderMaterial.new()
	mat.shader = _slash_shader()
	mat.set_shader_parameter("col", col)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_place(parent, mi)
	mi.top_level = true
	mi.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, deg_to_rad(tilt_deg)), origin)
	mi.scale = Vector3.ONE * 0.75
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * 1.15, 0.18).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_method(func(a: float): mat.set_shader_parameter("fade", a), 1.0, 0.0, 0.2)
	tw.chain().tween_callback(mi.queue_free)


## Плоская дуга в плоскости XZ, выгнутая вперёд (-Z). UV.x — вдоль дуги, UV.y — от внутреннего края к внешнему.
static var _arc_cache := {}


static func _arc_mesh(sweep: float) -> ArrayMesh:
	var key := int(sweep * 100)
	if _arc_cache.has(key):
		return _arc_cache[key]
	var n := 24
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in n + 1:
		var k := float(i) / n
		var a := -sweep * 0.5 + sweep * k
		var dir := Vector3(sin(a), 0.0, -cos(a))
		verts.append(dir * 0.55)
		verts.append(dir * 1.6)
		uvs.append(Vector2(k, 0.0))
		uvs.append(Vector2(k, 1.0))
	for i in n:
		var a := i * 2
		idx.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_arc_cache[key] = m
	return m


static var _slash_sh: Shader


static func _slash_shader() -> Shader:
	if _slash_sh == null:
		_slash_sh = Shader.new()
		_slash_sh.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 col : source_color = vec4(1.0);
uniform float fade = 1.0;
void fragment() {
	// ярче к внешнему краю и к концу взмаха, к началу — сходит на нет
	// UV может чуть выйти за 0 — pow от отрицательного даёт «не число» и разгорается в свечении
	float v = clamp(UV.y, 0.0, 1.0);
	float edge = pow(v, 2.2) * (1.0 - smoothstep(0.92, 1.0, v));
	float tail = smoothstep(0.0, 0.55, clamp(UV.x, 0.0, 1.0));
	ALBEDO = col.rgb * 1.4;
	ALPHA = edge * tail * fade * 0.85;
}
"""
	return _slash_sh


## Толчок камеры от события в мире (сила падает к radius). Тряска — отдельно (shake).
func impulse(pos: Vector3, strength: float, radius: float = 12.0) -> void:
	impulse_added.emit(pos, strength * shake_strength, radius)


func shake(amount: float) -> void:
	if amount > 0.0:
		trauma_added.emit(amount * shake_strength)


## Взрыв огня: огненный шар-частицы, искры, дым, вспышка света.
func fire_burst(parent: Node, pos: Vector3, radius: float = 1.6) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var p := _burst(parent, pos, 56, 0.6, radius * 4.0, 1.2, Color(1.0, 0.62, 0.18), Color(0.9, 0.15, 0.05, 0.0), 0.75)
	p.gravity = Vector3(0, 3.0, 0)
	p.damping_min = 6.0
	p.damping_max = 10.0
	_ball(parent, pos, radius * 0.95, Color(1.0, 0.55, 0.15), 0.28)
	var smoke := _burst(parent, pos, 18, 1.1, radius * 1.6, 1.0, Color(0.2, 0.17, 0.15), Color(0.15, 0.13, 0.12, 0.0), 1.1, false)
	smoke.gravity = Vector3(0, 1.6, 0)
	var light := OmniLight3D.new()
	light.light_bake_mode = Light3D.BAKE_DISABLED   # мимо SDFGI: дешевле и без вспышек-артефактов
	light.light_color = Color(1.0, 0.6, 0.25)
	light.light_energy = 6.0
	light.omni_range = radius * 5.0
	_place(parent, light)
	light.global_position = pos
	var tw := light.create_tween()
	tw.tween_property(light, "light_energy", 0.0, 0.35)
	tw.tween_callback(light.queue_free)


## Шлейф за огненным шаром (дочерний узел снаряда).
func fire_trail() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 24
	p.lifetime = 0.35
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.18
	p.direction = Vector3.UP
	p.spread = 60.0
	p.initial_velocity_min = 0.2
	p.initial_velocity_max = 1.0
	p.gravity = Vector3(0, 1.0, 0)
	p.scale_amount_min = 0.15
	p.scale_amount_max = 0.3
	p.color_ramp = _ramp(Color(1.0, 0.7, 0.25, 0.9), Color(0.8, 0.1, 0.02, 0.0))
	p.mesh = _quad(Color(1.0, 0.6, 0.2))
	return p


## Кольцо пыли по полу (удар оземь, появление врага).
func dust_ring(parent: Node, pos: Vector3, r: float) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var p := _burst(parent, pos + Vector3.UP * 0.15, 34, 0.9, r * 3.0, 1.0, Color(0.55, 0.5, 0.44), Color(0.4, 0.37, 0.33, 0.0), 0.9, false)
	p.flatness = 0.9
	p.gravity = Vector3(0, 0.8, 0)
	p.damping_min = 3.0
	p.damping_max = 6.0


## Порыв ветра: поток полупрозрачных клочьев вперёд по направлению yaw на длину rng.
func gust(parent: Node, pos: Vector3, yaw: float, rng: float) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.85
	p.lifetime = 0.55
	p.amount = 60
	p.direction = Vector3.FORWARD
	p.spread = 20.0
	p.flatness = 0.3
	p.initial_velocity_min = rng * 1.3
	p.initial_velocity_max = rng * 2.1
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 0.3
	p.scale_amount_max = 0.8
	p.color_ramp = _ramp(Color(0.75, 0.9, 1.0, 0.28), Color(0.75, 0.9, 1.0, 0.0))
	p.mesh = _quad(Color(0.85, 0.95, 1.0))
	p.rotation.y = yaw
	_place(parent, p)
	p.global_position = pos
	get_tree().create_timer(1.2, false).timeout.connect(p.queue_free)
	for k in 3:
		_wind_ring(parent, pos, yaw, rng, 0.09 * k)


## Кольцо ветра: дуга из тора, летит вперёд, расширяется и тает.
func _wind_ring(parent: Node, pos: Vector3, yaw: float, rng: float, delay: float) -> void:
	var mi := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.87
	t.outer_radius = 1.0
	t.rings = 32
	t.ring_segments = 6
	mi.mesh = t
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(0.75, 0.92, 1.0, 0.0)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_place(parent, mi)
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	mi.global_position = pos + fwd * 0.6
	mi.rotation = Vector3(PI * 0.5, yaw, 0.0)
	mi.scale = Vector3.ONE * 0.35
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mat, "albedo_color:a", 0.42, 0.06).set_delay(delay)
	tw.tween_property(mi, "global_position", pos + fwd * rng * 0.9, 0.42).set_delay(delay).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(mi, "scale", Vector3.ONE * 2.2, 0.42).set_delay(delay)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.3).set_delay(delay + 0.14)
	tw.chain().tween_callback(mi.queue_free)


## Вспышка-шар: быстро растёт и гаснет (сердце взрыва).
func _ball(parent: Node, pos: Vector3, radius: float, col: Color, sec: float) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 24
	sm.rings = 12
	mi.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(col, 0.85)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_place(parent, mi)
	mi.global_position = pos
	mi.scale = Vector3.ONE * radius * 0.3
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * radius, sec).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(mat, "albedo_color:a", 0.0, sec).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)


## Лечение: зелёные искры поднимаются вокруг героя.
func heal_burst(parent: Node, pos: Vector3) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var p := _burst(parent, pos + Vector3.DOWN * 0.6, 46, 1.2, 1.0, 2.6, Color(0.45, 1.0, 0.5), Color(0.2, 0.9, 0.4, 0.0), 0.3)
	p.gravity = Vector3(0, 2.6, 0)
	# столб света
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.75
	cyl.bottom_radius = 0.85
	cyl.height = 2.6
	cyl.cap_top = false
	cyl.cap_bottom = false
	mi.mesh = cyl
	var mat := ShaderMaterial.new()
	mat.shader = _pillar_shader()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_place(parent, mi)
	mi.global_position = pos + Vector3.UP * 0.4
	var tw := mi.create_tween()
	tw.tween_method(func(v: float): mat.set_shader_parameter("power", v), 1.0, 0.0, 0.9)
	tw.tween_callback(mi.queue_free)
	var light := OmniLight3D.new()
	light.light_bake_mode = Light3D.BAKE_DISABLED   # мимо SDFGI: дешевле и без вспышек-артефактов
	light.light_color = Color(0.4, 1.0, 0.5)
	light.light_energy = 3.0
	light.omni_range = 5.0
	_place(parent, light)
	light.global_position = pos
	var tl := light.create_tween()
	tl.tween_property(light, "light_energy", 0.0, 0.8)
	tl.tween_callback(light.queue_free)


var _pillar: Shader

func _pillar_shader() -> Shader:
	if _pillar == null:
		_pillar = Shader.new()
		_pillar.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform float power = 1.0;
void fragment() {
	float rise = 1.0 - clamp(UV.y * 2.0, 0.0, 1.0);
	float fade = pow(clamp(1.0 - rise, 0.0, 1.0), 1.4) * 0.8 + 0.1;
	float streak = 0.6 + 0.4 * sin(UV.x * 40.0 + TIME * 4.0);
	ALBEDO = vec3(0.35, 1.0, 0.45);
	ALPHA = clamp(fade * streak * power * 0.45, 0.0, 1.0);
}
"""
	return _pillar


## Искры собираются по цвету и радиусу: общая заготовка.
func _burst(parent: Node, pos: Vector3, amount: int, life: float, speed: float, spread_r: float, c0: Color, c1: Color, scale_max: float, additive: bool = true) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.9
	p.lifetime = life
	p.amount = amount
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = spread_r * 0.3
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.scale_amount_min = scale_max * 0.4
	p.scale_amount_max = scale_max
	p.color_ramp = _ramp(Color(c0, 1.0), c1)
	p.mesh = _quad(c0, additive)
	_place(parent, p)
	p.global_position = pos
	get_tree().create_timer(life + 0.8, false).timeout.connect(p.queue_free)
	return p


## Добавить разовый эффект. Интерполяцию физики выключаем ДО входа в дерево: иначе узел, поставленный на место
## после add_child, первый кадр рисуется (а частицы вылетают) из начала координат.
func _place(parent: Node, n: Node3D) -> void:
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var parts := n as CPUParticles3D
	if parts != null:
		# частицы берут сглаженное положение, а оно обновится только к следующему кадру — тогда и вылетаем
		parts.emitting = false
		_live.append(parts)
		get_tree().process_frame.connect(func():
			if is_instance_valid(parts):
				parts.emitting = true, CONNECT_ONE_SHOT)
	parent.add_child(n)


func _ramp(a: Color, b: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, a)
	g.set_color(1, b)
	return g


func _quad(col: Color, additive: bool = true) -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	mat.albedo_texture = _dot_texture()
	mat.emission_enabled = additive
	mat.emission = col
	mat.emission_energy_multiplier = 0.35
	mat.proximity_fade_enabled = true      # мягкий край у земли и стен
	mat.proximity_fade_distance = 0.35
	quad.material = mat
	return quad


## Искры в точке: kind = hit (жёлтые), block (серые), parry (голубые, крупные, со вспышкой), blood.
## Надпись над головой («слабость!», «не берёт»): всплывает и тает за 0,9 с.
func float_text(parent: Node, pos: Vector3, text: String, col: Color) -> void:
	if parent == null:
		return
	var l := Label3D.new()
	l.text = text
	l.font_size = 72
	l.outline_size = 22
	l.outline_modulate = Color(0.05, 0.03, 0.02, 0.95)
	l.modulate = col
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.pixel_size = 0.006
	parent.add_child(l)
	l.global_position = pos
	var tw := l.create_tween().set_parallel(true)
	tw.tween_property(l, "global_position", pos + Vector3.UP * 0.7, 0.9)
	tw.tween_property(l, "modulate:a", 0.0, 0.9).set_delay(0.3)
	tw.chain().tween_callback(l.queue_free)


func spark(parent: Node, pos: Vector3, kind: String = "hit") -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.lifetime = 0.32
	p.amount = 14
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.08
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 6.5
	p.gravity = Vector3(0, -9.0, 0)
	p.scale_amount_min = 0.05
	p.scale_amount_max = 0.11
	var col := Color(1.0, 0.82, 0.4)
	match kind:
		"block":
			col = Color(0.85, 0.85, 0.8)
			p.amount = 10
		"parry":
			col = Color(0.65, 0.85, 1.0)
			p.amount = 28
			p.initial_velocity_max = 9.0
			p.scale_amount_max = 0.12
		"blood":
			col = Color(0.55, 0.05, 0.05)
			p.gravity = Vector3(0, -14.0, 0)
		"danger":
			# красный блик: парировать нельзя
			col = Color(1.0, 0.18, 0.1)
			p.amount = 14
			p.initial_velocity_min = 0.6
			p.initial_velocity_max = 2.2
			p.gravity = Vector3.ZERO
			p.scale_amount_min = 0.16
			p.scale_amount_max = 0.28
			p.lifetime = 0.35
		"tell":
			# блик оружия перед ударом врага — подсказка для парирования
			col = Color(1.0, 0.95, 0.7)
			p.amount = 8
			p.initial_velocity_min = 0.5
			p.initial_velocity_max = 1.5
			p.gravity = Vector3.ZERO
			p.scale_amount_min = 0.12
			p.scale_amount_max = 0.2
			p.lifetime = 0.25
	var grad := Gradient.new()
	grad.set_color(0, Color(col, 1.0))
	grad.set_color(1, Color(col, 0.0))
	p.color_ramp = grad
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true   # иначе частица теряет масштаб и рисуется квадратом 1×1 м
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = _dot_texture()
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA   # искра у самой камеры не закрывает экран
	mat.distance_fade_min_distance = 0.8
	mat.distance_fade_max_distance = 2.2
	mat.emission_enabled = kind != "blood"
	mat.emission = col
	mat.emission_energy_multiplier = 2.0
	if kind in ["hit", "block", "parry"]:
		# искры стали — вытянутые чёрточки вдоль полёта, а не круглые точки
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
		mat.albedo_texture = null
		mat.albedo_color = Color(3.0, 3.0, 3.0)
		mat.emission_energy_multiplier = 3.5
		var streak := BoxMesh.new()
		streak.size = Vector3(0.22, 2.6, 0.22)
		streak.material = mat
		p.particle_flag_align_y = true
		p.amount += 8
		p.initial_velocity_min *= 1.2
		p.initial_velocity_max *= 1.3
		p.mesh = streak
	else:
		quad.material = mat
		p.mesh = quad
	_place(parent, p)
	p.global_position = pos
	if kind == "parry":
		var light := OmniLight3D.new()
		light.light_bake_mode = Light3D.BAKE_DISABLED   # мимо SDFGI: дешевле и без вспышек-артефактов
		light.light_color = col
		light.light_energy = 3.0
		light.omni_range = 4.0
		p.add_child(light)
		var tw := light.create_tween()
		tw.tween_property(light, "light_energy", 0.0, 0.25)
	get_tree().create_timer(1.0, false).timeout.connect(p.queue_free)

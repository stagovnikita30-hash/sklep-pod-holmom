class_name FoliageAmbience
extends Node3D
## «Жизнь» верхнего мира (FOLIAGE_AND_AMBIENCE.md §7), не перегружая кадр:
## - пыльца и искорки света над лугами — облако частиц вокруг героя, гуще на диких полянах, дрейф по ветру;
## - опадающие листья — только под деревьями (доля частиц = полог леса вокруг героя), листья кувыркаются в шейдере;
## - дым из труб — у каждой трубы (метка chimney у дома), виден до smoke_range м, сносится ветром;
## - облачко семян и травинок при приземлении и на галопе в высокой траве (сигнал FoliageSystem.pusher_event).
## Все текстуры — градиенты, собранные кодом; своих ассетов и чужих файлов нет.

var sys: FoliageSystem
var s: FoliageSettings
var pollen: GPUParticles3D
var leaves: GPUParticles3D
var puffs: GPUParticles3D
var smokes: Array = []
var _sample_t := 0.0


func setup(system: FoliageSystem, houses_root: Node) -> FoliageAmbience:
	name = "Жизнь"
	sys = system
	s = system.settings
	pollen = _pollen()
	add_child(pollen)
	leaves = _leaves()
	add_child(leaves)
	puffs = _puffs()
	add_child(puffs)
	if s.smoke and houses_root != null:
		for n in houses_root.get_children():
			if n is Node3D and n.has_meta("chimney"):
				var sm := _smoke()
				n.add_child(sm)
				sm.position = n.get_meta("chimney")
				smokes.append(sm)
	sys.pusher_event.connect(_on_push)
	return self


func _process(dt: float) -> void:
	if sys == null or sys.target == null or not is_instance_valid(sys.target):
		return
	var p := sys.target.global_position
	pollen.global_position = p + Vector3(0, 1.2, 0)
	leaves.global_position = p + Vector3(0, 5.0, 0)
	var wd := s.wind_dir.normalized() if s.wind_dir.length() > 0.01 else Vector2(1, 0)
	var drift := Vector3(wd.x, 0, wd.y) * (0.25 + s.wind_strength * 0.9)
	(pollen.process_material as ParticleProcessMaterial).gravity = drift + Vector3(0, 0.03, 0)
	(leaves.process_material as ParticleProcessMaterial).gravity = drift * 1.4 + Vector3(0, -1.2, 0)
	for sm: GPUParticles3D in smokes:
		(sm.process_material as ParticleProcessMaterial).gravity = Vector3(wd.x, 0, wd.y) * (0.15 + s.wind_strength * 0.7) + Vector3(0, 0.12, 0)
	_sample_t -= dt
	if _sample_t <= 0.0:                     # доля частиц по месту — раз в 0,4 с (дёшево)
		_sample_t = 0.4
		var st := sys.field.site(p.x, p.z)
		var meadow := float(st.get("tall", 0.0)) if bool(st.get("ok", false)) else 0.0
		pollen.amount_ratio = clampf(0.25 + meadow * 0.9, 0.0, 1.0)
		leaves.amount_ratio = clampf(sys.field.forest_at(p.x, p.z) * 1.2, 0.0, 1.0)


func _on_push(kind: String, pos: Vector3, _strength: float) -> void:
	if not s.seed_puffs or sys.field == null:
		return
	var st := sys.field.site(pos.x, pos.z)
	if not bool(st.get("ok", false)) or float(st.get("tall", 0.0)) < 0.35 and kind != "land":
		return
	if float(st.get("dens", 0.0)) < 0.2:
		return
	puffs.global_position = pos + Vector3(0, 0.45, 0)
	puffs.restart()


# ---------------------------------------------------------------- частицы

static func _soft_dot(inner: Color, outer: Color) -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, inner)
	g.set_color(1, outer)
	var tx := GradientTexture2D.new()
	tx.gradient = g
	tx.fill = GradientTexture2D.FILL_RADIAL
	tx.fill_from = Vector2(0.5, 0.5)
	tx.fill_to = Vector2(0.5, 0.0)
	tx.width = 64
	tx.height = 64
	return tx


static func _fade_ramp(peak: Color) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.75, 1.0])
	g.colors = PackedColorArray([Color(peak, 0.0), peak, peak, Color(peak, 0.0)])
	var tx := GradientTexture1D.new()
	tx.gradient = g
	return tx


func _pollen() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "Пыльца"
	p.amount = maxi(s.pollen, 1)
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-24, -6, -24), Vector3(48, 14, 48))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(16, 1.6, 16)
	pm.initial_velocity_min = 0.05
	pm.initial_velocity_max = 0.25
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_scale = 3.0
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.15
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	pm.color_ramp = _fade_ramp(Color(1.0, 0.95, 0.7, 0.9))
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.07, 0.07)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft_dot(Color(1, 1, 0.9, 1), Color(1, 0.9, 0.6, 0))
	m.albedo_color = Color(1.0, 0.92, 0.65)
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 0.3
	m.distance_fade_max_distance = 1.2
	q.material = m
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


func _leaves() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "Листопад"
	p.amount = maxi(s.leaves, 1)
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-22, -16, -22), Vector3(44, 24, 44))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(9, 3, 9)                # ближе к герою — листья видно в кадре
	pm.direction = Vector3(0, -1, 0)
	pm.spread = 60.0
	pm.initial_velocity_min = 0.5                 # сразу падает ~0,7 м/с; торможение почти гасит тяжесть — лист не разгоняется
	pm.initial_velocity_max = 0.9
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.2
	pm.turbulence_noise_scale = 4.0
	pm.turbulence_influence_min = 0.1
	pm.turbulence_influence_max = 0.25
	pm.damping_min = 0.95
	pm.damping_max = 1.1
	pm.scale_min = 0.7
	pm.scale_max = 1.3
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = PackedColorArray([Color(0.36, 0.52, 0.18), Color(0.78, 0.66, 0.22), Color(0.70, 0.36, 0.14)])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_initial_ramp = gt
	p.process_material = pm
	p.draw_pass_1 = _leaf_mesh()
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## Лист: ромб из двух треугольников, кувыркается в шейдере (своя фаза у каждой частицы).
static func _leaf_mesh() -> ArrayMesh:
	var v := PackedVector3Array([Vector3(-0.085, 0, 0), Vector3(0, 0, 0.05), Vector3(0.085, 0, 0), Vector3(0, 0, -0.05)])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://art/shaders/foliage_leaf_particle.gdshader")
	m.surface_set_material(0, mat)
	return m


func _puffs() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "Семена"
	p.amount = 18
	p.lifetime = 1.6
	p.one_shot = true
	p.explosiveness = 0.9
	p.emitting = false
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-4, -2, -4), Vector3(8, 5, 8))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.6
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 70.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 1.6
	pm.gravity = Vector3(0, -0.6, 0)
	pm.damping_min = 1.0
	pm.damping_max = 2.0
	pm.scale_min = 0.6
	pm.scale_max = 1.2
	pm.color_ramp = _fade_ramp(Color(0.95, 0.9, 0.62, 0.95))
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.05)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft_dot(Color(1, 1, 0.92, 1), Color(1, 1, 0.9, 0))
	q.material = m
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


func _smoke() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "Дым"
	p.amount = 48
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.local_coords = false
	p.visibility_range_end = s.smoke_range
	p.visibility_range_end_margin = 30.0
	p.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	p.visibility_aabb = AABB(Vector3(-10, -1, -10), Vector3(20, 16, 20))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.18
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 8.0
	pm.initial_velocity_min = 0.45
	pm.initial_velocity_max = 0.7
	pm.damping_min = 0.05
	pm.damping_max = 0.12
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -12.0
	pm.angular_velocity_max = 12.0
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.25))
	sc.add_point(Vector2(1.0, 1.0))
	var sct := CurveTexture.new()
	sct.curve = sc
	pm.scale_curve = sct
	pm.scale_min = 3.2
	pm.scale_max = 4.4
	pm.color_ramp = _fade_ramp(Color(0.74, 0.74, 0.73, 0.5))      # серее неба, иначе на светлом небе не видно
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft_dot(Color(1, 1, 1, 0.9), Color(1, 1, 1, 0))
	m.roughness = 1.0
	m.proximity_fade_enabled = true
	m.proximity_fade_distance = 0.8
	q.material = m
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

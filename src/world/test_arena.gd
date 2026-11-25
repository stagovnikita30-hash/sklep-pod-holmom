class_name TestArena
extends Node3D
## Этап 1: тестовая арена и сцена-образец вида. Всё строится кодом:
## рельеф с прудом и холмом-ориентиром, трава с ветром, деревья, камни, уступы и пропасть для автопрыжка,
## манекены для захвата цели, солнце, небо, объёмный туман. Качество — из настроек (Prefs: quality).

const SPAWN := Vector3(0.0, 0.0, 6.0)
const GRASS_DENSITY := 20.0         # травинок на м² (в гуще; на пролысинах меньше)
const GRASS_RADIUS := 42.0
const GRASS_CHUNK := 16.0

var terrain := TerrainGen.new()
var player: Player
var tokens: AttackTokens
var combat := {}            # data/combat.json
var enemies: Array = []
var camera_rig: CameraRig
var hud: PlayHud
var env: Environment
var _rng := RandomNumberGenerator.new()


func build() -> TestArena:
	name = "TestArena"
	_rng.seed = 12345
	_build_environment()
	_build_ground()
	_build_water()
	_build_grass()
	_build_trees()
	_build_rocks()
	_build_traversal()
	_build_landmark()
	_build_dummies()
	_build_player()
	Game.reset()
	PuzzleYard.new().build(self)
	combat = Content.load_json("res://data/combat.json")
	tokens = AttackTokens.new(combat.get("tokens", {}))
	spawn_enemies()
	Fx.prewarm(self)
	Audio.set_zone("outdoor")
	Audio.music("calm")
	return self


func ground_y(x: float, z: float) -> float:
	return terrain.height(x, z)


# ---------------------------------------------------------------- свет и небо

func _build_environment() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.22, 0.42, 0.78)
	sky_mat.sky_horizon_color = Color(0.74, 0.80, 0.86)
	sky_mat.ground_bottom_color = Color(0.22, 0.25, 0.2)
	sky_mat.ground_horizon_color = Color(0.68, 0.72, 0.7)
	sky_mat.sun_angle_max = 20.0
	sky_mat.sun_curve = 0.1
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.06
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.6
	env.sdfgi_use_occlusion = true
	env.sdfgi_energy = 0.8
	env.fog_enabled = true
	env.fog_light_color = Color(0.72, 0.78, 0.86)
	env.fog_density = 0.0016
	env.fog_aerial_perspective = 0.5
	env.fog_sky_affect = 0.25
	env.volumetric_fog_density = 0.0045
	env.volumetric_fog_albedo = Color(1.0, 0.97, 0.92)
	env.volumetric_fog_anisotropy = 0.65
	env.volumetric_fog_length = 70.0
	env.volumetric_fog_ambient_inject = 0.25
	env.adjustment_enabled = true
	we.environment = env
	add_child(we)
	_apply_prefs()
	Prefs.changed.connect(_apply_prefs)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-34.0, 38.0, 0.0)
	sun.light_color = Color(1.0, 0.93, 0.82)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.directional_shadow_max_distance = 120.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.light_volumetric_fog_energy = 1.4
	add_child(sun)


## Настройки изображения применяются сразу (окно настроек меняет Prefs на лету).
func _apply_prefs() -> void:
	if env == null:
		return
	var q := str(Prefs.get_value("quality"))
	env.ssao_enabled = q != "low"
	env.sdfgi_enabled = q == "high"
	env.volumetric_fog_enabled = q == "high"
	env.adjustment_brightness = float(Prefs.get_value("brightness"))
	env.adjustment_contrast = float(Prefs.get_value("contrast"))
	env.adjustment_saturation = float(Prefs.get_value("saturation")) * 1.02
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if sun != null:
		sun.shadow_enabled = q != "low"


# ---------------------------------------------------------------- земля и вода

func _build_ground() -> void:
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.collision_layer = Player.LAYER_WORLD
	body.collision_mask = 0
	var mi := MeshInstance3D.new()
	mi.mesh = terrain.build_mesh()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://art/shaders/terrain.gdshader")
	mat.set_shader_parameter("detail", _noise_tex(0.04, 512, false))
	mi.material_override = mat
	body.add_child(mi)
	var col := CollisionShape3D.new()
	col.shape = terrain.build_shape()
	body.add_child(col)
	add_child(body)


func _build_water() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Pond"
	var plane := PlaneMesh.new()
	plane.size = Vector2(TerrainGen.POND_R * 2.6, TerrainGen.POND_R * 2.6)
	mi.mesh = plane
	mi.position = Vector3(TerrainGen.POND.x, TerrainGen.WATER_Y, TerrainGen.POND.y)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://art/shaders/water.gdshader")
	mat.set_shader_parameter("ripple_a", _noise_tex(0.05, 256, true))
	mat.set_shader_parameter("ripple_b", _noise_tex(0.09, 256, true))
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _noise_tex(freq: float, size: int, normal_map: bool) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.frequency = freq
	n.fractal_octaves = 3
	var t := NoiseTexture2D.new()
	t.width = size
	t.height = size
	t.seamless = true
	t.noise = n
	t.as_normal_map = normal_map
	t.bump_strength = 6.0
	t.generate_mipmaps = true
	return t


# ---------------------------------------------------------------- трава

func _build_grass() -> void:
	var blade := _blade_mesh()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://art/shaders/grass.gdshader")
	var holder := Node3D.new()
	holder.name = "Grass"
	add_child(holder)
	var steps := int(ceil(GRASS_RADIUS * 2.0 / GRASS_CHUNK))
	var start := -GRASS_RADIUS
	var total := 0
	for cz in steps:
		for cx in steps:
			var x0 := start + cx * GRASS_CHUNK
			var z0 := start + cz * GRASS_CHUNK
			var center := Vector2(x0 + GRASS_CHUNK * 0.5, z0 + GRASS_CHUNK * 0.5)
			if center.length() > GRASS_RADIUS + GRASS_CHUNK * 0.7:
				continue
			var xf: Array = []
			var colors: Array = []
			var count := int(GRASS_CHUNK * GRASS_CHUNK * GRASS_DENSITY)
			for i in count:
				var x := x0 + _rng.randf() * GRASS_CHUNK
				var z := z0 + _rng.randf() * GRASS_CHUNK
				if Vector2(x, z).length() > GRASS_RADIUS or not terrain.grass_ok(x, z):
					continue
				var dens := terrain.grass_density(x, z)
				if _rng.randf() > dens:
					continue
				var s := _rng.randf_range(0.55, 1.0) * lerpf(0.7, 1.15, dens)
				var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.8, 1.3), s))
				xf.append(Transform3D(basis, Vector3(x - center.x, terrain.height(x, z) - 0.02, z - center.y)))
				var v := _rng.randf_range(0.82, 1.15)
				colors.append(Color(v, v * _rng.randf_range(0.95, 1.05), v * 0.95))
			if xf.is_empty():
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = blade
			mm.instance_count = xf.size()
			for i in xf.size():
				mm.set_instance_transform(i, xf[i])
				mm.set_instance_color(i, colors[i])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = mat
			mmi.position = Vector3(center.x, 0.0, center.y)
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_end = 48.0
			mmi.visibility_range_end_margin = 6.0
			holder.add_child(mmi)
			total += xf.size()
	Trace.line("arena grass %d" % total)


func _blade_mesh() -> ArrayMesh:
	var w := 0.055
	var h := 0.42
	var verts := PackedVector3Array([Vector3(-w * 0.5, 0, 0), Vector3(w * 0.5, 0, 0), Vector3(-w * 0.32, h * 0.5, 0.01),
		Vector3(w * 0.32, h * 0.5, 0.01), Vector3(0, h, 0.03)])
	var uvs := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(0, 0.5), Vector2(1, 0.5), Vector2(0.5, 1)])
	var norms := PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	var idx := PackedInt32Array([0, 2, 1, 1, 2, 3, 2, 4, 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.custom_aabb = AABB(Vector3(-0.5, -0.1, -0.5), Vector3(1.0, 1.2, 1.0))
	return m


# ---------------------------------------------------------------- деревья, камни, уступы, ориентир

func _build_trees() -> void:
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.36, 0.25, 0.16)
	trunk_mat.roughness = 0.9
	var leaf_mats: Array = []
	for c in [Color(0.24, 0.45, 0.16), Color(0.32, 0.52, 0.18), Color(0.20, 0.38, 0.15)]:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.85
		m.rim_enabled = true
		m.rim = 0.35
		m.rim_tint = 0.6
		m.backlight_enabled = true
		m.backlight = Color(0.2, 0.3, 0.08)
		leaf_mats.append(m)
	var holder := Node3D.new()
	holder.name = "Trees"
	add_child(holder)
	var placed := 0
	var tries := 0
	while placed < 46 and tries < 600:
		tries += 1
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(24.0, 70.0)
		var x := cos(a) * r
		var z := sin(a) * r
		if terrain.height(x, z) < TerrainGen.WATER_Y + 0.6 or terrain.normal(x, z).y < 0.82 or TerrainGen.yard_distance(x, z) < 2.0:
			continue
		holder.add_child(_tree(Vector3(x, terrain.height(x, z), z), trunk_mat, leaf_mats[placed % leaf_mats.size()]))
		placed += 1


func _tree(pos: Vector3, trunk_mat: Material, leaf_mat: Material) -> Node3D:
	var t := StaticBody3D.new()
	t.collision_layer = Player.LAYER_WORLD
	t.position = pos
	var h := _rng.randf_range(3.0, 5.0)
	var trunk := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.16
	cyl.bottom_radius = 0.3
	cyl.height = h
	cyl.radial_segments = 8
	trunk.mesh = cyl
	trunk.material_override = trunk_mat
	trunk.position.y = h * 0.5
	t.add_child(trunk)
	for i in 4:
		var blob := MeshInstance3D.new()
		var sp := SphereMesh.new()
		var r := _rng.randf_range(1.1, 1.8) * (1.0 if i == 0 else 0.75)
		sp.radius = r
		sp.height = r * 1.6
		sp.radial_segments = 12
		sp.rings = 6
		blob.mesh = sp
		blob.material_override = leaf_mat
		blob.position = Vector3(_rng.randf_range(-0.6, 0.6), h + _rng.randf_range(-0.3, 0.8), _rng.randf_range(-0.6, 0.6)) if i > 0 else Vector3(0, h + 0.3, 0)
		t.add_child(blob)
	var col := CollisionShape3D.new()
	var cs := CylinderShape3D.new()
	cs.radius = 0.32
	cs.height = h
	col.shape = cs
	col.position.y = h * 0.5
	t.add_child(col)
	return t


func _stone_mat(c: Color = Color(0.56, 0.55, 0.52)) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.albedo_texture = _noise_tex(0.06, 256, false)
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.35, 0.35, 0.35)
	m.roughness = 0.92
	return m


func _build_rocks() -> void:
	var mat := _stone_mat(Color(0.62, 0.6, 0.57))
	for i in 18:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(14.0, 60.0)
		var x := cos(a) * r
		var z := sin(a) * r
		var s := _rng.randf_range(0.5, 2.2)
		var tilt := Vector3(_rng.randf() * 0.5, _rng.randf() * TAU, _rng.randf() * 0.5)
		if TerrainGen.yard_distance(x, z) < s + 0.5:
			continue
		var rock := StaticBody3D.new()
		rock.collision_layer = Player.LAYER_WORLD
		var mi := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = s
		sp.height = s * 1.3
		sp.radial_segments = 7
		sp.rings = 4
		mi.mesh = sp
		mi.material_override = mat
		rock.add_child(mi)
		var col := CollisionShape3D.new()
		var sh := SphereShape3D.new()
		sh.radius = s * 0.8
		col.shape = sh
		rock.add_child(col)
		rock.position = Vector3(x, terrain.height(x, z) + s * 0.25, z)
		rock.rotation = tilt
		add_child(rock)


## Уступы: ступень 0,5 м, площадки 1,2 м с пропастью 2,6 м между ними (проверка автопрыжка),
## пандус 20° с земли на площадку 2,5 м (подход слева, разбег к пропасти свободен).
func _build_traversal() -> void:
	var mat := _stone_mat()
	var holder := Node3D.new()
	holder.name = "Traversal"
	add_child(holder)
	var gy := terrain.height(12.0, 0.0)
	holder.add_child(_block(Vector3(10.0, gy, 2.0), Vector3(3.0, 0.5, 3.0), mat))
	holder.add_child(_block(Vector3(14.0, gy, -2.0), Vector3(4.0, 1.2, 6.0), mat))
	holder.add_child(_block(Vector3(20.6, gy, -2.0), Vector3(4.0, 1.2, 6.0), mat))
	holder.add_child(_block(Vector3(16.0, gy, -12.0), Vector3(6.0, 2.5, 6.0), mat))
	var ang := asin(2.45 / 7.2)
	var ramp := _block(Vector3.ZERO, Vector3(7.2, 0.4, 3.0), mat)
	ramp.position = Vector3(13.0 - 3.6 * cos(ang), gy + 1.2, -12.0)
	ramp.rotation.z = ang
	holder.add_child(ramp)


func _block(base: Vector3, size: Vector3, mat: Material) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = Player.LAYER_WORLD
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	b.add_child(mi)
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	col.shape = bs
	b.add_child(col)
	b.position = base + Vector3(0.0, size.y * 0.5 - 0.05, 0.0)
	return b


## Ориентир: каменная башня-руина на холме, видна отовсюду.
func _build_landmark() -> void:
	var mat := _stone_mat(Color(0.7, 0.66, 0.6))
	var base := Vector3(TerrainGen.HILL.x, terrain.height(TerrainGen.HILL.x, TerrainGen.HILL.y), TerrainGen.HILL.y)
	var tower := MeshInstance3D.new()
	tower.name = "Landmark"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.7
	cyl.bottom_radius = 2.4
	cyl.height = 16.0
	cyl.radial_segments = 10
	tower.mesh = cyl
	tower.material_override = mat
	tower.position = base + Vector3(0, 7.5, 0)
	add_child(tower)
	var cap := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.2
	cm.bottom_radius = 2.4
	cm.height = 3.5
	cm.radial_segments = 10
	cap.mesh = cm
	var roof := StandardMaterial3D.new()
	roof.albedo_color = Color(0.55, 0.2, 0.16)
	roof.roughness = 0.8
	cap.material_override = roof
	cap.position = base + Vector3(0, 17.2, 0)
	add_child(cap)


# ---------------------------------------------------------------- манекены и герой

const DUMMIES := [
	["Гоблин", "res://assets/kaykit/skeletons/characters/Skeleton_Minion.glb", 1.5, Vector3(4.0, 0, -4.0)],
	["Скелет", "res://assets/kaykit/skeletons/characters/Skeleton_Warrior.glb", 1.75, Vector3(-5.0, 0, -5.0)],
	["Огр", "res://assets/kaykit/adventurers/characters/Barbarian.glb", 2.6, Vector3(1.0, 0, -12.0)],
	["Рыцарь", "res://assets/kaykit/adventurers/characters/Mage.glb", 1.8, Vector3(-10.0, 0, 3.0)],
]


func _build_dummies() -> void:
	for d in DUMMIES:
		var dummy := TrainingDummy.new()
		var p: Vector3 = d[3]
		dummy.position = Vector3(p.x, terrain.height(p.x, p.z), p.z)
		add_child(dummy)
		dummy.setup(str(d[1]), float(d[2]), str(d[0]))
		dummy.look_at(Vector3(SPAWN.x, dummy.position.y, SPAWN.z), Vector3.UP)


## Лагерь врагов на западе: два гоблина-рубаки и скелет-лучник. Спят, пока герой не подойдёт.
const CAMP := [
	["swordsman", "Рубака", Vector3(-22.0, 0, 8.0)],
	["swordsman", "Рубака-2", Vector3(-25.0, 0, 12.0)],
	["archer", "Лучник", Vector3(-30.0, 0, 2.0)],
]


func spawn_enemies() -> void:
	for e in enemies:
		if is_instance_valid(e):
			e.queue_free()
	enemies.clear()
	tokens.clear()
	for c in CAMP:
		var p: Vector3 = c[2]
		spawn_enemy(str(c[0]), str(c[1]), Vector3(p.x, terrain.height(p.x, p.z) + 0.1, p.z))


func spawn_enemy(kind: String, title: String, pos: Vector3) -> Enemy:
	var e := Enemy.new()
	e.position = pos
	add_child(e)
	e.setup(kind, combat.get("enemies", {}), tokens, title)
	e.facing_yaw = PlayerRules.yaw_of(Vector3(SPAWN.x, 0, SPAWN.z) - Vector3(pos.x, 0, pos.z))
	e.died.connect(_on_enemy_died)
	enemies.append(e)
	return e


func enemy_named(title: String) -> Enemy:
	for e in enemies:
		if is_instance_valid(e) and str(e.name) == title:
			return e
	return null


func _on_enemy_died(_e: Enemy) -> void:
	for e in enemies:
		if is_instance_valid(e) and not e.is_dead():
			return
	# все повержены — победа над лагерем, через 6 с новая волна (для отработки)
	Trace.line("arena camp cleared")
	if hud != null:
		hud.banner("Лагерь разбит!", 3.0)
	Audio.play("win", -4.0)
	get_tree().create_timer(6.0, false).timeout.connect(func():
		if is_inside_tree():
			spawn_enemies())


func _on_player_died() -> void:
	await get_tree().create_timer(float(combat.get("player", {}).get("respawn_sec", 2.5)), false).timeout
	if not is_inside_tree():
		return
	Fx.reset()
	player.respawn(Vector3(SPAWN.x, terrain.height(SPAWN.x, SPAWN.z) + 0.1, SPAWN.z), 0.0)


func _build_player() -> void:
	player = Player.new()
	player.name = "Hero"
	player.position = Vector3(SPAWN.x, terrain.height(SPAWN.x, SPAWN.z) + 0.05, SPAWN.z)
	add_child(player)
	camera_rig = CameraRig.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	camera_rig.setup(player)
	player.died.connect(_on_player_died)
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	hud = PlayHud.new()
	layer.add_child(hud)
	hud.setup(player)

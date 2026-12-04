class_name CombatLab
extends Level
## Боевая арена этапа 7 (COMBAT_AND_AI.md §8, сцена scenes/test/combat_lab.tscn, данные data/combat_lab.json).
## Проверить всё вместе: живая камера, меч и щит, прыжок и удар с прыжка, рывок по холмам и мосту, все виды врагов,
## мини-босс и босс, рикошет кинжалов, распад и взрывы. Север — −Z. Старт на юге в зоне безопасности.
## Враги не стоят с начала: группы появляются на тактических точках (encounters) — по расстоянию и видимости,
## по кругу-триггеру или по входу в зону (SpawnRules). В зонах безопасности (старт, ворота арены) врагов нет.
## Всё строится кодом из своих сеток (MeshKit, NatureKit, BridgeKit); подмены — art/custom/<id>.glb.
## Точки старта (--spawn=…): "" — юг, bridge, ruins, headsman, boss.

const DATA := "res://data/combat_lab.json"
const SPAWNS := {"bridge": [0.0, 16.0, 0.0], "ruins": [0.0, -10.0, 0.0], "headsman": [8.0, -16.0, -60.0], "boss": [0.0, -38.0, 0.0]}
const COMMANDS := ["lab_spawn_off", "lab_spawn_on", "lab_wake_all", "lab_boss_phase2", "lab_slowmo"]

var data := {}
var terrain: OverworldTerrain
var safe_zones: Array = []          # {c: Vector2, r, kind} — враги здесь не появляются
var encounters: Array = []          # {cfg, state: dormant|active|cleared, members: [Enemy]}
var spawn_on := true
var boss: Boss
var headsman: Boss
var altar_top := Vector3.ZERO
var spawned := 0
var spawned_in_safe := 0            # проверка: должно остаться 0
var _panel: Label
var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()
var _stone_mat: StandardMaterial3D


func build_level(spawn: String = "") -> Level:
	name = "CombatLab"
	id = "combat_lab"
	Game.reset(true)                 # тренировка: всё открыто, всё с начала
	data = Content.load_json(DATA)
	init_combat()
	_rng.seed = int(data.get("seed", 77))
	_noise.seed = int(data.get("seed", 77))
	_noise.frequency = 0.045
	for z in data.get("safe_zones", []):
		safe_zones.append({"c": Vector2(float(z["c"][0]), float(z["c"][1])), "r": float(z["r"]), "kind": str(z.get("kind", "safe"))})
	_stone_mat = MeshKit.material()
	_build_environment()
	_build_terrain()
	_build_bridge()
	_build_props()
	_build_covers()
	_build_ruins()
	_build_arena()
	_build_nature()
	_build_dummies()
	var sp: Array = data.get("spawn", [0.0, 50.0])
	var at := Vector3(float(sp[0]), 0.0, float(sp[1]))
	var yaw := deg_to_rad(float(data.get("spawn_yaw", 0.0)))
	if SPAWNS.has(spawn):
		var s: Array = SPAWNS[spawn]
		at = Vector3(float(s[0]), 0.0, float(s[1]))
		yaw = deg_to_rad(float(s[2]))
	at.y = ground_y(at.x, at.z) + 0.1
	add_player(at, yaw)
	_build_panel()
	_init_encounters()
	Fx.prewarm(self)
	Audio.set_zone("outdoor")
	Audio.music("calm")
	return self


func ground_y(x: float, z: float) -> float:
	return terrain.height(x, z) if terrain != null else 0.0


func wants_sdfgi() -> bool:
	return false


# ---------------------------------------------------------------- небо и свет

func _build_environment() -> void:
	var e := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.3, 0.46, 0.74)
	sky_mat.sky_horizon_color = Color(0.78, 0.74, 0.7)
	sky_mat.ground_horizon_color = Color(0.7, 0.66, 0.62)
	sky_mat.ground_bottom_color = Color(0.3, 0.28, 0.25)
	sky_mat.sun_angle_max = 20.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.8
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.glow_enabled = true
	e.glow_intensity = 0.6
	e.glow_bloom = 0.08
	e.fog_enabled = true
	e.fog_light_color = Color(0.76, 0.72, 0.68)
	e.fog_density = 0.0016
	e.fog_aerial_perspective = 0.4
	e.volumetric_fog_density = 0.0025
	e.volumetric_fog_albedo = Color(1.0, 0.95, 0.9)
	e.volumetric_fog_anisotropy = 0.6
	e.volumetric_fog_length = 60.0
	e.adjustment_enabled = true
	use_environment(e)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-32.0, 150.0, 0.0)       # вечернее солнце с севера-запада: силуэты читаются контровым светом
	sun.light_color = Color(1.0, 0.86, 0.7)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	sun.light_volumetric_fog_energy = 1.2
	add_child(sun)
	apply_prefs()


# ---------------------------------------------------------------- рельеф

func _build_terrain() -> void:
	var size := float(data.get("size", 130.0))
	terrain = OverworldTerrain.new(size, float(data.get("cell", 1.0)), int(data.get("seed", 77)))
	terrain.water_y = -100.0
	terrain.snow_line = 999.0
	var base := float(data.get("base_y", 2.0))
	var rv: Dictionary = data.get("ravine", {})
	var rz := float(rv.get("z", 2.0))
	var rw := float(rv.get("width", 9.0)) * 0.5
	var rd := float(rv.get("depth", 6.0))
	var wall := float(rv.get("wall", 3.0))
	var path: Array = data.get("path", [])
	for iz in terrain.n:
		for ix in terrain.n:
			var x := terrain.wx(ix)
			var z := terrain.wx(iz)
			var i := terrain.idx(ix, iz)
			var y := base + _noise.get_noise_2d(x, z) * 0.45
			for hl in data.get("hills", []):
				var c := Vector2(float(hl["c"][0]), float(hl["c"][1]))
				var d := Vector2(x, z).distance_to(c) / float(hl["r"])
				y += float(hl["h"]) * exp(-d * d * 2.2)
			# овраг поперёк карты; к краям мелеет — обойти можно далеко сбоку
			var dz := absf(z - rz)
			var taper := 1.0 - smoothstep(34.0, 46.0, absf(x))
			if dz < rw + wall:
				var k := 1.0 if dz < rw else 1.0 - smoothstep(0.0, 1.0, (dz - rw) / wall)
				y -= rd * k * taper
				if k * taper > 0.25:
					terrain.gorge[i] = 1
			terrain.h[i] = y
			terrain.road[i] = 1.0 - smoothstep(1.3, 2.6, _path_dist(Vector2(x, z), path))
	var ar: Dictionary = data.get("arena", {})
	var ac := Vector2(float(ar["c"][0]), float(ar["c"][1]))
	terrain.flatten_circle(ac, float(ar.get("r", 14.0)) + 1.0, 4.0, base)
	var sp: Array = data.get("spawn", [0.0, 50.0])
	terrain.flatten_circle(Vector2(float(sp[0]), float(sp[1])), 8.0, 4.0, base)
	terrain.flatten_circle(Vector2(0.0, 36.0), 9.0, 4.0, base)          # учебный двор
	var hr: Dictionary = data.get("headsman_ring", {})
	if not hr.is_empty():
		terrain.flatten_circle(Vector2(float(hr["c"][0]), float(hr["c"][1])), float(hr["r"]), 3.0, base + 0.3)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://art/shaders/terrain.gdshader")
	mat.set_shader_parameter("detail", _noise_tex(0.04, 512))
	var body := StaticBody3D.new()
	body.name = "Рельеф"
	body.collision_layer = Player.LAYER_WORLD
	body.collision_mask = 0
	add_child(body)
	var cells := int(data.get("chunk", 40))
	var iz0 := 0
	while iz0 < terrain.n - 1:
		var ix0 := 0
		while ix0 < terrain.n - 1:
			var m := terrain.chunk_mesh(ix0, iz0, cells)
			var mi := MeshInstance3D.new()
			mi.name = "Кусок_%d_%d" % [ix0 / cells, iz0 / cells]
			mi.mesh = m
			mi.material_override = mat
			body.add_child(mi)
			var cs := CollisionShape3D.new()
			cs.shape = OverworldTerrain.chunk_shape(m)
			body.add_child(cs)
			ix0 += cells
		iz0 += cells


static func _path_dist(p: Vector2, path: Array) -> float:
	var best := INF
	for k in path.size() - 1:
		var a := Vector2(float(path[k][0]), float(path[k][1]))
		var b := Vector2(float(path[k + 1][0]), float(path[k + 1][1]))
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)))
	return best


func _noise_tex(freq: float, size: int) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.frequency = freq
	n.fractal_octaves = 3
	var t := NoiseTexture2D.new()
	t.width = size
	t.height = size
	t.seamless = true
	t.noise = n
	return t


func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, ground_y(x, z), z)


# ---------------------------------------------------------------- мост через овраг

func _build_bridge() -> void:
	var b: Dictionary = data.get("bridge", {})
	if b.is_empty():
		return
	var a := _ground(float(b["a"][0]), float(b["a"][1]))
	var c := _ground(float(b["b"][0]), float(b["b"][1]))
	var cfg: Dictionary = Content.load_json("res://data/overworld.json").get("bridges", {})
	var body := BridgeKit.build({"a": a, "b": c, "kind": str(b.get("kind", "stone")), "span": Vector2(a.x - c.x, a.z - c.z).length(),
		"width": float(b.get("width", 4.2)), "road": "арена"}, terrain, cfg)
	add_child(body)


# ---------------------------------------------------------------- бочки, ящики, кувшины, телеги

func _build_props() -> void:
	var keg_cfg: Dictionary = data.get("keg", {})
	var n := 0
	for p in data.get("props", []):
		n += 1
		var at := _ground(float(p["at"][0]), float(p["at"][1]))
		match str(p["type"]):
			"keg":
				var k := PowderKeg.new()
				k.name = "Бочка-%d" % n
				add_child(k)
				k.setup(keg_cfg)
				k.global_position = at
				k.rotation.y = _rng.randf() * TAU
			"crate", "jug":
				var s := ShatterProp.new()
				s.name = ("Ящик-%d" if str(p["type"]) == "crate" else "Кувшин-%d") % n
				add_child(s)
				s.setup(str(p["type"]), str(p.get("drop", "")))
				s.global_position = at + (Vector3.UP * 0.9 if bool(p.get("stack", false)) else Vector3.ZERO)
				s.rotation.y = _rng.randf_range(-0.4, 0.4)
			"cart":
				_cart(at, deg_to_rad(float(p.get("yaw", 0.0))), n)


## Телега у дороги: своя модель (LabCart) или art/custom/cart.glb. Не «hurtable» — меч её не задевает.
func _cart(at: Vector3, yaw: float, n: int) -> void:
	var body := StaticBody3D.new()
	body.name = "Телега-%d" % n
	body.collision_layer = Player.LAYER_WORLD
	body.collision_mask = 0
	add_child(body)
	body.global_position = at
	body.rotation.y = yaw
	var custom := ModelOverrides.instance("cart")
	if custom != null:
		custom.rotation.y = PI
		body.add_child(custom)
	else:
		body.add_child(LabCart._build_view())
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.5, 1.3, 2.6)
	cs.shape = bs
	cs.position.y = 0.75
	body.add_child(cs)


# ---------------------------------------------------------------- укрытия стрелков

## Валун-укрытие и точка cover_point за ним (от тропы). Арбалетчик после выстрела перебегает к такой точке.
func _build_covers() -> void:
	var i := 0
	for c in data.get("covers", []):
		i += 1
		var p := Vector2(float(c[0]), float(c[1]))
		var toward := Vector2(0.0, p.y) - p
		toward = toward.normalized() if toward.length() > 0.1 else Vector2(0, 1)
		var rock_at := p + toward * 1.4
		var body := StaticBody3D.new()
		body.name = "Укрытие-%d" % i
		body.collision_layer = Player.LAYER_WORLD
		body.collision_mask = 0
		add_child(body)
		body.global_position = _ground(rock_at.x, rock_at.y) - Vector3.UP * 0.15
		var mi := MeshInstance3D.new()
		mi.mesh = NatureKit.rock_mesh()
		mi.material_override = _stone_mat
		mi.scale = Vector3(1.4, 1.5, 1.2)
		mi.rotation.y = _rng.randf() * TAU
		body.add_child(mi)
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 1.1
		cyl.height = 1.6
		cs.shape = cyl
		cs.position.y = 0.8
		body.add_child(cs)
		var mk := Marker3D.new()
		mk.name = "Точка укрытия-%d" % i
		mk.add_to_group("cover_point")
		add_child(mk)
		mk.global_position = _ground(p.x, p.y)


# ---------------------------------------------------------------- руины: стены для рикошета

func _build_ruins() -> void:
	var i := 0
	for r in data.get("ruins", []):
		i += 1
		var at := _ground(float(r["at"][0]), float(r["at"][1]))
		_wall("Руина-%d" % i, at - Vector3.UP * 0.3, deg_to_rad(float(r.get("yaw", 0.0))), float(r.get("len", 5.0)), float(r.get("h", 3.0)) + 0.3, 0.8, true)


## Каменная стена из рядов блоков разной длины и тона (кладка со смещением швов), верх неровный (руина).
## Столкновение — один ящик; кинжал отскакивает от неё (StaticBody3D).
func _wall(nm: String, at: Vector3, yaw: float, length: float, h: float, thick: float, broken: bool) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = nm
	body.collision_layer = Player.LAYER_WORLD
	body.collision_mask = 0
	add_child(body)
	body.global_position = at
	body.rotation.y = yaw
	var k := MeshKit.new()
	var row_h := 0.42
	var rows := int(ceil(h / row_h))
	var tops: Array = []
	for c in int(ceil(length / 0.7)) + 1:
		tops.append(h - (_rng.randf_range(0.0, 1.2) if broken else 0.0))
	for row in rows:
		var x := -length * 0.5 - (0.35 if row % 2 == 1 else 0.0)
		while x < length * 0.5:
			var bl := _rng.randf_range(0.55, 0.95)
			var x0 := maxf(x, -length * 0.5)
			var x1 := minf(x + bl, length * 0.5)
			var y0 := row * row_h
			var col_i := clampi(int((x0 + length * 0.5) / 0.7), 0, tops.size() - 1)
			if y0 < float(tops[col_i]) and x1 - x0 > 0.08:
				var t := _rng.randf()
				var col := Color(0.5, 0.48, 0.44).lerp(Color(0.38, 0.37, 0.35), t)
				k.cube(Vector3((x0 + x1) * 0.5, y0 + row_h * 0.5, _rng.randf_range(-0.03, 0.03)),
					Vector3(x1 - x0 - 0.03, row_h - 0.03, thick - _rng.randf_range(0.0, 0.06)), col, col.lightened(0.08))
			x += bl
	var mi := k.instance(nm)
	mi.material_override = _stone_mat
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(length, h, thick)
	cs.shape = bs
	cs.position.y = h * 0.5
	body.add_child(cs)
	return body


# ---------------------------------------------------------------- арена босса

func _build_arena() -> void:
	var ar: Dictionary = data.get("arena", {})
	if ar.is_empty():
		return
	var c := Vector2(float(ar["c"][0]), float(ar["c"][1]))
	var pr := float(ar.get("pillar_r", 13.2))
	var count := int(ar.get("pillars", 14))
	var gate := Vector2(float(ar["gate"][0]), float(ar["gate"][1]))
	for i in count:
		var a := TAU * i / count
		var p := c + Vector2(sin(a), cos(a)) * pr
		if p.distance_to(gate) < 3.5:
			continue                                       # проход у ворот
		var broken := i % 4 == 1
		_pillar("Колонна-%d" % i, _ground(p.x, p.y), 2.0 if broken else 4.2, i % 3 == 0)
	# ворота: две высокие колонны и жаровни
	for sx in [-2.6, 2.6]:
		_pillar("Ворота", _ground(gate.x + sx, gate.y), 5.0, true)
		_brazier(_ground(gate.x + sx * 1.35, gate.y - 1.2))
	# алтарь: невысокий помост с кругом рун
	var al := Vector2(float(ar["altar"][0]), float(ar["altar"][1]))
	var ar_r := float(ar.get("altar_r", 2.2))
	var base := _ground(al.x, al.y)
	var dais := StaticBody3D.new()
	dais.name = "Алтарь"
	dais.collision_layer = Player.LAYER_WORLD
	dais.collision_mask = 0
	add_child(dais)
	dais.global_position = base
	var ov := ModelOverrides.instance("blood_altar")
	if ov != null:
		dais.add_child(ov)
	else:
		var k := MeshKit.new()
		k.cylinder(Transform3D(Basis(), Vector3(0, -0.4, 0)), ar_r + 0.35, ar_r + 0.2, 0.5, 20, Color(0.33, 0.3, 0.29))
		k.cylinder(Transform3D(Basis(), Vector3(0, 0.1, 0)), ar_r, ar_r - 0.1, 0.2, 20, Color(0.4, 0.37, 0.35))
		for i in 6:                                        # клыки-менгиры по краю
			var a := TAU * i / 6.0 + 0.3
			k.cone(Transform3D(Basis(Vector3.UP, a), Vector3(cos(a) * (ar_r - 0.2), 0.3, sin(a) * (ar_r - 0.2))), 0.22, 1.1, 5, Color(0.3, 0.27, 0.27))
		var mi := k.instance("Помост")
		mi.material_override = _stone_mat
		dais.add_child(mi)
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = ar_r
	cyl.height = 0.6
	cs.shape = cyl
	cs.position.y = 0.0
	dais.add_child(cs)
	altar_top = base + Vector3.UP * 0.32
	_rune_ring(altar_top + Vector3.UP * 0.02, ar_r * 0.8, Color(0.9, 0.1, 0.15))
	lamp(altar_top + Vector3.UP * 1.0, Color(1.0, 0.25, 0.25), 1.6, 8.0)
	# камни отскока за алтарём: гладкие плиты под углом, с белой полосой рун — читается «бросай сюда»
	var si := 0
	for st in ar.get("stones", []):
		si += 1
		var nrm := Vector2(float(st["normal"][0]), float(st["normal"][1])).normalized()
		_ricochet_stone("Камень отскока-%d" % si, _ground(float(st["at"][0]), float(st["at"][1])) - Vector3.UP * 0.3,
			nrm, float(st.get("w", 2.6)), float(st.get("h", 3.0)) + 0.3)


func _pillar(nm: String, at: Vector3, h: float, capital: bool) -> void:
	var body := StaticBody3D.new()
	body.name = nm
	body.collision_layer = Player.LAYER_WORLD
	body.collision_mask = 0
	add_child(body)
	body.global_position = at - Vector3.UP * 0.2
	var k := MeshKit.new()
	var stone := Color(0.46, 0.44, 0.41)
	k.cylinder(Transform3D(), 0.75, 0.7, 0.45, 8, stone.darkened(0.15))              # база
	var segs := int(ceil((h - 0.45) / 0.9))
	for s in segs:                                                                   # барабаны колонны
		var y := 0.45 + s * 0.9
		var hh := minf(0.88, h - y)
		k.cylinder(Transform3D(Basis(Vector3.UP, s * 0.4), Vector3(0, y, 0)), 0.52, 0.5, hh, 8, stone.lerp(Color(0.36, 0.35, 0.33), _rng.randf()))
	if capital:
		k.cylinder(Transform3D(Basis(), Vector3(0, h, 0)), 0.55, 0.78, 0.35, 8, stone.lightened(0.05))
	var mi := k.instance(nm)
	mi.material_override = _stone_mat
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.6
	cyl.height = h
	cs.shape = cyl
	cs.position.y = h * 0.5
	body.add_child(cs)


func _brazier(at: Vector3) -> void:
	var k := MeshKit.new()
	var iron := Color(0.2, 0.19, 0.18)
	for i in 3:
		var a := TAU * i / 3.0
		k.cylinder(Transform3D(Basis(Vector3(cos(a), 0, sin(a)).cross(Vector3.UP).normalized(), 0.18), Vector3(cos(a) * 0.25, 0, sin(a) * 0.25)), 0.03, 0.03, 1.0, 5, iron)
	k.cylinder(Transform3D(Basis(), Vector3(0, 0.95, 0)), 0.22, 0.42, 0.25, 10, iron)
	var mi := k.instance("Жаровня")
	mi.material_override = _stone_mat
	add_child(mi)
	mi.global_position = at
	var fire := Fx.fire_trail()
	fire.amount = 40
	fire.lifetime = 0.7
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fire.emission_sphere_radius = 0.22
	fire.direction = Vector3.UP
	fire.gravity = Vector3(0, 2.5, 0)
	add_child(fire)
	fire.global_position = at + Vector3.UP * 1.25
	lamp(at + Vector3.UP * 1.6, Color(1.0, 0.62, 0.3), 2.2, 9.0)


func _rune_ring(at: Vector3, r: float, col: Color) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Руны алтаря"
	var tm := TorusMesh.new()
	tm.inner_radius = 0.92
	tm.outer_radius = 1.0
	tm.rings = 48
	tm.ring_segments = 4
	mi.mesh = tm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(col, 0.7)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = at
	mi.scale = Vector3(r, 0.1, r)


## Камень отскока: плита, повёрнутая лицом по нормали nrm (xz), с поясом светлых рун на лице.
func _ricochet_stone(nm: String, at: Vector3, nrm: Vector2, w: float, h: float) -> void:
	var body := StaticBody3D.new()
	body.name = nm
	body.collision_layer = Player.LAYER_WORLD
	body.collision_mask = 0
	body.add_to_group("ricochet_stone")
	add_child(body)
	body.global_position = at
	body.rotation.y = atan2(nrm.x, nrm.y)              # локальная +Z смотрит по нормали
	var t := 0.5
	var ov := ModelOverrides.instance("ricochet_stone")
	if ov != null:
		body.add_child(ov)
	else:
		var k := MeshKit.new()
		var stone := Color(0.52, 0.5, 0.47)
		k.box(Transform3D(Basis(), Vector3(0, h * 0.5, 0)), Vector3(w, h, t), stone, stone.lightened(0.1))
		k.box(Transform3D(Basis(), Vector3(0, 0.2, 0)), Vector3(w + 0.4, 0.4, t + 0.35), stone.darkened(0.2))     # подошва
		k.box(Transform3D(Basis(Vector3.FORWARD, 0.06), Vector3(0, h + 0.12, 0)), Vector3(w * 0.9, 0.25, t * 0.9), stone.darkened(0.1))   # навершие
		var mi := k.instance(nm)
		mi.material_override = _stone_mat
		body.add_child(mi)
		var glow := MeshKit.new()
		for i in 5:                                    # руны — короткие черты на лице плиты
			var x := -w * 0.36 + i * w * 0.18
			glow.quad(Vector3(x - 0.05, h * 0.42, t * 0.5 + 0.01), Vector3(x + 0.05, h * 0.42, t * 0.5 + 0.01),
				Vector3(x + 0.05, h * 0.72, t * 0.5 + 0.01), Vector3(x - 0.05, h * 0.72, t * 0.5 + 0.01), Color.WHITE)
		glow.quad(Vector3(-w * 0.42, h * 0.38, t * 0.5 + 0.01), Vector3(w * 0.42, h * 0.38, t * 0.5 + 0.01),
			Vector3(w * 0.42, h * 0.4, t * 0.5 + 0.01), Vector3(-w * 0.42, h * 0.4, t * 0.5 + 0.01), Color.WHITE)
		var gm := glow.instance("Руны")
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.85, 0.95, 1.0)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		gm.material_override = mat
		gm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(gm)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(w, h, t)
	cs.shape = bs
	cs.position.y = h * 0.5
	body.add_child(cs)


# ---------------------------------------------------------------- деревья, камни, манекены

func _build_nature() -> void:
	for tr in data.get("trees", []):
		var at := _ground(float(tr[0]), float(tr[1])) - Vector3.UP * 0.2
		var body := StaticBody3D.new()
		body.name = "Дерево"
		body.collision_layer = Player.LAYER_WORLD
		body.collision_mask = 0
		add_child(body)
		body.global_position = at
		var mi := MeshInstance3D.new()
		mi.mesh = NatureKit.tree_mesh(str(tr[2]))
		mi.material_override = _stone_mat
		var s := _rng.randf_range(0.9, 1.2)
		mi.scale = Vector3.ONE * s
		mi.rotation.y = _rng.randf() * TAU
		body.add_child(mi)
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.4 * s
		cyl.height = 4.0
		cs.shape = cyl
		cs.position.y = 2.0
		body.add_child(cs)
	for rk in data.get("rocks", []):
		var at := _ground(float(rk[0]), float(rk[1])) - Vector3.UP * 0.2
		var body := StaticBody3D.new()
		body.name = "Камень"
		body.collision_layer = Player.LAYER_WORLD
		body.collision_mask = 0
		add_child(body)
		body.global_position = at
		var mi := MeshInstance3D.new()
		mi.mesh = NatureKit.rock_mesh()
		mi.material_override = _stone_mat
		var s := float(rk[2])
		mi.scale = Vector3(s, s * 0.9, s)
		mi.rotation.y = _rng.randf() * TAU
		body.add_child(mi)
		var cs := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 0.85 * s
		cs.shape = sph
		cs.position.y = 0.3 * s
		body.add_child(cs)


func _build_dummies() -> void:
	var i := 0
	for d in data.get("dummies", []):
		i += 1
		var dummy := TrainingDummy.new()
		dummy.position = _ground(float(d[0]), float(d[1]))
		add_child(dummy)
		dummy.setup("res://assets/kaykit/skeletons/characters/Skeleton_Warrior.glb", 1.75, "Манекен-%d" % i)
		dummy.rotation.y = PI


# ---------------------------------------------------------------- враги на тактических точках

func _init_encounters() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--lab-spawn=off":
			spawn_on = false
	for e in data.get("encounters", []):
		encounters.append({"cfg": e, "state": "dormant", "members": []})


func _physics_process(_dt: float) -> void:
	_commands()
	if player == null or not spawn_on:
		return
	var hp := Vector2(player.global_position.x, player.global_position.z)
	var sc: Dictionary = data.get("spawn_cfg", {})
	for enc in encounters:
		match str(enc["state"]):
			"dormant":
				if _should_wake(enc, hp, sc):
					_wake(enc)
			"active":
				var alive := 0
				for m in enc["members"]:
					if is_instance_valid(m) and not (m as Enemy).is_dead():
						alive += 1
				if alive == 0:
					enc["state"] = "cleared"
					Trace.line("lab encounter cleared %s" % str(enc["cfg"]["id"]))


## Проснуться ли группе: distance — подошёл и видит место (SpawnRules.should_wake); trigger — вошёл в круг;
## zone — вошёл в зону. Никогда — если герой ближе min_player_dist к точке (не появляться перед носом).
func _should_wake(enc: Dictionary, hp: Vector2, sc: Dictionary) -> bool:
	var cfg: Dictionary = enc["cfg"]
	var at := Vector2(float(cfg["at"][0]), float(cfg["at"][1]))
	var d := hp.distance_to(at)
	match str(cfg.get("wake", "distance")):
		"trigger":
			var tr := Vector2(float(cfg["trigger"][0]), float(cfg["trigger"][1]))
			return hp.distance_to(tr) < float(cfg.get("trigger_r", 5.0)) and d >= float(sc.get("min_player_dist", 7.0)) * 0.5
		"zone":
			var z: Dictionary = cfg["zone"]
			return hp.distance_to(Vector2(float(z["c"][0]), float(z["c"][1]))) < float(z["r"])
	var sight := Sight.clear(get_world_3d(), player.global_position + Vector3.UP * 1.6, _ground(at.x, at.y) + Vector3.UP * 1.5, [player])
	return SpawnRules.should_wake(d, sight, false, sc)


func _wake(enc: Dictionary) -> void:
	enc["state"] = "active"
	var cfg: Dictionary = enc["cfg"]
	var at := Vector2(float(cfg["at"][0]), float(cfg["at"][1]))
	var pad := float(data.get("spawn_cfg", {}).get("push_pad", 1.5))
	for m in cfg.get("members", []):
		var p := at + Vector2(float(m["off"][0]), float(m["off"][1]))
		p = SpawnRules.push_out(p, safe_zones, pad)
		if SpawnRules.in_zone(p, safe_zones) != "":
			spawned_in_safe += 1
		var pos := _ground(p.x, p.y) + Vector3.UP * 0.1
		if str(m["kind"]) == "vampire_lord":
			pos = altar_top + Vector3.UP * 0.05
		var to_hero := player.global_position - pos
		var e := spawn_enemy(str(m["kind"]), str(m.get("name", m["kind"])), pos, PlayerRules.yaw_of(to_hero))
		# по кругу-триггеру и зоне — засада, сразу в бой; по дистанции ближний бой ещё не заметил героя (можно обойти),
		# а стрелки — дозорные: точка проснулась, потому что герой у них на виду, и они бьют издалека
		e.alerted = str(cfg.get("wake", "distance")) != "distance" or e.ranged
		(enc["members"] as Array).append(e)
		spawned += 1
		_appear_fx(pos, e._height)
		if e is Boss:
			var b := e as Boss
			if str(m["kind"]) == "vampire_lord":
				boss = b
				b.cast_anchor = altar_top
			else:
				headsman = b
			b.wake()
			if hud != null:
				hud.show_boss(b, str(b.d.get("name", b.name)))
			b.died.connect(func(_x: Enemy) -> void:
				if hud != null:
					hud.show_boss(null, ""))
			if story != null and b.d.has("intro_line"):
				VoiceLines.say(self, str(b.d.get("name", b.name)), str(b.d["intro_line"]))
	Trace.line("lab encounter wake %s (%d)" % [str(cfg["id"]), (enc["members"] as Array).size()])
	if story != null:
		story.event({"on": "combat", "what": "encounter_" + str(cfg["id"])})


## Появление: столб пыли и тёмный дымок, глухой удар — враг выходит «из тени» на тактической точке.
func _appear_fx(pos: Vector3, h: float) -> void:
	var p := Fx._burst(self, pos + Vector3.UP * h * 0.5, 20, 0.9, 2.0, 0.7, Color(0.25, 0.22, 0.25, 0.8), Color(0.15, 0.12, 0.15, 0.0), 0.5, false)
	p.gravity = Vector3(0, 1.2, 0)
	Fx.dust_ring(self, pos + Vector3.UP * 0.05, 1.6)
	Audio.play_at("summon_small", pos, -4.0, 0.9)


# ---------------------------------------------------------------- панель, клавиши, команды сценариев

func _build_panel() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	_panel = Label.new()
	_panel.position = Vector2(16, 200)
	_panel.add_theme_font_size_override("font_size", 14)
	_panel.add_theme_color_override("font_outline_color", Color.BLACK)
	_panel.add_theme_constant_override("outline_size", 6)
	_panel.text = str(data.get("keys", ""))
	layer.add_child(_panel)


func _commands() -> void:
	for c in COMMANDS:
		if not Game.has_flag(c):
			continue
		Game.set_flag(c, false)
		match c:
			"lab_spawn_off":
				spawn_on = false
			"lab_spawn_on":
				spawn_on = true
			"lab_wake_all":
				for enc in encounters:
					if str(enc["state"]) == "dormant":
						_wake(enc)
			"lab_boss_phase2":
				_boss_phase2()
			"lab_slowmo":
				Engine.time_scale = 0.3 if Engine.time_scale > 0.5 else 1.0


func _boss_phase2() -> void:
	for enc in encounters:
		if str(enc["cfg"]["id"]) == "boss" and str(enc["state"]) == "dormant":
			_wake(enc)
	if boss != null and not boss.is_dead():
		boss.hp = int(boss.max_hp * 0.6)
		boss._check_phase()


func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	match (ev as InputEventKey).physical_keycode:
		KEY_F1:
			go_to("combat_lab", "")
		KEY_F2:
			_jump_to("bridge")
		KEY_F3:
			_jump_to("ruins")
		KEY_F4:
			_jump_to("headsman")
		KEY_F5:
			_jump_to("boss")
		KEY_F6:
			_boss_phase2()
			Game.toast.emit("Босс — во второй фазе")
		KEY_F7:
			spawn_on = not spawn_on
			Game.toast.emit("Враги " + ("появляются" if spawn_on else "не появляются"))
		KEY_F8:
			Engine.time_scale = 0.3 if Engine.time_scale > 0.5 else 1.0
			Game.toast.emit("Замедление" if Engine.time_scale < 1.0 else "Обычная скорость")


func _jump_to(where: String) -> void:
	var s: Array = SPAWNS[where]
	var at := _ground(float(s[0]), float(s[1])) + Vector3.UP * 0.1
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.facing_yaw = deg_to_rad(float(s[2]))
	player.reset_physics_interpolation()
	if camera_rig != null:
		camera_rig.yaw = player.facing_yaw
		camera_rig.snap()


func debug_level_state() -> Dictionary:
	var st := {"lab_spawned": spawned, "lab_spawned_in_safe": spawned_in_safe,
		"lab_kegs": get_tree().get_nodes_in_group("powder_keg").size(),
		"lab_scorch": get_tree().get_nodes_in_group("scorch").size(),
		"lab_death_fx": 0, "lab_shards": 0, "lab_daggers": get_tree().get_nodes_in_group("dagger").size(),
		"lab_runes": get_tree().get_nodes_in_group("rune_zone").size(),
		"lab_children": get_child_count()}
	for n in get_children():
		if n is DeathFx:
			st["lab_death_fx"] += 1
		elif n is ShatterProp.Shards:
			st["lab_shards"] += 1
	var crates := 0
	for n in get_children():
		if n is ShatterProp and not (n as ShatterProp).is_dead():
			crates += 1
	st["lab_crates"] = crates
	for enc in encounters:
		st["enc_" + str(enc["cfg"]["id"])] = str(enc["state"])
	if boss != null and is_instance_valid(boss):
		var bs := boss.debug_state()
		for k in ["phase", "hp", "casting", "casts_broken", "vulnerable", "state", "healed", "drained", "shielded_hits", "streak_breaks"]:
			if bs.has(k):
				st["boss_" + k] = bs[k]
	return st

class_name NatureKit
extends RefCounted
## Деревья, камни и трава верхнего мира (WORLD_GEN_PLAN.md §6).
## Деревья — MultiMesh по участкам region×region: вблизи полная модель (до near_range), дальше — простая «карточка»
## на 10–40 треугольников (до far_range) — так лес читается до самых гор, как дальние упрощённые сосны в референсах.
## Столкновения — только стволы (цилиндры) и камни, кроны проходимы для камеры.

const REGION := 128.0
const TREE_KINDS := ["oak", "beech", "birch", "spruce"]

static var _near: Dictionary = {}
static var _far: Dictionary = {}
static var _fancy: Dictionary = {}
static var _bush: Dictionary = {}
static var _rock_mesh: ArrayMesh

## Крона для «живой» версии (FOLIAGE_AND_AMBIENCE.md §5): центр и полуоси объёма кроны по породе (м, до масштаба дерева).
const CROWN := {"oak": [Vector3(0, 6.3, 0), Vector3(3.9, 2.5, 3.9)], "beech": [Vector3(0, 6.9, 0), Vector3(3.3, 2.5, 3.3)],
	"birch": [Vector3(0, 6.9, 0), Vector3(2.3, 2.7, 2.3)], "spruce": [Vector3(0, 5.4, 0), Vector3(2.6, 5.2, 2.6)]}


## Полная модель дерева в метрах (масштаб 1 ≈ 9–14 м). Цвет вершин; листва зеленее коры (для подсветки на просвет).
static func tree_mesh(kind: String) -> ArrayMesh:
	if _near.has(kind):
		return _near[kind]
	var kit := MeshKit.new()
	_tree_parts(kit, kind)
	var m := kit.commit()
	_near[kind] = m
	return m


static func _tree_parts(kit: MeshKit, kind: String) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	match kind:
		"spruce":
			kit.cylinder(Transform3D(Basis.IDENTITY, Vector3(0, -0.4, 0)), 0.32, 0.12, 4.0, 6, Color(0.30, 0.21, 0.15))
			var c := [Color(0.12, 0.25, 0.15), Color(0.14, 0.28, 0.17), Color(0.10, 0.22, 0.13)]
			for k in 4:
				var y := 1.8 + k * 2.3
				kit.cone(Transform3D(Basis(Vector3.UP, k * 0.7), Vector3(0, y, 0)), 2.9 - k * 0.6, 3.6 - k * 0.3, 8, c[k % 3])
		"birch":
			kit.cylinder(Transform3D(Basis.IDENTITY, Vector3(0, -0.4, 0)), 0.2, 0.1, 8.0, 6, Color(0.86, 0.84, 0.78))
			for k in 5:
				kit.cube(Vector3(0, 0.8 + k * 1.3, 0), Vector3(0.36, 0.1, 0.36), Color(0.15, 0.14, 0.13))
			var c := [Color(0.42, 0.58, 0.22), Color(0.48, 0.62, 0.26), Color(0.38, 0.52, 0.2)]
			for k in 7:
				var a := rng.randf() * TAU
				var r := rng.randf_range(0.3, 1.5)
				kit.blob(Vector3(cos(a) * r, rng.randf_range(5.0, 8.6), sin(a) * r), Vector3(1.6, 1.9, 1.6) * rng.randf_range(0.8, 1.1), c[k % 3], rng, 3, 6)
		"beech":
			kit.cylinder(Transform3D(Basis.IDENTITY, Vector3(0, -0.4, 0)), 0.38, 0.22, 5.5, 7, Color(0.42, 0.40, 0.36))
			var c := [Color(0.24, 0.42, 0.15), Color(0.28, 0.47, 0.17), Color(0.22, 0.38, 0.14)]
			for k in 8:
				var a := rng.randf() * TAU
				var r := rng.randf_range(0.5, 2.4)
				kit.blob(Vector3(cos(a) * r, rng.randf_range(5.2, 8.4) - r * 0.25, sin(a) * r), Vector3(2.3, 1.9, 2.3) * rng.randf_range(0.85, 1.1), c[k % 3], rng, 3, 7)
		_:  # oak
			kit.cylinder(Transform3D(Basis.IDENTITY, Vector3(0, -0.4, 0)), 0.5, 0.3, 4.4, 7, Color(0.33, 0.24, 0.16))
			for k in 3:
				var a := TAU * k / 3.0 + 0.4
				kit.cylinder(Transform3D(Basis(Vector3(cos(a + PI * 0.5), 0, sin(a + PI * 0.5)), 0.7), Vector3(0, 3.6, 0)), 0.24, 0.12, 2.6, 5, Color(0.33, 0.24, 0.16))
			var c := [Color(0.22, 0.37, 0.14), Color(0.26, 0.42, 0.15), Color(0.19, 0.33, 0.12)]
			for k in 9:
				var a := rng.randf() * TAU
				var r := rng.randf_range(0.6, 2.8)
				kit.blob(Vector3(cos(a) * r, rng.randf_range(5.0, 7.6) - r * 0.2, sin(a) * r), Vector3(2.5, 2.0, 2.5) * rng.randf_range(0.85, 1.15), c[k % 3], rng, 3, 7)


## Ближняя модель для живой растительности: та же порода, но крона с мягким объёмом — нормали листвы смотрят от
## центра кроны (свет ложится на крону как на один ком, без «гранёных» пятен), в альфе вершин — затенение глубины
## кроны (внутри и снизу темнее), по краю — 70–110 «листьев»-ромбиков: силуэт рваный, лиственный, а не гладкий шар
## (приём «насыпных листьев» вокруг кроны из Mini Ninjas, сделан геометрией, без текстур).
static func tree_mesh_fancy(kind: String) -> ArrayMesh:
	if _fancy.has(kind):
		return _fancy[kind]
	var kit := MeshKit.new()
	_tree_parts(kit, kind)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind) + 17
	var cr: Array = CROWN.get(kind, CROWN["oak"])
	var leaf := Color(0.24, 0.40, 0.15)
	match kind:
		"birch":
			leaf = Color(0.44, 0.60, 0.24)
		"beech":
			leaf = Color(0.27, 0.45, 0.16)
		"spruce":
			leaf = Color(0.12, 0.26, 0.15)
	crownify(kit, cr[0], cr[1], rng, 0 if kind == "spruce" else (80 if kind == "birch" else 110), leaf, 0.55)
	var m := kit.commit()
	_fancy[kind] = m
	return m


## Мягкий объём кроны: нормали листвы (зелёные вершины) — от центра, альфа — затенение глубины; leaves ромбиков по краю.
static func crownify(kit: MeshKit, center: Vector3, radius: Vector3, rng: RandomNumberGenerator, leaves: int, leaf: Color, leaf_size: float) -> void:
	for k in leaves:
		var u := rng.randf_range(-0.35, 1.0)                # больше листьев сверху и по бокам
		var a := rng.randf() * TAU
		var dir := Vector3(cos(a) * sqrt(1.0 - u * u), u, sin(a) * sqrt(1.0 - u * u))
		var p := center + dir * radius * rng.randf_range(0.82, 1.06)
		var side := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
		var up := side.cross(dir).normalized()
		var sz := leaf_size * rng.randf_range(0.7, 1.3)
		var rot := rng.randf() * TAU
		var ax := (side * cos(rot) + up * sin(rot)) * sz
		var ay := (up * cos(rot) - side * sin(rot)) * sz * 0.55
		var c := leaf.lightened(rng.randf_range(0.0, 0.14) + maxf(dir.y, 0.0) * 0.1).darkened(rng.randf_range(0.0, 0.08))
		var o := dir * 0.04
		kit.tri(p - ax + o, p + ay + o, p + ax + o, c)
		kit.tri(p - ax + o, p + ax + o, p - ay + o, c)
	for i in kit.verts.size():
		var col: Color = kit.cols[i]
		if col.g <= col.r:
			continue
		var v: Vector3 = kit.verts[i]
		var q := (v - center) / radius
		var sph := q.normalized() if q.length() > 0.01 else Vector3.UP
		kit.norms[i] = (kit.norms[i] * 0.3 + sph * 0.7).normalized()
		var depth := clampf(q.length(), 0.0, 1.0)
		var low := smoothstep(center.y - radius.y, center.y + radius.y * 0.8, v.y)
		col.a = clampf((0.3 + 0.7 * depth) * (0.65 + 0.35 * low), 0.0, 1.0)
		kit.cols[i] = col


## Куст (3 вида): ком из 4–7 «шаров» листвы с мягким объёмом и рваным краем; вид 2 — с ягодами.
static func bush_mesh(v: int) -> ArrayMesh:
	if _bush.has(v):
		return _bush[v]
	var kit := MeshKit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242 + v * 31
	var greens := [Color(0.22, 0.38, 0.13), Color(0.27, 0.43, 0.15), Color(0.19, 0.33, 0.12)]
	var r := 1.0 if v != 1 else 0.8
	var hgt := 0.85 if v != 1 else 1.25
	var n := 5 if v != 1 else 6
	kit.cylinder(Transform3D(Basis.IDENTITY, Vector3(0, -0.1, 0)), 0.09, 0.05, 0.5, 5, Color(0.30, 0.22, 0.15), false)
	for k in n:
		var a := TAU * k / n + rng.randf() * 0.5
		var rr := rng.randf_range(0.2, 0.55) * r
		kit.blob(Vector3(cos(a) * rr, hgt * rng.randf_range(0.45, 0.8), sin(a) * rr), Vector3(0.62, 0.52, 0.62) * r * rng.randf_range(0.85, 1.15),
			greens[k % 3], rng, 3, 6)
	kit.blob(Vector3(0, hgt * 0.95, 0), Vector3(0.55, 0.45, 0.55) * r, greens[1].lightened(0.05), rng, 3, 6)
	var center := Vector3(0, hgt * 0.62, 0)
	var rad := Vector3(1.05 * r, hgt * 0.62, 1.05 * r)
	crownify(kit, center, rad, rng, 70, greens[0], 0.2)
	if v == 2:                                          # ягоды: красные точки по поверхности
		for k in 26:
			var a := rng.randf() * TAU
			var u := rng.randf_range(-0.1, 0.9)
			var dir := Vector3(cos(a) * sqrt(1.0 - u * u), u, sin(a) * sqrt(1.0 - u * u))
			var p := center + dir * rad * 1.02
			kit.cube(p, Vector3(0.07, 0.07, 0.07), Color(0.75, 0.10, 0.12))
	var m := kit.commit()
	_bush[v] = m
	return m


## Кусты мира: MultiMesh по участкам REGION м, по виду; видны до vis м; столкновений нет (куст раздвигается героем).
static func build_bushes(bushes: Array, mat: Material, vis: float) -> Node3D:
	var root := Node3D.new()
	root.name = "Кусты"
	var groups := {}
	for b in bushes:
		var p: Vector3 = b["p"]
		var key := "%d,%d,%d" % [int(floor(p.x / REGION)), int(floor(p.z / REGION)), int(b["v"])]
		if not groups.has(key):
			groups[key] = []
		var s := float(b["s"])
		(groups[key] as Array).append(Transform3D(Basis(Vector3.UP, float(b["yaw"])).scaled(Vector3(s, s * 0.95, s)), p))
	for key in groups:
		var parts: PackedStringArray = (key as String).split(",")
		var origin := Vector3((int(parts[0]) + 0.5) * REGION, 0.0, (int(parts[1]) + 0.5) * REGION)
		var xfs: Array = groups[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var v := int(parts[2])
		var model: Mesh = ModelFit.mesh(str(ModelFit.cfg().get("bush", "bush")))   # свой куст (этап 9)
		var vs := Vector3.ONE
		if model != null:
			var bv: Array = ModelFit.cfg().get("bush_variants", [])
			if v < bv.size():
				vs = Vector3(float(bv[v][0]), float(bv[v][1]), float(bv[v][2]))
		mm.mesh = model if model != null else bush_mesh(v)
		mm.instance_count = xfs.size()
		for i in xfs.size():
			var xf: Transform3D = xfs[i]
			xf.origin -= origin
			xf.basis = xf.basis.scaled_local(vs)
			mm.set_instance_transform(i, xf)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "куст_%s" % key.replace(",", "_")
		mmi.multimesh = mm
		if model == null:
			mmi.material_override = mat
		mmi.position = origin
		mmi.visibility_range_end = vis
		mmi.visibility_range_end_margin = 20.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		root.add_child(mmi)
	return root


## Дальняя «карточка»: крестом две ромбовидные плоскости-силуэта и пенёк ствола — 10–40 треугольников.
static func far_mesh(kind: String) -> ArrayMesh:
	if _far.has(kind):
		return _far[kind]
	var kit := MeshKit.new()
	var leaf := Color(0.20, 0.36, 0.15) if kind != "spruce" else Color(0.12, 0.24, 0.15)
	if kind == "birch":
		leaf = Color(0.38, 0.52, 0.22)
	var trunk := Color(0.30, 0.22, 0.15)
	if kind == "spruce":
		kit.cone(Transform3D(Basis.IDENTITY, Vector3(0, 0.6, 0)), 3.0, 10.0, 5, leaf)
	else:
		var top := 9.6 if kind == "birch" else 9.0
		var r := 2.0 if kind == "birch" else 3.4
		kit.cylinder(Transform3D(Basis.IDENTITY, Vector3(0, -0.4, 0)), 0.4, 0.3, 4.5, 4, trunk, false)
		for k in 2:
			var b := Basis(Vector3.UP, PI * 0.5 * k)
			var pts := [b * Vector3(0, 3.2, 0), b * Vector3(r, 5.6, 0), b * Vector3(r * 0.7, 7.6, 0), b * Vector3(0, top, 0),
				b * Vector3(-r * 0.7, 7.6, 0), b * Vector3(-r, 5.6, 0)]
			for i in range(1, 5):
				kit.tri(pts[0], pts[i], pts[i + 1], leaf)
	var m := kit.commit()
	_far[kind] = m
	return m


static func rock_mesh() -> ArrayMesh:
	if _rock_mesh != null:
		return _rock_mesh
	var kit := MeshKit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	kit.blob(Vector3(0, 0.35, 0), Vector3(1.0, 0.75, 0.85), Color(0.50, 0.48, 0.45), rng, 3, 7)
	kit.blob(Vector3(0.55, 0.15, 0.3), Vector3(0.5, 0.4, 0.45), Color(0.46, 0.45, 0.42), rng, 2, 6)
	_rock_mesh = kit.commit()
	return _rock_mesh


## Все деревья мира: участки по REGION м, в каждом по MultiMesh на вид дерева (ближний и дальний).
## Стволы — цилиндры в одном StaticBody3D.
## mat — материал живой растительности (FoliageSystem.tree_material): тогда вблизи — крона с мягким объёмом
## (tree_mesh_fancy); без него — прежние модели и шейдер foliage_sway (режим «--foliage=old»).
static func build_trees(trees: Array, cfg: Dictionary, live_mat: Material = null) -> Node3D:
	var root := Node3D.new()
	root.name = "Деревья"
	var near_r := float(cfg.get("near_range", 260.0))
	var far_r := float(cfg.get("far_range", 1300.0))
	var mat: Material = live_mat
	if mat == null:
		var sm := ShaderMaterial.new()
		sm.shader = load("res://art/shaders/foliage_sway.gdshader")
		mat = sm
	var groups := {}          # "rx,rz,kind" → Array[Transform3D]; порода со своей моделью — "kind#id"
	var tm: Dictionary = ModelFit.cfg().get("trees", {})
	for tr in trees:
		var p: Vector3 = tr["p"]
		var kind := str(tr["kind"])
		var ids: Array = tm.get(kind, [])
		if not ids.is_empty():                      # своя модель (этап 9): вариант — по месту дерева
			var id := str(ids[absi(int(p.x * 7.0) * 31 + int(p.z * 7.0)) % ids.size()])
			if ModelOverrides.has(id):
				kind += "#" + id
		var key := "%d,%d,%s" % [int(floor(p.x / REGION)), int(floor(p.z / REGION)), kind]
		if not groups.has(key):
			groups[key] = []
		var s := float(tr["s"])
		(groups[key] as Array).append(Transform3D(Basis(Vector3.UP, float(tr["yaw"])).scaled(Vector3(s, s, s)), p))
	for key in groups:
		var parts: PackedStringArray = (key as String).split(",")
		var origin := Vector3((int(parts[0]) + 0.5) * REGION, 0.0, (int(parts[1]) + 0.5) * REGION)
		var xfs: Array = groups[key]
		var kp := parts[2].split("#")
		var model: Mesh = ModelFit.mesh(kp[1]) if kp.size() > 1 else null
		for lod in 2:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			if lod == 0:
				if model != null:
					mm.mesh = model
				else:
					mm.mesh = tree_mesh_fancy(kp[0]) if live_mat != null else tree_mesh(kp[0])
			else:
				mm.mesh = far_mesh(kp[0])
			mm.instance_count = xfs.size()
			for i in xfs.size():
				var xf: Transform3D = xfs[i]
				xf.origin -= origin
				mm.set_instance_transform(i, xf)
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "%s_%s_%s" % [parts[2].replace("#", "_"), parts[0] + "_" + parts[1], "near" if lod == 0 else "far"]
			mmi.multimesh = mm
			if lod == 1 or model == null:
				mmi.material_override = mat           # своя модель — со своим материалом (текстура)
			mmi.position = origin
			if lod == 0:
				mmi.visibility_range_end = near_r
				mmi.visibility_range_end_margin = 20.0
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			else:
				mmi.visibility_range_begin = near_r
				mmi.visibility_range_begin_margin = 20.0
				mmi.visibility_range_end = far_r
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mmi)
	var body := StaticBody3D.new()
	body.name = "Стволы"
	body.collision_layer = Player.LAYER_WORLD
	body.collision_mask = 0
	for tr in trees:
		var p: Vector3 = tr["p"]
		var s := float(tr["s"])
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.4 * s
		cyl.height = 4.0 * s
		cs.shape = cyl
		cs.position = p + Vector3.UP * (2.0 * s - 0.3)
		body.add_child(cs)
	root.add_child(body)
	return root


static func build_rocks(rocks: Array) -> Node3D:
	var root := StaticBody3D.new()
	root.name = "Камни"
	root.collision_layer = Player.LAYER_WORLD
	root.collision_mask = 0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var model: Mesh = ModelFit.mesh(str(ModelFit.cfg().get("rock", "rock")))   # свой камень (этап 9)
	mm.mesh = model if model != null else rock_mesh()
	mm.instance_count = rocks.size()
	var ab := model.get_aabb() if model != null else AABB()
	for i in rocks.size():
		var r: Dictionary = rocks[i]
		var s := float(r["s"])
		var p: Vector3 = r["p"]
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, float(r["yaw"])).scaled(Vector3(s, s * 0.9, s)), p - Vector3.UP * 0.15 * s))
		var cs := CollisionShape3D.new()
		if model != null:                           # своя модель: цилиндр по её габариту (простая форма)
			var cy := CylinderShape3D.new()
			cy.radius = minf(ab.size.x, ab.size.z) * 0.45 * s
			cy.height = ab.size.y * 0.9 * s
			cs.shape = cy
			cs.position = p + Vector3.UP * (cy.height * 0.5 - 0.15 * s)
		else:
			var sh := SphereShape3D.new()
			sh.radius = 0.85 * s
			cs.shape = sh
			cs.position = p + Vector3.UP * (0.05 * s)
		root.add_child(cs)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	if model == null:
		mmi.material_override = MeshKit.material()
	mmi.visibility_range_end = 700.0
	mmi.visibility_range_end_margin = 40.0
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	root.add_child(mmi)
	return root

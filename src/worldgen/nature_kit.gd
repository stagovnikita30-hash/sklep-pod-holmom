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
static var _rock_mesh: ArrayMesh


## Полная модель дерева в метрах (масштаб 1 ≈ 9–14 м). Цвет вершин; листва зеленее коры (для подсветки на просвет).
static func tree_mesh(kind: String) -> ArrayMesh:
	if _near.has(kind):
		return _near[kind]
	var kit := MeshKit.new()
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
	var m := kit.commit()
	_near[kind] = m
	return m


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
static func build_trees(trees: Array, cfg: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Деревья"
	var near_r := float(cfg.get("near_range", 260.0))
	var far_r := float(cfg.get("far_range", 1300.0))
	var mat := ShaderMaterial.new()
	mat.shader = load("res://art/shaders/foliage_sway.gdshader")
	var groups := {}          # "rx,rz,kind" → Array[Transform3D]
	for tr in trees:
		var p: Vector3 = tr["p"]
		var key := "%d,%d,%s" % [int(floor(p.x / REGION)), int(floor(p.z / REGION)), str(tr["kind"])]
		if not groups.has(key):
			groups[key] = []
		var s := float(tr["s"])
		(groups[key] as Array).append(Transform3D(Basis(Vector3.UP, float(tr["yaw"])).scaled(Vector3(s, s, s)), p))
	for key in groups:
		var parts: PackedStringArray = (key as String).split(",")
		var origin := Vector3((int(parts[0]) + 0.5) * REGION, 0.0, (int(parts[1]) + 0.5) * REGION)
		var xfs: Array = groups[key]
		for lod in 2:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = tree_mesh(parts[2]) if lod == 0 else far_mesh(parts[2])
			mm.instance_count = xfs.size()
			for i in xfs.size():
				var xf: Transform3D = xfs[i]
				xf.origin -= origin
				mm.set_instance_transform(i, xf)
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "%s_%s_%s" % [parts[2], parts[0] + "_" + parts[1], "near" if lod == 0 else "far"]
			mmi.multimesh = mm
			mmi.material_override = mat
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
	mm.mesh = rock_mesh()
	mm.instance_count = rocks.size()
	for i in rocks.size():
		var r: Dictionary = rocks[i]
		var s := float(r["s"])
		var p: Vector3 = r["p"]
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, float(r["yaw"])).scaled(Vector3(s, s * 0.9, s)), p - Vector3.UP * 0.15 * s))
		var cs := CollisionShape3D.new()
		var sh := SphereShape3D.new()
		sh.radius = 0.85 * s
		cs.shape = sh
		cs.position = p + Vector3.UP * (0.05 * s)
		root.add_child(cs)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = MeshKit.material()
	mmi.visibility_range_end = 700.0
	root.add_child(mmi)
	return root

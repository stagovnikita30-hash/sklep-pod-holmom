class_name DungeonProps
extends RefCounted
## Набор реквизита подземелий (DUNGEONS_AND_PUZZLES.md §10): бочки, ящики, полки, вёдра, фонари, камни, табуреты,
## столы (Poly Haven, CC0), кости и черепа (KayKit Halloween, CC0), клетки, паутина, балки-крепи, мостки (своё, кодом).
## Каталог и числа — data/dungeon_props.json. Своя модель капитана art/custom/dg_<id>.glb (ModelOverrides) подменяет
## вид, коллизия — из каталога. Повторяющееся (batch) рисуется MultiMesh-ами по кускам 16 м: одна отрисовка на сетку
## куска; дальше vis м — не рисуется (плавно тает), у импортированных сеток вдобавок свои LOD Godot.
## Твёрдое — общее тело на слое «тела» (как укрытия склепа: герой и враги не проходят, камера не цепляется).

const DATA := "res://data/dungeon_props.json"
const PH_MODELS := "res://assets/polyhaven/models/"
const CHUNK := 16.0

static var _cat: Dictionary = {}
static var _src := {}            # src → {meshes: [{mesh, xf}], aabb} или {}
static var _mats := {}
static var _web_tex: ImageTexture

var parent: Node3D
var body: StaticBody3D
var batches := {}                # "id|chunk" → {id, xfs: []}
var placed := {}                 # id → сколько
var singles: Array = []
var rng := RandomNumberGenerator.new()


static func cat() -> Dictionary:
	if _cat.is_empty():
		_cat = Content.load_json(DATA)
	return _cat


static func spec(id: String) -> Dictionary:
	return cat().get("props", {}).get(id, {})


func _init(parent_: Node3D, seed_: int = 5) -> void:
	parent = parent_
	rng.seed = seed_
	body = StaticBody3D.new()
	body.name = "Реквизит-тело"
	body.collision_layer = Player.LAYER_ACTORS
	body.collision_mask = 0
	parent.add_child(body)


## Поставить предмет id в xf (низ — на полу, +Z модели — в зал). extra — поправки к записи каталога (пролёт крепи,
## высота свода над клеткой …). Возвращает узел (одиночный) или null (в партии).
func add(id: String, xf: Transform3D, extra: Dictionary = {}) -> Node3D:
	var sp := spec(id)
	if sp.is_empty():
		push_warning("нет реквизита " + id)
		return null
	if not extra.is_empty():
		sp = sp.duplicate()
		sp.merge(extra, true)
	placed[id] = int(placed.get(id, 0)) + 1
	var k := float(sp.get("jitter_scale", 0.0))
	if k > 0.0:
		xf = xf.scaled_local(Vector3.ONE * (1.0 + rng.randf_range(-k, k)))
	_collide(sp, xf)
	var custom := ModelOverrides.instance("dg_" + id)
	if custom != null:
		custom.transform = xf * custom.transform
		parent.add_child(custom)
		singles.append(custom)
		return custom
	var src := str(sp.get("src", ""))
	if src.begins_with("proc:"):
		var n := _proc(src.substr(5), sp, xf)
		if n != null:
			parent.add_child(n, true)          # читаемые имена: Клетка, Клетка2 … (поиск в проверках)
			singles.append(n)
		return n
	if bool(sp.get("batch", false)):
		var c := Vector2i(floori(xf.origin.x / CHUNK), floori(xf.origin.z / CHUNK))
		var key := "%s|%d,%d" % [id, c.x, c.y]
		if not batches.has(key):
			batches[key] = {"id": id, "xfs": []}
		batches[key]["xfs"].append(xf)
		return null
	var node := _model_node(id, sp)
	if node == null:
		return null
	node.transform = xf * node.transform
	parent.add_child(node)
	singles.append(node)
	return node


## Собрать партии в MultiMesh (вызывать один раз после всех add).
func commit() -> void:
	for key in batches.keys():
		var b: Dictionary = batches[key]
		var sp := spec(str(b["id"]))
		var src := _load_src(str(sp.get("src", "")), sp)
		if src.is_empty():
			continue
		for part in src["meshes"]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = part["mesh"]
			var xfs: Array = b["xfs"]
			mm.instance_count = xfs.size()
			for i in xfs.size():
				mm.set_instance_transform(i, (xfs[i] as Transform3D) * (part["xf"] as Transform3D))
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "Партия_%s" % str(key).replace("|", "_").replace(",", "_")
			mmi.multimesh = mm
			_look(mmi, sp, part)
			parent.add_child(mmi)
	batches.clear()


func stats() -> Dictionary:
	var n := 0
	for k in placed.keys():
		n += int(placed[k])
	return {"props": n, "kinds": placed.size(), "singles": singles.size()}


# ---------------------------------------------------------------- загрузка и вид

## Сетки источника с нормировкой: высота h (или scale), низ на y=0, центр по x/z — в нуле.
static func _load_src(src: String, sp: Dictionary) -> Dictionary:
	var key := src + "|" + str(sp.get("h", "")) + "|" + str(sp.get("scale", "")) + "|" + str(sp.get("part", ""))
	if _src.has(key):
		return _src[key]
	var path := ""
	if src.begins_with("ph:"):
		var id := src.substr(3)
		path = "%s%s/%s_1k.gltf" % [PH_MODELS, id, id]
	elif src.begins_with("kk:"):
		path = "res://assets/kaykit/%s.gltf" % src.substr(3)
	if path == "" or not ResourceLoader.exists(path):
		_src[key] = {}
		return {}
	var root := (load(path) as PackedScene).instantiate() as Node3D
	var parts: Array = []
	var aabb := AABB()
	var first := true
	var want_part := int(sp.get("part", -1))
	var idx := 0
	for mi_n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := mi_n as MeshInstance3D
		if mi.mesh == null:
			continue
		if want_part >= 0 and idx != want_part:
			idx += 1
			continue
		idx += 1
		var xf := _rel(mi, root)
		var bb := xf * mi.mesh.get_aabb()
		aabb = bb if first else aabb.merge(bb)
		first = false
		parts.append({"mesh": mi.mesh, "xf": xf})
	root.free()
	if parts.is_empty():
		_src[key] = {}
		return {}
	var s := float(sp.get("scale", 1.0))
	if sp.has("h") and aabb.size.y > 0.001:
		s = float(sp["h"]) / aabb.size.y
	var fix := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * s), Vector3(-aabb.get_center().x * s, -aabb.position.y * s, -aabb.get_center().z * s))
	if sp.has("yaw"):
		fix = Transform3D(Basis(Vector3.UP, deg_to_rad(float(sp["yaw"]))), Vector3.ZERO) * fix
	for p in parts:
		p["xf"] = fix * (p["xf"] as Transform3D)
	var res := {"meshes": parts, "size": aabb.size * s}
	_src[key] = res
	return res


static func _rel(n: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


func _model_node(id: String, sp: Dictionary) -> Node3D:
	var src := _load_src(str(sp.get("src", "")), sp)
	if src.is_empty():
		return null
	var n := Node3D.new()
	n.name = "Реквизит_" + id
	for p in src["meshes"]:
		var mi := MeshInstance3D.new()
		mi.mesh = p["mesh"]
		mi.transform = p["xf"]
		_look(mi, sp, p)
		n.add_child(mi)
	return n


## Тени, дальность показа и подкраска (tint — множитель цвета материала).
static func _look(g: GeometryInstance3D, sp: Dictionary, part: Dictionary) -> void:
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(sp.get("shadow", true)) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var vis := float(sp.get("vis", 45.0))
	if vis > 0.0:
		g.visibility_range_end = vis
		g.visibility_range_end_margin = vis * 0.15
		g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	if sp.has("tint"):
		var mesh := part["mesh"] as Mesh
		var tint := Color(str(sp["tint"]))
		var key := "%s|%s" % [str(mesh.get_rid()), str(sp["tint"])]
		if not _mats.has(key):
			var src := mesh.surface_get_material(0) as BaseMaterial3D
			var m: BaseMaterial3D = src.duplicate() if src != null else StandardMaterial3D.new()
			m.albedo_color = m.albedo_color * tint
			_mats[key] = m
		g.material_override = _mats[key]


## Коллизия из каталога: col = {box: [x, y, z]} или {cyl: [r, h]}; solid = false — без тела.
func _collide(sp: Dictionary, xf: Transform3D) -> void:
	if not bool(sp.get("solid", false)):
		return
	var c: Dictionary = sp.get("col", {})
	if c.has("posts"):                         # крепь: два столба по краям пролёта
		for sx in [-0.5, 0.5]:
			var ps := CollisionShape3D.new()
			var pb := BoxShape3D.new()
			pb.size = Vector3(float(c["posts"][2]), float(c["posts"][1]), float(c["posts"][2]))
			ps.shape = pb
			ps.transform = xf * Transform3D(Basis.IDENTITY, Vector3(sx * float(c["posts"][0]), pb.size.y * 0.5, 0))
			ps.transform.basis = ps.transform.basis.orthonormalized()
			body.add_child(ps)
		return
	var cs := CollisionShape3D.new()
	if c.has("cyl"):
		var shp := CylinderShape3D.new()
		shp.radius = float(c["cyl"][0])
		shp.height = float(c["cyl"][1])
		cs.shape = shp
		cs.transform = xf * Transform3D(Basis.IDENTITY, Vector3.UP * shp.height * 0.5)
	else:
		var sz: Array = c.get("box", [0.8, 0.8, 0.8])
		var bs := BoxShape3D.new()
		bs.size = Vector3(float(sz[0]), float(sz[1]), float(sz[2]))
		cs.shape = bs
		cs.transform = xf * Transform3D(Basis.IDENTITY, Vector3.UP * bs.size.y * 0.5)
	cs.transform.basis = cs.transform.basis.orthonormalized()
	body.add_child(cs)


# ---------------------------------------------------------------- материалы своих форм (фото-текстуры CC0)

static func pbr_mat(id: String, size: float, tint: Color) -> Material:
	var key := "%s|%s|%s" % [id, str(size), tint.to_html()]
	if _mats.has(key):
		return _mats[key]
	var m := ORMMaterial3D.new()
	if CaveLook.pbr_ready([id]):
		m.albedo_texture = load(CaveLook.tex_path(id, "diff"))
		m.normal_enabled = true
		m.normal_texture = load(CaveLook.tex_path(id, "nor_gl"))
		m.orm_texture = load(CaveLook.tex_path(id, "arm"))
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE / size
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	else:
		m.roughness = 0.8
	m.albedo_color = tint
	_mats[key] = m
	return m


static func wood() -> Material:
	var w: Dictionary = cat().get("materials", {}).get("wood", {})
	return pbr_mat(str(w.get("tex", "rough_wood")), float(w.get("size", 1.6)), Color(str(w.get("tint", "#a08a70"))))


static func iron() -> Material:
	var w: Dictionary = cat().get("materials", {}).get("iron", {})
	var m := pbr_mat(str(w.get("tex", "rust_coarse_01")), float(w.get("size", 1.0)), Color(str(w.get("tint", "#4a3e36"))))
	if m is ORMMaterial3D:
		(m as ORMMaterial3D).metallic = float(w.get("metallic", 0.55))
	return m


# ---------------------------------------------------------------- свои формы

func _proc(kind: String, sp: Dictionary, xf: Transform3D) -> Node3D:
	match kind:
		"cobweb":
			return _cobweb(sp, xf)
		"cage_hang":
			return _cage(sp, xf, true)
		"cage_floor":
			return _cage(sp, xf, false)
		"beam":
			return _beam(sp, xf)
		"walkway":
			return _walkway(sp, xf)
		"bone_pile":
			return _bone_pile(sp, xf)
	return null


## Клетка: прутья по кругу (висячая, на цепи от свода) или квадратная напольная с дверцей; железо с ржавчиной.
func _cage(sp: Dictionary, xf: Transform3D, hang: bool) -> Node3D:
	var n := Node3D.new()
	n.name = "Клетка"
	n.transform = xf
	var kit := MeshKit.new()
	var c := Color.WHITE
	var h := float(sp.get("cage_h", 1.6 if hang else 2.1))
	if hang:
		var r := float(sp.get("cage_r", 0.5))
		var y0 := float(sp.get("hang_y", 1.6))
		var bars := 10
		for i in bars:
			var a := TAU * i / bars
			var p := Vector3(cos(a) * r, y0, sin(a) * r)
			kit.cylinder(Transform3D(Basis.IDENTITY, p), 0.018, 0.018, h, 5, c, false)
		for y in [y0, y0 + h * 0.5, y0 + h]:
			_ring(kit, Vector3(0, y, 0), r, 0.03, c)
		kit.cylinder(Transform3D(Basis.IDENTITY, Vector3(0, y0 - 0.03, 0)), r, r, 0.04, 14, c)
		# купол: четыре дуги к кольцу подвеса
		for i in 4:
			var a := TAU * i / 4.0 + 0.4
			var p0 := Vector3(cos(a) * r, y0 + h, sin(a) * r)
			var p1 := Vector3(0, y0 + h + r * 0.7, 0)
			_rod(kit, p0, p1, 0.022, c)
		_ring(kit, Vector3(0, y0 + h + r * 0.72, 0), 0.08, 0.02, c)
		# цепь подвеса до свода
		var top := float(sp.get("ceil", 4.0))
		var y := y0 + h + r * 0.8
		var k := 0
		while y < top - 0.05:
			var lk := Transform3D(Basis(Vector3.UP, PI * 0.5 * (k % 2)), Vector3(0, y + 0.06, 0))
			kit.box(lk, Vector3(0.05, 0.12, 0.012), c)
			y += 0.1
			k += 1
	else:
		var w := float(sp.get("cage_w", 1.6))
		var hw := w * 0.5
		for cx in [-hw, hw]:
			for cz in [-hw, hw]:
				kit.box(Transform3D(Basis.IDENTITY, Vector3(cx, h * 0.5, cz)), Vector3(0.07, h, 0.07), c)
		for side in 4:
			var b := Basis(Vector3.UP, PI * 0.5 * side)
			var nb := int(w / 0.17)
			for i in range(1, nb):
				var x := -hw + w * i / nb
				if side == 0 and absf(x) < 0.32:      # дверца — приоткрыта, без прутьев в проёме
					continue
				kit.cylinder(Transform3D(b, b * Vector3(x, 0.0, hw)), 0.016, 0.016, h, 5, c, false)
			kit.box(Transform3D(b, b * Vector3(0, h - 0.03, hw)), Vector3(w, 0.06, 0.05), c)
			kit.box(Transform3D(b, b * Vector3(0, 0.05, hw)), Vector3(w, 0.06, 0.05), c)
		# дверца, повёрнутая на петлях
		var door := Transform3D(Basis(Vector3.UP, -0.9), Vector3(-0.32, 0, hw))
		for i in 4:
			kit.cylinder(door * Transform3D(Basis.IDENTITY, Vector3(0.08 + i * 0.16, 0, 0)), 0.016, 0.016, h * 0.86, 5, c, false)
		kit.box(door * Transform3D(Basis.IDENTITY, Vector3(0.32, h * 0.86, 0)), Vector3(0.64, 0.05, 0.04), c)
		kit.box(Transform3D(Basis.IDENTITY, Vector3(0, h, 0)), Vector3(w, 0.04, w), c)
	var mi := MeshInstance3D.new()
	mi.mesh = kit.commit()
	mi.material_override = iron()
	_vis(mi, sp)
	n.add_child(mi)
	return n


static func _ring(kit: MeshKit, at: Vector3, r: float, t: float, c: Color) -> void:
	var seg := 14
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		_rod(kit, at + Vector3(cos(a0) * r, 0, sin(a0) * r), at + Vector3(cos(a1) * r, 0, sin(a1) * r), t, c)


static func _rod(kit: MeshKit, a: Vector3, b: Vector3, r: float, c: Color) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.001:
		return
	var y := d / l
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	kit.cylinder(Transform3D(Basis(x, y, z), a), r, r, l, 5, c, false)


## Балки-крепи: два столба у стены и прогон под сводом (или поперёк прохода, если задана ширина span).
func _beam(sp: Dictionary, xf: Transform3D) -> Node3D:
	var n := Node3D.new()
	n.name = "Крепь"
	n.transform = xf
	var kit := MeshKit.new()
	var c := Color.WHITE
	var span := float(sp.get("span", 3.2))
	var h := float(sp.get("beam_h", 3.4))
	var t := float(sp.get("thick", 0.24))
	var jit := func() -> float: return rng.randf_range(-0.03, 0.03)
	for sx in [-0.5, 0.5]:
		kit.box(Transform3D(Basis(Vector3.FORWARD, jit.call()), Vector3(sx * span, h * 0.5, 0)), Vector3(t, h, t), c)
	kit.box(Transform3D(Basis(Vector3.FORWARD, jit.call() * 0.5), Vector3(0, h + t * 0.5, 0)), Vector3(span + t * 1.6, t * 1.1, t * 1.1), c)
	# подкосы
	for sx in [-1.0, 1.0]:
		var a := Vector3(sx * span * 0.5, h - 0.7, 0)
		var b := Vector3(sx * (span * 0.5 - 0.6), h, 0)
		var d := b - a
		var bas := Basis(Vector3.FORWARD, atan2(-d.x, d.y))
		kit.box(Transform3D(bas, (a + b) * 0.5), Vector3(t * 0.6, d.length() + 0.1, t * 0.6), c)
	var mi := MeshInstance3D.new()
	mi.mesh = kit.commit()
	mi.material_override = wood()
	_vis(mi, sp)
	n.add_child(mi)
	return n


## Мостки: доски на двух лагах, чуть кривые, с щелями.
func _walkway(sp: Dictionary, xf: Transform3D) -> Node3D:
	var n := Node3D.new()
	n.name = "Мостки"
	n.transform = xf
	var kit := MeshKit.new()
	var c := Color.WHITE
	var l := float(sp.get("len", 3.0))
	var w := float(sp.get("w", 1.0))
	for sx in [-w * 0.35, w * 0.35]:
		kit.box(Transform3D(Basis.IDENTITY, Vector3(sx, 0.05, 0)), Vector3(0.1, 0.1, l), c)
	var z := -l * 0.5 + 0.12
	while z < l * 0.5 - 0.1:
		var bas := Basis(Vector3.UP, rng.randf_range(-0.05, 0.05)) * Basis(Vector3.FORWARD, rng.randf_range(-0.03, 0.03))
		kit.box(Transform3D(bas, Vector3(rng.randf_range(-0.04, 0.04), 0.12, z)), Vector3(w * rng.randf_range(0.92, 1.05), 0.04, 0.2), c)
		z += rng.randf_range(0.24, 0.3)
	var mi := MeshInstance3D.new()
	mi.mesh = kit.commit()
	mi.material_override = wood()
	_vis(mi, sp)
	n.add_child(mi)
	return n


## Груда костей: несколько костей и череп (KayKit), разбросано вокруг точки.
func _bone_pile(sp: Dictionary, xf: Transform3D) -> Node3D:
	var n := Node3D.new()
	n.name = "Кости"
	n.transform = xf
	var parts: Array = [["bone", int(sp.get("bones", 4))], ["skull", 1], ["ribcage", 1 if rng.randf() < 0.5 else 0]]
	for pr in parts:
		for i in int(pr[1]):
			var p := Vector3(rng.randf_range(-0.45, 0.45), 0.0, rng.randf_range(-0.3, 0.35))
			var b := Basis(Vector3.UP, rng.randf() * TAU)
			if str(pr[0]) == "bone":
				b = b * Basis(Vector3.FORWARD, PI * 0.5) * Basis(Vector3.UP, rng.randf() * TAU)
				p.y = 0.04
			var gx := xf * Transform3D(b, p)
			var cnt := int(placed.get(str(pr[0]), 0))
			add(str(pr[0]), gx)
			placed[str(pr[0])] = cnt + 1
	return n


## Паутина в углу под сводом: провисшая сетка с рисунком (свой, кодом), сгорает от огня (группа flammable).
func _cobweb(sp: Dictionary, xf: Transform3D) -> Node3D:
	var web := Cobweb.new()
	web.name = "Паутина"
	web.transform = xf
	web.build(float(sp.get("size", 1.3)), _web_texture(), Color(str(sp.get("tint", "#c9c4bb"))),
		float(sp.get("corner_back", 0.75)), float(sp.get("rise", 1.4)))
	_vis(web.mesh_node, sp)
	return web


static func _web_texture() -> ImageTexture:
	if _web_tex != null:
		return _web_tex
	var s := 256
	var img := Image.create(s, s, true, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	var o := Vector2(2, 2)                     # угол паутины — левый верхний угол картинки
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 77
	var spokes: Array = []
	for i in 9:
		var a := deg_to_rad(4.0 + i * 82.0 / 8.0 + rng2.randf_range(-3, 3))
		spokes.append(a)
		_line(img, o, o + Vector2(cos(a), sin(a)) * s * 1.42, 0.55)
	var r := 18.0
	while r < s * 1.3:
		for i in spokes.size() - 1:
			var a0: float = spokes[i]
			var a1: float = spokes[i + 1]
			var r0 := r * rng2.randf_range(0.96, 1.04)
			var r1 := r * rng2.randf_range(0.96, 1.04)
			var p0 := o + Vector2(cos(a0), sin(a0)) * r0
			var p1 := o + Vector2(cos(a1), sin(a1)) * r1
			var mid := (p0 + p1) * 0.5 - (p0 + p1 - o * 2.0).normalized() * r * 0.06
			_line(img, p0, mid, 0.42)
			_line(img, mid, p1, 0.42)
		r += rng2.randf_range(13.0, 20.0)
	# рваные клочья
	for i in 6:
		var c := Vector2(rng2.randf_range(30, 200), rng2.randf_range(30, 200))
		for k in 5:
			_line(img, c, c + Vector2(rng2.randf_range(-24, 24), rng2.randf_range(-24, 24)), 0.3)
	img.generate_mipmaps()
	_web_tex = ImageTexture.create_from_image(img)
	return _web_tex


static func _line(img: Image, a: Vector2, b: Vector2, alpha: float) -> void:
	var n := int(a.distance_to(b)) + 1
	var s := img.get_width()
	for i in n:
		var p := a.lerp(b, float(i) / n)
		var x := int(p.x)
		var y := int(p.y)
		if x < 0 or y < 0 or x >= s or y >= s:
			continue
		var c := img.get_pixel(x, y)
		img.set_pixel(x, y, Color(1, 1, 1, maxf(c.a, alpha)))
		if x + 1 < s:
			var c2 := img.get_pixel(x + 1, y)
			img.set_pixel(x + 1, y, Color(1, 1, 1, maxf(c2.a, alpha * 0.45)))


static func _vis(g: GeometryInstance3D, sp: Dictionary) -> void:
	if g == null:
		return
	var vis := float(sp.get("vis", 40.0))
	if vis > 0.0:
		g.visibility_range_end = vis
		g.visibility_range_end_margin = vis * 0.15
		g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	if not bool(sp.get("shadow", true)):
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

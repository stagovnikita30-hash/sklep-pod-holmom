class_name GlyphArt
extends RefCounted
## Знаки архитектора (DUNGEONS_AND_PUZZLES.md §5): свои начертания из отрезков в квадрате [-1, 1]² — солнце, луна, око,
## ключ, волна, венец. Пластина — тёсаный камень с врезанными штрихами, которые могут светиться (glow 0..1).
## Метки рядом со знаком (засечки 1–3) говорят, к какому кольцу двери он относится.

const NAMES := {"sun": "Солнце", "moon": "Луна", "eye": "Око", "key": "Ключ", "wave": "Волна", "crown": "Венец"}
const ORDER := ["sun", "moon", "eye", "key", "wave", "crown"]


## Отрезки знака (пары точек).
static func strokes(g: String) -> Array:
	var s: Array = []
	match g:
		"sun":
			s.append_array(_circle(Vector2.ZERO, 0.42, 10))
			for i in 8:
				var a := TAU * i / 8.0
				s.append([Vector2(cos(a), sin(a)) * 0.6, Vector2(cos(a), sin(a)) * 0.92])
		"moon":
			s.append_array(_arc(Vector2.ZERO, 0.8, PI * 0.3, PI * 1.7, 10))
			s.append_array(_arc(Vector2(0.35, 0.0), 0.62, PI * 0.42, PI * 1.58, 8))
		"eye":
			s.append_array(_arc(Vector2(0, -0.55), 0.95, PI * 0.2, PI * 0.8, 6))
			s.append_array(_arc(Vector2(0, 0.55), 0.95, PI * 1.2, PI * 1.8, 6))
			s.append_array(_circle(Vector2.ZERO, 0.22, 8))
		"key":
			s.append_array(_circle(Vector2(0, 0.52), 0.3, 8))
			s.append([Vector2(0, 0.22), Vector2(0, -0.9)])
			s.append([Vector2(0, -0.62), Vector2(0.3, -0.62)])
			s.append([Vector2(0, -0.86), Vector2(0.38, -0.86)])
		"wave":
			for row in 2:
				var y := 0.28 - row * 0.56
				for i in 6:
					var x0 := -0.9 + i * 0.3
					s.append([Vector2(x0, y + 0.16 * sin(i * PI * 0.5)), Vector2(x0 + 0.3, y + 0.16 * sin((i + 1) * PI * 0.5))])
		"crown":
			var pts := [Vector2(-0.8, -0.55), Vector2(-0.8, 0.35), Vector2(-0.4, -0.05), Vector2(0, 0.7), Vector2(0.4, -0.05), Vector2(0.8, 0.35), Vector2(0.8, -0.55)]
			for i in pts.size() - 1:
				s.append([pts[i], pts[i + 1]])
			s.append([Vector2(-0.8, -0.55), Vector2(0.8, -0.55)])
	return s


static func _circle(c: Vector2, r: float, n: int) -> Array:
	return _arc(c, r, 0.0, TAU, n)


static func _arc(c: Vector2, r: float, a0: float, a1: float, n: int) -> Array:
	var s: Array = []
	for i in n:
		var t0 := lerpf(a0, a1, float(i) / n)
		var t1 := lerpf(a0, a1, float(i + 1) / n)
		s.append([c + Vector2(cos(t0), sin(t0)) * r, c + Vector2(cos(t1), sin(t1)) * r])
	return s


## Сетка штрихов знака в плоскости XY (лицо +Z), размер size м, толщина штриха th.
static func stroke_kit(g: String, size: float, th: float = 0.035) -> MeshKit:
	var kit := MeshKit.new()
	var half := size * 0.5
	for seg in strokes(g):
		var a: Vector2 = seg[0] * half
		var b: Vector2 = seg[1] * half
		var mid := (a + b) * 0.5
		var len_ := a.distance_to(b) + th
		var ang := atan2(b.y - a.y, b.x - a.x)
		kit.box(Transform3D(Basis(Vector3(0, 0, 1), ang), Vector3(mid.x, mid.y, 0.0)), Vector3(len_, th, th * 0.8), Color(1, 1, 1))
	return kit


## Материал штрихов: тёмная резьба, которая светится по glow.
static func glow_material(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.12, 0.11, 0.1)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 0.0
	m.roughness = 0.6
	return m


## Каменная пластина со знаком; засечки notches (0–3) — номер кольца двери. Узел: «Камень», «Штрихи» (материал glow).
static func plate(g: String, size: float, col: Color, glow: float, notches: int = 0) -> Node3D:
	var root := Node3D.new()
	var kit := MeshKit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(g)
	StoneKit.block(kit, Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.05)), Vector3(size * 1.35, size * 1.35, 0.1), StoneKit.STONE.darkened(0.12), rng, 0.03)
	root.add_child(CaveLook.mason_instance(kit, "Камень"))
	var st := stroke_kit(g, size)
	for i in notches:
		st.box(Transform3D(Basis.IDENTITY, Vector3((i - (notches - 1) * 0.5) * size * 0.16, -size * 0.6, 0.0)), Vector3(size * 0.06, size * 0.14, 0.03), Color.WHITE)
	var mi := st.instance("Штрихи")
	var mat := glow_material(col)
	mat.emission_energy_multiplier = glow * 3.0
	mi.material_override = mat
	mi.position.z = 0.005
	root.add_child(mi)
	return root


static func set_glow(plate_node: Node, glow: float) -> void:
	var mi := plate_node.get_node_or_null("Штрихи") as MeshInstance3D
	if mi != null and mi.material_override is StandardMaterial3D:
		(mi.material_override as StandardMaterial3D).emission_energy_multiplier = glow * 3.0

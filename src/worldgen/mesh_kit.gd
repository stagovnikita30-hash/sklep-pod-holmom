class_name MeshKit
extends RefCounted
## Сборщик простой геометрии с цветом вершин (дома, мосты, ориентиры, лошадь): коробки, призмы крыш, цилиндры, конусы.
## Всё собирается в один ArrayMesh — один вызов отрисовки на постройку. Нормали плоские (каждая грань своя),
## так рубленые формы читаются издалека. Своё, без чужих ассетов (GAME_BIBLE §1).

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var cols := PackedColorArray()


func is_empty() -> bool:
	return verts.is_empty()


## Треугольник (обход против часовой, если смотреть снаружи).
func tri(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		return
	n = n.normalized()
	verts.append_array([a, c, b])      # Godot: передняя грань — по часовой стрелке
	norms.append_array([n, n, n])
	cols.append_array([col, col, col])


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	tri(a, b, c, col)
	tri(a, c, d, col)


## Коробка: xf — положение и поворот центра, size — полные размеры.
func box(xf: Transform3D, size: Vector3, col: Color, top_col: Color = Color(0, 0, 0, 0)) -> void:
	var h := size * 0.5
	var p := [
		xf * Vector3(-h.x, -h.y, -h.z), xf * Vector3(h.x, -h.y, -h.z), xf * Vector3(h.x, -h.y, h.z), xf * Vector3(-h.x, -h.y, h.z),
		xf * Vector3(-h.x, h.y, -h.z), xf * Vector3(h.x, h.y, -h.z), xf * Vector3(h.x, h.y, h.z), xf * Vector3(-h.x, h.y, h.z)]
	var tc := top_col if top_col.a > 0.0 else col
	quad(p[4], p[7], p[6], p[5], tc)        # верх
	quad(p[0], p[1], p[2], p[3], col.darkened(0.25))   # низ
	quad(p[3], p[2], p[6], p[7], col)       # +z
	quad(p[1], p[0], p[4], p[5], col)       # −z
	quad(p[2], p[1], p[5], p[6], col.darkened(0.06))   # +x
	quad(p[0], p[3], p[7], p[4], col.darkened(0.06))   # −x


## Коробка по центру и размеру без поворота (частый случай).
func cube(center: Vector3, size: Vector3, col: Color, top_col: Color = Color(0, 0, 0, 0)) -> void:
	box(Transform3D(Basis.IDENTITY, center), size, col, top_col)


## Двускатная крыша: основание w×d на высоте 0 в осях xf, конёк вдоль X высотой h, свес over со всех сторон.
## Фронтоны (треугольники стен) — цветом wall_col, если он задан.
func gable_roof(xf: Transform3D, w: float, d: float, h: float, over: float, col: Color, wall_col: Color = Color(0, 0, 0, 0), thick: float = 0.22) -> void:
	var hw := w * 0.5 + over
	var hd := d * 0.5 + over
	var drop := h * over / (d * 0.5)              # свес уходит ниже стены по уклону
	var ridge_l := xf * Vector3(-hw, h, 0.0)
	var ridge_r := xf * Vector3(hw, h, 0.0)
	var el_f := xf * Vector3(-hw, -drop, hd)
	var er_f := xf * Vector3(hw, -drop, hd)
	var el_b := xf * Vector3(-hw, -drop, -hd)
	var er_b := xf * Vector3(hw, -drop, -hd)
	quad(el_f, er_f, ridge_r, ridge_l, col)               # скат к +z
	quad(er_b, el_b, ridge_l, ridge_r, col.darkened(0.08)) # скат к −z
	var up := xf.basis * Vector3(0, -thick, 0)
	quad(el_f + up, ridge_l + up, ridge_r + up, er_f + up, col.darkened(0.45))   # исподы скатов
	quad(er_b + up, ridge_r + up, ridge_l + up, el_b + up, col.darkened(0.45))
	quad(el_f, el_f + up, er_f + up, er_f, col.darkened(0.3))                     # торцы свеса
	quad(er_b, er_b + up, el_b + up, el_b, col.darkened(0.3))
	if wall_col.a > 0.0:
		var w2 := w * 0.5
		var d2 := d * 0.5
		tri(xf * Vector3(w2, 0, d2), xf * Vector3(w2, 0, -d2), xf * Vector3(w2, h * (1.0 - 0.0), 0), wall_col.darkened(0.06))
		tri(xf * Vector3(-w2, 0, -d2), xf * Vector3(-w2, 0, d2), xf * Vector3(-w2, h, 0), wall_col.darkened(0.06))


## Шатровая (пирамидальная) крыша: квадрат/прямоугольник w×d, вершина на высоте h, свес over.
func pyramid_roof(xf: Transform3D, w: float, d: float, h: float, over: float, col: Color) -> void:
	var hw := w * 0.5 + over
	var hd := d * 0.5 + over
	var drop := h * over / (minf(w, d) * 0.5)
	var top := xf * Vector3(0, h, 0)
	var c := [xf * Vector3(-hw, -drop, hd), xf * Vector3(hw, -drop, hd), xf * Vector3(hw, -drop, -hd), xf * Vector3(-hw, -drop, -hd)]
	for i in 4:
		tri(c[i], c[(i + 1) % 4], top, col.darkened(0.05 * i))
	quad(c[3], c[2], c[1], c[0], col.darkened(0.5))


## Цилиндр (или усечённый конус) вдоль оси Y узла xf: от y=0 до y=h.
func cylinder(xf: Transform3D, r0: float, r1: float, h: float, segs: int, col: Color, caps: bool = true) -> void:
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var b0 := xf * Vector3(cos(a0) * r0, 0, sin(a0) * r0)
		var b1 := xf * Vector3(cos(a1) * r0, 0, sin(a1) * r0)
		var t0 := xf * Vector3(cos(a0) * r1, h, sin(a0) * r1)
		var t1 := xf * Vector3(cos(a1) * r1, h, sin(a1) * r1)
		var c := col.darkened(0.12 * (0.5 + 0.5 * sin(a0 * 1.0 + 0.6)))
		quad(b1, b0, t0, t1, c)
		if caps:
			if r1 > 0.001:
				tri(xf * Vector3(0, h, 0), t1, t0, col)
			tri(xf * Vector3(0, 0, 0), b0, b1, col.darkened(0.3))


func cone(xf: Transform3D, r: float, h: float, segs: int, col: Color) -> void:
	cylinder(xf, r, 0.0, h, segs, col, true)


## «Комок» листвы/камня: ромбовидный многогранник с неровностью (для крон, валунов, пучков).
func blob(center: Vector3, radius: Vector3, col: Color, rng: RandomNumberGenerator, rings: int = 3, segs: int = 6) -> void:
	var pts: Array = []
	for j in rings + 1:
		var row: Array = []
		var v := PI * j / rings
		for i in segs:
			var u := TAU * i / segs + (0.5 if j % 2 == 1 else 0.0) * TAU / segs
			var k := 1.0 if j == 0 or j == rings else rng.randf_range(0.82, 1.12)
			row.append(center + Vector3(sin(v) * cos(u) * radius.x, cos(v) * radius.y, sin(v) * sin(u) * radius.z) * k)
		pts.append(row)
	for j in rings:
		for i in segs:
			var a: Vector3 = pts[j][i]
			var b: Vector3 = pts[j][(i + 1) % segs]
			var c: Vector3 = pts[j + 1][(i + 1) % segs]
			var d: Vector3 = pts[j + 1][i]
			var shade := col.lightened(0.08) if j == 0 else (col.darkened(0.18) if j == rings - 1 else col)
			quad(a, b, c, d, shade)


## Гладкий эллипсоид (без случайной неровности, в отличие от blob): тело, голова, суставы. xf — центр и поворот.
func ellipsoid(xf: Transform3D, radius: Vector3, col: Color, rings: int = 6, segs: int = 10) -> void:
	var pts: Array = []
	for j in rings + 1:
		var row: Array = []
		var v := PI * j / rings
		for i in segs:
			var u := TAU * i / segs
			row.append(xf * Vector3(sin(v) * cos(u) * radius.x, cos(v) * radius.y, sin(v) * sin(u) * radius.z))
		pts.append(row)
	for j in rings:
		var shade := col.lightened(0.06 * (1.0 - float(j) / rings)).darkened(0.16 * float(j) / rings)
		for i in segs:
			quad(pts[j][i], pts[j][(i + 1) % segs], pts[j + 1][(i + 1) % segs], pts[j + 1][i], shade)


## Добавить другой набор, сдвинув его на xf.
func append_kit(other: MeshKit, xf: Transform3D = Transform3D.IDENTITY) -> void:
	for i in other.verts.size():
		verts.append(xf * other.verts[i])
		norms.append((xf.basis * other.norms[i]).normalized())
		cols.append(other.cols[i])


func commit() -> ArrayMesh:
	var m := ArrayMesh.new()
	if verts.is_empty():
		return m
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## Общий материал «цвет из вершин» — один на все постройки (меньше переключений).
static var _mat: StandardMaterial3D


static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 0.92
		_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED     # страховка от перепутанного обхода граней
	return _mat


## Готовый узел с сеткой из набора.
func instance(name_: String = "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if name_ != "":
		mi.name = name_
	mi.mesh = commit()
	mi.material_override = material()
	return mi

class_name FoliageMeshes
extends RefCounted
## Сетки растительности, собранные кодом (FOLIAGE_AND_AMBIENCE.md §2) — без текстур и чужих ассетов.
## Пучок — 5–10 изогнутых многосегментных травинок из одной точки (не плоский крест-карточка): у каждой травинки
## поперечный излом-«желобок» (3 вершины в ряду), сужение к острию, свой наклон и изгиб. Высота пучка — 1 (масштаб
## по Y задаёт экземпляр), ширина — в метрах.
##
## Атрибуты для шейдера foliage_grass.gdshader: UV.x — поперёк (0..1), UV.y — доля высоты травинки (0 корень, 1 кончик);
## UV2.x — случайное травинки (оттенок, дрожь), UV2.y — метка: 0 травинка, 1 метёлка/початок/лепесток, 0,5 — серединка цветка.
## Цвет вершин — белый: цвет экземпляра (MultiMesh) приходит в шейдер как есть.
##
## lod 0 — ближняя зона (полные пучки), lod 1 — средняя (меньше травинок и сегментов, без излома).

static var _cache := {}


## Спрайты капитана (этап 9): art/foliage/foliage_<вид>.png — пучок из скрещённых карточек с этой текстурой
## (FOLIAGE_AND_AMBIENCE.md §17). Нет файла — пучок травинок, как раньше.
const SPRITE_DIR := "res://art/foliage/"


static func sprite_path(kind: String) -> String:
	var p := SPRITE_DIR + "foliage_" + kind + ".png"
	return p if ResourceLoader.exists(p) else ""


## Пучок-карточки: lod 0 — 3 плоскости через 60°, lod 1 — 2 крест-накрест; высота 1, ширина — по пропорции спрайта
## (aspect = ширина/высота) × width_mul. По 3 сегмента в высоту, чтобы ветер и приминание гнули плавно.
## UV.x — поперёк (0..1), UV.y — доля высоты (0 корень, 1 верх), UV2.x — случайное плоскости, UV2.y = 0.
static func card_clump(kind: String, lod: int, aspect: float, width_mul: float = 1.0) -> ArrayMesh:
	var key := "card_%s_%d_%.3f_%.2f" % [kind, lod, aspect, width_mul]
	if _cache.has(key):
		return _cache[key]
	var b := _Builder.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind) + 31
	var n := 3 if lod == 0 else 2
	var w := aspect * width_mul
	var segs := 3 if lod == 0 else 2
	var a0 := rng.randf() * PI
	for i in n:
		var a := a0 + PI * i / n
		var side := Vector3(cos(a), 0.0, sin(a))
		var nrm := side.cross(Vector3.UP).normalized()
		var rnd := rng.randf()
		var base := b.v.size()
		for r in segs + 1:
			var t := float(r) / segs
			for c in 2:
				var x := (float(c) - 0.5) * w
				var p := side * x + Vector3.UP * t
				b._add(p, (nrm + Vector3.UP * 0.6).normalized(), Vector2(float(c), t), Vector2(rnd, 0.0))
		for r in segs:
			var i0 := base + r * 2
			b._quad(i0, i0 + 1, i0 + 3, i0 + 2)
	var m := b.commit()
	m.custom_aabb = AABB(Vector3(-w, -0.2, -w), Vector3(2.0 * w, 1.5, 2.0 * w))
	_cache[key] = m
	return m


static func clump(kind: String, lod: int, variant: int = 0) -> ArrayMesh:
	var key := "%s_%d_%d" % [kind, lod, variant]
	if _cache.has(key):
		return _cache[key]
	var b := _Builder.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind) + variant * 977
	match kind:
		"tall":
			_tall(b, rng, lod)
		"reed":
			_reed(b, rng, lod)
		"flower":
			_flower(b, rng, lod)
		"fern":
			_fern(b, rng, lod)
		_:
			_grass(b, rng, lod)
	var m := b.commit()
	m.custom_aabb = AABB(Vector3(-0.9, -0.2, -0.9), Vector3(1.8, 1.5, 1.8))
	_cache[key] = m
	return m


## Луговой пучок: 10 травинок (средняя зона — 5), 4 сегмента (2), веером от центра.
static func _grass(b: _Builder, rng: RandomNumberGenerator, lod: int) -> void:
	var n := 10 if lod == 0 else 5
	for i in n:
		var a := TAU * (i + rng.randf() * 0.6) / n
		var dir := Vector2(cos(a), sin(a))
		var root := Vector3(dir.x, 0, dir.y) * rng.randf_range(0.0, 0.07)
		b.blade(root, dir, rng.randf_range(0.07, 0.3), rng.randf_range(0.55, 1.0), rng.randf_range(0.022, 0.034),
			4 if lod == 0 else 2, lod == 0, rng.randf_range(-0.5, 0.5), rng.randf(), 0.0, 1.6)


## Высокая луговая трава: 8 тонких травинок (5) и 2 стебля с метёлками (1) — читается как «дикая поляна».
static func _tall(b: _Builder, rng: RandomNumberGenerator, lod: int) -> void:
	var n := 8 if lod == 0 else 5
	for i in n:
		var a := TAU * (i + rng.randf() * 0.7) / n
		var dir := Vector2(cos(a), sin(a))
		var root := Vector3(dir.x, 0, dir.y) * rng.randf_range(0.0, 0.09)
		b.blade(root, dir, rng.randf_range(0.1, 0.34), rng.randf_range(0.62, 0.95), rng.randf_range(0.016, 0.026),
			5 if lod == 0 else 2, lod == 0, rng.randf_range(-0.6, 0.6), rng.randf(), 0.0, 1.8)
	for k in (2 if lod == 0 else 1):
		var a := rng.randf() * TAU
		var dir := Vector2(cos(a), sin(a))
		var lean := rng.randf_range(0.05, 0.16)
		var top := b.blade(Vector3.ZERO, dir, lean, rng.randf_range(0.92, 1.04), 0.006, 4 if lod == 0 else 2, false, 0.0,
			rng.randf(), 0.0, 1.5)
		# метёлка: узкие колоски вдоль верхушки стебля, слегка отогнутые в стороны и свисающие
		var bits := 9 if lod == 0 else 4
		for j in bits:
			var u := float(j) / bits
			var p := top - Vector3(dir.x, 0, dir.y) * lean * 0.2 * u - Vector3.UP * 0.2 * u
			var side := Vector3(cos(a + j * 2.4), 0, sin(a + j * 2.4))
			var along := (Vector3.UP * 0.75 + side * 0.45 - Vector3(dir.x, 0, dir.y) * 0.2).normalized()
			b.diamond(p + along * 0.03, side.cross(Vector3.UP).normalized() * 0.008, along * 0.032, rng.randf(), 1.0)


## Камыш и осока: прямые тонкие листья (лёгкий наклон) и 1–2 стебля с бурыми початками.
static func _reed(b: _Builder, rng: RandomNumberGenerator, lod: int) -> void:
	var n := 7 if lod == 0 else 4
	for i in n:
		var a := TAU * (i + rng.randf()) / n
		var dir := Vector2(cos(a), sin(a))
		var root := Vector3(dir.x, 0, dir.y) * rng.randf_range(0.0, 0.1)
		b.blade(root, dir, rng.randf_range(0.03, 0.16), rng.randf_range(0.7, 1.0), rng.randf_range(0.012, 0.02),
			3 if lod == 0 else 2, lod == 0, rng.randf_range(-0.3, 0.3), rng.randf(), 0.0, 2.2)
	for k in (2 if lod == 0 else 1):
		var a := rng.randf() * TAU
		var dir := Vector2(cos(a), sin(a))
		var top := b.blade(Vector3(dir.x, 0, dir.y) * 0.03, dir, 0.03, rng.randf_range(0.88, 1.0), 0.005, 3 if lod == 0 else 2,
			false, 0.0, rng.randf(), 0.0, 1.5)
		b.cylinder(top - Vector3.UP * 0.17, 0.028, 0.14, 5 if lod == 0 else 4, rng.randf(), 1.0)


## Кучка из 3 цветов: стебель, два листика у земли, головка — 6 лепестков (метка 1, цвет экземпляра) и серединка.
static func _flower(b: _Builder, rng: RandomNumberGenerator, lod: int) -> void:
	for k in 3:
		var a := TAU * k / 3.0 + rng.randf() * 0.8
		var dir := Vector2(cos(a), sin(a))
		var root := Vector3(dir.x, 0, dir.y) * rng.randf_range(0.03, 0.11)
		var h := rng.randf_range(0.7, 1.0)
		var top := b.blade(root, dir, rng.randf_range(0.03, 0.1), h, 0.007, 3 if lod == 0 else 2, false, 0.0, rng.randf(), 0.0, 1.4)
		if lod == 0:
			for j in 2:
				var la := a + (j - 0.5) * 2.2
				b.blade(root, Vector2(cos(la), sin(la)), 0.12, 0.28, 0.02, 2, true, 0.0, rng.randf(), 0.0, 1.3)
		var petals := 6 if lod == 0 else 4
		var pr := rng.randf_range(0.035, 0.055)
		var tilt := Vector3(dir.x, 0, dir.y) * 0.25
		var up := (Vector3.UP + tilt).normalized()
		var ax := up.cross(Vector3(dir.x, 0, dir.y)).normalized()
		var az := ax.cross(up).normalized()
		for j in petals:
			var pa := TAU * j / petals
			var pd := ax * cos(pa) + az * sin(pa)
			var pd2 := ax * cos(pa + 0.45) + az * sin(pa + 0.45)
			var pd3 := ax * cos(pa - 0.45) + az * sin(pa - 0.45)
			b.tri(top, top + pd2 * pr * 0.8 + up * 0.008, top + pd * pr + up * 0.012, up, 1.0)
			b.tri(top, top + pd * pr + up * 0.012, top + pd3 * pr * 0.8 + up * 0.008, up, 1.0)
		b.diamond(top + up * 0.012, ax * pr * 0.32, az * pr * 0.32, 0.5, 0.5)


## Папоротник: 7 вай (5), сильно выгнутых наружу; край вайи — зубчатый (ширина скачет по длине), с изломом.
static func _fern(b: _Builder, rng: RandomNumberGenerator, lod: int) -> void:
	var n := 7 if lod == 0 else 5
	for i in n:
		var a := TAU * (i + rng.randf() * 0.5) / n
		var dir := Vector2(cos(a), sin(a))
		b.frond(Vector3(dir.x, 0, dir.y) * 0.04, dir, rng.randf_range(0.45, 0.7), rng.randf_range(0.6, 0.9),
			rng.randf_range(0.06, 0.085), 8 if lod == 0 else 4, lod == 0, rng.randf())


# ---------------------------------------------------------------- сборщик

class _Builder:
	var v := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()

	func _add(p: Vector3, n: Vector3, a: Vector2, b: Vector2) -> int:
		v.append(p)
		nrm.append(n)
		uv.append(a)
		uv2.append(b)
		return v.size() - 1

	## Травинка от root по направлению dir (по земле): наклон lean (м на кончике при высоте 1), высота h, полуширина w,
	## segs сегментов, fold — поперечный излом, twist — поворот плоскости, rnd — случайное, flag — метка, pw — изгиб.
	## Возвращает точку кончика.
	func blade(root: Vector3, dir: Vector2, lean: float, h: float, w: float, segs: int, fold: bool, twist: float,
			rnd: float, flag: float, pw: float) -> Vector3:
		var d3 := Vector3(dir.x, 0, dir.y)
		var side := Vector3(-dir.y, 0, dir.x).rotated(Vector3.UP, twist)
		var rows: Array = []
		var tip := Vector3.ZERO
		for j in segs + 1:
			var u := float(j) / segs
			var c := root + d3 * lean * pow(u, pw) + Vector3.UP * h * u * (1.0 - 0.3 * lean * lean * u)
			if j == segs:
				tip = c
				break
			var c2 := root + d3 * lean * pow(minf(u + 0.05, 1.0), pw) + Vector3.UP * h * minf(u + 0.05, 1.0)
			var tg := (c2 - c).normalized()
			var fn := side.cross(tg).normalized()
			if fn.dot(d3 + Vector3.UP * 0.3) < 0.0:
				fn = -fn
			var soft := (fn * 0.5 + Vector3.UP * 0.45 + d3 * 0.3).normalized()
			var ww := w * pow(1.0 - u, 0.65) * (0.8 + 0.2 * sin(u * PI))
			var row := []
			row.append(_add(c - side * ww, (soft - side * 0.35).normalized(), Vector2(0, u), Vector2(rnd, flag)))
			if fold:
				row.append(_add(c + fn * ww * 0.35, soft, Vector2(0.5, u), Vector2(rnd, flag)))
			row.append(_add(c + side * ww, (soft + side * 0.35).normalized(), Vector2(1, u), Vector2(rnd, flag)))
			rows.append(row)
		var ti := _add(tip, (d3 * 0.3 + Vector3.UP).normalized(), Vector2(0.5, 1.0), Vector2(rnd, flag))
		for j in rows.size():
			var ra: Array = rows[j]
			if j + 1 < rows.size():
				var rb: Array = rows[j + 1]
				for k in ra.size() - 1:
					_quad(ra[k], rb[k], rb[k + 1], ra[k + 1])
			else:
				for k in ra.size() - 1:
					_tri_i(ra[k], ti, ra[k + 1])
		return tip

	## Вайя папоротника: как травинка, но выгнута дугой и с зубчатым краем.
	func frond(root: Vector3, dir: Vector2, reach: float, h: float, w: float, segs: int, fold: bool, rnd: float) -> void:
		var d3 := Vector3(dir.x, 0, dir.y)
		var side := Vector3(-dir.y, 0, dir.x)
		var rows: Array = []
		var pts: Array = []
		for j in segs + 1:
			var u := float(j) / segs
			pts.append(root + d3 * reach * u + Vector3.UP * h * sin(u * PI * 0.62) * (1.0 - 0.35 * u * u))
		for j in segs:
			var u := float(j) / segs
			var c: Vector3 = pts[j]
			var tg: Vector3 = ((pts[j + 1] as Vector3) - c).normalized()
			var fn := side.cross(tg).normalized()
			if fn.y < 0.0:
				fn = -fn
			var soft := (fn * 0.6 + Vector3.UP * 0.4).normalized()
			var ww := w * pow(sin(PI * minf(u * 1.08 + 0.06, 1.0)), 0.7) * (0.62 + 0.38 * absf(sin(u * 23.0)))
			var row := []
			row.append(_add(c - side * ww, (soft - side * 0.3).normalized(), Vector2(0, u), Vector2(rnd, 0.0)))
			if fold:
				row.append(_add(c + fn * ww * 0.25, soft, Vector2(0.5, u), Vector2(rnd, 0.0)))
			row.append(_add(c + side * ww, (soft + side * 0.3).normalized(), Vector2(1, u), Vector2(rnd, 0.0)))
			rows.append(row)
		var ti := _add(pts[segs], Vector3.UP, Vector2(0.5, 1.0), Vector2(rnd, 0.0))
		for j in rows.size():
			var ra: Array = rows[j]
			if j + 1 < rows.size():
				var rb: Array = rows[j + 1]
				for k in ra.size() - 1:
					_quad(ra[k], rb[k], rb[k + 1], ra[k + 1])
			else:
				for k in ra.size() - 1:
					_tri_i(ra[k], ti, ra[k + 1])

	## Ромбик (2 треугольника) с центром p и полуосями a, b; UV.y = 1 (кончик).
	func diamond(p: Vector3, a: Vector3, b: Vector3, rnd: float, flag: float) -> void:
		var n := a.cross(b).normalized()
		if n.y < 0.0:
			n = -n
		var i0 := _add(p - a, n, Vector2(0, 1), Vector2(rnd, flag))
		var i1 := _add(p + b, n, Vector2(0.5, 1), Vector2(rnd, flag))
		var i2 := _add(p + a, n, Vector2(1, 1), Vector2(rnd, flag))
		var i3 := _add(p - b, n, Vector2(0.5, 1), Vector2(rnd, flag))
		_tri_i(i0, i1, i2)
		_tri_i(i0, i2, i3)

	func tri(a: Vector3, b: Vector3, c: Vector3, n: Vector3, flag: float) -> void:
		var i0 := _add(a, n, Vector2(0.5, 1), Vector2(0.5, flag))
		var i1 := _add(b, n, Vector2(0, 1), Vector2(0.5, flag))
		var i2 := _add(c, n, Vector2(1, 1), Vector2(0.5, flag))
		_tri_i(i0, i1, i2)

	## Початок камыша: цилиндр высотой h от точки p вверх.
	func cylinder(p: Vector3, r: float, h: float, segs: int, rnd: float, flag: float) -> void:
		var ring0: Array = []
		var ring1: Array = []
		for i in segs:
			var a := TAU * i / segs
			var o := Vector3(cos(a), 0, sin(a))
			ring0.append(_add(p + o * r * 0.8, o, Vector2(0, 0.97), Vector2(rnd, flag)))
			ring1.append(_add(p + o * r + Vector3.UP * h, o, Vector2(0, 1.0), Vector2(rnd, flag)))
		for i in segs:
			var j := (i + 1) % segs
			_quad(ring0[i], ring1[i], ring1[j], ring0[j])
		var top := _add(p + Vector3.UP * (h + 0.03), Vector3.UP, Vector2(0.5, 1.0), Vector2(rnd, flag))
		for i in segs:
			_tri_i(ring1[i], top, ring1[(i + 1) % segs])

	func _quad(a: int, b: int, c: int, d: int) -> void:
		idx.append_array([a, b, c, a, c, d])

	func _tri_i(a: int, b: int, c: int) -> void:
		idx.append_array([a, b, c])

	func commit() -> ArrayMesh:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = nrm
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_TEX_UV2] = uv2
		var cols := PackedColorArray()
		cols.resize(v.size())
		cols.fill(Color.WHITE)
		arr[Mesh.ARRAY_COLOR] = cols
		arr[Mesh.ARRAY_INDEX] = idx
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return m


## Треугольников в сетке (для отчёта и тестов).
static func tri_count(m: ArrayMesh) -> int:
	var n := 0
	for si in m.get_surface_count():
		var a := m.surface_get_arrays(si)
		var ind: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		n += ind.size() / 3 if not ind.is_empty() else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return n

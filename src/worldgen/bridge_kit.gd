class_name BridgeKit
extends RefCounted
## Мосты через реку и разлом (WORLD_GEN_PLAN.md §5). Генератор дорог отдаёт концы a и b — точки дороги на берегах,
## уже выровненные по высоте (насыпь у низкого берега, уклон настила ≤ max_deck_grade). Здесь мост собирается по ним:
##   stone  — каменный, 1–2 арки, быки до дна, парапеты; настил чуть горбится (arch_rise);
##   timber — бревенчатый на сваях через 6 м, перила из жердей;
##   rope   — подвесной через разлом: доски, верёвочные поручни, столбы на краях; настил провисает (rope_sag).
## Настил заходит на берег на overlap и лежит вровень с дорогой (+6 см) — стык без ступеньки.
## Столкновения: верх настила — одна сплошная трёхмерная поверхность (без щелей между досками), поручни/парапеты — коробки.

const STONE := Color(0.55, 0.53, 0.49)
const STONE_DARK := Color(0.40, 0.38, 0.35)
const DECK_ROAD := Color(0.50, 0.42, 0.30)
const WOOD := Color(0.44, 0.31, 0.19)
const WOOD_DARK := Color(0.30, 0.21, 0.13)
const ROPE := Color(0.62, 0.53, 0.36)
const LIFT := 0.06


static func build(br: Dictionary, t: OverworldTerrain, cfg: Dictionary) -> StaticBody3D:
	var a: Vector3 = br["a"]
	var b: Vector3 = br["b"]
	var kind := str(br["kind"])
	var span := float(br["span"])
	var w := float(br.get("width", cfg.get("deck_width", 4.0)))
	var ov := float(cfg.get("overlap", 2.0))
	var rail_h := float(cfg.get("rail_h", 1.1))
	var mid := (a + b) * 0.5
	var fwd := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
	var side := Vector3(-fwd.z, 0.0, fwd.x)
	var body := StaticBody3D.new()
	body.name = "Мост_%s_%s" % [kind, str(br.get("road", ""))]
	body.collision_layer = Player.LAYER_WORLD
	body.collision_mask = 0
	body.position = mid
	body.set_meta("bridge", br)
	var rise := 0.0
	match kind:
		"stone":
			rise = minf(span * float(cfg.get("arch_rise", 0.07)), 1.6)
		"rope":
			rise = -span * float(cfg.get("rope_sag", 0.035))
	# отсчёты вдоль моста: s от −ov/span до 1 + ov/span
	var s0 := -ov / span
	var s1 := 1.0 + ov / span
	var n := maxi(8, int(ceil((s1 - s0) * span / 1.2)))
	var ss := PackedFloat32Array()
	var cs := PackedVector3Array()           # центр верха настила (локально к mid)
	for k in n + 1:
		var s := lerpf(s0, s1, float(k) / n)
		var sc := clampf(s, 0.0, 1.0)
		var y := lerpf(a.y, b.y, sc) + rise * 4.0 * sc * (1.0 - sc) + LIFT
		var p := a + fwd * (s * span)
		if s < 0.0 or s > 1.0:                       # заход на берег: от конца моста плавно к земле — без порога
			var kb := s / s0 if s < 0.0 else (s - 1.0) / (s1 - 1.0)
			y = lerpf(y, t.height(p.x, p.z) + LIFT, kb)
		ss.append(s)
		cs.append(Vector3(p.x, y, p.z) - mid)
	var kit := MeshKit.new()
	_deck_collision(body, cs, side, w)
	var mid_id := str(ModelFit.cfg().get("bridges", {}).get(kind, ""))
	var model := mid_id != "" and ModelOverrides.has(mid_id)      # своя модель (этап 9): вид — она, столкновения — свои
	var vkit := MeshKit.new() if model and kind != "timber" else kit
	match kind:
		"stone":
			_stone(vkit, body, cs, ss, side, w, rail_h, t, mid, span)
		"timber":
			_timber(kit, body, cs, ss, side, w, rail_h, t, mid, span, not model)
		_:
			_rope(vkit, body, cs, ss, side, w, rail_h, t, mid, span)
	if not kit.is_empty():
		body.add_child(kit.instance("Вид"))
	if model:
		body.add_child(_bent_model(mid_id, kind, cs, ss, side, w, span))
	return body


## Своя модель моста, изогнутая по настилу: в файле длина вдоль X, верх настила — y = 0 (tools/blender/prep_prop.py deck=1).
## Длина растягивается на мост (каменный и бревенчатый — от берега до берега с заходом, кусками по tile м; подвесной —
## между столбами), каждая вершина поднимается на высоту настила в своём месте — модель ложится ровно на столкновения.
static func _bent_model(id: String, kind: String, cs: PackedVector3Array, ss: PackedFloat32Array, side: Vector3, w: float, span: float) -> MeshInstance3D:
	var src := ModelFit.mesh(id)
	var ab := src.get_aabb()
	var s_a := ss[0]
	var s_b := ss[ss.size() - 1]
	if kind == "rope":
		s_a = 0.0
		s_b = 1.0
	var tile := float(ModelFit.cfg().get("tile", {}).get(id, 0.0))
	var tiles := 1 if tile <= 0.0 else maxi(1, int(round((s_b - s_a) * span / tile)))
	var kz := w / float(ModelFit.cfg().get("bridge_width", 4.0))
	var out := ArrayMesh.new()
	for ti in tiles:
		for si in src.get_surface_count():
			var arrs := src.surface_get_arrays(si)
			var v: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
			var nr: PackedVector3Array = arrs[Mesh.ARRAY_NORMAL] if arrs[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
			for i in v.size():
				var p := v[i]
				var u := (p.x - ab.position.x) / ab.size.x
				var s := lerpf(s_a, s_b, (ti + u) / tiles)
				var c := _deck_at(cs, ss, s)
				v[i] = c + Vector3.UP * p.y + side * (p.z * kz)
				if not nr.is_empty():
					var tg := (_deck_at(cs, ss, s + 0.01) - _deck_at(cs, ss, s - 0.01)).normalized()
					var up := side.cross(tg).normalized()
					var n := nr[i]
					nr[i] = (tg * n.x + up * n.y + side * n.z).normalized()
			arrs[Mesh.ARRAY_VERTEX] = v
			if not nr.is_empty():
				arrs[Mesh.ARRAY_NORMAL] = nr
			arrs[Mesh.ARRAY_TANGENT] = null
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrs)
			out.surface_set_material(out.get_surface_count() - 1, src.surface_get_material(si))
	var mi := MeshInstance3D.new()
	mi.name = "Модель_" + id
	mi.mesh = out
	return mi


## Верх настила по отсчёту s (отсчёты ss равномерны): между соседними точками — по прямой, за краями — крайняя.
static func _deck_at(cs: PackedVector3Array, ss: PackedFloat32Array, s: float) -> Vector3:
	var n := cs.size() - 1
	var f := clampf((s - ss[0]) / (ss[n] - ss[0]) * n, 0.0, float(n))
	var i := mini(int(f), n - 1)
	return cs[i].lerp(cs[i + 1], f - i)


## Сплошной верх настила для столкновений: лента из треугольников по отсчётам.
static func _deck_collision(body: StaticBody3D, cs: PackedVector3Array, side: Vector3, w: float) -> void:
	var faces := PackedVector3Array()
	var hw := side * (w * 0.5)
	for k in cs.size() - 1:
		var l0 := cs[k] - hw
		var r0 := cs[k] + hw
		var l1 := cs[k + 1] - hw
		var r1 := cs[k + 1] + hw
		faces.append_array([l0, l1, r1, l0, r1, r0])
	var sh := ConcavePolygonShape3D.new()
	sh.set_faces(faces)
	sh.backface_collision = true
	var col := CollisionShape3D.new()
	col.name = "Настил"
	col.shape = sh
	body.add_child(col)


## Грань с нормалью наружу (out): порядок вершин подбирается сам.
static func _face(kit: MeshKit, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, col: Color, out: Vector3) -> void:
	if (p1 - p0).cross(p2 - p0).dot(out) >= 0.0:
		kit.quad(p0, p1, p2, p3, col)
	else:
		kit.quad(p0, p3, p2, p1, col)


## Коробка вдоль отрезка p0→p1 (с наклоном): ширина поперёк thick, высота h над линией.
static func _beam(kit: MeshKit, body: StaticBody3D, p0: Vector3, p1: Vector3, side: Vector3, thick: float, h: float, col: Color, collide: bool) -> void:
	var z := (p1 - p0)
	var length := z.length()
	if length < 0.01:
		return
	z /= length
	var x := side.normalized()
	var y := z.cross(x).normalized()
	var basis := Basis(x, y, z)
	var center := (p0 + p1) * 0.5 + y * (h * 0.5)
	var size := Vector3(thick, h, length + 0.02)
	kit.box(Transform3D(basis, center), size, col)
	if collide:
		var c := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		c.shape = bs
		c.transform = Transform3D(basis, center)
		body.add_child(c)


static func _ground(t: OverworldTerrain, mid: Vector3, p: Vector3) -> float:
	return t.height(p.x + mid.x, p.z + mid.z) - mid.y


# ---------------------------------------------------------------- каменный

static func _stone(kit: MeshKit, body: StaticBody3D, cs: PackedVector3Array, ss: PackedFloat32Array, side: Vector3, w: float, rail_h: float,
		t: OverworldTerrain, mid: Vector3, span: float) -> void:
	var arches := 1 if span <= 20.0 else 2
	var water := t.water_y - mid.y
	var deck_t := 0.7
	var hw := w * 0.5
	var bots := PackedFloat32Array()
	for k in cs.size():
		var s := ss[k]
		var g := _ground(t, mid, cs[k])
		var bot := g - 0.6
		if s > 0.02 and s < 0.98:
			var j := mini(arches - 1, int(s * arches))
			var a0 := float(j) / arches
			var a1 := float(j + 1) / arches
			var u := (s - (a0 + a1) * 0.5) / ((a1 - a0) * 0.5)          # −1..1 в пределах арки
			var crown := cs[k].y - deck_t - 0.2
			var crown_mid := lerpf(cs[0].y, cs[cs.size() - 1].y, (a0 + a1) * 0.5) - deck_t
			crown = minf(crown, crown_mid + 0.6)
			var spring := minf(water + 0.2, crown - 1.2)
			var arch := spring + (crown - spring) * sqrt(maxf(0.0, 1.0 - u * u * 0.96))
			if arch > g:
				bot = arch
		bots.append(minf(bot, cs[k].y - deck_t))
	for k in cs.size() - 1:
		var l0 := cs[k] - side * hw
		var r0 := cs[k] + side * hw
		var l1 := cs[k + 1] - side * hw
		var r1 := cs[k + 1] + side * hw
		_face(kit, l0, l1, r1, r0, DECK_ROAD, Vector3.UP)
		var d0 := Vector3.UP * (bots[k] - cs[k].y)
		var d1 := Vector3.UP * (bots[k + 1] - cs[k + 1].y)
		var sh := STONE.darkened(0.04 * float(k % 3))
		_face(kit, l0, l1, l1 + d1, l0 + d0, sh, -side)                       # стены-щёки
		_face(kit, r0, r1, r1 + d1, r0 + d0, sh, side)
		_face(kit, l0 + d0, l1 + d1, r1 + d1, r0 + d0, STONE_DARK, Vector3.DOWN)   # свод снизу
	# торцы у берегов
	for e: int in [0, cs.size() - 1]:
		var c := cs[e]
		var d := Vector3.UP * (bots[e] - c.y)
		var out := (cs[0] - cs[1]).normalized() if e == 0 else (cs[e] - cs[e - 1]).normalized()
		_face(kit, c - side * hw, c + side * hw, c + side * hw + d, c - side * hw + d, STONE, out)
	# быки между арками: до дна, с водорезом
	for j in range(1, arches):
		var s := float(j) / arches
		var k := 0
		while k < ss.size() - 1 and ss[k] < s:
			k += 1
		var c := cs[k]
		var g := _ground(t, mid, c)
		var top := c.y - deck_t
		var hgt := top - (g - 1.0)
		var fwd := (cs[mini(k + 1, cs.size() - 1)] - cs[maxi(k - 1, 0)])
		fwd.y = 0.0
		fwd = fwd.normalized()
		var basis := Basis(side, Vector3.UP, fwd)
		var center := Vector3(c.x, top - hgt * 0.5, c.z)
		kit.box(Transform3D(basis, center), Vector3(w + 0.8, hgt, 2.2), STONE.darkened(0.08))
		for sd: float in [-1.0, 1.0]:
			kit.box(Transform3D(basis * Basis(Vector3.UP, PI * 0.25), center + side * sd * (hw + 0.6)), Vector3(1.4, hgt, 1.4), STONE.darkened(0.1))
		var cshape := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(w + 0.8, hgt, 2.2)
		cshape.shape = bs
		cshape.transform = Transform3D(basis, center)
		body.add_child(cshape)
	# парапеты — только над пролётом; на концах — тумбы
	for k in cs.size() - 1:
		if ss[k] < 0.0 or ss[k + 1] > 1.0:
			continue
		for sd: float in [-1.0, 1.0]:
			var o := side * sd * (hw - 0.2)
			_beam(kit, body, cs[k] + o, cs[k + 1] + o, side, 0.42, rail_h * 0.85, STONE.lightened(0.04), true)
			_beam(kit, body, cs[k] + o + Vector3.UP * rail_h * 0.85, cs[k + 1] + o + Vector3.UP * rail_h * 0.85, side, 0.55, 0.14, STONE.lightened(0.12), false)
	for e: int in [0, cs.size() - 1]:
		var k := e
		while (ss[k] < 0.0 or ss[k] > 1.0) and k > 0 and k < cs.size() - 1:
			k += 1 if e == 0 else -1
		for sd: float in [-1.0, 1.0]:
			var p := cs[k] + side * sd * (hw - 0.2)
			kit.cube(p + Vector3.UP * (rail_h * 0.6), Vector3(0.75, rail_h * 1.2, 0.75), STONE)


# ---------------------------------------------------------------- бревенчатый

static func _timber(kit: MeshKit, body: StaticBody3D, cs: PackedVector3Array, ss: PackedFloat32Array, side: Vector3, w: float, rail_h: float,
		t: OverworldTerrain, mid: Vector3, span: float, deck_vis: bool = true) -> void:
	var hw := w * 0.5
	for k in (cs.size() - 1 if deck_vis else 0):      # настил и продольные балки (со своей моделью — она)
		_beam(kit, body, cs[k] - Vector3.UP * 0.25, cs[k + 1] - Vector3.UP * 0.25, side, w, 0.25, WOOD.darkened(0.06 * float(k % 2)), false)
		for sd: float in [-1.0, 1.0]:                           # продольные балки под настилом
			var o := side * sd * (hw - 0.3) - Vector3.UP * 0.65
			_beam(kit, body, cs[k] + o, cs[k + 1] + o, side, 0.35, 0.4, WOOD_DARK, false)
	# сваи через ~6 м — до дна
	var piles := maxi(1, int(round(span / 6.0)))
	for j in range(0, piles + 1):
		var s := float(j) / piles
		var k := 0
		while k < ss.size() - 1 and ss[k] < s:
			k += 1
		var c := cs[k]
		var g := _ground(t, mid, c)
		var top := c.y - 0.65
		if top - g < 0.4:
			continue
		for sd: float in [-1.0, 1.0]:
			var p := c + side * sd * (hw - 0.3)
			kit.cylinder(Transform3D(Basis.IDENTITY, Vector3(p.x, g - 1.0, p.z)), 0.28, 0.24, top - g + 1.0, 7, WOOD_DARK)
			var cshape := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.28
			cyl.height = top - g + 1.0
			cshape.shape = cyl
			cshape.position = Vector3(p.x, (top + g - 1.0) * 0.5, p.z)
			body.add_child(cshape)
		_beam(kit, body, c - side * (hw + 0.2) - Vector3.UP * 0.9, c + side * (hw + 0.2) - Vector3.UP * 0.9, Vector3(side.z, 0, -side.x), 0.4, 0.3, WOOD_DARK, false)
	# перила: стойки через ~2 м, жердь сверху и посередине
	for k in cs.size() - 1:
		if ss[k] < 0.0 or ss[k + 1] > 1.0:
			continue
		for sd: float in [-1.0, 1.0]:
			var o := side * sd * (hw - 0.1)
			_beam(kit, body, cs[k] + o + Vector3.UP * (rail_h - 0.1), cs[k + 1] + o + Vector3.UP * (rail_h - 0.1), side, 0.14, 0.14, WOOD, false)
			_beam(kit, body, cs[k] + o + Vector3.UP * (rail_h * 0.5), cs[k + 1] + o + Vector3.UP * (rail_h * 0.5), side, 0.1, 0.1, WOOD, false)
			_rail_collider(body, cs[k] + o, cs[k + 1] + o, side, rail_h)
			if k % 2 == 0:
				kit.cube(cs[k] + o + Vector3.UP * (rail_h * 0.5), Vector3(0.18, rail_h, 0.18), WOOD_DARK)


# ---------------------------------------------------------------- подвесной

static func _rope(kit: MeshKit, body: StaticBody3D, cs: PackedVector3Array, ss: PackedFloat32Array, side: Vector3, w: float, rail_h: float,
		_t: OverworldTerrain, _mid: Vector3, _span: float) -> void:
	var hw := w * 0.5 - 0.6                          # подвесной уже дорожного
	# доски поперёк с щелями (вид), снизу две несущие верёвки
	for k in cs.size() - 1:
		var p0 := cs[k]
		var p1 := cs[k + 1]
		var n := 2
		for q in n:
			var a := p0.lerp(p1, (q + 0.08) / n)
			var b := p0.lerp(p1, (q + 0.86) / n)
			_beam(kit, body, a - Vector3.UP * 0.1, b - Vector3.UP * 0.1, side, hw * 2.0 + (0.3 if q % 2 == 0 else 0.1), 0.1,
					WOOD.lightened(0.05 * float((k + q) % 3)), false)
		for sd: float in [-1.0, 1.0]:
			var o := side * sd * (hw - 0.15) - Vector3.UP * 0.16
			_beam(kit, body, p0 + o, p1 + o, side, 0.08, 0.08, ROPE, false)
	# поручни: верёвка провисает сильнее настила между столбами; вертикальные подвесы
	var i_a := 0
	while i_a < ss.size() - 1 and ss[i_a] < 0.0:
		i_a += 1
	var i_b := ss.size() - 1
	while i_b > 0 and ss[i_b] > 1.0:
		i_b -= 1
	for sd: float in [-1.0, 1.0]:
		var o := side * sd * (hw + 0.05)
		for k in range(i_a, i_b):
			var ra := cs[k] + o + Vector3.UP * rail_h
			var rb := cs[k + 1] + o + Vector3.UP * rail_h
			_beam(kit, body, ra, rb, side, 0.07, 0.07, ROPE, false)
			_rail_collider(body, cs[k] + o, cs[k + 1] + o, side, rail_h)
			if k % 2 == 0:
				_beam(kit, body, cs[k] + o - Vector3.UP * 0.16, cs[k] + o + Vector3.UP * rail_h, Vector3(side.z, 0, -side.x), 0.04, 0.04, ROPE, false)
		for e: int in [i_a, i_b]:                         # столбы на краях с растяжками в землю
			var p := cs[e] + side * sd * (hw + 0.35)
			kit.cylinder(Transform3D(Basis.IDENTITY, p - Vector3.UP * 1.2), 0.22, 0.18, rail_h + 2.4, 7, WOOD_DARK)
			kit.cube(p + Vector3.UP * (rail_h + 1.2), Vector3(0.5, 0.18, 0.5), WOOD)
			var c := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.22
			cyl.height = rail_h + 2.4
			c.shape = cyl
			c.position = p + Vector3.UP * (rail_h * 0.5)
			body.add_child(c)
			var back := (cs[0] - cs[1]).normalized() if e == i_a else (cs[cs.size() - 1] - cs[cs.size() - 2]).normalized()
			back.y = 0.0
			_beam(kit, body, p + Vector3.UP * (rail_h + 1.0), p + back.normalized() * 2.2 - Vector3.UP * 0.2, side, 0.06, 0.06, ROPE, false)


## Невидимая стенка поручня: не даёт свалиться с моста, высота как у поручня.
static func _rail_collider(body: StaticBody3D, p0: Vector3, p1: Vector3, side: Vector3, h: float) -> void:
	var z := p1 - p0
	var length := z.length()
	if length < 0.01:
		return
	z /= length
	var x := side.normalized()
	var y := z.cross(x).normalized()
	var c := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.2, h, length + 0.05)
	c.shape = bs
	c.transform = Transform3D(Basis(x, y, z), (p0 + p1) * 0.5 + y * (h * 0.5))
	body.add_child(c)

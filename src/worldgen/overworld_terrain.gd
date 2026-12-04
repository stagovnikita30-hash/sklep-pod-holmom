class_name OverworldTerrain
extends RefCounted
## Таблица высот верхнего мира (WORLD_GEN_PLAN.md §2): сетка с шагом cell м, центр мира — (0, 0), −Z — север.
## Рядом с высотами — разметка: вода (река/озеро), разлом, краска дороги, занятость (дома, ориентиры, мосты).
## Высота между узлами — билинейно. Отсюда же — куски сетки земли с цветом вершин и формы столкновений.

const WATER_RIVER := 1
const WATER_LAKE := 2

var size := 1024.0
var cell := 2.0
var n := 513                       # узлов по стороне
var half := 512.0
var h := PackedFloat32Array()      # высоты узлов
var water := PackedByteArray()     # 0 — суша, 1 — русло реки, 2 — озеро (там, где земля ниже воды)
var gorge := PackedByteArray()     # 1 — дно и стены разлома
var road := PackedFloat32Array()   # 0..1 — краска дороги (цвет земли)
var road_d := PackedFloat32Array() # расстояние до ближайшей дороги (м), INF — далеко
var busy := PackedByteArray()      # 1 — занято постройкой/ориентиром/мостом (деревья и камни сюда не ставим)
var water_y := 1.2
var snow_line := 72.0
## Поле растительности (FoliageField): если задано, земля под густой травой окрашивается в цвет травы у корней —
## дальняя зона «окрашенная земля» читается как луг, а у корней пучков нет шва (FOLIAGE_AND_AMBIENCE.md §3).
var foliage: RefCounted = null
var _tint := FastNoiseLite.new()


func _init(size_: float = 1024.0, cell_: float = 2.0, seed_: int = 1) -> void:
	size = size_
	cell = cell_
	n = int(round(size / cell)) + 1
	half = size * 0.5
	h.resize(n * n)
	water.resize(n * n)
	gorge.resize(n * n)
	road.resize(n * n)
	road_d.resize(n * n)
	road_d.fill(INF)
	busy.resize(n * n)
	_tint.seed = seed_ + 101
	_tint.frequency = 0.02
	_tint.fractal_octaves = 3


# ---------------------------------------------------------------- узлы и выборка

func idx(ix: int, iz: int) -> int:
	return iz * n + ix


## Мировая координата узла.
func wx(i: int) -> float:
	return i * cell - half


## Узел (дробный) по мировой координате.
func gx(x: float) -> float:
	return (x + half) / cell


func inside(x: float, z: float) -> bool:
	return absf(x) <= half and absf(z) <= half


func hnode(ix: int, iz: int) -> float:
	return h[clampi(iz, 0, n - 1) * n + clampi(ix, 0, n - 1)]


## Высота в точке (билинейно между узлами).
func height(x: float, z: float) -> float:
	var fx := clampf(gx(x), 0.0, n - 1.001)
	var fz := clampf(gx(z), 0.0, n - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var i := iz * n + ix
	var a := lerpf(h[i], h[i + 1], tx)
	var b := lerpf(h[i + n], h[i + n + 1], tx)
	return lerpf(a, b, tz)


func normal(x: float, z: float) -> Vector3:
	var e := cell
	var dx := height(x + e, z) - height(x - e, z)
	var dz := height(x, z + e) - height(x, z - e)
	return Vector3(-dx, 2.0 * e, -dz).normalized()


## Крутизна: подъём на метр (0 — ровно, 1 — 45°).
func slope(x: float, z: float) -> float:
	var e := cell
	var dx := (height(x + e, z) - height(x - e, z)) / (2.0 * e)
	var dz := (height(x, z + e) - height(x, z - e)) / (2.0 * e)
	return Vector2(dx, dz).length()


## Ближайший узел.
func near_idx(x: float, z: float) -> int:
	var ix := clampi(int(round(gx(x))), 0, n - 1)
	var iz := clampi(int(round(gx(z))), 0, n - 1)
	return iz * n + ix


func water_kind(x: float, z: float) -> int:
	return water[near_idx(x, z)]


func is_gorge(x: float, z: float) -> bool:
	return gorge[near_idx(x, z)] != 0


func is_busy(x: float, z: float) -> bool:
	return busy[near_idx(x, z)] != 0


## Поверхность воды над точкой (для плавания героя и лошади); −INF — суша.
func water_at(x: float, z: float) -> float:
	return water_y if water[near_idx(x, z)] != 0 else -INF


## Пометить прямоугольник (повёрнутый на yaw) занятым — деревья и камни его обходят.
func mark_busy(c: Vector2, w: float, d: float, yaw: float, pad: float = 1.0) -> void:
	var r := Vector2(w, d).length() * 0.5 + pad
	var ax := Vector2(cos(yaw), -sin(yaw))
	var az := Vector2(sin(yaw), cos(yaw))
	for iz in range(maxi(0, int(gx(c.y - r))), mini(n - 1, int(gx(c.y + r)) + 1) + 1):
		for ix in range(maxi(0, int(gx(c.x - r))), mini(n - 1, int(gx(c.x + r)) + 1) + 1):
			var p := Vector2(wx(ix), wx(iz)) - c
			if absf(p.dot(ax)) <= w * 0.5 + pad and absf(p.dot(az)) <= d * 0.5 + pad:
				busy[iz * n + ix] = 1


func mark_busy_circle(c: Vector2, r: float) -> void:
	for iz in range(maxi(0, int(gx(c.y - r))), mini(n - 1, int(gx(c.y + r)) + 1) + 1):
		for ix in range(maxi(0, int(gx(c.x - r))), mini(n - 1, int(gx(c.x + r)) + 1) + 1):
			if Vector2(wx(ix), wx(iz)).distance_to(c) <= r:
				busy[iz * n + ix] = 1


## Сгладить землю к высоте y в круге (r — полная сила, fade — ширина перехода). Воду и разлом не трогает.
func flatten_circle(c: Vector2, r: float, fade: float, y: float) -> void:
	var rr := r + fade
	for iz in range(maxi(0, int(gx(c.y - rr))), mini(n - 1, int(gx(c.y + rr)) + 1) + 1):
		for ix in range(maxi(0, int(gx(c.x - rr))), mini(n - 1, int(gx(c.x + rr)) + 1) + 1):
			var i := iz * n + ix
			if water[i] != 0 or gorge[i] != 0:
				continue
			var d := Vector2(wx(ix), wx(iz)).distance_to(c)
			var k := 1.0 - smoothstep(r, rr, d)
			if k > 0.0:
				h[i] = lerpf(h[i], y, k)


## То же для повёрнутого прямоугольника w×d (площадка под дом), сила strength.
func flatten_rect(c: Vector2, w: float, d: float, yaw: float, fade: float, y: float, strength: float = 1.0) -> void:
	var r := Vector2(w, d).length() * 0.5 + fade
	var ax := Vector2(cos(yaw), -sin(yaw))
	var az := Vector2(sin(yaw), cos(yaw))
	for iz in range(maxi(0, int(gx(c.y - r))), mini(n - 1, int(gx(c.y + r)) + 1) + 1):
		for ix in range(maxi(0, int(gx(c.x - r))), mini(n - 1, int(gx(c.x + r)) + 1) + 1):
			var i := iz * n + ix
			if water[i] != 0 or gorge[i] != 0 or road[i] > 0.3:
				continue
			var p := Vector2(wx(ix), wx(iz)) - c
			var ex := maxf(absf(p.dot(ax)) - w * 0.5, 0.0)
			var ez := maxf(absf(p.dot(az)) - d * 0.5, 0.0)
			var k := (1.0 - smoothstep(0.0, fade, Vector2(ex, ez).length())) * strength
			if k > 0.0:
				h[i] = lerpf(h[i], y, k)


## Отпечаток для тестов: меняется при любой правке рельефа.
func checksum() -> int:
	var s := 0.0
	var i := 0
	while i < h.size():
		s += h[i] * float(i % 97 + 1)
		i += 7
	return int(s * 10.0)


# ---------------------------------------------------------------- сетка земли

## Цвет земли (sRGB): трава двух тонов, сухая трава, земля на склонах, камень на кручах, снег сверху,
## дорога (утоптанная земля), ил и галька в русле, рыжий камень в разломе.
func ground_color(i: int, nrm: Vector3, x: float, z: float) -> Color:
	var hy := h[i]
	var t := _tint.get_noise_2d(x, z) * 0.5 + 0.5
	var c := Color(0.25, 0.37, 0.14).lerp(Color(0.38, 0.47, 0.19), t)
	c = c.lerp(Color(0.47, 0.45, 0.25), smoothstep(0.62, 0.85, t) * 0.5)          # сухие пятна
	if foliage != null:
		var gm: Color = foliage.call("ground_mix", x, z)
		c = c.lerp(Color(gm.r, gm.g, gm.b), gm.a * (1.0 - smoothstep(0.06, 0.22, 1.0 - nrm.y)))
	var sl := 1.0 - nrm.y
	c = c.lerp(Color(0.42, 0.34, 0.22), smoothstep(0.10, 0.22, sl))                  # земля на склоне
	var rock := Color(0.47, 0.46, 0.44).lerp(Color(0.36, 0.35, 0.34), t)
	if gorge[i] != 0:
		rock = Color(0.50, 0.40, 0.31).lerp(Color(0.40, 0.31, 0.25), t)
	c = c.lerp(rock, smoothstep(0.26, 0.42, sl))                                     # скала на круче
	var snow := smoothstep(snow_line - 6.0 + t * 10.0, snow_line + 6.0 + t * 10.0, hy) * smoothstep(0.55, 0.25, sl)
	c = c.lerp(Color(0.92, 0.94, 0.97), snow)
	if hy < water_y + 0.35:
		c = c.lerp(Color(0.34, 0.31, 0.24), smoothstep(water_y + 0.35, water_y - 0.2, hy))   # мокрый берег, ил
	var rd := road[i]
	if rd > 0.0:
		c = c.lerp(Color(0.52, 0.44, 0.31).lerp(Color(0.46, 0.38, 0.27), t), rd)
	return c


## Кусок сетки: узлы [ix0..ix0+cells] × [iz0..iz0+cells]; координаты — мировые.
func chunk_mesh(ix0: int, iz0: int, cells: int) -> ArrayMesh:
	var ix1 := mini(ix0 + cells, n - 1)
	var iz1 := mini(iz0 + cells, n - 1)
	var w := ix1 - ix0 + 1
	var d := iz1 - iz0 + 1
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	verts.resize(w * d)
	norms.resize(w * d)
	cols.resize(w * d)
	uvs.resize(w * d)
	for jz in d:
		var iz := iz0 + jz
		for jx in w:
			var ix := ix0 + jx
			var i := iz * n + ix
			var x := wx(ix)
			var z := wx(iz)
			var dx := hnode(ix + 1, iz) - hnode(ix - 1, iz)
			var dz := hnode(ix, iz + 1) - hnode(ix, iz - 1)
			var nrm := Vector3(-dx, 2.0 * cell, -dz).normalized()
			var k := jz * w + jx
			verts[k] = Vector3(x, h[i], z)
			norms[k] = nrm
			cols[k] = ground_color(i, nrm, x, z)
			uvs[k] = Vector2(x, z)
	var ind := PackedInt32Array()
	ind.resize((w - 1) * (d - 1) * 6)
	var q := 0
	for jz in d - 1:
		for jx in w - 1:
			var a := jz * w + jx
			var b := a + 1
			var c := a + w
			var e := c + 1
			ind[q] = a
			ind[q + 1] = b
			ind[q + 2] = c
			ind[q + 3] = b
			ind[q + 4] = e
			ind[q + 5] = c
			q += 6
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = ind
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## Форма столкновений куска: треугольники сетки (Jolt держит их хорошо; дробный шаг сетки — не помеха).
static func chunk_shape(m: ArrayMesh) -> ConcavePolygonShape3D:
	var s := ConcavePolygonShape3D.new()
	s.set_faces(m.get_faces())
	s.backface_collision = true
	return s

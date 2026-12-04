class_name CaveMesher
extends RefCounted
## Сетка камня по полю CaveSdf (DUNGEONS_AND_PUZZLES.md §3): «наивные сети поверхности» — в каждой ячейке решётки,
## где поле меняет знак, одна вершина (среднее точек пересечения рёбер), на каждое пересечённое ребро — четырёхугольник
## из вершин четырёх соседних ячеек. Получается гладкая замкнутая скала без коробок и швов, нормаль — по градиенту поля
## (смотрит в воздух). Решётка считается только рядом с залами и галереями. Сетка режется на куски chunk м
## (отсечение по видимости, свет считается по кускам), у каждого куска — своя форма столкновений из тех же треугольников.
## Цвет вершин: r — затенённость щелей (AO по полю), g — «пол» (насколько грань смотрит вверх), b — пятна (шум).

var sdf: CaveSdf
var h := 0.65
var chunk := 16.0
var stats := {"samples": 0, "verts": 0, "tris": 0, "chunks": 0, "ms": 0}
var _o := Vector3.ZERO
var _n := Vector3i.ZERO
var _d := PackedFloat32Array()
var _done := PackedByteArray()
var _cv := PackedInt32Array()         # вершина ячейки или -1
var _vp := PackedVector3Array()       # позиции вершин
var _vn := PackedVector3Array()       # нормали
var _vc := PackedColorArray()
var _tint := FastNoiseLite.new()


func _init(sdf_: CaveSdf, cell: float = 0.65, chunk_: float = 16.0) -> void:
	sdf = sdf_
	h = cell
	chunk = chunk_
	_tint.seed = 5
	_tint.frequency = 0.12


func _idx(i: int, j: int, k: int) -> int:
	return (k * _n.y + j) * _n.x + i


func _pos(i: int, j: int, k: int) -> Vector3:
	return _o + Vector3(i, j, k) * h


## Построить куски: Array из {mesh: ArrayMesh, faces: PackedVector3Array (для формы столкновений), key: Vector3i}.
func build() -> Array:
	var t0 := Time.get_ticks_msec()
	var b := sdf.bounds()
	_o = (b.position / h).floor() * h
	_n = Vector3i(ceili(b.size.x / h) + 2, ceili(b.size.y / h) + 2, ceili(b.size.z / h) + 2)
	var total := _n.x * _n.y * _n.z
	_d.resize(total)
	_d.fill(1.0)
	_done.resize(total)
	_done.fill(0)
	_cv.resize(total)
	_cv.fill(-1)
	var pad := 1.0 + sdf.wall_amp + sdf.detail_amp
	var ranges: Array = []
	for r: AABB in sdf.regions(pad):
		var lo := Vector3i(((r.position - _o) / h).floor()).clamp(Vector3i.ZERO, _n - Vector3i.ONE)
		var hi := Vector3i(((r.end - _o) / h).ceil()).clamp(Vector3i.ZERO, _n - Vector3i.ONE)
		ranges.append([lo, hi])
		var sel := sdf.select(r)
		for k in range(lo.z, hi.z + 1):
			for j in range(lo.y, hi.y + 1):
				for i in range(lo.x, hi.x + 1):
					var id := _idx(i, j, k)
					if _done[id] == 1:
						continue
					_done[id] = 1
					_d[id] = sdf.density_in(_pos(i, j, k), sel)
					stats["samples"] += 1
	# вершины ячеек
	for rg in ranges:
		var lo: Vector3i = rg[0]
		var hi: Vector3i = rg[1]
		for k in range(lo.z, mini(hi.z, _n.z - 2) + 1):
			for j in range(lo.y, mini(hi.y, _n.y - 2) + 1):
				for i in range(lo.x, mini(hi.x, _n.x - 2) + 1):
					var id := _idx(i, j, k)
					if _cv[id] != -1:
						continue
					_cell_vertex(i, j, k, id)
	# грани по рёбрам
	var tris := {}            # ключ куска → Array номеров вершин (по три на треугольник; Array — по ссылке, упакованные массивы копируются)
	var seen := PackedByteArray()
	seen.resize(total)
	seen.fill(0)
	for rg in ranges:
		var lo: Vector3i = rg[0]
		var hi: Vector3i = rg[1]
		for k in range(maxi(lo.z, 1), mini(hi.z, _n.z - 2) + 1):
			for j in range(maxi(lo.y, 1), mini(hi.y, _n.y - 2) + 1):
				for i in range(maxi(lo.x, 1), mini(hi.x, _n.x - 2) + 1):
					var id := _idx(i, j, k)
					if seen[id] == 1:
						continue
					seen[id] = 1
					var d0 := _d[id]
					# ребро по x: ячейки (i, j-1, k-1) (i, j, k-1) (i, j, k) (i, j-1, k)
					var dx := _d[_idx(i + 1, j, k)]
					if (d0 < 0.0) != (dx < 0.0):
						_quad(tris, _idx(i, j - 1, k - 1), _idx(i, j, k - 1), id, _idx(i, j - 1, k), d0 < 0.0, Vector3(-1, 0, 0))
					var dy := _d[_idx(i, j + 1, k)]
					if (d0 < 0.0) != (dy < 0.0):
						_quad(tris, _idx(i - 1, j, k - 1), _idx(i, j, k - 1), id, _idx(i - 1, j, k), d0 < 0.0, Vector3(0, -1, 0))
					var dz := _d[_idx(i, j, k + 1)]
					if (d0 < 0.0) != (dz < 0.0):
						_quad(tris, _idx(i - 1, j - 1, k), _idx(i, j - 1, k), id, _idx(i - 1, j, k), d0 < 0.0, Vector3(0, 0, -1))
	var out: Array = []
	for key in tris.keys():
		var ids: Array = tris[key]
		if ids.is_empty():
			continue
		var v := PackedVector3Array()
		var nn := PackedVector3Array()
		var cc := PackedColorArray()
		v.resize(ids.size())
		nn.resize(ids.size())
		cc.resize(ids.size())
		for q in ids.size():
			var vi: int = ids[q]
			v[q] = _vp[vi]
			nn[q] = _vn[vi]
			cc[q] = _vc[vi]
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = nn
		arr[Mesh.ARRAY_COLOR] = cc
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.append({"mesh": m, "faces": v, "key": key})
		stats["tris"] += v.size() / 3
	stats["verts"] = _vp.size()
	stats["chunks"] = out.size()
	stats["ms"] = Time.get_ticks_msec() - t0
	_d = PackedFloat32Array()           # решётка больше не нужна
	_done = PackedByteArray()
	_cv = PackedInt32Array()
	return out


const _CORNERS := [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(0, 1, 0), Vector3i(1, 1, 0),
	Vector3i(0, 0, 1), Vector3i(1, 0, 1), Vector3i(0, 1, 1), Vector3i(1, 1, 1)]
const _EDGES := [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]]


func _cell_vertex(i: int, j: int, k: int, id: int) -> void:
	var ds := PackedFloat32Array()
	ds.resize(8)
	var neg := 0
	for c in 8:
		var o: Vector3i = _CORNERS[c]
		ds[c] = _d[_idx(i + o.x, j + o.y, k + o.z)]
		if ds[c] < 0.0:
			neg += 1
	if neg == 0 or neg == 8:
		_cv[id] = -2
		return
	var acc := Vector3.ZERO
	var cnt := 0
	for e in _EDGES:
		var a: int = e[0]
		var b: int = e[1]
		if (ds[a] < 0.0) == (ds[b] < 0.0):
			continue
		var t := ds[a] / (ds[a] - ds[b])
		var pa := Vector3(_CORNERS[a])
		var pb := Vector3(_CORNERS[b])
		acc += pa.lerp(pb, t)
		cnt += 1
	var local := acc / float(cnt)
	var p := _pos(i, j, k) + local * h
	# градиент по углам ячейки (растёт в камень) → нормаль в воздух
	var g := Vector3(
		(ds[1] - ds[0]) + (ds[3] - ds[2]) + (ds[5] - ds[4]) + (ds[7] - ds[6]),
		(ds[2] - ds[0]) + (ds[3] - ds[1]) + (ds[6] - ds[4]) + (ds[7] - ds[5]),
		(ds[4] - ds[0]) + (ds[5] - ds[1]) + (ds[6] - ds[2]) + (ds[7] - ds[3]))
	var nrm := -g.normalized() if g.length_squared() > 1e-10 else Vector3.UP
	_cv[id] = _vp.size()
	_vp.append(p)
	_vn.append(nrm)
	# затенение щелей: насколько близко камень на шаг и два от поверхности в воздух
	var a1 := _sample(p + nrm * 0.9)
	var a2 := _sample(p + nrm * 2.0)
	var ao := clampf(0.35 + (-a1) * 0.45 + (-a2) * 0.25, 0.25, 1.0)
	var floorish := clampf((nrm.y - 0.45) / 0.45, 0.0, 1.0)
	var tint := 0.5 + 0.5 * _tint.get_noise_3dv(p)
	# a — высота над полом под точкой (0…4 м → 0…1): сырость и мох у пола в шейдере cave_pbr
	var fy := sdf.floor_at(p.x, p.z, p.y) if sdf != null else NAN
	var above := 1.0 if is_nan(fy) else clampf((p.y - fy) / 4.0, 0.0, 1.0)
	_vc.append(Color(ao, floorish, tint, above))


## Поле по решётке (трилинейно); вне посчитанного — камень.
func _sample(p: Vector3) -> float:
	var q := (p - _o) / h
	var i := int(floor(q.x))
	var j := int(floor(q.y))
	var k := int(floor(q.z))
	if i < 0 or j < 0 or k < 0 or i >= _n.x - 1 or j >= _n.y - 1 or k >= _n.z - 1:
		return 1.0
	var f := q - Vector3(i, j, k)
	var c00 := lerpf(_d[_idx(i, j, k)], _d[_idx(i + 1, j, k)], f.x)
	var c10 := lerpf(_d[_idx(i, j + 1, k)], _d[_idx(i + 1, j + 1, k)], f.x)
	var c01 := lerpf(_d[_idx(i, j, k + 1)], _d[_idx(i + 1, j, k + 1)], f.x)
	var c11 := lerpf(_d[_idx(i, j + 1, k + 1)], _d[_idx(i + 1, j + 1, k + 1)], f.x)
	return lerpf(lerpf(c00, c10, f.y), lerpf(c01, c11, f.y), f.z)


func _quad(tris: Dictionary, a: int, b: int, c: int, d: int, _air_low: bool, _axis: Vector3) -> void:
	var ia := _cv[a]
	var ib := _cv[b]
	var ic := _cv[c]
	var idd := _cv[d]
	if ia < 0 or ib < 0 or ic < 0 or idd < 0:
		return
	var pa := _vp[ia]
	var key := Vector3i((pa / chunk).floor())
	if not tris.has(key):
		tris[key] = []
	var t: Array = tris[key]
	_tri(t, ia, ib, ic)
	_tri(t, ia, ic, idd)


## Треугольник лицом в воздух (по средней нормали вершин); Godot: передняя грань — по часовой стрелке.
func _tri(t: Array, a: int, b: int, c: int) -> void:
	var pa := _vp[a]
	var pb := _vp[b]
	var pc := _vp[c]
	var fn := (pb - pa).cross(pc - pa)
	if fn.length_squared() < 1e-10:
		return
	var want := _vn[a] + _vn[b] + _vn[c]
	if fn.dot(want) < 0.0:
		var tmp := b
		b = c
		c = tmp
	# сейчас (b - a) × (c - a) смотрит в воздух → кладём a, c, b (по часовой при взгляде из воздуха)
	t.append(a)
	t.append(c)
	t.append(b)

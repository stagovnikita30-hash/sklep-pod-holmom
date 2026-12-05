class_name ModelFit
extends RefCounted
## Мерки своих моделей мира (art/custom/<id>.glb, этап 9) — для простых столкновений и посадки без ручных чисел:
## габарит, габарит полосы высот, «столбики» занятости по клеткам (руина, замок), первая сетка (для MultiMesh),
## передняя стена у двери. Всё в системе координат файла (до масштаба узла), кэш по id.
## Числа посадки (след стен, осадка, доля карниза) — data/living_world.json → models.world.

static var _pts: Dictionary = {}       # id → PackedVector3Array (вершины всех сеток модели)
static var _mesh: Dictionary = {}      # id → Mesh


## Настройки мира для своих моделей (data/living_world.json → models.world).
static func cfg() -> Dictionary:
	return ModelOverrides.cfg().get("models", {}).get("world", {})


## Первая сетка модели (с её материалами) — для MultiMesh деревьев, кустов, камней; null — файла нет.
static func mesh(id: String) -> Mesh:
	if _mesh.has(id):
		return _mesh[id]
	var m: Mesh = null
	var n := ModelOverrides.instance(id)
	if n != null:
		var mi := _first_mesh(n)
		if mi != null:
			m = mi.mesh
		n.free()
	_mesh[id] = m
	return m


static func _first_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _first_mesh(c)
		if r != null:
			return r
	return null


## Все вершины модели в её системе (с учётом вложенных узлов, без масштаба из models.scale).
static func points(id: String) -> PackedVector3Array:
	if _pts.has(id):
		return _pts[id]
	var out := PackedVector3Array()
	var n := ModelOverrides.instance(id)
	if n != null:
		n.scale = Vector3.ONE
		_collect(n, Transform3D.IDENTITY, out, true)
		n.free()
	_pts[id] = out
	return out


static func _collect(n: Node, xf: Transform3D, out: PackedVector3Array, root: bool) -> void:
	var x := xf
	if n is Node3D and not root:
		x = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var m := (n as MeshInstance3D).mesh
		for s in m.get_surface_count():
			var v: PackedVector3Array = m.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			for p in v:
				out.append(x * p)
	for c in n.get_children():
		_collect(c, x, out, false)


## Габарит модели; band — только вершины с y в [y0, y1] (и |x| < x_half, если задано).
static func aabb(id: String, y0: float = -INF, y1: float = INF, x_half: float = INF) -> AABB:
	var pts := points(id)
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for p in pts:
		if p.y < y0 or p.y > y1 or absf(p.x) > x_half:
			continue
		lo = lo.min(p)
		hi = hi.max(p)
	if lo.x > hi.x:
		return AABB()
	return AABB(lo, hi - lo)


## «Столбики» для столкновений: след модели делится на клетки cell м, в каждой — коробка от низа до самой высокой
## вершины клетки (клетки ниже min_h пропускаются). Грубо, но без сетки-треугольников: руина, замок, колокольня.
static func columns(id: String, cell: float, min_h: float) -> Array:
	var pts := points(id)
	var box := aabb(id)
	var nx := maxi(1, ceili(box.size.x / cell))
	var nz := maxi(1, ceili(box.size.z / cell))
	var top := PackedFloat32Array()
	top.resize(nx * nz)
	top.fill(-INF)
	for p in pts:
		var ix := clampi(int((p.x - box.position.x) / cell), 0, nx - 1)
		var iz := clampi(int((p.z - box.position.z) / cell), 0, nz - 1)
		top[iz * nx + ix] = maxf(top[iz * nx + ix], p.y)
	var out: Array = []
	for iz in nz:
		for ix in nx:
			var h := top[iz * nx + ix] - box.position.y
			if h < min_h:
				continue
			var c := Vector3(box.position.x + (ix + 0.5) * cell, box.position.y + h * 0.5, box.position.z + (iz + 0.5) * cell)
			out.append(AABB(c - Vector3(cell, h, cell) * 0.5, Vector3(cell, h, cell)))
	return out


static func reset() -> void:
	_pts.clear()
	_mesh.clear()

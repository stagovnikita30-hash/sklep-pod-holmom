class_name TerrainGen
extends RefCounted
## Рельеф тестовой арены: ровная середина, холмы вокруг, пруд, холм-ориентир на севере, горы по краю.
## Высота — чистая функция координат (для тестов и расстановки травы); сетка и столкновения строятся из неё.

var size := 200            # метров по стороне, шаг сетки 1 м (мир — из data/world.json → terrain.size)
const FLAT_R := 26.0       # радиус ровной середины
const POND := Vector2(-20.0, -12.0)
const POND_R := 9.0
const WATER_Y := -0.9
const HILL := Vector2(0.0, -72.0)
const YARD := Rect2(-10.4, 7.0, 33.8, 13.6)   # двор головоломок: ровная площадка на высоте 0
const YARD_FADE := 5.0

var _n1 := FastNoiseLite.new()
var _n2 := FastNoiseLite.new()


func _init(seed_: int = 7) -> void:
	_n1.seed = seed_
	_n1.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n1.frequency = 0.012
	_n1.fractal_octaves = 4
	_n2.seed = seed_ + 1
	_n2.frequency = 0.08


func height(x: float, z: float) -> float:
	var r := Vector2(x, z).length()
	var far_k := smoothstep(FLAT_R, FLAT_R + 22.0, r)
	var h := (_n1.get_noise_2d(x, z) * 7.0 + 2.5) * far_k
	h += _n2.get_noise_2d(x, z) * 0.18 * (1.0 - far_k)          # лёгкая неровность в середине
	var dh := Vector2(x, z).distance_to(HILL)
	h += 17.0 * exp(-dh * dh / (2.0 * 16.0 * 16.0))                # холм-ориентир
	var dp := Vector2(x, z).distance_to(POND)
	h -= 2.4 * (1.0 - smoothstep(POND_R * 0.35, POND_R, dp))       # пруд
	if r > 80.0:
		h += (r - 80.0) * 0.7                                        # горы по краю — граница арены
	return h * smoothstep(0.0, YARD_FADE, yard_distance(x, z))


## Сузить расчёты до куска (у мира — перебор дорог); у арены нечего сужать.
func focus(_r: Rect2) -> void:
	pass


## Сколько метров от точки до двора головоломок (0 — внутри).
static func yard_distance(x: float, z: float) -> float:
	var dx := maxf(maxf(YARD.position.x - x, x - YARD.end.x), 0.0)
	var dz := maxf(maxf(YARD.position.y - z, z - YARD.end.y), 0.0)
	return Vector2(dx, dz).length()


func normal(x: float, z: float) -> Vector3:
	var e := 0.5
	var dx := height(x + e, z) - height(x - e, z)
	var dz := height(x, z + e) - height(x, z - e)
	return Vector3(-dx, 2.0 * e, -dz).normalized()


## Цвет земли (в sRGB): трава двух оттенков, земля на склонах, камень на крутых, ил у пруда.
func ground_color(x: float, z: float, n: Vector3) -> Color:
	var g1 := Color(0.25, 0.37, 0.15)
	var g2 := Color(0.36, 0.45, 0.19)
	var c := g1.lerp(g2, clampf(_n2.get_noise_2d(x * 0.4, z * 0.4) * 0.5 + 0.5, 0.0, 1.0))
	c = c.lerp(Color(0.40, 0.36, 0.22), clampf(0.55 - grass_density(x, z), 0.0, 0.55))   # пролысины
	var slope := 1.0 - n.y
	c = c.lerp(Color(0.45, 0.36, 0.24), smoothstep(0.18, 0.32, slope))
	c = c.lerp(Color(0.48, 0.47, 0.44), smoothstep(0.38, 0.55, slope))
	var dp := Vector2(x, z).distance_to(POND)
	c = c.lerp(Color(0.36, 0.32, 0.22), 1.0 - smoothstep(POND_R * 0.8, POND_R * 1.15, dp))
	return c


## Густота травы 0..1: пятна гущи и пролысины по шуму.
func grass_density(x: float, z: float) -> float:
	return clampf(_n2.get_noise_2d(x * 0.6 + 40.0, z * 0.6) * 0.9 + 0.62, 0.08, 1.0)


## Густота травы 0..1 в точке, 0 — расти нельзя. Мир берёт её из запечённой таблицы (быстро), арена считает.
func grass_fast(x: float, z: float) -> float:
	return grass_density(x, z) if grass_ok(x, z) else 0.0


## Можно ли растить траву: не в воде и не на крутом склоне.
func grass_ok(x: float, z: float) -> bool:
	if height(x, z) < WATER_Y + 0.25 or PuzzleYard.paved(x, z):
		return false
	return normal(x, z).y > 0.86


func build_mesh() -> ArrayMesh:
	var n := size + 1
	var half := size * 0.5
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	verts.resize(n * n)
	norms.resize(n * n)
	cols.resize(n * n)
	uv2.resize(n * n)
	for iz in n:
		for ix in n:
			var x := ix - half
			var z := iz - half
			var i := iz * n + ix
			var nr := normal(x, z)
			verts[i] = Vector3(x, height(x, z), z)
			norms[i] = nr
			cols[i] = ground_color(x, z, nr)
			uv2[i] = masks(x, z)
	for iz in size:
		for ix in size:
			var a := iz * n + ix
			var b := a + 1
			var c := a + n
			var d := c + 1
			idx.append_array([a, b, c, b, d, c])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


func build_shape() -> HeightMapShape3D:
	var n := size + 1
	var half := size * 0.5
	var data := PackedFloat32Array()
	data.resize(n * n)
	for iz in n:
		for ix in n:
			data[iz * n + ix] = height(ix - half, iz - half)
	var s := HeightMapShape3D.new()
	s.map_width = n
	s.map_depth = n
	s.map_data = data
	return s


## Маски для шейдера земли (UV2): x — тропа, y — площадь. У арены их нет.
func masks(_x: float, _z: float) -> Vector2:
	return Vector2.ZERO

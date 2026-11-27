class_name WorldTerrain
extends TerrainGen
## Рельеф мира (−Z — север; все числа — data/world.json → terrain). Город — на возвышенности: ровное плато с обрывами,
## въезды — пандусы дорог. К северу под обрывом — луг и река с мостом, за ней дорога через лес на северо-запад к кладбищу
## и входу в склеп у подножия хребта. Замок — на своём холме с обрывами. Внутри карты — скальные горы (не забраться),
## по краю — отвесные стены. Высота — чистая функция координат; таблица высот и сетка земли запекаются (TerrainBake).

const BAKE_VERSION := 9       # менять при любой правке формул высоты и цвета: запечённая земля пересчитается

var pads: Array = []          # {c: Vector2, r, y, fade} — круглые ровные площадки
var plateaus: Array = []      # {rect: Rect2, y, fade, round} — ровные возвышенности со скруглёнными углами (город)
var mountains: Array = []     # {a: Vector2, b: Vector2, r, h} — скальный массив вдоль отрезка a—b, r — полуширина у подножия
var lakes: Array = []         # {c: Vector2, r, bed} — глубокие озёра (в них плавают); поверхность — water_y
var roads: Array = []         # [Vector2, Vector2] — отрезки дороги
var road_ys: Array = []       # [y начала, y конца]: дорога между ними — пандус (с площадки вниз, на холм замка)
var road_w := 2.2
var river_z := -34.0
var river_half := 4.5
var river_bed := -1.3
var water_y := -0.55
var bridge_x := 0.0
var hill := Vector2(0.0, -90.0)
var hill_h := 16.0
var hill_r := 13.0
var edge := 80.0              # «радиус» играбельной земли (по сглаженному квадрату); дальше — отвесные стены гор
var edge_noise := 8.0
var square := Vector2.ZERO
var square_r := 7.0
var door := Vector2(INF, INF)   # вход в склеп (data/world.json → crypt_door): за его стенами склон поднят вровень с верхом
var door_y := 3.0
const DOOR_HALF := 10.5         # стены входа — до ±10 м от двери
const DOOR_TOP := 4.6           # над основанием двери: чуть выше стен (4 м), щели за стеной нет


var _crag := FastNoiseLite.new()   # «рваный» камень: гребни и трещины на горах и скалах края
var _edge_n := FastNoiseLite.new() # плавные волны линии края (одна октава: мелкие волны гасили крутизну — можно было залезть)


func _init(cfg: Dictionary = {}, seed_: int = 11) -> void:
	super._init(seed_)
	_crag.seed = seed_ + 7
	_crag.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_crag.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_crag.fractal_octaves = 3
	_crag.frequency = 0.05
	_edge_n.seed = seed_ + 11
	_edge_n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_edge_n.fractal_type = FastNoiseLite.FRACTAL_NONE
	_edge_n.frequency = 0.006
	var t: Dictionary = cfg.get("terrain", {})
	river_z = float(t.get("river_z", river_z))
	river_half = float(t.get("river_half", river_half))
	river_bed = float(t.get("river_bed", river_bed))
	water_y = float(t.get("water_y", water_y))
	bridge_x = float(t.get("bridge_x", bridge_x))
	edge = float(t.get("edge", edge))
	edge_noise = float(t.get("edge_noise", edge_noise))
	size = int(t.get("size", size))
	road_w = float(t.get("road_w", road_w))
	var hh: Array = t.get("hill", [0, -90, 16, 13])
	hill = Vector2(float(hh[0]), float(hh[1]))
	hill_h = float(hh[2])
	hill_r = float(hh[3])
	for p in t.get("plateaus", []):
		var r := Rect2(Vector2(float(p[0]), float(p[1])), Vector2(float(p[2]) - float(p[0]), float(p[3]) - float(p[1])))
		plateaus.append({"rect": r, "y": float(p[4]), "fade": float(p[5]), "round": float(p[6])})
	for p in t.get("pads", []):
		pads.append({"c": Vector2(float(p[0]), float(p[1])), "r": float(p[2]), "y": float(p[3]), "fade": float(p[4])})
	for m in t.get("mountains", []):
		mountains.append({"a": Vector2(float(m[0]), float(m[1])), "b": Vector2(float(m[2]), float(m[3])),
				"r": float(m[4]), "h": float(m[5])})
	for lk in t.get("lakes", []):
		lakes.append({"c": Vector2(float(lk[0]), float(lk[1])), "r": float(lk[2]), "bed": float(lk[3])})
	for r in t.get("roads", []):
		var a := Vector2(float(r[0]), float(r[1]))
		var b := Vector2(float(r[2]), float(r[3]))
		roads.append([a, b])
		road_ys.append([surface_y(a), surface_y(b)])
	var sq: Array = t.get("square", [0, 0, 7])
	square = Vector2(float(sq[0]), float(sq[1]))
	square_r = float(sq[2])
	var cd: Dictionary = cfg.get("crypt_door", {})
	if cd.has("at"):
		door = Vector2(float(cd["at"][0]), float(cd["at"][1]))
		door_y = float(cd.get("y", door_y))


## Ключ запечённой земли: меняется с данными рельефа и версией формул.
static func bake_key(cfg: Dictionary) -> String:
	var parts := [BAKE_VERSION, cfg.get("terrain", {}), cfg.get("crypt_door", {})]
	return JSON.stringify(parts).md5_text()


## Середина русла (река чуть петляет).
func river_center(x: float) -> float:
	return river_z + sin(x * 0.045) * 3.5


## Высота ровной поверхности в точке (площадка или плато, иначе низина — 0): концы дорог, пандусы.
func surface_y(p: Vector2) -> float:
	var y := 0.0
	for pl in plateaus:
		if _plateau_d(p, pl) <= 0.0:
			y = float(pl["y"])
	for pd in pads:
		if p.distance_to(pd["c"]) <= float(pd["r"]):
			y = float(pd["y"])
	return y


var _grid := PackedFloat32Array()   # высоты на сетке 1 м — считаются один раз (bake), дальше берутся из таблицы
var _baked := false


## Посчитать таблицу высот (один раз при загрузке): трава, деревья и сетка земли потом не пересчитывают шум.
func bake() -> void:
	var n := size + 1
	var half := size * 0.5
	_grid.resize(n * n)
	for iz in n:
		for ix in n:
			_grid[iz * n + ix] = _raw_height(ix - half, iz - half)
	_baked = true


var _grass := PackedByteArray()     # густота травы по сетке 1 м (0 — не растёт), запекается вместе с высотами


## Посчитать таблицу травы (после bake): трава при загрузке больше не считает склоны, дороги и шум на каждую травинку.
func bake_grass() -> void:
	var n := size + 1
	var half := size * 0.5
	_grass.resize(n * n)
	for iz in n:
		focus(Rect2(-half, iz - half - 1.0, float(size), 2.0))
		for ix in n:
			var x := ix - half
			var z := iz - half
			_grass[iz * n + ix] = clampi(int(grass_density(x, z) * 255.0), 1, 255) if grass_ok(x, z) else 0
	focus(Rect2())


func use_grass(g: PackedByteArray) -> void:
	_grass = g


func grass_bytes() -> PackedByteArray:
	return _grass


func grass_fast(x: float, z: float) -> float:
	var n := size + 1
	if _grass.size() != n * n:
		return super.grass_fast(x, z)
	var ix := clampi(int(round(x + size * 0.5)), 0, size)
	var iz := clampi(int(round(z + size * 0.5)), 0, size)
	return _grass[iz * n + ix] / 255.0


## Взять готовую таблицу высот (из TerrainBake).
func use_grid(g: PackedFloat32Array) -> void:
	_grid = g
	_baked = true


func grid() -> PackedFloat32Array:
	return _grid


func height(x: float, z: float) -> float:
	if not _baked:
		return _raw_height(x, z)
	var n := size + 1
	var fx := clampf(x + size * 0.5, 0.0, size - 0.001)
	var fz := clampf(z + size * 0.5, 0.0, size - 0.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var i := iz * n + ix
	var a := lerpf(_grid[i], _grid[i + 1], tx)
	var b := lerpf(_grid[i + n], _grid[i + n + 1], tx)
	return lerpf(a, b, tz)


## Сглаженный квадрат (суперэллипс): углы карты скруглены, край — не по линейке.
static func edge_metric(x: float, z: float) -> float:
	return pow(pow(absf(x), 4.0) + pow(absf(z), 4.0), 0.25)


func _raw_height(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var h := _n1.get_noise_2d(x, z) * 2.2 + 0.6
	h += _n2.get_noise_2d(x, z) * 0.15
	h = maxf(h, water_y + 0.35)          # лужи только в реке: низины выше воды (иначе блики-«шарики» по полю)
	var dh := p.distance_to(hill)
	h += hill_h * exp(-dh * dh / (2.0 * hill_r * hill_r))
	for m in mountains:
		h += _mountain(p, m)
	# край карты: отвесная стена (круче 60°), выше — гребни; дойти до края нельзя
	var e := edge_metric(x, z) - edge + _edge_n.get_noise_2d(x, z) * edge_noise
	if e > 0.0:
		# первые 7 м — отвесная стена (подъём ≥ 1,7 м на метр при любых волнах края), выше — гребни и рваный камень
		var up := maxf(e - 6.0, 0.0)
		h += minf(e, 7.0) * 3.2 + maxf(e - 7.0, 0.0) * 1.25 + absf(_n2.get_noise_2d(x * 0.12, z * 0.12)) * up * 0.6
		h += (_crag.get_noise_2d(x, z) * 0.5 + 0.5) * minf(up, 10.0) * 0.6
	for pl in plateaus:
		var d := _plateau_d(p, pl) + _n2.get_noise_2d(x * 0.2 + 70.0, z * 0.2) * 1.5
		h = lerpf(h, float(pl["y"]), 1.0 - smoothstep(0.0, float(pl["fade"]), d))
	for pd in pads:
		var d := p.distance_to(pd["c"])
		var k := 1.0 - smoothstep(float(pd["r"]), float(pd["r"]) + float(pd["fade"]), d)
		h = lerpf(h, float(pd["y"]), k)
	# дорога сглаживает рельеф под собой; с возвышенности — пандус, по бокам насыпь не круче 0,5 м на метр (без ям)
	var rr := _road_near(p)
	var rd: float = rr.x
	var ry: float = rr.y
	if rd < road_w + 3.0:
		h = lerpf(h, ry, (1.0 - smoothstep(road_w, road_w + 3.0, rd)) * 0.85)
	if rd < 14.0 and ry > 0.05:
		h = maxf(h, ry - maxf(0.0, rd - road_w) * 0.5)
	# река: русло ниже воды, мягкие берега; к краю карты русло мельче — река уходит под скалы
	var dz := absf(z - river_center(x))
	var bank := 1.0 - smoothstep(river_half - 1.0, river_half + 2.5, dz)
	bank *= 1.0 - smoothstep(edge - 14.0, edge - 2.0, absf(x))
	h = lerpf(h, minf(h, river_bed), bank)
	# озёра: чаша, у берега мелко, в середине глубоко — плыть
	for lk in lakes:
		var dl := p.distance_to(lk["c"])
		var r: float = lk["r"]
		if dl < r + 6.0:
			var t := clampf(dl / r, 0.0, 1.0)
			var bowl := lerpf(float(lk["bed"]), water_y - 0.3, t * t)
			h = lerpf(h, minf(h, bowl), 1.0 - smoothstep(r, r + 6.0, dl))
	return _door_fill(x, z, h)


## Поверхность воды над точкой (река или озеро), −INF — суша.
func water_at(x: float, z: float) -> float:
	for lk in lakes:
		if Vector2(x, z).distance_to(lk["c"]) < float(lk["r"]) + 4.0:
			return water_y
	if absf(z - river_center(x)) < river_half + 2.0 and absf(x) < edge - 4.0:
		return water_y
	return -INF


## Скальный массив: короткое подножие, дальше — отвесная стена уступами (слоистая скала, 70°+), сверху рваный гребень.
func _mountain(p: Vector2, m: Dictionary) -> float:
	var a: Vector2 = m["a"]
	var b: Vector2 = m["b"]
	var r: float = m["r"]
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
	var d := p.distance_to(a + ab * t)
	if d > r * 1.2:
		return 0.0
	d += _n1.get_noise_2d(p.x + 400.0, p.y) * r * 0.15
	if d >= r:
		return 0.0
	var k := 1.0 - d / r
	var prof := smoothstep(0.0, 0.2, k) * 0.15 + smoothstep(0.1, 0.55, k) * 0.85
	var sp := prof * 4.0
	prof = lerpf(prof, (floor(sp) + smoothstep(0.3, 0.7, sp - floor(sp))) / 4.0, 0.6)     # уступы-полки
	var crest := 0.72 + absf(_n2.get_noise_2d(p.x * 0.06, p.y * 0.06)) * 0.6
	var crag := _crag.get_noise_2d(p.x, p.y) * 0.5 + 0.5
	return float(m["h"]) * prof * crest * (0.82 + crag * 0.3)


## Расстояние от точки до плато со скруглёнными углами (0 и меньше — внутри).
static func _plateau_d(p: Vector2, pl: Dictionary) -> float:
	var rect: Rect2 = pl["rect"]
	var rr: float = minf(float(pl["round"]), minf(rect.size.x, rect.size.y) * 0.5)
	var q := (p - rect.get_center()).abs() - (rect.size * 0.5 - Vector2(rr, rr))
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - rr


var _focus: Array = []      # дороги около куска, который сейчас строится (трава, сетка земли): остальные не перебираем
var _focused := false


## Сузить поиск дорог до прямоугольника (с запасом); пустой Rect2 — снова все дороги. Трава и сетка земли зовут на свой кусок.
func focus(r: Rect2) -> void:
	if r.size == Vector2.ZERO:
		_focused = false
		return
	_focus.clear()
	var rr := r.grow(16.0)
	for i in roads.size():
		var a: Vector2 = roads[i][0]
		var b: Vector2 = roads[i][1]
		if Rect2(a, Vector2.ZERO).expand(b).grow(0.5).intersects(rr):
			_focus.append(i)
	_focused = true


## Ближайшая дорога: (расстояние, высота дороги в этом месте).
func _road_near(p: Vector2) -> Vector2:
	var best := INF
	var y := 0.0
	for i in (_focus if _focused else range(roads.size())):
		var a: Vector2 = roads[i][0]
		var b: Vector2 = roads[i][1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		if d < best:
			best = d
			y = lerpf(float(road_ys[i][0]), float(road_ys[i][1]), smoothstep(0.0, 1.0, t))
	return Vector2(best, y)


## За стенами входа в склеп (к северу, −Z) склон засыпан вровень с верхом стен: щели между стеной и холмом нет
## (капитан застревал там). По бокам — крутой скальный уступ (круче 50°: не забраться).
func _door_fill(x: float, z: float, h: float) -> float:
	if door.x == INF:
		return h
	var behind := door.y - z                   # >0 — за стеной
	var dx := absf(x - door.x)
	if behind < 0.2 or dx > DOOR_HALF + 3.0:
		return h
	var k := smoothstep(0.2, 0.9, behind) * (1.0 - smoothstep(DOOR_HALF, DOOR_HALF + 3.0, dx))
	return maxf(h, lerpf(h, door_y + DOOR_TOP, k))


func road_distance(x: float, z: float) -> float:
	return _road_near(Vector2(x, z)).x


func in_water(x: float, z: float) -> bool:
	return height(x, z) < water_y


func ground_color(x: float, z: float, n: Vector3) -> Color:
	var g1 := Color(0.25, 0.37, 0.15)
	var g2 := Color(0.36, 0.45, 0.19)
	var c := g1.lerp(g2, clampf(_n2.get_noise_2d(x * 0.4, z * 0.4) * 0.5 + 0.5, 0.0, 1.0))
	c = c.lerp(Color(0.40, 0.36, 0.22), clampf(0.55 - grass_density(x, z), 0.0, 0.55))
	var slope := 1.0 - n.y
	c = c.lerp(Color(0.45, 0.36, 0.24), smoothstep(0.18, 0.32, slope))
	c = c.lerp(Color(0.48, 0.47, 0.44), smoothstep(0.38, 0.55, slope))
	var rd := road_distance(x, z)
	c = c.lerp(Color(0.47, 0.39, 0.26), 1.0 - smoothstep(road_w * 0.6, road_w + 0.6, rd))       # дорога
	var sq := Vector2(x, z).distance_to(square)
	c = c.lerp(Color(0.52, 0.48, 0.40), 1.0 - smoothstep(square_r - 1.0, square_r + 0.5, sq))  # площадь
	var h := height(x, z)
	c = c.lerp(Color(0.33, 0.30, 0.22), 1.0 - smoothstep(water_y - 0.2, water_y + 0.5, h))      # ил у воды
	return c


func grass_ok(x: float, z: float) -> bool:
	if height(x, z) < water_y + 0.3:
		return false
	if road_distance(x, z) < road_w + 0.3 or Vector2(x, z).distance_to(square) < square_r + 0.5:
		return false
	return normal(x, z).y > 0.86


func masks(x: float, z: float) -> Vector2:
	var rd := road_distance(x, z)
	var road := 1.0 - smoothstep(road_w * 0.55, road_w + 0.7, rd)
	var sq := 1.0 - smoothstep(square_r - 1.2, square_r + 0.4, Vector2(x, z).distance_to(square))
	return Vector2(road, sq)


## Внутри ли точка ровного места (площадка или плато, с запасом m): деревья там не растут.
func on_flat_site(x: float, z: float, m: float = 1.5) -> bool:
	var p := Vector2(x, z)
	for pd in pads:
		if p.distance_to(pd["c"]) < float(pd["r"]) + m:
			return true
	for pl in plateaus:
		if _plateau_d(p, pl) < m:
			return true
	return false


## Кусок сетки земли: клетки [ix0, ix0+n) × [iz0, iz0+n) таблицы высот (нужен bake или use_grid). Вершины — в мировых координатах.
func build_chunk(ix0: int, iz0: int, n: int) -> ArrayMesh:
	var half := size * 0.5
	var w := mini(n, size - ix0) + 1
	var d := mini(n, size - iz0) + 1
	var gn := size + 1
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	focus(Rect2(ix0 - half, iz0 - half, n, n))
	verts.resize(w * d)
	norms.resize(w * d)
	cols.resize(w * d)
	uv2.resize(w * d)
	for jz in d:
		for jx in w:
			var gx := ix0 + jx
			var gz := iz0 + jz
			var x := gx - half
			var z := gz - half
			var hl := _grid[gz * gn + maxi(gx - 1, 0)]
			var hr := _grid[gz * gn + mini(gx + 1, size)]
			var hd := _grid[maxi(gz - 1, 0) * gn + gx]
			var hu := _grid[mini(gz + 1, size) * gn + gx]
			var nr := Vector3(hl - hr, 2.0, hd - hu).normalized()
			var i := jz * w + jx
			verts[i] = Vector3(x, _grid[gz * gn + gx], z)
			norms[i] = nr
			cols[i] = ground_color(x, z, nr)
			uv2[i] = masks(x, z)
	for jz in d - 1:
		for jx in w - 1:
			var a := jz * w + jx
			var b := a + 1
			var c := a + w
			var e := c + 1
			idx.append_array([a, b, c, b, e, c])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	focus(Rect2())
	return mesh


## Столкновения земли из таблицы высот.
func build_shape() -> HeightMapShape3D:
	var n := size + 1
	var s := HeightMapShape3D.new()
	s.map_width = n
	s.map_depth = n
	s.map_data = _grid if _baked else super.build_shape().map_data
	return s


## Ловушки рельефа: клетки сетки 1 м, куда от start можно дойти (спуск — любой, подъём — не круче max_rise на метр),
## но откуда к start не вернуться. Нужен bake(). Возвращает мировые точки (x, z) таких клеток.
func traps(start: Vector2, max_rise: float = 0.95) -> Array:
	var fwd := _reach(start, max_rise, false)
	var back := _reach(start, max_rise, true)
	var n := size + 1
	var half := size * 0.5
	var out: Array = []
	for i in n * n:
		if fwd[i] == 1 and back[i] == 0:
			out.append(Vector2(i % n - half, i / n - half))
	return out


## Куда можно дойти от start (по клеткам сетки), если подъём не круче max_rise на метр. reverse — откуда можно прийти в start.
func reachable(start: Vector2, max_rise: float) -> PackedByteArray:
	return _reach(start, max_rise, false)


## Куда дойдёт герой: стоять можно только там, где склон не круче max_slope (тангенс; 50° — 1,19), как у CharacterBody3D
## (на крутом он соскальзывает, как ни иди — хоть наискосок). Ступенька до step м — без оглядки на склон.
func reachable_walk(start: Vector2, max_slope: float = 1.19, step: float = 0.35) -> PackedByteArray:
	var n := size + 1
	var half := size * 0.5
	var steep := PackedByteArray()
	steep.resize(n * n)
	for iz in n:
		for ix in n:
			var hl := _grid[iz * n + maxi(ix - 1, 0)]
			var hr := _grid[iz * n + mini(ix + 1, size)]
			var hd := _grid[maxi(iz - 1, 0) * n + ix]
			var hu := _grid[mini(iz + 1, size) * n + ix]
			if Vector2(hr - hl, hu - hd).length() * 0.5 > max_slope:
				steep[iz * n + ix] = 1
	var sx := clampi(int(round(start.x + half)), 0, size)
	var sz := clampi(int(round(start.y + half)), 0, size)
	var s0 := sz * n + sx
	var mark := PackedByteArray()
	mark.resize(n * n)
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
	var q := PackedInt32Array([s0])
	mark[s0] = 1
	var head := 0
	while head < q.size():
		var c := q[head]
		head += 1
		var cx := c % n
		var cz := c / n
		for dd in dirs:
			var nx: int = cx + dd.x
			var nz: int = cz + dd.y
			if nx < 0 or nz < 0 or nx > size or nz > size:
				continue
			var nb := nz * n + nx
			if mark[nb] == 1:
				continue
			var rise: float = _grid[nb] - _grid[c]
			if rise <= step or (steep[nb] == 0 and rise <= max_slope * (1.4142 if dd.x != 0 and dd.y != 0 else 1.0)):
				mark[nb] = 1
				q.append(nb)
	return mark


func _reach(start: Vector2, max_rise: float, reverse: bool) -> PackedByteArray:
	var n := size + 1
	var half := size * 0.5
	var sx := clampi(int(round(start.x + half)), 0, size)
	var sz := clampi(int(round(start.y + half)), 0, size)
	var s0 := sz * n + sx
	var mark := PackedByteArray()
	mark.resize(n * n)
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
	var q := PackedInt32Array([s0])
	mark[s0] = 1
	var head := 0
	while head < q.size():
		var c := q[head]
		head += 1
		var cx := c % n
		var cz := c / n
		for dd in dirs:
			var nx: int = cx + dd.x
			var nz: int = cz + dd.y
			if nx < 0 or nz < 0 or nx > size or nz > size:
				continue
			var nb := nz * n + nx
			if mark[nb] == 1:
				continue
			var lim := max_rise * (1.4142 if dd.x != 0 and dd.y != 0 else 1.0)
			var rise: float = (_grid[c] - _grid[nb]) if reverse else (_grid[nb] - _grid[c])
			if rise <= lim:
				mark[nb] = 1
				q.append(nb)
	return mark

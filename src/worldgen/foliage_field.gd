class_name FoliageField
extends RefCounted
## Поле растительности верхнего мира (FOLIAGE_AND_AMBIENCE.md §3) — единый источник правды, где и какая трава растёт.
## Строится после WorldGen.generate и до сборки сетки земли; генератор мира не трогает (своё зерно, свои шумы).
##
## Что внутри:
## - грубые поля на сетке G м: дикие поляны (meadow), сухость (dry), полог леса (forest);
## - расстояние до воды на сетке рельефа (для камыша и прибрежной травы);
## - точные фигуры-исключения: дома (+пятачок у двери), мосты (+заход настила на берег), входы в пещеры (+поляна-подход),
##   ориентиры, камни, свои области из data/overworld.json → foliage.overrides и clear_area() на ходу (стык с пещерами).
##   У каждой фигуры — полоса edge_taper, где трава ниже и реже, поэтому края мягкие, без «стрижки под линейку».
## - scatter_chunk(): чистая функция «кусок → экземпляры по слоям» (можно звать из фоновых потоков и из тестов).

const G := 4.0                    # шаг грубой сетки, м
const BUCKET := 32.0              # корзины для быстрого поиска фигур
const LAYERS := ["grass", "tall", "reed", "flower", "fern"]
const LATTICE := 1.0           # шаг решётки условий роста внутри куска, м
const STRIDE := 20                # float на экземпляр в MultiMesh.buffer: 12 (Transform3D) + 4 цвет + 4 свои данные
## Радиус основания ориентиров BuildingKit (м): трава подходит к стене, но не прорастает внутрь.
const LANDMARK_R := {"keep": 12.5, "watchtower": 4.6, "windmill": 4.2, "ruin": 6.8, "great_tree": 1.8}
const FLOWER_COLORS := [Color(0.86, 0.16, 0.12), Color(0.30, 0.42, 0.90), Color(0.96, 0.95, 0.86), Color(0.98, 0.80, 0.18),
	Color(0.78, 0.46, 0.86)]

var t: OverworldTerrain
var s: FoliageSettings
var seed_value := 0
var road_half := 2.1
var nf := 0                       # узлов грубой сетки по стороне
var meadow := PackedFloat32Array()
var dry := PackedFloat32Array()
var forest := PackedFloat32Array()
var water_d := PackedFloat32Array()   # на сетке рельефа: расстояние до воды, м (дальше полосы — big)
var settlements: Array = []       # {c: Vector2, r}
var shapes: Array = []            # фигуры-исключения (см. _add_*)
var build_ms := 0
var _buckets := {}                # Vector2i → PackedInt32Array индексов фигур
var _road_seg := PackedVector2Array()   # отрезки осей дорог парами (a, b)
var _tree_b := {}                 # Vector2i (клетка 8 м) → PackedVector2Array стволов — для find_spot
var _road_b := {}                 # Vector2i → PackedInt32Array номеров отрезков рядом с корзиной
var _clump := FastNoiseLite.new()
var _flower := FastNoiseLite.new()


## Собрать поле по готовому миру. data — data/overworld.json (дороги, foliage.overrides), s — настройки.
static func build(gen: WorldGen, data: Dictionary, settings: FoliageSettings) -> FoliageField:
	var f := FoliageField.new()
	f._build(gen, data, settings)
	return f


func _build(gen: WorldGen, data: Dictionary, settings: FoliageSettings) -> void:
	var t0 := Time.get_ticks_msec()
	t = gen.t
	s = settings
	seed_value = gen.seed_value
	road_half = float(data.get("roads", {}).get("width", 4.2)) * 0.5
	_clump.seed = seed_value + 701
	_clump.frequency = s.clump_freq
	_clump.fractal_octaves = 2
	_flower.seed = seed_value + 702
	_flower.frequency = 0.045
	for st in gen.settlements:
		settlements.append({"c": st["c"], "r": float(st["radius"])})
	_coarse_fields(gen)
	_water_distance()
	_collect_shapes(gen, data)
	_collect_roads(gen)
	build_ms = Time.get_ticks_msec() - t0


# ---------------------------------------------------------------- грубые поля

func _coarse_fields(gen: WorldGen) -> void:
	nf = int(round(t.size / G)) + 1
	meadow.resize(nf * nf)
	dry.resize(nf * nf)
	forest.resize(nf * nf)
	var mn := FastNoiseLite.new()
	mn.seed = seed_value + 703
	mn.frequency = s.meadow_freq
	mn.fractal_octaves = 3
	var dn := FastNoiseLite.new()
	dn.seed = seed_value + 704
	dn.frequency = s.dry_freq
	dn.fractal_octaves = 2
	var lo := s.meadow_cover
	for iz in nf:
		var z := iz * G - t.half
		for ix in nf:
			var x := ix * G - t.half
			var i := iz * nf + ix
			var m := mn.get_noise_2d(x, z) * 0.5 + 0.5
			meadow[i] = smoothstep(1.0 - lo - 0.08, 1.0 - lo + 0.16, m)
			dry[i] = smoothstep(0.45, 0.85, dn.get_noise_2d(x, z) * 0.5 + 0.5)
	# полог леса: каждое дерево «закрывает» круг ~6 м (с затуханием) — под ним трава реже, растут папоротники
	for tr in gen.trees:
		var p: Vector3 = tr["p"]
		var tk := Vector2i(int(floor(p.x / 8.0)), int(floor(p.z / 8.0)))
		var tl: PackedVector2Array = _tree_b.get(tk, PackedVector2Array())
		tl.append(Vector2(p.x, p.z))
		_tree_b[tk] = tl
		var r := 5.5 * float(tr["s"])
		var gx0 := int(floor((p.x - r + t.half) / G))
		var gz0 := int(floor((p.z - r + t.half) / G))
		var gx1 := int(ceil((p.x + r + t.half) / G))
		var gz1 := int(ceil((p.z + r + t.half) / G))
		for gz in range(maxi(gz0, 0), mini(gz1, nf - 1) + 1):
			for gx in range(maxi(gx0, 0), mini(gx1, nf - 1) + 1):
				var d := Vector2(gx * G - t.half - p.x, gz * G - t.half - p.z).length()
				var k := 1.0 - smoothstep(r * 0.45, r, d)
				var i := gz * nf + gx
				if k > forest[i]:
					forest[i] = k


## Билинейная выборка грубого поля.
func _coarse(arr: PackedFloat32Array, x: float, z: float) -> float:
	var fx := clampf((x + t.half) / G, 0.0, nf - 1.001)
	var fz := clampf((z + t.half) / G, 0.0, nf - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var i := iz * nf + ix
	return lerpf(lerpf(arr[i], arr[i + 1], tx), lerpf(arr[i + nf], arr[i + nf + 1], tx), tz)


func meadow_at(x: float, z: float) -> float:
	return _coarse(meadow, x, z)


func dry_at(x: float, z: float) -> float:
	return _coarse(dry, x, z)


func forest_at(x: float, z: float) -> float:
	return _coarse(forest, x, z)


# ---------------------------------------------------------------- вода

## Расстояние до воды: поиск в ширину от узлов воды, у которых есть сухой сосед, на глубину полосы берега.
func _water_distance() -> void:
	var n := t.n
	water_d.resize(n * n)
	water_d.fill(999.0)
	var reach := s.shore_band + 3.0
	var depth := int(ceil(reach / t.cell))
	var src_x := PackedInt32Array()
	src_x.resize(n * n)
	var src_z := PackedInt32Array()
	src_z.resize(n * n)
	var q := PackedInt32Array()
	for iz in range(1, n - 1):
		for ix in range(1, n - 1):
			var i := iz * n + ix
			if t.water[i] == 0:
				continue
			if t.water[i - 1] == 0 or t.water[i + 1] == 0 or t.water[i - n] == 0 or t.water[i + n] == 0:
				water_d[i] = 0.0
				src_x[i] = ix
				src_z[i] = iz
				q.append(i)
	var head := 0
	while head < q.size():
		var i := q[head]
		head += 1
		var ix := i % n
		var iz := i / n
		for nb in [i - 1, i + 1, i - n, i + n]:
			if nb < 0 or nb >= n * n or t.water[nb] != 0:
				continue
			var jx: int = nb % n
			var jz: int = nb / n
			if absi(jx - ix) > 1:
				continue
			var d := Vector2(jx - src_x[i], jz - src_z[i]).length() * t.cell
			if d < water_d[nb] and d <= reach and absi(jx - src_x[i]) <= depth and absi(jz - src_z[i]) <= depth:
				water_d[nb] = d
				src_x[nb] = src_x[i]
				src_z[nb] = src_z[i]
				q.append(nb)


## Расстояние до воды в точке (м); в воде — 0.
func water_dist(x: float, z: float) -> float:
	var fx := clampf(t.gx(x), 0.0, t.n - 1.001)
	var fz := clampf(t.gx(z), 0.0, t.n - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var i := iz * t.n + ix
	var a := lerpf(minf(water_d[i], 50.0), minf(water_d[i + 1], 50.0), tx)
	var b := lerpf(minf(water_d[i + t.n], 50.0), minf(water_d[i + t.n + 1], 50.0), tx)
	return lerpf(a, b, tz)


## Оси дорог отрезками в корзинах: у дороги расстояние считается точно, а не по сетке рельефа (сетка 2 м
## на краю полотна ошибается до метра — трава заходила бы на дорогу).
func _collect_roads(gen: WorldGen) -> void:
	var pad := road_half + s.road_pad + s.road_short + s.edge_taper + 2.0
	for r in gen.roads:
		var pts: PackedVector3Array = r["pts"]
		for i in pts.size() - 1:                  # с мостами: подъезд к настилу — тоже дорога
			var a := Vector2(pts[i].x, pts[i].z)
			var b := Vector2(pts[i + 1].x, pts[i + 1].z)
			var idx := _road_seg.size() / 2
			_road_seg.append(a)
			_road_seg.append(b)
			for bz in range(int(floor((minf(a.y, b.y) - pad) / BUCKET)), int(floor((maxf(a.y, b.y) + pad) / BUCKET)) + 1):
				for bx in range(int(floor((minf(a.x, b.x) - pad) / BUCKET)), int(floor((maxf(a.x, b.x) + pad) / BUCKET)) + 1):
					var k := Vector2i(bx, bz)
					if not _road_b.has(k):
						_road_b[k] = PackedInt32Array()
					var arr: PackedInt32Array = _road_b[k]
					arr.append(idx)
					_road_b[k] = arr


## Расстояние до края дороги, м (отрицательное — на полотне). Рядом с дорогой — точно до оси (и не больше,
## чем по сетке рельефа, по которой дорога красится), вдали — по сетке.
func road_edge(x: float, z: float) -> float:
	var grid := _road_grid(x, z)
	var k := Vector2i(int(floor(x / BUCKET)), int(floor(z / BUCKET)))
	if not _road_b.has(k):
		return grid
	var p := Vector2(x, z)
	var best := INF
	for idx in (_road_b[k] as PackedInt32Array):
		var a := _road_seg[idx * 2]
		var ab := _road_seg[idx * 2 + 1] - a
		var h := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		best = minf(best, p.distance_squared_to(a + ab * h))
	return minf(sqrt(best) - road_half, grid)


func _road_grid(x: float, z: float) -> float:
	var fx := clampf(t.gx(x), 0.0, t.n - 1.001)
	var fz := clampf(t.gx(z), 0.0, t.n - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var i := iz * t.n + ix
	var a := lerpf(minf(t.road_d[i], 999.0), minf(t.road_d[i + 1], 999.0), tx)
	var b := lerpf(minf(t.road_d[i + t.n], 999.0), minf(t.road_d[i + t.n + 1], 999.0), tx)
	return lerpf(a, b, tz) - road_half


func settle_at(p: Vector2) -> float:
	var k := 0.0
	for st in settlements:
		var r := float(st["r"])
		k = maxf(k, 1.0 - smoothstep(r * 0.75, r * 1.05, p.distance_to(st["c"])))
	return k


# ---------------------------------------------------------------- фигуры-исключения

func _collect_shapes(gen: WorldGen, data: Dictionary) -> void:
	for hs in gen.houses:
		var c: Vector2 = hs["c"]
		var yaw := float(hs["yaw"])
		var w := float(hs["w"])
		var d := float(hs["d"])
		var jetty := 0.35 if int(hs.get("floors", 1)) > 1 else 0.0
		_add_rect(c, w * 0.5 + s.house_pad, d * 0.5 + jetty + s.house_pad, yaw, "house")
		_add_circle(BuildingRules.door_point(c, d, yaw, 1.2), s.door_apron, "door")
	for br in gen.bridges:
		var a: Vector3 = br["a"]
		var b: Vector3 = br["b"]
		var dir := Vector2(b.x - a.x, b.z - a.z).normalized()
		var ov := 2.5
		_add_capsule(Vector2(a.x, a.z) - dir * ov, Vector2(b.x, b.z) + dir * ov, float(br.get("width", 4.0)) * 0.5 + s.bridge_pad, "bridge")
	for cv in gen.caves:
		var p: Vector3 = cv["pos"]
		var fc: Vector2 = cv["facing"]
		_add_circle(Vector2(p.x, p.z), s.cave_r, "cave")
		_add_capsule(Vector2(p.x, p.z), Vector2(p.x, p.z) + fc * s.cave_apron, 2.6, "cave_apron")
		var fp := CaveVestibule.footprint(cv)            # сени перед скалой: стены, осыпь, арка
		_add_rect(fp["c"], float(fp["hw"]), float(fp["hd"]), float(fp["yaw"]), "cave_vestibule")
	for lm in gen.landmarks:
		if not lm.has("pos") or str(lm["kind"]) == "church":
			continue
		var p: Vector3 = lm["pos"]
		_add_circle(Vector2(p.x, p.z), float(LANDMARK_R.get(str(lm["kind"]), 5.0)) + s.landmark_pad, "landmark")
	for rk in gen.rocks:
		var p: Vector3 = rk["p"]
		_add_circle(Vector2(p.x, p.z), 0.75 * float(rk["s"]), "rock")
	for ov in data.get("foliage", {}).get("overrides", []):
		var at: Vector2 = Vector2.INF
		if ov.has("at"):
			at = Vector2(float(ov["at"][0]), float(ov["at"][1]))
		elif ov.has("cave"):
			for cv in gen.caves:
				if str(cv["id"]) == str(ov["cave"]):
					var p: Vector3 = cv["pos"]
					at = Vector2(p.x, p.z)
		if at != Vector2.INF:
			_add_circle(at, float(ov.get("r", 4.0)), "override")


func _add_rect(c: Vector2, hw: float, hd: float, yaw: float, kind: String) -> void:
	_add({"k": 0, "c": c, "hw": hw, "hd": hd, "ax": Vector2(cos(yaw), -sin(yaw)), "az": Vector2(sin(yaw), cos(yaw)),
		"bound": Vector2(hw, hd).length(), "kind": kind})


func _add_circle(c: Vector2, r: float, kind: String) -> void:
	_add({"k": 1, "c": c, "r": r, "bound": r, "kind": kind})


func _add_capsule(a: Vector2, b: Vector2, r: float, kind: String) -> void:
	_add({"k": 2, "a": a, "b": b, "c": (a + b) * 0.5, "r": r, "bound": a.distance_to(b) * 0.5 + r, "kind": kind})


func _add(sh: Dictionary) -> void:
	var idx := shapes.size()
	shapes.append(sh)
	var c: Vector2 = sh["c"]
	var r := float(sh["bound"]) + s.edge_taper + 0.5
	for bz in range(int(floor((c.y - r) / BUCKET)), int(floor((c.y + r) / BUCKET)) + 1):
		for bx in range(int(floor((c.x - r) / BUCKET)), int(floor((c.x + r) / BUCKET)) + 1):
			var k := Vector2i(bx, bz)
			if not _buckets.has(k):
				_buckets[k] = PackedInt32Array()
			var arr: PackedInt32Array = _buckets[k]
			arr.append(idx)
			_buckets[k] = arr


## Очистить круг от травы на ходу (вход в пещеру открылся, поставили лагерь…): фигура добавляется, куски
## травы, которые её задевают, система пересоберёт (FoliageSystem.clear_area).
func clear_area(c: Vector2, r: float) -> void:
	_add_circle(c, r, "runtime")


static func shape_sd(sh: Dictionary, p: Vector2) -> float:
	match int(sh["k"]):
		0:
			var q: Vector2 = p - sh["c"]
			var ex := absf(q.dot(sh["ax"])) - float(sh["hw"])
			var ez := absf(q.dot(sh["az"])) - float(sh["hd"])
			return Vector2(maxf(ex, 0.0), maxf(ez, 0.0)).length() + minf(maxf(ex, ez), 0.0)
		1:
			return p.distance_to(sh["c"]) - float(sh["r"])
		_:
			var a: Vector2 = sh["a"]
			var ab: Vector2 = (sh["b"] as Vector2) - a
			var h := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
			return p.distance_to(a + ab * h) - float(sh["r"])


## Наименьшее «расстояние со знаком» до фигур-исключений (меньше 0 — внутри). Дальше полосы — big.
func hard_sd(p: Vector2) -> float:
	var k := Vector2i(int(floor(p.x / BUCKET)), int(floor(p.y / BUCKET)))
	if not _buckets.has(k):
		return 99.0
	var best := 99.0
	for idx in (_buckets[k] as PackedInt32Array):
		best = minf(best, shape_sd(shapes[idx], p))
	return best


# ---------------------------------------------------------------- рост в точке

## Условия в точке: {ok, dens, h_mul, tall, shore, reed_ok, forest, dry, settle, slope, y}. Для травы, тестов и куч.
func site(x: float, z: float) -> Dictionary:
	var out := {"ok": false}
	if not t.inside(x, z):
		return out
	var i := t.near_idx(x, z)
	if t.gorge[i] != 0:
		return out
	var y := t.height(x, z)
	if y > t.snow_line - 10.0:
		return out
	var re := road_edge(x, z)
	if re < s.road_pad:
		return out
	var sd := hard_sd(Vector2(x, z))
	if sd < 0.0:
		return out
	var sl := t.slope(x, z)
	if sl > s.max_slope:
		return out
	var wet := t.water[i] != 0
	var depth := t.water_y - y
	var wd := 0.0 if wet else water_dist(x, z)
	var edge := minf(smoothstep(s.road_pad, s.road_pad + s.edge_taper, re), smoothstep(0.0, s.edge_taper, sd))
	var road_h := lerpf(0.35, 1.0, smoothstep(s.road_pad, s.road_pad + s.road_short, re))
	var shape_h := lerpf(0.3, 1.0, smoothstep(0.0, s.edge_taper * 1.6, sd))
	var st := settle_at(Vector2(x, z))
	var fo := forest_at(x, z)
	var sk := 1.0 - smoothstep(s.max_slope * 0.55, s.max_slope, sl)
	var shore := 1.0 - smoothstep(s.shore_band * 0.35, s.shore_band, wd)
	out["ok"] = true
	out["sd"] = sd
	out["re"] = re
	out["y"] = y
	out["wet"] = wet
	out["depth"] = depth
	out["water_d"] = wd
	out["edge"] = edge
	out["h_mul"] = minf(road_h, shape_h) * lerpf(1.0, s.settle_mow, st) * lerpf(1.0, 0.72, fo)
	out["dens"] = 0.0 if wet else edge * sk * lerpf(1.0, 0.45, fo)
	out["tall"] = maxf(meadow_at(x, z), shore * 0.85) * (1.0 - st) * (1.0 - fo * 0.8) * edge * sk
	out["shore"] = shore
	out["forest"] = fo
	out["dry"] = dry_at(x, z) * (1.0 - shore)
	out["settle"] = st
	out["slope"] = sl
	return out


## Насколько землю под травой красить в цвет травы и каким цветом (для OverworldTerrain.ground_color).
## a — сила (0 — земля как есть), rgb — цвет густой травы у корней.
func ground_mix(x: float, z: float) -> Color:
	var m := meadow_at(x, z)
	var dr := dry_at(x, z)
	var fo := forest_at(x, z)
	var base := s.color_base.lerp(s.color_tip_dry * 0.62, dr * s.dry_amount)
	base = base.lerp(s.color_root.lerp(s.color_base, 0.5), m * 0.45)                # густые поляны — темнее у земли
	base = base.lerp(Color(0.20, 0.22, 0.10), fo * 0.55)                              # лесная подстилка
	var a := s.ground_tint * (0.7 + 0.3 * m)
	if re_near_road(x, z):
		a *= 0.4
	return Color(base.r, base.g, base.b, clampf(a, 0.0, 1.0))


func re_near_road(x: float, z: float) -> bool:
	return road_edge(x, z) < s.road_pad + 1.0


# ---------------------------------------------------------------- раскладка куска

## Экземпляры всех слоёв в куске key (сторона chunk м). Чистая функция: то же поле и тот же кусок — тот же результат.
## Условия роста считаются на решётке 1 м (site), у границ (стены, дорога, вода) каждый кандидат проверяется точно.
## Вывод: {center: Vector3, layers: {слой: {buf: PackedFloat32Array, count, keep, ymin, ymax}}}.
## Свои данные экземпляра (INSTANCE_CUSTOM): x — сухость, y — сочность/случайный оттенок, z — случайное, w — порядок 0..1
## (первые mid_keep остаются в средней зоне). Цвет экземпляра (COLOR): цвет земли у корня; у цветов — цвет лепестков.
func scatter_chunk(key: Vector2i, chunk: float) -> Dictionary:
	var x0 := key.x * chunk
	var z0 := key.y * chunk
	var center := Vector3(x0 + chunk * 0.5, 0.0, z0 + chunk * 0.5)
	center.y = t.height(center.x, center.z)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(key.x, key.y, seed_value))
	var cells := int(ceil(chunk / LATTICE))
	var lat: Array = []
	lat.resize((cells + 1) * (cells + 1))
	var any := false
	for jz in cells + 1:
		for jx in cells + 1:
			var st := site(x0 + jx * LATTICE, z0 + jz * LATTICE)
			if bool(st["ok"]):
				st["root"] = _root_color(x0 + jx * LATTICE, z0 + jz * LATTICE, float(st["forest"]))
				any = true
			lat[jz * (cells + 1) + jx] = st
	var area := chunk * chunk
	var dm := s.density
	var layers := {}
	var tries := {"grass": s.meadow_per_m2, "tall": s.tall_per_m2, "reed": s.reed_per_m2, "flower": s.flower_per_m2,
		"fern": s.fern_per_m2}
	for ln in LAYERS:
		var arr: Array = []
		# спрайты капитана: в одной карточке много травинок — пучков реже (FoliageSettings.sprite_density)
		var sm := float(s.sprite_density.get(ln, 1.0)) if (s.sprites and FoliageMeshes.sprite_path(ln) != "") else 1.0
		var nt := int(area * float(tries[ln]) * dm * sm) if any else 0
		for _n in nt:
			var x := x0 + rng.randf() * chunk
			var z := z0 + rng.randf() * chunk
			var r1 := rng.randf()
			var r2 := rng.randf()
			var r3 := rng.randf()
			var r4 := rng.randf()
			var st: Dictionary = lat[int(round((z - z0) / LATTICE)) * (cells + 1) + int(round((x - x0) / LATTICE))]
			if not bool(st["ok"]):
				continue
			var e := _place(ln, st, x, z, r1, r2, r3, r4)
			if not e.is_empty():
				arr.append(e)
		layers[ln] = _pack(arr, center)
	return {"center": center, "layers": layers, "key": key}


func _pack(arr: Array, center: Vector3) -> Dictionary:
	var buf := PackedFloat32Array()
	buf.resize(arr.size() * STRIDE)
	var ymin := INF
	var ymax := -INF
	for k in arr.size():
		var e: Dictionary = arr[k]
		var o := k * STRIDE
		var yaw := float(e["yaw"])
		var sx := float(e["w"])
		var sy := float(e["h"])
		var cs := cos(yaw)
		var sn := sin(yaw)
		var p: Vector3 = e["p"]
		var ly := p.y - center.y
		# Transform3D построчно: базис — поворот вокруг Y и масштаб (sx, sy, sx), затем сдвиг от центра куска
		buf[o] = cs * sx
		buf[o + 1] = 0.0
		buf[o + 2] = sn * sx
		buf[o + 3] = p.x - center.x
		buf[o + 4] = 0.0
		buf[o + 5] = sy
		buf[o + 6] = 0.0
		buf[o + 7] = ly
		buf[o + 8] = -sn * sx
		buf[o + 9] = 0.0
		buf[o + 10] = cs * sx
		buf[o + 11] = p.z - center.z
		var c: Color = e["col"]
		buf[o + 12] = c.r
		buf[o + 13] = c.g
		buf[o + 14] = c.b
		buf[o + 15] = c.a
		buf[o + 16] = float(e["dry"])
		buf[o + 17] = float(e["lush"])
		buf[o + 18] = float(e["rnd"])
		buf[o + 19] = (k + 0.5) / arr.size()
		ymin = minf(ymin, ly)
		ymax = maxf(ymax, ly + sy)
	return {"buf": buf, "count": arr.size(), "keep": int(ceil(arr.size() * s.mid_keep)),
		"ymin": ymin if arr.size() > 0 else 0.0, "ymax": ymax if arr.size() > 0 else 0.0}


## Один кандидат слоя ln в точке (x, z); st — условия ближайшего узла решётки. Пусто — здесь не растёт.
func _place(ln: String, st: Dictionary, x: float, z: float, r1: float, r2: float, r3: float, r4: float) -> Dictionary:
	# точные проверки у границ: решётка 1 м не должна «пропустить» травинку на дорогу, в стену или в воду
	if float(st["sd"]) < LATTICE * 1.5 + 0.2 and hard_sd(Vector2(x, z)) < 0.0:
		return {}
	if float(st["re"]) < s.road_pad + LATTICE * 1.5 and road_edge(x, z) < s.road_pad:
		return {}
	var y := t.height(x, z)
	if ln != "reed" and (y < t.water_y + 0.08 or t.water[t.near_idx(x, z)] != 0):
		return {}
	var cl := _clump.get_noise_2d(x, z) * 0.5 + 0.5
	var clump := lerpf(1.0, smoothstep(0.3, 0.68, cl), s.clump_contrast)
	var jit := 1.0 + (r2 - 0.5) * 2.0 * s.height_jitter
	var dens := 0.0
	var h := 0.0
	var w := 1.0
	var col: Color = st["root"]
	match ln:
		"grass":
			dens = float(st["dens"]) * lerpf(0.55, 1.0, clump)
			h = lerpf(s.base_height, s.max_height * 0.8, float(st["tall"]) * clump) * jit * float(st["h_mul"])
			w = lerpf(0.85, 1.25, r3)
		"tall":
			dens = float(st["dens"]) * float(st["tall"]) * clump
			h = s.max_height * lerpf(0.82, 1.12, r2) * lerpf(0.75, 1.0, clump) * float(st["h_mul"])
			w = lerpf(0.9, 1.35, r3)
		"reed":
			var wd := float(st["water_d"])
			var depth := t.water_y - y
			if depth > 0.0:
				dens = 1.0 - smoothstep(0.15, 0.45, depth)                     # мелководье у берега
				y = maxf(y, t.water_y - 0.45)
			else:
				dens = (1.0 - smoothstep(0.0, s.shore_band * 0.55, wd)) * float(st["edge"])
			dens *= lerpf(0.45, 1.0, clump) * (1.0 - float(st["settle"]) * 0.6)
			h = s.reed_height * lerpf(0.75, 1.15, r2) * maxf(float(st["h_mul"]), 0.7)
			w = lerpf(0.9, 1.3, r3)
		"flower":
			if bool(st["wet"]):
				return {}
			var fl := _flower.get_noise_2d(x, z) * 0.5 + 0.5
			dens = float(st["dens"]) * smoothstep(0.52, 0.72, fl) * (1.0 - float(st["forest"])) * (1.0 - float(st["shore"]) * 0.7)
			dens = maxf(dens, float(st["dens"]) * float(st["settle"]) * 0.35)               # палисадники у домов
			h = lerpf(0.42, 0.75, r2) * lerpf(0.8, 1.25, float(st["tall"])) * maxf(float(st["h_mul"]), 0.6)
			w = lerpf(0.9, 1.2, r3)
			var cn := _flower.get_noise_2d(x * 0.3 + 91.0, z * 0.3 - 37.0) * 0.5 + 0.5
			col = FLOWER_COLORS[int(floor(cn * FLOWER_COLORS.size() * 1.6 + r4 * 0.8)) % FLOWER_COLORS.size()]
		"fern":
			if bool(st["wet"]):
				return {}
			dens = smoothstep(0.3, 0.75, float(st["forest"])) * float(st["edge"]) * (1.0 - smoothstep(0.5, 0.8, float(st["slope"])))
			h = lerpf(0.55, 0.95, r2) * float(st["h_mul"]) / 0.72
			w = h * lerpf(0.9, 1.25, r3)
	if dens <= 0.0 or r1 > dens or h < 0.06:
		return {}
	return {"p": Vector3(x, y - 0.03, z), "yaw": r4 * TAU, "w": w, "h": h, "col": col,
		"dry": float(st["dry"]) * s.dry_amount, "lush": float(st["shore"]) * 0.6 + r3 * 0.4, "rnd": r2}


## Цвет у корня — от земли под пучком (переход трава/земля без шва).
func _root_color(x: float, z: float, fo: float) -> Color:
	var gm := ground_mix(x, z)
	var c := s.color_root.lerp(Color(gm.r, gm.g, gm.b) * 0.55, 0.45)
	return c.lerp(Color(0.13, 0.12, 0.07), fo * 0.4)


# ---------------------------------------------------------------- кусты и места

## Кусты: опушки леса, обочины (не на дороге), берега, палисадники. Свои числа случайности — от зерна мира.
## Вывод: Array of {p: Vector3, s: float, yaw: float, v: int (вид 0..2)}.
func bushes() -> Array:
	var out: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 31 + 7
	var sp := s.bush_spacing
	var lim := t.half * 0.88
	var z := -lim
	while z < lim:
		var x := -lim
		while x < lim:
			var px := x + rng.randf() * sp
			var pz := z + rng.randf() * sp
			var roll := rng.randf()
			var sc := rng.randf_range(0.7, 1.35)
			var yaw := rng.randf() * TAU
			var v := rng.randi() % 3
			x += sp
			var st := site(px, pz)
			if not bool(st["ok"]) or bool(st["wet"]) or float(st["y"]) < t.water_y + 0.2 or float(st["water_d"]) < 1.0:
				continue
			var fo := float(st["forest"])
			var edge_forest := smoothstep(0.08, 0.35, fo) * (1.0 - smoothstep(0.6, 0.95, fo))
			var re := road_edge(px, pz)
			var shoulder := smoothstep(2.0, 3.5, re) * (1.0 - smoothstep(6.0, 12.0, re)) * 0.35
			var shore := float(st["shore"]) * 0.4
			var garden := float(st["settle"]) * 0.18
			var p := maxf(maxf(edge_forest, shoulder), maxf(shore, garden)) * s.bush_cover * float(st["edge"])
			if hard_sd(Vector2(px, pz)) < 1.5 * sc or re < 2.0:
				continue
			if roll > p or float(st["slope"]) > 0.6:
				continue
			out.append({"p": Vector3(px, float(st["y"]) - 0.1, pz), "s": sc, "yaw": yaw, "v": v})
		z += sp
	return out


## Расстояние до ближайшего ствола, м (дальше 8 м — 8).
func tree_dist(p: Vector2) -> float:
	var k := Vector2i(int(floor(p.x / 8.0)), int(floor(p.y / 8.0)))
	var best := 8.0
	for dz in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			for q in (_tree_b.get(k + Vector2i(dx, dz), PackedVector2Array()) as PackedVector2Array):
				best = minf(best, p.distance_to(q))
	return best


## Лучшее место вида kind ("meadow" — дикая поляна, "shore" — камыш у воды) ближе всего к точке near.
## Нужна ровная земля и запас от исключений; для испытательной сцены и сценариев.
func find_spot(kind: String, near: Vector2, max_r: float = 320.0) -> Vector3:
	var best := Vector3.INF
	var best_score := -INF
	var step := 6.0
	var r := -max_r
	while r <= max_r:
		var q := -max_r
		while q <= max_r:
			var p := near + Vector2(q, r)
			q += step
			if p.distance_to(near) > max_r:
				continue
			var st := site(p.x, p.y)
			if not bool(st["ok"]) or bool(st["wet"]) or float(st["slope"]) > 0.25 or road_edge(p.x, p.y) < 6.0:
				continue
			if hard_sd(p) < 6.0 or tree_dist(p) < 4.0:
				continue
			var score := 0.0
			match kind:
				"meadow":
					score = float(st["tall"]) * float(st["edge"]) - float(st["forest"]) - float(st["shore"]) * 0.5
				"shore":
					var wd := float(st["water_d"])
					if wd < 2.0 or wd > 4.5:
						continue
					score = float(st["edge"]) - absf(wd - 3.0) * 0.1
				"forest":                       # опушка: полог рядом, но камере есть место
					score = 1.0 - absf(float(st["forest"]) - 0.5) * 2.0 - float(st["slope"])
			score -= p.distance_to(near) / max_r * 0.25
			if score > best_score:
				best_score = score
				best = Vector3(p.x, float(st["y"]), p.y)
		r += step
	return best

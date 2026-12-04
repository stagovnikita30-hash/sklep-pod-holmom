class_name WorldGen
extends RefCounted
## Генератор верхнего мира (этап 5, WORLD_GEN_PLAN.md). Чистая логика без узлов: из data/overworld.json и зерна
## строит таблицу высот (OverworldTerrain) и списки — поселения, ориентиры, входы в пещеры, дороги, мосты, дома,
## деревья, камни. Узлы из этого собирает OverworldLab. Одно зерно — один и тот же мир (тест test_worldgen_seed).
##
## Слои рельефа (по порядку):
##   1. долины и холмы — шум с искривлением (domain warp) + гребни;
##   2. горные массивы вдоль ломаных (художественные точки), седловина-перевал;
##   3. столовые горы (плато с обрывами) и одна тропа-пандус наверх;
##   4. скрытые карманы — чаши за кольцом скал с одним проходом;
##   5. стена гор по краю карты;
##   6. долина и русло реки, разлом (ущелье), озёра — вырезаются;
##   7. площадки поселений и ориентиров, дороги (поиск пути, уклон не круче max_grade), подсыпка под дома.

var cfg := {}
var seed_value := 1
var t: OverworldTerrain
var play := 440.0
var mountains: Array = []    # {name, pts: PackedVector2Array, width, height, pass, pass_depth}
var plateaus: Array = []     # {name, c: Vector2, r, height, cliff, top_y, ramp_a: Vector2, ramp_b: Vector2}
var river := {}              # {pts: PackedVector2Array (частые), width, valley, ...}
var gorge := {}
var lakes: Array = []        # {name, c: Vector2, r, depth}
var pockets: Array = []      # {name, c: Vector2, r, rim, gap}
var settlements: Array = []  # {id, name, c: Vector2, y, radius, houses, stable, church}
var landmarks: Array = []    # {id, kind, name, pos: Vector3, top: float, yaw}
var caves: Array = []        # {id, pos: Vector3, yaw, cell, facing: Vector2}
var sites := {}              # id → Vector3 (концы дорог)
var roads: Array = []        # {a, b, pts: PackedVector3Array}
var bridges: Array = []      # {kind, over, a: Vector3, b: Vector3, span, width}
var houses: Array = []       # {kind, style, c: Vector2, yaw, w, d, floors, settlement, roof}
var trees: Array = []        # {p: Vector3, kind: String, s: float}
var rocks: Array = []        # {p: Vector3, s: float}
var stable := {}             # {c: Vector2, yaw} — конюшня (лошадь и овёс)
var spawn := Vector3.ZERO
var spawn_yaw := 0.0
var times := {}              # этап → мс

var _rng := RandomNumberGenerator.new()
var _rot := 0                # поворот раскладки на _rot × 90°
var _mirror := false
var _hills := FastNoiseLite.new()
var _ridge := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _border := FastNoiseLite.new()
var _forest := FastNoiseLite.new()
var _river_d := PackedFloat32Array()   # расстояние до оси реки (м)
var _gorge_d := PackedFloat32Array()


## Построить мир. seed_ < 0 — зерно из данных; size_/cell_ > 0 — другой размер (маленькая карта для тестов).
static func generate(data: Dictionary, seed_: int = -1, size_: float = 0.0, cell_: float = 0.0) -> WorldGen:
	var g := WorldGen.new()
	g.run(data, seed_, size_, cell_)
	return g


func run(data: Dictionary, seed_: int, size_: float, cell_: float) -> void:
	cfg = data
	seed_value = seed_ if seed_ >= 0 else int(cfg.get("seed", 1))
	var sz := size_ if size_ > 0.0 else float(cfg.get("size", 1024))
	var cl := cell_ if cell_ > 0.0 else float(cfg.get("cell", 2.0))
	play = minf(float(cfg.get("play_radius", 440)), sz * 0.43)
	t = OverworldTerrain.new(sz, cl, seed_value)
	t.water_y = float(cfg.get("river", {}).get("water_y", 1.2))
	t.snow_line = float(cfg.get("snow_line", 72.0))
	_rng.seed = hash("world:%d" % seed_value)
	var lay: Dictionary = cfg.get("layout", {})
	_rot = (seed_value % 4) if bool(lay.get("rotate_by_seed", true)) else 0
	_mirror = (int(seed_value / 4) % 2 == 1) if bool(lay.get("mirror_by_seed", true)) else false
	_setup_noise()
	_step("layout", _layout)
	_step("base", _base_heights)
	_step("mountains", _stamp_mountains)
	_step("plateaus", _stamp_plateaus)
	_step("pockets", _stamp_pockets)
	_step("border", _stamp_border)
	_step("water", _carve_water)
	_step("sites", _place_sites)
	_step("caves", _find_caves)
	_step("roads", _build_roads)
	_step("houses", _place_houses)
	_step("water_mask", _update_water_mask)
	_step("trees", _scatter)
	_step("vestibules", _clear_vestibules)
	_choose_spawn()


## Сени пещер выступают из скалы (CaveVestibule): деревья и камни с их площади убираем. Без случайности — раскладка
## всего остального мира по зерну не меняется.
func _clear_vestibules() -> void:
	if caves.is_empty():
		return
	var fps: Array = []
	for cv in caves:
		fps.append(CaveVestibule.footprint(cv))
	var inside := func(p: Vector3, pad: float) -> bool:
		for fp in fps:
			var yaw := float(fp["yaw"])
			var q := Vector2(p.x, p.z) - (fp["c"] as Vector2)
			var lx := q.dot(Vector2(cos(yaw), -sin(yaw)))
			var lz := q.dot(Vector2(sin(yaw), cos(yaw)))
			if absf(lx) < float(fp["hw"]) + pad and absf(lz) < float(fp["hd"]) + pad:
				return true
		return false
	trees = trees.filter(func(tr: Dictionary) -> bool: return not inside.call(tr["p"], 2.5))
	rocks = rocks.filter(func(rk: Dictionary) -> bool: return not inside.call(rk["p"], 0.8 * float(rk["s"])))


func _step(id: String, f: Callable) -> void:
	var t0 := Time.get_ticks_usec()
	f.call()
	times[id] = (Time.get_ticks_usec() - t0) / 1000


func total_ms() -> int:
	var s := 0
	for k in times:
		s += int(times[k])
	return s


func _setup_noise() -> void:
	var b: Dictionary = cfg.get("base", {})
	_hills.seed = seed_value
	_hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_hills.frequency = float(b.get("hills_freq", 0.0042))
	_hills.fractal_octaves = 4
	_hills.domain_warp_enabled = true
	_hills.domain_warp_amplitude = float(b.get("warp", 55.0))
	_hills.domain_warp_frequency = 0.004
	_ridge.seed = seed_value + 3
	_ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_ridge.fractal_octaves = 4
	_ridge.frequency = float(b.get("ridge_freq", 0.009))
	_detail.seed = seed_value + 5
	_detail.frequency = float(b.get("detail_freq", 0.05))
	_detail.fractal_octaves = 2
	_border.seed = seed_value + 9
	_border.frequency = 0.012
	_border.fractal_octaves = 3
	_forest.seed = seed_value + 13
	_forest.frequency = float(cfg.get("trees", {}).get("forest_freq", 0.006))
	_forest.fractal_octaves = 3


# ---------------------------------------------------------------- 0. раскладка по зерну

## Доли радиуса [-1..1] → метры, с поворотом/отражением раскладки и сдвигом.
func _pt(a, jitter: bool = true) -> Vector2:
	var p := Vector2(float(a[0]), float(a[1]))
	if _mirror:
		p.x = -p.x
	for i in _rot:
		p = Vector2(-p.y, p.x)
	if jitter:
		var j := float(cfg.get("layout", {}).get("jitter", 0.035))
		p += Vector2(_rng.randf_range(-j, j), _rng.randf_range(-j, j))
	return p * play


func _pts(list: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for a in list:
		out.append(_pt(a))
	return out


func _layout() -> void:
	for m in cfg.get("mountains", []):
		mountains.append({"name": str(m.get("name", "")), "pts": _spline(_pts(m["pts"]), t.cell),
				"width": float(m.get("width", 0.12)) * play, "height": float(m.get("height", 70.0)),
				"pass": float(m.get("pass", -1.0)), "pass_depth": float(m.get("pass_depth", 0.0))})
	for p in cfg.get("plateaus", []):
		plateaus.append({"name": str(p.get("name", "")), "c": _pt(p["at"]), "r": float(p.get("r", 0.1)) * play,
				"height": float(p.get("height", 20.0)), "cliff": float(p.get("cliff", 6.0))})
	var rv: Dictionary = cfg.get("river", {})
	if rv.has("pts"):
		river = rv.duplicate()
		river["pts"] = _spline(_pts(rv["pts"]), t.cell)
	var gg: Dictionary = cfg.get("gorge", {})
	if gg.has("pts"):
		gorge = gg.duplicate()
		gorge["pts"] = _spline(_pts(gg["pts"]), t.cell)
	for lk in cfg.get("lakes", []):
		lakes.append({"name": str(lk.get("name", "")), "c": _pt(lk["at"]), "r": float(lk.get("r", 0.08)) * play,
				"depth": float(lk.get("depth", 4.0))})
	for pk in cfg.get("pockets", []):
		var gap := float(pk.get("gap", 0.0))
		if _mirror:
			gap = PI - gap
		gap += _rot * PI * 0.5
		pockets.append({"name": str(pk.get("name", "")), "c": _pt(pk["at"]), "r": float(pk.get("r", 0.07)) * play,
				"rim": float(pk.get("rim", 12.0)), "gap": gap})
	for s in cfg.get("settlements", []):
		settlements.append({"id": str(s["id"]), "name": str(s.get("name", s["id"])), "c": _pt(s["at"]),
				"radius": float(s.get("radius", 50.0)), "houses": int(s.get("houses", 6)),
				"stable": bool(s.get("stable", false)), "church": bool(s.get("church", false)), "y": 0.0})


## Гладкая кривая через точки (Катмулл — Ром), шаг step м.
static func _spline(p: PackedVector2Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if p.size() < 2:
		return p
	for i in p.size() - 1:
		var p0 := p[maxi(i - 1, 0)]
		var p1 := p[i]
		var p2 := p[i + 1]
		var p3 := p[mini(i + 2, p.size() - 1)]
		var steps := maxi(2, int(p1.distance_to(p2) / step))
		for k in steps:
			var u := float(k) / steps
			var u2 := u * u
			var u3 := u2 * u
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * u + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * u3))
	out.append(p[p.size() - 1])
	return out


## Поле расстояний до кривой: в каждом узле в пределах radius — расстояние до ближайшей точки кривой и её доля длины.
func _dist_field(pts: PackedVector2Array, radius: float) -> Array:
	var d := PackedFloat32Array()
	var s := PackedFloat32Array()
	d.resize(t.n * t.n)
	d.fill(INF)
	s.resize(t.n * t.n)
	var cnt := pts.size()
	var r_cells := int(ceil(radius / t.cell))
	for k in cnt:
		var p := pts[k]
		var cx := int(round(t.gx(p.x)))
		var cz := int(round(t.gx(p.y)))
		var frac := float(k) / maxf(1.0, cnt - 1.0)
		for iz in range(maxi(0, cz - r_cells), mini(t.n - 1, cz + r_cells) + 1):
			var dz := t.wx(iz) - p.y
			for ix in range(maxi(0, cx - r_cells), mini(t.n - 1, cx + r_cells) + 1):
				var dx := t.wx(ix) - p.x
				var dd := sqrt(dx * dx + dz * dz)
				var i := iz * t.n + ix
				if dd < d[i]:
					d[i] = dd
					s[i] = frac
	return [d, s]


# ---------------------------------------------------------------- 1. долины и холмы

func _base_heights() -> void:
	var b: Dictionary = cfg.get("base", {})
	var vy := float(b.get("valley_y", 3.0))
	var amp := float(b.get("hills_amp", 15.0))
	var ramp := float(b.get("ridge_amp", 8.0))
	var damp := float(b.get("detail_amp", 0.9))
	var n := t.n
	for iz in n:
		var z := t.wx(iz)
		for ix in n:
			var x := t.wx(ix)
			var v := clampf(_hills.get_noise_2d(x, z) * 0.75 + 0.5, 0.0, 1.0)
			var hills := pow(v, 1.6) * amp                       # широкие долины, круглые холмы
			var rg := (_ridge.get_noise_2d(x, z) * 0.5 + 0.5)
			hills += rg * rg * ramp * smoothstep(0.35, 0.8, v)     # гребни — только на холмах, не в долинах
			t.h[iz * n + ix] = vy + hills + _detail.get_noise_2d(x, z) * damp


# ---------------------------------------------------------------- 2. горы

func _stamp_mountains() -> void:
	for m in mountains:
		var w := float(m["width"])
		var hh := float(m["height"])
		var f := _dist_field(m["pts"], w)
		var d: PackedFloat32Array = f[0]
		var s: PackedFloat32Array = f[1]
		var ps := float(m["pass"])
		var pd := float(m["pass_depth"])
		for i in d.size():
			if d[i] >= w:
				continue
			var k := 1.0 - d[i] / w
			var x := t.wx(i % t.n)
			var z := t.wx(i / t.n)
			var rg := _ridge.get_noise_2d(x * 1.7, z * 1.7) * 0.5 + 0.5
			var prof := pow(k, 1.35) * (0.62 + 0.38 * rg)          # склон + рваные гребни
			if ps >= 0.0:
				prof *= 1.0 - pd * exp(-pow((s[i] - ps) / 0.07, 2.0))   # седловина перевала
			t.h[i] += hh * prof


# ---------------------------------------------------------------- 3. столовые горы (плато с обрывами + пандус)

func _stamp_plateaus() -> void:
	for p in plateaus:
		var c: Vector2 = p["c"]
		var r := float(p["r"])
		var cliff := float(p["cliff"])
		var top := t.height(c.x, c.y) + float(p["height"])
		p["top_y"] = top
		var rr := r + cliff
		for iz in range(maxi(0, int(t.gx(c.y - rr * 1.2))), mini(t.n - 1, int(t.gx(c.y + rr * 1.2)) + 1) + 1):
			for ix in range(maxi(0, int(t.gx(c.x - rr * 1.2))), mini(t.n - 1, int(t.gx(c.x + rr * 1.2)) + 1) + 1):
				var q := Vector2(t.wx(ix), t.wx(iz)) - c
				var ang := q.angle()
				var edge := r * (1.0 + 0.12 * _border.get_noise_2d(cos(ang) * 60.0 + c.x, sin(ang) * 60.0 + c.y))
				var k := 1.0 - smoothstep(edge, edge + cliff, q.length())
				if k <= 0.0:
					continue
				var i := iz * t.n + ix
				var top_here := top + _detail.get_noise_2d(t.wx(ix), t.wx(iz)) * 0.5
				t.h[i] = maxf(t.h[i], lerpf(t.h[i], top_here, k))
	# пандус: одна тропа наверх — к ближайшему поселению
	for p in plateaus:
		var c: Vector2 = p["c"]
		var best := Vector2(0, 0)
		var bd := INF
		for s in settlements:
			var dd := c.distance_to(s["c"])
			if dd < bd:
				bd = dd
				best = s["c"]
		var want := (best - c).normalized() if bd < INF else Vector2(0, 1)
		var top := float(p["top_y"])
		var grade := float(cfg.get("roads", {}).get("max_grade", 0.2)) * 0.8
		var length := float(p["height"]) / grade
		var dir := want
		var best_score := INF
		for j in 24:                            # пандус — подальше от реки, разлома, озёр и края мира, по возможности к поселению
			var cand := Vector2.from_angle(TAU * j / 24.0)
			var score := (1.0 - cand.dot(want)) * 2.0
			for k in 9:
				var q: Vector2 = c + cand * (float(p["r"]) + length * k / 8.0)
				score += _layout_clash(q) * 10.0
			if score < best_score:
				best_score = score
				dir = cand
		var a: Vector2 = c + dir * (float(p["r"]) - 4.0)
		var b: Vector2 = a + dir * length
		p["ramp_a"] = a
		p["ramp_b"] = b
		var bottom := t.height(b.x, b.y)
		var steps := int(length / t.cell)
		for k in steps + 1:
			var u := float(k) / steps
			var q := a.lerp(b, u)
			var y := lerpf(top, maxf(bottom, top - float(p["height"])), u)
			_set_disc(q, 5.0, 4.0, y)


## Насколько точка мешает (по художественным точкам, до вырезания воды): 1 — у реки, разлома, озера, края или другого плато.
func _layout_clash(q: Vector2) -> float:
	var v := 0.0
	if edge_k(q.x, q.y) > 0.8:
		v += 1.0
	if river.has("pts") and _poly_dist(river["pts"], q) < float(river.get("valley", 34.0)) + 10.0:
		v += 1.0
	if gorge.has("pts") and _poly_dist(gorge["pts"], q) < float(gorge.get("width", 17.0)) * 0.5 + float(gorge.get("rise_width", 55.0)) + 8.0:
		v += 1.0
	for lk in lakes:
		if q.distance_to(lk["c"]) < float(lk["r"]) + 25.0:
			v += 1.0
	return v


static func _poly_dist(pts: PackedVector2Array, q: Vector2) -> float:
	var best := INF
	var k := 0
	while k < pts.size():
		best = minf(best, pts[k].distance_to(q))
		k += 3
	return best


## Землю — к высоте y в круге (насыпь или выемка пандуса), с плавным краем.
func _set_disc(c: Vector2, r: float, fade: float, y: float) -> void:
	var rr := r + fade
	for iz in range(maxi(0, int(t.gx(c.y - rr))), mini(t.n - 1, int(t.gx(c.y + rr)) + 1) + 1):
		for ix in range(maxi(0, int(t.gx(c.x - rr))), mini(t.n - 1, int(t.gx(c.x + rr)) + 1) + 1):
			var i := iz * t.n + ix
			var k := 1.0 - smoothstep(r, rr, Vector2(t.wx(ix), t.wx(iz)).distance_to(c))
			if k >= 0.999:
				t.h[i] = y
			elif y > t.h[i]:
				t.h[i] = lerpf(t.h[i], y, k)          # насыпь — плавно
			else:
				t.h[i] = lerpf(t.h[i], y, k * k)      # выемка — круче, но не ступенькой


## Поднять землю до y в круге (насыпь), с плавным краем.
func _raise_disc(c: Vector2, r: float, fade: float, y: float) -> void:
	var rr := r + fade
	for iz in range(maxi(0, int(t.gx(c.y - rr))), mini(t.n - 1, int(t.gx(c.y + rr)) + 1) + 1):
		for ix in range(maxi(0, int(t.gx(c.x - rr))), mini(t.n - 1, int(t.gx(c.x + rr)) + 1) + 1):
			var i := iz * t.n + ix
			var k := 1.0 - smoothstep(r, rr, Vector2(t.wx(ix), t.wx(iz)).distance_to(c))
			var target := lerpf(t.h[i], y, k)
			if target > t.h[i]:
				t.h[i] = target


# ---------------------------------------------------------------- 4. скрытые карманы

func _stamp_pockets() -> void:
	for p in pockets:
		var c: Vector2 = p["c"]
		var r := float(p["r"])
		var rim := float(p["rim"])
		var gap := float(p["gap"])
		var floor_y := t.height(c.x, c.y)
		p["floor_y"] = floor_y
		var rr := r * 1.7
		for iz in range(maxi(0, int(t.gx(c.y - rr))), mini(t.n - 1, int(t.gx(c.y + rr)) + 1) + 1):
			for ix in range(maxi(0, int(t.gx(c.x - rr))), mini(t.n - 1, int(t.gx(c.x + rr)) + 1) + 1):
				var q := Vector2(t.wx(ix), t.wx(iz)) - c
				var d := q.length()
				var i := iz * t.n + ix
				var inner := 1.0 - smoothstep(r * 0.55, r * 0.85, d)
				t.h[i] = lerpf(t.h[i], floor_y, inner)          # ровная чаша внутри
				var ad := absf(wrapf(q.angle() - gap, -PI, PI))
				var open := smoothstep(0.22, 0.42, ad)           # проход в кольце
				var ring := exp(-pow((d - r) / (r * 0.32), 2.0))
				t.h[i] += rim * ring * open * (0.75 + 0.25 * (_ridge.get_noise_2d(t.wx(ix) * 2.0, t.wx(iz) * 2.0) * 0.5 + 0.5))


# ---------------------------------------------------------------- 5. край мира

func _stamp_border() -> void:
	var bd: Dictionary = cfg.get("border", {})
	var start := float(bd.get("start", 0.86))
	var hh := float(bd.get("height", 120.0))
	var nz := float(bd.get("noise", 26.0))
	for iz in t.n:
		for ix in t.n:
			var x := t.wx(ix)
			var z := t.wx(iz)
			var e := pow(pow(absf(x) / t.half, 6.0) + pow(absf(z) / t.half, 6.0), 1.0 / 6.0)   # скруглённый квадрат
			e += _border.get_noise_2d(x, z) * 0.05
			if e <= start:
				continue
			var k := smoothstep(start, 1.0, e)
			var i := iz * t.n + ix
			t.h[i] += k * k * hh + k * (_ridge.get_noise_2d(x * 0.7, z * 0.7) * 0.5 + 0.5) * nz


## Насколько точка внутри мира: 0 — центр, 1 — край (тот же скруглённый квадрат).
func edge_k(x: float, z: float) -> float:
	return pow(pow(absf(x) / t.half, 6.0) + pow(absf(z) / t.half, 6.0), 1.0 / 6.0)


# ---------------------------------------------------------------- 6. река, разлом, озёра

func _carve_water() -> void:
	var wy := t.water_y
	if river.has("pts"):
		var half_w := float(river.get("width", 11.0)) * 0.5
		var valley := float(river.get("valley", 34.0))
		var bank := float(river.get("bank", 1.6))
		var depth := float(river.get("depth", 2.8))
		var f := _dist_field(river["pts"], valley + 30.0)
		_river_d = f[0]
		for i in _river_d.size():
			var d := _river_d[i]
			if d >= valley + 30.0:
				continue
			var floor_v := wy + bank
			var kv := 1.0 - smoothstep(valley * 0.5, valley + 30.0, d)       # долина реки: склоны к ровному полу
			t.h[i] = lerpf(t.h[i], floor_v, kv * kv * (3.0 - 2.0 * kv))
			var kc := 1.0 - smoothstep(half_w - 1.0, half_w + 2.5, d)         # русло
			var bed := wy - depth * (1.0 - pow(minf(d / half_w, 1.0), 2.0)) - 0.3
			t.h[i] = lerpf(t.h[i], bed, kc)
	if gorge.has("pts"):
		var gp: PackedVector2Array = gorge["pts"]
		var gw := float(gorge.get("width", 17.0)) * 0.5
		var gf := float(gorge.get("floor", 5.0)) * 0.5
		var gdep := float(gorge.get("depth", 22.0))
		var rise := float(gorge.get("rise", 0.0))
		if rise > 0.0:                            # разлом режет каменную полку, а не ровную долину
			var rw := float(gorge.get("rise_width", 60.0))
			var fr := _dist_field(gp, gw + rw)
			var dr: PackedFloat32Array = fr[0]
			var sr: PackedFloat32Array = fr[1]
			var top := float(cfg.get("base", {}).get("valley_y", 3.0)) + rise
			for i in dr.size():
				if dr[i] >= gw + rw:
					continue
				var k := (1.0 - smoothstep(gw, gw + rw, dr[i])) * (1.0 - smoothstep(0.8, 1.0, sr[i]))
				var x := t.wx(i % t.n)
				var z := t.wx(i / t.n)
				var y := top + _ridge.get_noise_2d(x * 1.3, z * 1.3) * 3.0
				t.h[i] = maxf(t.h[i], lerpf(t.h[i], y, k * k * (3.0 - 2.0 * k)))
		var rims := PackedFloat32Array()
		for p in gp:
			rims.append(t.height(p.x, p.y))
		var f2 := _dist_field(gp, gw + 6.0)
		_gorge_d = f2[0]
		var s2: PackedFloat32Array = f2[1]
		for i in _gorge_d.size():
			var d := _gorge_d[i]
			if d >= gw + 6.0:
				continue
			var si := clampi(int(s2[i] * (gp.size() - 1)), 0, gp.size() - 1)
			var end_k := smoothstep(0.82, 1.0, s2[i])                        # к устью дно выходит к реке
			var floor_y := lerpf(maxf(rims[si] - gdep, wy + 0.4), wy + 0.4, end_k)
			var x := t.wx(i % t.n)
			var z := t.wx(i / t.n)
			var wob := _detail.get_noise_2d(x * 0.6, z * 0.6) * 1.5           # неровные стены
			var k := 1.0 - smoothstep(gf, gw + wob, d)
			var target := lerpf(t.h[i], floor_y, k)
			if target < t.h[i]:
				t.h[i] = target
			if d < gw - 0.5:
				t.gorge[i] = 1
	for lk in lakes:
		var c: Vector2 = lk["c"]
		var r := float(lk["r"])
		var dep := float(lk["depth"])
		var rr := r + 22.0
		for iz in range(maxi(0, int(t.gx(c.y - rr))), mini(t.n - 1, int(t.gx(c.y + rr)) + 1) + 1):
			for ix in range(maxi(0, int(t.gx(c.x - rr))), mini(t.n - 1, int(t.gx(c.x + rr)) + 1) + 1):
				var i := iz * t.n + ix
				var d := Vector2(t.wx(ix), t.wx(iz)).distance_to(c)
				var shore := 1.0 - smoothstep(r, rr, d)
				t.h[i] = lerpf(t.h[i], wy + 0.8, shore * shore)
				var kb := 1.0 - smoothstep(r * 0.75, r * 1.05, d)
				t.h[i] = lerpf(t.h[i], wy - dep * (1.0 - pow(minf(d / r, 1.0), 2.0)) - 0.3, kb)
	_update_water_mask()


## Вода там, где земля ниже уровня воды в коридоре реки или в чаше озера.
func _update_water_mask() -> void:
	t.water.fill(0)
	var half_w := float(river.get("width", 11.0)) * 0.5 + 3.0
	for i in t.h.size():
		if t.h[i] >= t.water_y - 0.02:
			continue
		if _river_d.size() == t.h.size() and _river_d[i] < half_w:
			t.water[i] = OverworldTerrain.WATER_RIVER
	for lk in lakes:
		var c: Vector2 = lk["c"]
		var r := float(lk["r"]) * 1.1
		for iz in range(maxi(0, int(t.gx(c.y - r))), mini(t.n - 1, int(t.gx(c.y + r)) + 1) + 1):
			for ix in range(maxi(0, int(t.gx(c.x - r))), mini(t.n - 1, int(t.gx(c.x + r)) + 1) + 1):
				var i := iz * t.n + ix
				if t.h[i] < t.water_y - 0.02:
					t.water[i] = OverworldTerrain.WATER_LAKE


# ---------------------------------------------------------------- 7. поселения и ориентиры

func _place_sites() -> void:
	for s in settlements:
		var c: Vector2 = _flat_spot(s["c"], float(s["radius"]) * 0.6, float(s["radius"]))
		s["c"] = c
		var y := _mean_height(c, float(s["radius"]) * 0.6)
		s["y"] = y
		_soft_flatten(c, float(s["radius"]), y, 0.82)
		sites[str(s["id"])] = Vector3(c.x, t.height(c.x, c.y), c.y)
	for l in cfg.get("landmarks", []):
		var kind := str(l.get("kind", ""))
		var lm := {"id": str(l["id"]), "kind": kind, "name": str(l.get("name", l["id"])), "yaw": _rng.randf() * TAU}
		var pos := Vector2.ZERO
		match str(l.get("on", "")):
			"pass":
				var m: Dictionary = mountains[clampi(int(l.get("mountain", 0)), 0, mountains.size() - 1)]
				var pts: PackedVector2Array = m["pts"]
				pos = _saddle(pts, float(m["pass"]))
			"plateau":
				var p: Dictionary = plateaus[clampi(int(l.get("plateau", 0)), 0, plateaus.size() - 1)]
				pos = p["c"]
				lm["plateau"] = p
			_:
				if l.has("settlement"):
					pos = Vector2.ZERO    # церковь ставит раскладка домов (она — часть поселения)
				else:
					pos = _highest_near(_pt(l["near"]), float(l.get("search", 0.08)) * play)
		if l.has("settlement"):
			lm["settlement"] = str(l["settlement"])
			landmarks.append(lm)
			continue
		var y := t.height(pos.x, pos.y)
		if kind == "keep":
			y = _mean_height(pos, 10.0)
		t.flatten_circle(pos, _pad_r(kind), 5.0, y)
		lm["pos"] = Vector3(pos.x, y, pos.y)
		lm["top"] = _top_h(kind)
		t.mark_busy_circle(pos, _pad_r(kind) + 1.0)
		landmarks.append(lm)
		sites[str(lm["id"])] = lm["pos"]
		if lm.has("plateau"):                     # на плато — одна тропа: дороги приходят к низу пандуса
			var pl: Dictionary = lm["plateau"]
			var rb: Vector2 = pl["ramp_b"]
			sites[str(lm["id"])] = Vector3(rb.x, t.height(rb.x, rb.y), rb.y)


func _pad_r(kind: String) -> float:
	return {"keep": 15.0, "watchtower": 6.5, "windmill": 6.0, "ruin": 9.0, "great_tree": 7.0}.get(kind, 6.0)


## Высота постройки ориентира над землёй (для проверки видимости).
static func _top_h(kind: String) -> float:
	return {"church": 25.0, "watchtower": 19.0, "keep": 23.0, "windmill": 15.0, "ruin": 9.0, "great_tree": 21.0}.get(kind, 10.0)


## Ровное место рядом с c: меньше всего уклон и нет воды в радиусе r.
func _flat_spot(c: Vector2, search: float, r: float) -> Vector2:
	var best := c
	var bs := INF
	for k in 28:
		var q := c if k == 0 else c + Vector2(_rng.randf_range(-search, search), _rng.randf_range(-search, search))
		var score := 0.0
		for j in 8:
			var a := TAU * j / 8.0
			var p := q + Vector2(cos(a), sin(a)) * r * 0.6
			score += t.slope(p.x, p.y)
			if _near_water(p, 6.0):
				score += 3.0
		score += q.distance_to(c) / search * 0.4
		if score < bs:
			bs = score
			best = q
	return best


func _near_water(p: Vector2, r: float) -> bool:
	if _river_d.size() == t.h.size() and _river_d[t.near_idx(p.x, p.y)] < float(river.get("width", 11.0)) * 0.5 + r:
		return true
	if _gorge_d.size() == t.h.size() and _gorge_d[t.near_idx(p.x, p.y)] < float(gorge.get("width", 17.0)) * 0.5 + r:
		return true
	for lk in lakes:
		if p.distance_to(lk["c"]) < float(lk["r"]) + r:
			return true
	return false


func _mean_height(c: Vector2, r: float) -> float:
	var s := 0.0
	var k := 0
	for j in 13:
		var a := TAU * j / 12.0
		var p := c + (Vector2(cos(a), sin(a)) * r if j < 12 else Vector2.ZERO)
		s += t.height(p.x, p.y)
		k += 1
	return s / k


func _soft_flatten(c: Vector2, r: float, y: float, strength: float) -> void:
	for iz in range(maxi(0, int(t.gx(c.y - r))), mini(t.n - 1, int(t.gx(c.y + r)) + 1) + 1):
		for ix in range(maxi(0, int(t.gx(c.x - r))), mini(t.n - 1, int(t.gx(c.x + r)) + 1) + 1):
			var i := iz * t.n + ix
			if t.water[i] != 0 or t.gorge[i] != 0:
				continue
			var k := (1.0 - smoothstep(r * 0.45, r, Vector2(t.wx(ix), t.wx(iz)).distance_to(c))) * strength
			t.h[i] = lerpf(t.h[i], y, k)


## Самая высокая пологая точка рядом (мельница, руина, дуб — на возвышении, чтобы их видно издалека).
func _highest_near(c: Vector2, r: float) -> Vector2:
	var best := c
	var by := -INF
	var step := maxf(t.cell * 2.0, 5.0)
	var steps := int(r / step)
	for jz in range(-steps, steps + 1):
		for jx in range(-steps, steps + 1):
			var p := c + Vector2(jx, jz) * step
			if p.distance_to(c) > r or not t.inside(p.x, p.y) or edge_k(p.x, p.y) > 0.82:
				continue
			if _near_water(p, 8.0) or t.slope(p.x, p.y) > 0.3:
				continue
			var around := 0.0                      # к вершине должна вести дорога: склоны вокруг не круче ~25°
			for j in 8:
				var q := p + Vector2.from_angle(TAU * j / 8.0) * 16.0
				around += t.slope(q.x, q.y)
			if around / 8.0 > 0.45:
				continue
			var y := t.height(p.x, p.y)
			if y > by:
				by = y
				best = p
	return best


## Седловина перевала: самая низкая точка гребня (оси хребта) около доли s его длины.
func _saddle(pts: PackedVector2Array, s: float) -> Vector2:
	var c := clampi(int(s * (pts.size() - 1)), 0, pts.size() - 1)
	var span := maxi(3, int(pts.size() * 0.06))
	var best := pts[c]
	var by := INF
	for k in range(maxi(0, c - span), mini(pts.size() - 1, c + span) + 1):
		var y := t.height(pts[k].x, pts[k].y)
		if y < by:
			by = y
			best = pts[k]
	return best


# ---------------------------------------------------------------- 7б. входы в пещеры (стык с этапом 6)

func _find_caves() -> void:
	var cc: Dictionary = cfg.get("caves", {})
	var count := int(cc.get("count", 3))
	var min_cliff := float(cc.get("min_cliff", 8.0))
	var probe := float(cc.get("probe", 7.0))
	var spacing := float(cc.get("spacing", 150.0))
	var cand: Array = []
	var step := maxf(t.cell * 3.0, 6.0)
	var lim := play * 1.02
	var z := -lim
	while z <= lim:
		var x := -lim
		while x <= lim:
			var p := Vector2(x + _rng.randf_range(-2.0, 2.0), z + _rng.randf_range(-2.0, 2.0))
			x += step
			if edge_k(p.x, p.y) > 0.8 or t.slope(p.x, p.y) > 0.3 or _near_water(p, 6.0) or t.is_busy(p.x, p.y):
				continue
			var y0 := t.height(p.x, p.y)
			var best_dir := Vector2.ZERO
			var best_rise := 0.0
			for j in 12:
				var a := TAU * j / 12.0
				var dir := Vector2(cos(a), sin(a))
				var q := p + dir * probe
				var rise := t.height(q.x, q.y) - y0
				var mid := t.height(p.x + dir.x * probe * 0.5, p.y + dir.y * probe * 0.5) - y0
				var back := t.height(p.x - dir.x * 5.0, p.y - dir.y * 5.0) - y0
				if rise >= min_cliff and mid >= min_cliff * 0.3 and absf(back) < 1.2 and rise > best_rise:
					best_rise = rise
					best_dir = dir
			if best_dir != Vector2.ZERO:
				cand.append({"p": p, "dir": best_dir, "score": best_rise + _rng.randf() * 2.0})
		z += step
	cand.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["score"]) > float(b["score"]))
	for c in cand:
		if caves.size() >= count:
			break
		var p: Vector2 = c["p"]
		var ok := true
		for cv in caves:
			if p.distance_to(Vector2((cv["pos"] as Vector3).x, (cv["pos"] as Vector3).z)) < spacing:
				ok = false
				break
		for sid in sites:
			var sp: Vector3 = sites[sid]
			if p.distance_to(Vector2(sp.x, sp.z)) < 40.0:
				ok = false
		if not ok:
			continue
		var dir: Vector2 = c["dir"]
		var y := t.height(p.x, p.y)
		var mouth := p + dir * 2.0
		t.flatten_circle(p - dir * 1.5, 4.5, 4.0, y)
		var cid := "cave%d" % caves.size()
		var yaw := atan2(-dir.x, -dir.y)            # лицом от скалы (+z входа смотрит наружу)
		caves.append({"id": cid, "pos": Vector3(mouth.x, y, mouth.y), "yaw": yaw, "cell": float(cc.get("cell", 4.0)),
				"facing": -dir})
		t.mark_busy_circle(mouth, 5.0)
		sites[cid] = Vector3(p.x - dir.x * 3.0, y, p.y - dir.y * 3.0)


# ---------------------------------------------------------------- 7в. дороги и мосты

func _build_roads() -> void:
	var rc: Dictionary = cfg.get("roads", {})
	var grid := float(rc.get("grid", 8.0))
	var nr := int(t.size / grid)
	var astar := AStarGrid2D.new()
	astar.region = Rect2i(0, 0, nr, nr)
	astar.cell_size = Vector2(1, 1)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()
	var sc := float(rc.get("slope_cost", 60.0))
	var wc := float(rc.get("water_cost", 45.0))
	var gc := float(rc.get("gorge_cost", 70.0))
	var solid := float(rc.get("solid_slope", 1.1))
	var ns := _node_slopes()
	var per := maxi(1, int(round(grid / t.cell)))
	var g_edge := float(gorge.get("width", 17.0)) * 0.5 + 4.0
	var has_gd := _gorge_d.size() == t.h.size()
	for jz in nr:
		for jx in nr:
			var x := (jx + 0.5) * grid - t.half
			var z := (jz + 0.5) * grid - t.half
			var s := 0.0                         # крутизна по всем узлам клетки (обрыв не проскочит между пробами)
			var s_mean := 0.0
			var wet := false
			var gor := false
			for kz in per + 1:
				var iz := mini(jz * per + kz, t.n - 1)
				for kx in per + 1:
					var i := iz * t.n + mini(jx * per + kx, t.n - 1)
					s = maxf(s, ns[i])
					s_mean += ns[i]
					wet = wet or t.water[i] != 0
					gor = gor or t.gorge[i] != 0 or (has_gd and _gorge_d[i] < g_edge)   # стены разлома — не стена, а переправа
			s_mean /= float((per + 1) * (per + 1))
			var sw := 0.7 * s_mean + 0.3 * s
			var w := 1.0 + sc * sw * sw
			if wet or (t.height(x, z) < t.water_y + 0.1 and _near_water(Vector2(x, z), 1.0)):
				w = 1.0 + wc + sc * 0.05             # над водой встанет мост: крутизна берега не в счёт
			if gor:
				w = 1.0 + gc
			if t.is_busy(x, z):
				w += 8.0
			var p := Vector2i(jx, jz)
			if edge_k(x, z) > 0.9 or (s_mean > solid and not gor and not wet):
				astar.set_point_solid(p, true)
			else:
				astar.set_point_weight_scale(p, w)
	_gorge_crossings()
	var ids: Array = sites.keys()
	for id in ids:
		var sp: Vector3 = sites[id]
		var cpt := Vector2i(clampi(int((sp.x + t.half) / grid), 0, nr - 1), clampi(int((sp.z + t.half) / grid), 0, nr - 1))
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var q := cpt + Vector2i(dx, dz)
				if astar.is_in_boundsv(q):
					astar.set_point_solid(q, false)
	var links := _mst_links(ids)
	var extra: Array = rc.get("extra_links", []).duplicate()
	for k in int(gorge.get("crossings_n", 0)):
		extra.append(["gorge_a%d" % k, "gorge_b%d" % k])
	for l in extra:
		var a := str(l[0])
		var b := str(l[1])
		if sites.has(a) and sites.has(b) and not links.has([a, b]) and not links.has([b, a]):
			links.append([a, b])
	var joined := {}
	var li := 0
	while li < links.size():
		var l: Array = links[li]
		li += 1
		var a3: Vector3 = sites[l[0]]
		var b3: Vector3 = sites[l[1]]
		var pa := Vector2i(clampi(int((a3.x + t.half) / grid), 0, nr - 1), clampi(int((a3.z + t.half) / grid), 0, nr - 1))
		var pb := Vector2i(clampi(int((b3.x + t.half) / grid), 0, nr - 1), clampi(int((b3.z + t.half) / grid), 0, nr - 1))
		var path := astar.get_id_path(pa, pb, true)
		if path.size() < 2 or path[path.size() - 1] != pb:
			# не дойти: соединить с другим ближайшим объектом; совсем никак — вход в пещеру выбрасываем
			var b_id := str(l[1])
			var tries: int = int(l[2]) if l.size() > 2 else 0
			if tries < 4 and not joined.has(b_id):
				var alt := _nearest_site(b_id, [str(l[0])] + (l[3] if l.size() > 3 else []), tries)
				if alt != "":
					links.append([alt, b_id, tries + 1, [str(l[0])] + (l[3] if l.size() > 3 else [])])
					continue
			if b_id.begins_with("cave") and not joined.has(b_id):
				_drop_cave(b_id)
			continue
		joined[str(l[0])] = true
		joined[str(l[1])] = true
		var pts := PackedVector2Array([Vector2(a3.x, a3.z)])
		for k in range(1, path.size() - 1):
			pts.append(Vector2((path[k].x + 0.5) * grid - t.half, (path[k].y + 0.5) * grid - t.half))
		pts.append(Vector2(b3.x, b3.z))
		pts = _chaikin(_chaikin(_chaikin(pts)))
		pts = _resample(pts, t.cell)
		var road := _road_profile(pts, str(l[0]), str(l[1]))
		roads.append(road)
		_flatten_road(road)                      # по очереди: следующая дорога подхватывает уже врезанное полотно
	for lm in landmarks:                         # тропа по пандусу на плато: высоты — сам пандус
		if not lm.has("plateau"):
			continue
		var pl: Dictionary = lm["plateau"]
		var lp: Vector3 = lm["pos"]
		var rp := _resample(PackedVector2Array([pl["ramp_b"], pl["ramp_a"], Vector2(lp.x, lp.z)]), t.cell)
		var p3 := PackedVector3Array()
		var fx := PackedByteArray()
		for q in rp:
			p3.append(Vector3(q.x, t.height(q.x, q.y), q.y))
			fx.append(1)
		var ramp_road := {"a": str(lm["id"]) + "_ramp", "b": str(lm["id"]), "pts": p3, "fixed": fx}
		roads.append(ramp_road)
		_flatten_road(ramp_road)


## Ближайший к id объект, кроме перечисленных (для повторной попытки дороги).
func _nearest_site(id: String, skip: Array, _k: int) -> String:
	var p: Vector3 = sites[id]
	var best := ""
	var bd := INF
	for o in sites:
		if str(o) == id or skip.has(str(o)):
			continue
		var d := p.distance_to(sites[o])
		if d < bd:
			bd = d
			best = str(o)
	return best


func _drop_cave(id: String) -> void:
	for i in caves.size():
		if str(caves[i]["id"]) == id:
			caves.remove_at(i)
			break
	sites.erase(id)


## Крутизна в каждом узле (подъём на метр) — прямо по таблице, без билинейной выборки.
func _node_slopes() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(t.h.size())
	var n := t.n
	var inv := 1.0 / (2.0 * t.cell)
	for iz in range(1, n - 1):
		for ix in range(1, n - 1):
			var i := iz * n + ix
			var dx := (t.h[i + 1] - t.h[i - 1]) * inv
			var dz := (t.h[i + n] - t.h[i - n]) * inv
			out[i] = sqrt(dx * dx + dz * dz)
	return out


## Переход через разлом там, где велят данные (gorge.crossings — доли длины): по точке на каждом берегу —
## дорога между ними обязательно пересечёт разлом, и там встанет подвесной мост.
func _gorge_crossings() -> void:
	if not gorge.has("pts"):
		return
	var gp: PackedVector2Array = gorge["pts"]
	var gw := float(gorge.get("width", 17.0)) * 0.5
	var k := 0
	for f in gorge.get("crossings", []):
		var i := clampi(int(float(f) * (gp.size() - 1)), 1, gp.size() - 2)
		var dir := (gp[i + 1] - gp[i - 1]).normalized()
		var nrm := Vector2(-dir.y, dir.x)
		for side in 2:
			var q := gp[i] + nrm * (gw + 10.0) * (1.0 if side == 0 else -1.0)
			var y := t.height(q.x, q.y)
			t.flatten_circle(q, 4.0, 4.0, y)
			sites["gorge_%s%d" % ["a" if side == 0 else "b", k]] = Vector3(q.x, y, q.y)
		k += 1
	gorge["crossings_n"] = k


## Связи дорог: минимальное остовное дерево по расстоянию (Прим) — каждый объект на дороге, без лишних петель.
func _mst_links(ids: Array) -> Array:
	var out: Array = []
	if ids.size() < 2:
		return out
	var inside := {ids[0]: true}
	while inside.size() < ids.size():
		var best_a := ""
		var best_b := ""
		var bd := INF
		for a in inside:
			for b in ids:
				if inside.has(b):
					continue
				var pa: Vector3 = sites[a]
				var pb: Vector3 = sites[b]
				var d := Vector2(pa.x, pa.z).distance_to(Vector2(pb.x, pb.z)) + 5.0 * absf(pa.y - pb.y)   # подъём — длинная дорога
				if d < bd:
					bd = d
					best_a = str(a)
					best_b = str(b)
		inside[best_b] = true
		out.append([best_a, best_b])
	return out


static func _chaikin(p: PackedVector2Array) -> PackedVector2Array:
	if p.size() < 3:
		return p
	var out := PackedVector2Array([p[0]])
	for i in p.size() - 1:
		out.append(p[i].lerp(p[i + 1], 0.25))
		out.append(p[i].lerp(p[i + 1], 0.75))
	out.append(p[p.size() - 1])
	return out


static func _resample(p: PackedVector2Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array([p[0]])
	var carry := 0.0
	for i in p.size() - 1:
		var a := p[i]
		var b := p[i + 1]
		var seg := a.distance_to(b)
		var dpos := step - carry
		while dpos <= seg:
			out.append(a.lerp(b, dpos / seg))
			dpos += step
		carry = seg - (dpos - step)
	if out[out.size() - 1].distance_to(p[p.size() - 1]) > step * 0.3:
		out.append(p[p.size() - 1])
	return out


## Высоты дороги: мосты там, где путь пересёк воду или разлом; между мостами — сглаженная высота земли
## с уклоном не круче max_grade (подъёмы — серпантином поиска пути, насыпи — подсыпкой).
func _road_profile(pts: PackedVector2Array, a_id: String, b_id: String) -> Dictionary:
	var rc: Dictionary = cfg.get("roads", {})
	var bc: Dictionary = cfg.get("bridges", {})
	var g := float(rc.get("max_grade", 0.2))
	var cnt := pts.size()
	var flag := PackedInt32Array()
	flag.resize(cnt)
	for i in cnt:
		var p := pts[i]
		if t.is_gorge(p.x, p.y):
			flag[i] = 2
		elif t.water_kind(p.x, p.y) != 0 or (_river_d.size() == t.h.size() and _river_d[t.near_idx(p.x, p.y)] < float(river.get("width", 11.0)) * 0.5 + 0.5):
			flag[i] = 1
	# пролёты: от последнего сухого отсчёта до первого сухого, с запасом на берег
	var spans: Array = []
	var i0 := 0
	while i0 < cnt:
		if flag[i0] == 0:
			i0 += 1
			continue
		var over := flag[i0]
		var i1 := i0
		while i1 + 1 < cnt and flag[i1 + 1] != 0:
			i1 += 1
			if flag[i1] == 2:
				over = 2
		var a := maxi(0, i0 - 2)
		var b := mini(cnt - 1, i1 + 2)
		while a > 0 and (t.slope(pts[a].x, pts[a].y) > 0.6 or _near_water(pts[a], 0.5)):
			a -= 1
		while b < cnt - 1 and (t.slope(pts[b].x, pts[b].y) > 0.6 or _near_water(pts[b], 0.5)):
			b += 1
		if not spans.is_empty() and a <= int(spans[spans.size() - 1][1]):
			spans[spans.size() - 1][1] = b                # слились — один мост
		else:
			spans.append([a, b, over])
		i0 = i1 + 1
	var ys := PackedFloat32Array()
	ys.resize(cnt)
	var fixed := PackedByteArray()
	fixed.resize(cnt)
	var hw := float(rc.get("width", 4.2)) * 0.5
	for i in cnt:
		ys[i] = t.height(pts[i].x, pts[i].y)
		if t.road_d[t.near_idx(pts[i].x, pts[i].y)] < hw * 0.8:
			fixed[i] = 1                         # здесь уже лежит другая дорога — идём по её полотну
	fixed[0] = 1
	fixed[cnt - 1] = 1
	var bridge_list: Array = []
	for sp in spans:
		var a := int(sp[0])
		var b := int(sp[1])
		var span := pts[a].distance_to(pts[b])
		var ya := ys[a]
		var yb := ys[b]
		var mg := float(bc.get("max_deck_grade", 0.18))
		if absf(ya - yb) > mg * span:          # насыпь у низкого берега: настил не круче max_deck_grade
			if ya < yb:
				ya = yb - mg * span
			else:
				yb = ya - mg * span
		ys[a] = ya
		ys[b] = yb
		fixed[a] = 1
		fixed[b] = 1
		for k in range(a + 1, b):
			fixed[k] = 2                         # над водой/разломом — без земли
		bridge_list.append({"ia": a, "ib": b, "over": "gorge" if int(sp[2]) == 2 else "river"})
	# сглаживание между закреплёнными точками
	var win := int(rc.get("smooth", 7))
	var sm := ys.duplicate()
	for i in cnt:
		if fixed[i] != 0:
			continue
		var s := 0.0
		var k := 0
		for j in range(maxi(0, i - win), mini(cnt - 1, i + win) + 1):
			if fixed[j] == 2:
				continue
			s += ys[j]
			k += 1
		sm[i] = s / maxf(1.0, k)
	ys = sm
	var step := t.cell
	for _pass in 3:
		_cone_clamp(ys, fixed, g * step)
		for i in range(1, cnt):
			if fixed[i] == 0 and fixed[i - 1] != 2:
				ys[i] = clampf(ys[i], ys[i - 1] - g * step, ys[i - 1] + g * step)
		for i in range(cnt - 2, -1, -1):
			if fixed[i] == 0 and fixed[i + 1] != 2:
				ys[i] = clampf(ys[i], ys[i + 1] - g * step, ys[i + 1] + g * step)
	_cone_clamp(ys, fixed, g * step)
	var p3 := PackedVector3Array()
	for i in cnt:
		p3.append(Vector3(pts[i].x, ys[i], pts[i].y))
	for br in bridge_list:
		var a3 := p3[int(br["ia"])]
		var b3 := p3[int(br["ib"])]
		var span := Vector2(a3.x, a3.z).distance_to(Vector2(b3.x, b3.z))
		var kind := "rope"
		if br["over"] == "river":
			kind = "stone" if span <= float(bc.get("stone_max_span", 34.0)) else "timber"
		bridges.append({"kind": kind, "over": br["over"], "a": a3, "b": b3, "span": span,
				"width": float(bc.get("deck_width", 4.0)), "road": "%s-%s" % [a_id, b_id]})
		var mid := (a3 + b3) * 0.5
		t.mark_busy(Vector2(mid.x, mid.z), float(bc.get("deck_width", 4.0)) + 2.0, span + 4.0,
				atan2(b3.x - a3.x, b3.z - a3.z), 1.0)
	return {"a": a_id, "b": b_id, "pts": p3, "fixed": fixed}


## Высота свободного отсчёта не дальше «конусов» уклона от закреплённых соседей слева и справа (концы, мосты,
## уже лежащие дороги): от закреплённой точки дорога поднимается не круче gs на шаг. Нельзя уложиться — середина.
static func _cone_clamp(ys: PackedFloat32Array, fixed: PackedByteArray, gs: float) -> void:
	var cnt := ys.size()
	var lo_l := PackedFloat32Array()
	var hi_l := PackedFloat32Array()
	lo_l.resize(cnt)
	hi_l.resize(cnt)
	var fy := NAN
	var fd := 0
	for i in cnt:
		if fixed[i] == 1:
			fy = ys[i]
			fd = 0
		elif fixed[i] == 2:
			fy = NAN
		else:
			fd += 1
		lo_l[i] = -INF if is_nan(fy) else fy - gs * fd
		hi_l[i] = INF if is_nan(fy) else fy + gs * fd
	fy = NAN
	fd = 0
	for i in range(cnt - 1, -1, -1):
		if fixed[i] == 1:
			fy = ys[i]
			fd = 0
			continue
		elif fixed[i] == 2:
			fy = NAN
			continue
		fd += 1
		var lo := maxf(lo_l[i], -INF if is_nan(fy) else fy - gs * fd)
		var hi := minf(hi_l[i], INF if is_nan(fy) else fy + gs * fd)
		if lo > hi:
			ys[i] = (lo + hi) * 0.5
		else:
			ys[i] = clampf(ys[i], lo, hi)


## Врезать дорогу в землю: высота — от ближайшего отсчёта этой дороги, обочина — плавный переход, краска дороги.
## Узлы, где ближе уже лежащая дорога, не трогаются (на перекрёстках полотно одно).
func _flatten_road(road: Dictionary) -> void:
	var rc: Dictionary = cfg.get("roads", {})
	var hw := float(rc.get("width", 4.2)) * 0.5
	var sh := float(rc.get("shoulder", 4.0))
	var r := hw + sh
	var rc_cells := int(ceil(r / t.cell))
	var dist := {}                               # узел → [расстояние, высота] — только для узлов у этой дороги
	var pts: PackedVector3Array = road["pts"]
	var fixed: PackedByteArray = road["fixed"]
	for k in pts.size():
		if fixed[k] == 2:
			continue
		var p := pts[k]
		var cx := int(round(t.gx(p.x)))
		var cz := int(round(t.gx(p.z)))
		for iz in range(maxi(0, cz - rc_cells), mini(t.n - 1, cz + rc_cells) + 1):
			var dz := t.wx(iz) - p.z
			for ix in range(maxi(0, cx - rc_cells), mini(t.n - 1, cx + rc_cells) + 1):
				var dx := t.wx(ix) - p.x
				var d := sqrt(dx * dx + dz * dz)
				if d >= r:
					continue
				var i := iz * t.n + ix
				var cur: Array = dist.get(i, [INF, 0.0])
				if d < float(cur[0]):
					dist[i] = [d, p.y]
	var river_hw := float(river.get("width", 11.0)) * 0.5 + 1.0
	for i in dist:
		var d := float(dist[i][0])
		if d >= t.road_d[i] or t.gorge[i] != 0 or (_river_d.size() == t.h.size() and _river_d[i] < river_hw):
			continue
		var k := 1.0 - smoothstep(hw, r, d)
		t.h[i] = lerpf(t.h[i], float(dist[i][1]), k)
		t.road_d[i] = d
		var x := t.wx(i % t.n)
		var z := t.wx(i / t.n)
		t.road[i] = maxf(t.road[i], clampf(1.0 - smoothstep(hw - 0.9, hw + 0.5 + _detail.get_noise_2d(x * 2.0, z * 2.0) * 0.6, d), 0.0, 1.0))


# ---------------------------------------------------------------- 7г. дома вдоль дорог

func _place_houses() -> void:
	var hc: Dictionary = cfg.get("houses", {})
	var rw := float(cfg.get("roads", {}).get("width", 4.2))
	var sizes: Array = hc.get("sizes", [[8, 6]])
	var placed: Array = []          # прямоугольники {c, w, d, yaw}
	for b in bridges:
		var a3: Vector3 = b["a"]
		var b3: Vector3 = b["b"]
		var mid := (a3 + b3) * 0.5
		placed.append({"c": Vector2(mid.x, mid.z), "w": float(b["width"]) + 6.0, "d": float(b["span"]) + 14.0,
				"yaw": atan2(b3.x - a3.x, b3.z - a3.z)})
	for lm in landmarks:
		if lm.has("pos"):
			var lp: Vector3 = lm["pos"]
			var pr := _pad_r(str(lm["kind"])) * 2.0
			placed.append({"c": Vector2(lp.x, lp.z), "w": pr, "d": pr, "yaw": 0.0})
	for s in settlements:
		var c: Vector2 = s["c"]
		var radius := float(s["radius"])
		var lots: Array = []
		for road in roads:
			var pts: PackedVector3Array = road["pts"]
			var fixed: PackedByteArray = road["fixed"]
			var k := 2
			while k < pts.size() - 2:
				var p := Vector2(pts[k].x, pts[k].z)
				if fixed[k] == 0 and p.distance_to(c) < radius:
					var dir := Vector2(pts[k + 1].x - pts[k - 1].x, pts[k + 1].z - pts[k - 1].z).normalized()
					var nrm := Vector2(-dir.y, dir.x)
					lots.append({"p": p, "n": nrm, "dist": p.distance_to(c)})
					lots.append({"p": p, "n": -nrm, "dist": p.distance_to(c)})
				k += 3
		lots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["dist"]) < float(b["dist"]))
		var plan: Array = []
		if bool(s.get("church", false)):
			plan.append({"kind": "church", "w": 16.0, "d": 9.0})
		if bool(s.get("stable", false)):
			plan.append({"kind": "stable", "w": 12.0, "d": 7.0})
		plan.append({"kind": "tavern", "w": 12.0, "d": 8.0})
		if int(s["houses"]) >= 8:
			plan.append({"kind": "smithy", "w": 8.0, "d": 6.0})
		while plan.size() < int(s["houses"]):
			var sz: Array = sizes[_rng.randi() % sizes.size()]
			plan.append({"kind": "house", "w": float(sz[0]), "d": float(sz[1])})
		var fallback_angle := 0.0
		for item in plan:
			var done := false
			for lot in lots:
				if lot.get("used", false):
					continue
				var w := float(item["w"])
				var d := float(item["d"])
				var nrm: Vector2 = lot["n"]
				var cc: Vector2 = (lot["p"] as Vector2) + nrm * (rw * 0.5 + float(hc.get("setback", 2.5)) + d * 0.5)
				var yaw := atan2(-nrm.x, -nrm.y)        # перёд дома (+z) — к дороге
				if _lot_ok(cc, w, d, yaw, placed, hc):
					lot["used"] = true
					_add_house(item, s, cc, yaw, placed, hc)
					done = true
					break
			if not done:                                # нет места у дороги — по кругу у центра, лицом к центру
				for k in 12:
					fallback_angle += 0.9
					var cc := c + Vector2(cos(fallback_angle), sin(fallback_angle)) * radius * _rng.randf_range(0.45, 0.85)
					var yaw := atan2(c.x - cc.x, c.y - cc.y)
					if _lot_ok(cc, float(item["w"]), float(item["d"]), yaw, placed, hc):
						_add_house(item, s, cc, yaw, placed, hc)
						break


func _lot_ok(cc: Vector2, w: float, d: float, yaw: float, placed: Array, hc: Dictionary) -> bool:
	if not t.inside(cc.x, cc.y) or edge_k(cc.x, cc.y) > 0.84:
		return false
	var rect := {"c": cc, "w": w, "d": d, "yaw": yaw}
	for r in placed:
		if BuildingRules.overlap(rect, r, 2.5):
			return false
	var rw := float(cfg.get("roads", {}).get("width", 4.2)) * 0.5
	var ys: Array = []
	for p in BuildingRules.footprint_points(cc, w + 1.0, d + 1.0, yaw):
		var i := t.near_idx(p.x, p.y)
		if t.water[i] != 0 or t.gorge[i] != 0 or t.road_d[i] < rw + 0.6 or _near_water(p, 2.0):
			return false
		ys.append(t.height(p.x, p.y))
	return BuildingRules.seat(ys, hc)["tilt"] <= float(hc.get("max_tilt", 2.6))


func _add_house(item: Dictionary, s: Dictionary, cc: Vector2, yaw: float, placed: Array, hc: Dictionary) -> void:
	var w := float(item["w"])
	var d := float(item["d"])
	var kind := str(item["kind"])
	var ys: Array = []
	for p in BuildingRules.footprint_points(cc, w, d, yaw):
		ys.append(t.height(p.x, p.y))
	var st := BuildingRules.seat(ys, hc)
	if float(st["tilt"]) > 0.8:                     # подсыпка: сгладить перепад под домом (не до нуля — цоколь виден)
		t.flatten_rect(cc, w + 1.0, d + 1.0, yaw, 3.0, (float(st["floor_y"]) + float(st["base_y"])) * 0.5, 0.7)
	t.mark_busy(cc, w, d, yaw, 2.0)
	placed.append({"c": cc, "w": w, "d": d, "yaw": yaw})
	var style := "stone" if kind in ["church", "smithy"] or _rng.randf() < 0.25 else "timber"
	var floors := 2 if kind == "tavern" or (kind == "house" and w >= 10.0 and _rng.randf() < 0.6) else 1
	var roof: String = ["tile", "tile", "slate", "thatch"][_rng.randi() % 4]
	if kind == "church":
		roof = "slate"
	var hs := {"kind": kind, "style": style, "c": cc, "yaw": yaw, "w": w, "d": d, "floors": floors,
			"roof": roof, "settlement": str(s["id"]), "seed": _rng.randi()}
	houses.append(hs)
	if kind == "stable":
		stable = {"c": cc, "yaw": yaw, "w": w, "d": d}
	if kind == "church":
		for lm in landmarks:
			if str(lm.get("settlement", "")) == str(s["id"]) and str(lm["kind"]) == "church":
				var ax := Vector2(cos(yaw), -sin(yaw))
				var tower := cc + ax * (w * 0.5 - 3.0)
				lm["pos"] = Vector3(tower.x, t.height(tower.x, tower.y), tower.y)
				lm["top"] = _top_h("church")
				lm["yaw"] = yaw
				hs["landmark"] = str(lm["id"])


# ---------------------------------------------------------------- 8. деревья и камни

func _scatter() -> void:
	var tc: Dictionary = cfg.get("trees", {})
	var sp := float(tc.get("spacing", 7.0))
	var cover := float(tc.get("forest_cover", 0.45))
	var max_sl := float(tc.get("max_slope", 0.75))
	var rw := float(cfg.get("roads", {}).get("width", 4.2)) * 0.5
	var lim := t.half - sp
	var z := -lim
	while z < lim:
		var x := -lim
		while x < lim:
			var p := Vector2(x + _rng.randf_range(0.0, sp), z + _rng.randf_range(0.0, sp))
			x += sp
			var f := _forest.get_noise_2d(p.x, p.y) * 0.5 + 0.5
			var prob := smoothstep(cover - 0.05, cover + 0.18, f) * 0.85 + 0.035
			if _rng.randf() > prob:
				continue
			var i := t.near_idx(p.x, p.y)
			if t.water[i] != 0 or t.gorge[i] != 0 or t.busy[i] != 0 or t.road_d[i] < rw + 2.0:
				continue
			if _in_settlement(p, 0.85) and _rng.randf() > 0.12:
				continue
			var y := t.h[i]
			if y > t.snow_line - 4.0 or t.slope(p.x, p.y) > max_sl or y < t.water_y + 0.4:
				continue
			var kind := "oak"
			var wet := _near_water(p, 14.0)
			var r := _rng.randf()
			if y > 42.0 or (y > 26.0 and r < 0.6):
				kind = "spruce"
			elif wet and r < 0.55:
				kind = "birch"
			elif r < 0.32:
				kind = "beech"
			elif r < 0.45:
				kind = "spruce"
			elif r < 0.55:
				kind = "birch"
			trees.append({"p": Vector3(p.x, t.height(p.x, p.y), p.y), "kind": kind, "s": _rng.randf_range(0.8, 1.3),
					"yaw": _rng.randf() * TAU})
		z += sp
	var rk: Dictionary = cfg.get("rocks", {})
	var tries := 0
	while rocks.size() < int(rk.get("count", 260)) and tries < 20000:
		tries += 1
		var p := Vector2(_rng.randf_range(-play, play), _rng.randf_range(-play, play))
		var i := t.near_idx(p.x, p.y)
		if t.water[i] != 0 or t.busy[i] != 0 or t.road_d[i] < rw + 1.5:
			continue
		if t.slope(p.x, p.y) < float(rk.get("min_slope", 0.35)) and _rng.randf() > 0.15:
			continue
		rocks.append({"p": Vector3(p.x, t.height(p.x, p.y), p.y), "s": _rng.randf_range(0.6, 2.4), "yaw": _rng.randf() * TAU})


func _in_settlement(p: Vector2, k: float) -> bool:
	for s in settlements:
		if p.distance_to(s["c"]) < float(s["radius"]) * k:
			return true
	return false


# ---------------------------------------------------------------- старт и проверки

func _choose_spawn() -> void:
	var sid := str(cfg.get("lab", {}).get("spawn", "town"))
	var target := Vector2.ZERO
	for s in settlements:
		if str(s["id"]) == sid:
			target = s["c"]
	if not stable.is_empty():
		var st: Dictionary = stable
		target = (st["c"] as Vector2) + Vector2(sin(float(st["yaw"])), cos(float(st["yaw"]))) * (float(st["d"]) * 0.5 + 9.0)
	var best := Vector3(target.x, t.height(target.x, target.y), target.y)
	var bd := INF
	for road in roads:
		for p in (road["pts"] as PackedVector3Array):
			var d := Vector2(p.x, p.z).distance_to(target)
			if d < bd:
				bd = d
				best = p
	spawn = Vector3(best.x, t.height(best.x, best.z), best.z)
	if not stable.is_empty():
		var sc: Vector2 = stable["c"]
		spawn_yaw = atan2(-(sc.x - spawn.x), -(sc.y - spawn.z))      # лицом к конюшне
	else:
		spawn_yaw = 0.0


## Ориентиры, видимые из точки (глаза на высоте eye): луч над таблицей высот к верхней части постройки.
func visible_landmarks(from: Vector3, max_d: float = 1400.0, eye: float = 1.7) -> Array:
	var out: Array = []
	for lm in landmarks:
		if not lm.has("pos"):
			continue
		var lp: Vector3 = lm["pos"]
		var target := lp + Vector3.UP * float(lm.get("top", 10.0)) * 0.8
		var a := from + Vector3.UP * eye
		var dist := Vector2(a.x, a.z).distance_to(Vector2(target.x, target.z))
		if dist > max_d:
			continue
		var steps := maxi(4, int(dist / 4.0))
		var clear := true
		for k in range(1, steps):
			var q := a.lerp(target, float(k) / steps)
			if t.height(q.x, q.z) > q.y - 0.3:
				clear = false
				break
		if clear:
			out.append(str(lm["id"]))
	return out


## Все ориентиры и входы — список для данных этапа 6 и для отчёта.
func anchors() -> Dictionary:
	var lm: Array = []
	for l in landmarks:
		if l.has("pos"):
			var p: Vector3 = l["pos"]
			lm.append({"id": l["id"], "kind": l["kind"], "name": l["name"], "at": [snappedf(p.x, 0.1), snappedf(p.y, 0.1), snappedf(p.z, 0.1)]})
	var cv: Array = []
	for c in caves:
		var p: Vector3 = c["pos"]
		cv.append({"id": c["id"], "at": [snappedf(p.x, 0.1), snappedf(p.y, 0.1), snappedf(p.z, 0.1)],
				"yaw_deg": snappedf(rad_to_deg(float(c["yaw"])), 1.0), "cell": c["cell"]})
	return {"seed": seed_value, "landmarks": lm, "caves": cv}

class_name CaveSdf
extends RefCounted
## Форма пещеры как поле «расстояния до камня» (DUNGEONS_AND_PUZZLES.md §3): < 0 — воздух, > 0 — толща скалы.
## Воздух — сумма залов (купол над плоским полом, план — «суперэллипс»: от круга до скруглённого прямоугольника),
## галерей (арочный свод над полом, который плавно идёт по склону между точками) и ниш. Камень поверх воздуха —
## колонны, уступы, пандусы. Стыки сглажены (мягкий минимум), стены и свод — с шумом, пол почти ровный, чтобы по нему
## ходили без запинок. Чистая математика: CaveMesher строит по полю сетку, тесты спрашивают «здесь воздух?» и «где пол?».
## Числа — data/dungeon.json → cave (форма) и rooms / tunnels / solids / niches (план).

var rooms: Array = []        # {id, c: Vector3 (центр на уровне пола), r: Vector2, ceil, p, floor_noise}
var tunnels: Array = []      # {id, pts: Array[Vector3] (по полу), w, h}
var niches: Array = []       # {c: Vector3 (центр), h: Vector3 (полуразмеры)} — вырез воздуха
var solids: Array = []       # {kind: pillar|box|ramp, …} — камень поверх воздуха
var blend := 1.2             # мягкость стыков залов и галерей (м)
var wall_amp := 0.55         # шум стен и свода (м)
var wall_freq := 0.22
var detail_amp := 0.16
var detail_freq := 0.9
var floor_amp := 0.04
var floor_clear := 0.35      # выше пола на столько шум стен начинает расти (пол остаётся ровным)
var _noise := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _bounds := AABB()


func setup(data: Dictionary) -> CaveSdf:
	var c: Dictionary = data.get("cave", {})
	blend = float(c.get("blend", blend))
	wall_amp = float(c.get("wall_amp", wall_amp))
	wall_freq = float(c.get("wall_freq", wall_freq))
	detail_amp = float(c.get("detail_amp", detail_amp))
	detail_freq = float(c.get("detail_freq", detail_freq))
	floor_amp = float(c.get("floor_amp", floor_amp))
	floor_clear = float(c.get("floor_clear", floor_clear))
	var sd := int(data.get("seed", 11))
	_noise.seed = sd
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 1.0
	_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_noise.fractal_octaves = 3
	_detail.seed = sd + 7
	_detail.noise_type = FastNoiseLite.TYPE_CELLULAR
	_detail.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	_detail.frequency = 1.0
	for r in data.get("rooms", []):
		rooms.append({"id": str(r["id"]), "c": v3(r["c"]), "r": Vector2(float(r["r"][0]), float(r["r"][1])),
			"ceil": float(r.get("ceil", 6.0)), "p": float(r.get("p", 2.4)), "dome": float(r.get("dome", 0.5))})
	for t in data.get("tunnels", []):
		var pts: Array = []
		for p in t["pts"]:
			pts.append(v3(p))
		tunnels.append({"id": str(t["id"]), "pts": pts, "w": float(t.get("w", 3.2)), "h": float(t.get("h", 3.4))})
	for n in data.get("niches", []):
		niches.append({"c": v3(n["c"]), "h": v3(n["h"])})
	for s in data.get("solids", []):
		var d := (s as Dictionary).duplicate()
		if d.has("c"):
			d["c"] = v3(d["c"])
		if d.has("h"):
			d["h"] = v3(d["h"])
		solids.append(d)
	_bounds = _compute_bounds()
	return self


static func v3(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


## Где есть воздух (с запасом на толщину стен) — сетка строится только тут.
func bounds() -> AABB:
	return _bounds


## Куски объёма, где стоит считать поле: по коробке на зал, отрезок галереи, нишу (с запасом pad).
func regions(pad: float) -> Array:
	var out: Array = []
	for r in rooms:
		var c: Vector3 = r["c"]
		var rr: Vector2 = r["r"]
		out.append(AABB(Vector3(c.x - rr.x - pad, c.y - pad, c.z - rr.y - pad), Vector3(rr.x * 2.0 + pad * 2.0, float(r["ceil"]) + pad * 2.0, rr.y * 2.0 + pad * 2.0)))
	for t in tunnels:
		var pts: Array = t["pts"]
		for i in pts.size() - 1:
			var a: Vector3 = pts[i]
			var b: Vector3 = pts[i + 1]
			var lo := Vector3(minf(a.x, b.x), minf(a.y, b.y), minf(a.z, b.z))
			var hi := Vector3(maxf(a.x, b.x), maxf(a.y, b.y), maxf(a.z, b.z))
			var w := float(t["w"]) * 0.5 + pad
			out.append(AABB(lo - Vector3(w, pad, w), hi - lo + Vector3(w * 2.0, float(t["h"]) + pad * 2.0, w * 2.0)))
	for n in niches:
		var h: Vector3 = n["h"] + Vector3.ONE * pad
		out.append(AABB(n["c"] - h, h * 2.0))
	return out


func _compute_bounds() -> AABB:
	var regs := regions(2.0)
	if regs.is_empty():
		return AABB()
	var b: AABB = regs[0]
	for r in regs:
		b = b.merge(r)
	return b


# ---------------------------------------------------------------- поле

## Только фигуры, чья коробка задевает box (с запасом на сглаживание и шум): поле внутри box считается по ним
## точно так же, как по всем (дальние фигуры в мягкий минимум не вкладываются).
func select(box: AABB) -> Dictionary:
	var pad := blend * 2.0 + wall_amp + detail_amp + 0.5
	var big := box.grow(pad)
	var sel := {"rooms": [], "tunnels": [], "niches": [], "solids": []}
	for r in rooms:
		if big.intersects(_room_box(r)):
			sel["rooms"].append(r)
	for t in tunnels:
		var pts: Array = t["pts"]
		for i in pts.size() - 1:
			var a: Vector3 = pts[i]
			var b: Vector3 = pts[i + 1]
			var w := float(t["w"]) * 0.5
			var tb := AABB(Vector3(minf(a.x, b.x) - w, minf(a.y, b.y), minf(a.z, b.z) - w),
				Vector3(absf(a.x - b.x) + w * 2.0, absf(a.y - b.y) + float(t["h"]), absf(a.z - b.z) + w * 2.0))
			if big.intersects(tb):
				sel["tunnels"].append(t)
				break
	for n in niches:
		if big.intersects(AABB(n["c"] - n["h"], n["h"] * 2.0)):
			sel["niches"].append(n)
	for s in solids:
		sel["solids"].append(s)          # их мало, а камень должен резать воздух везде
	return sel


func _room_box(r: Dictionary) -> AABB:
	var c: Vector3 = r["c"]
	var rr: Vector2 = r["r"]
	return AABB(Vector3(c.x - rr.x, c.y, c.z - rr.y), Vector3(rr.x * 2.0, float(r["ceil"]), rr.y * 2.0))


var _all := {}


## Поле в точке: < 0 — воздух.
func density(p: Vector3) -> float:
	if _all.is_empty():
		_all = {"rooms": rooms, "tunnels": tunnels, "niches": niches, "solids": solids}
	return density_in(p, _all)


## Поле по выбранным фигурам (select) — так сетка считается быстрее.
func density_in(p: Vector3, sel: Dictionary) -> float:
	var best := 1e9
	var floor_y := -1e9
	var best_raw := 1e9
	for r in sel["rooms"]:
		var d := _room(p, r)
		if d < best_raw:
			best_raw = d
			floor_y = (r["c"] as Vector3).y
		best = _smin(best, d, blend)
	for t in sel["tunnels"]:
		var res := _tunnel(p, t)
		if res.x < best_raw:
			best_raw = res.x
			floor_y = res.y
		best = _smin(best, res.x, blend * 0.8)
	for n in sel["niches"]:
		best = _smin(best, _box(p - (n["c"] as Vector3), n["h"]), 0.25)
	# шум: стены и свод — крупные выпуклости и мелкие сколы; у пола почти ноль
	var above := p.y - floor_y
	var k := clampf((above - floor_clear) / 1.2, 0.0, 1.0)
	var big := _noise.get_noise_3d(p.x * wall_freq, p.y * wall_freq * 1.6, p.z * wall_freq)
	var fine := _detail.get_noise_3d(p.x * detail_freq, p.y * detail_freq, p.z * detail_freq)
	best += big * wall_amp * k + fine * detail_amp * k + big * floor_amp * (1.0 - k)
	for s in sel["solids"]:
		best = maxf(best, _solid(p, s))
	return best


## Высота пола под точкой (по плану, без шума) — для расстановки и проверок. NAN — над точкой нет пола.
func floor_at(x: float, z: float, y_hint: float = 0.0) -> float:
	var best := NAN
	var best_d := 1e9
	var p := Vector3(x, y_hint + 0.5, z)
	for r in rooms:
		var d := _room(Vector3(x, (r["c"] as Vector3).y + 0.5, z), r)
		if d < 0.0 and absf((r["c"] as Vector3).y - y_hint) < best_d:
			best_d = absf((r["c"] as Vector3).y - y_hint)
			best = (r["c"] as Vector3).y
	for t in tunnels:
		var res := _tunnel(Vector3(x, p.y, z), t)
		var fy := res.y
		if _tunnel(Vector3(x, fy + 0.5, z), t).x < 0.0 and absf(fy - y_hint) < best_d:
			best_d = absf(fy - y_hint)
			best = fy
	if is_nan(best):
		return best
	for s in solids:              # уступы и пандусы поднимают пол
		var top := _solid_top(x, z, s)
		if not is_nan(top) and top > best and top - best < 4.0:
			best = top
	return best


## Воздух ли в точке (с запасом margin от камня).
func is_air(p: Vector3, margin: float = 0.0) -> bool:
	return density(p) < -margin


# ---------------------------------------------------------------- фигуры

## Зал: план-суперэллипс радиусов r со степенью p, пол на c.y, свод — купол высотой ceil, к стенам ниже на долю dome.
func _room(p: Vector3, r: Dictionary) -> float:
	var c: Vector3 = r["c"]
	var rr: Vector2 = r["r"]
	var pw := float(r["p"])
	var u := absf(p.x - c.x) / rr.x
	var v := absf(p.z - c.z) / rr.y
	var q := pow(pow(u, pw) + pow(v, pw), 1.0 / pw)       # 1 — на стене
	var s := minf(rr.x, rr.y)
	var d_wall := (q - 1.0) * s
	var d_floor := c.y - p.y
	var h := float(r["ceil"]) * (1.0 - float(r["dome"]) * clampf(q, 0.0, 1.0) * clampf(q, 0.0, 1.0))
	var d_ceil := p.y - (c.y + h)
	return maxf(d_wall, maxf(d_floor, d_ceil))


## Галерея по ломаной pts (точки на полу): x — поле, y — высота пола в ближайшей точке.
func _tunnel(p: Vector3, t: Dictionary) -> Vector2:
	var pts: Array = t["pts"]
	var w := float(t["w"]) * 0.5
	var h := float(t["h"])
	var best := Vector2(1e9, 0.0)
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var ab := Vector2(b.x - a.x, b.z - a.z)
		var ap := Vector2(p.x - a.x, p.z - a.z)
		var L2 := maxf(1e-6, ab.length_squared())
		var tt := ap.dot(ab) / L2
		var tc := clampf(tt, 0.0, 1.0)
		var near := Vector2(a.x, a.z) + ab * tc
		var lat := Vector2(p.x, p.z).distance_to(near)
		var fy := lerpf(a.y, b.y, tc)
		var ext := maxf(0.0, maxf(-tt, tt - 1.0)) * sqrt(L2)   # за концом отрезка — скругление
		var d_side := sqrt(lat * lat + ext * ext) - w
		var d_floor := fy - p.y
		var arch := clampf(lat / w, 0.0, 1.0)
		var d_ceil := p.y - (fy + h * (1.0 - 0.38 * arch * arch))
		var d := maxf(d_side, maxf(d_floor, d_ceil))
		if d < best.x:
			best = Vector2(d, fy)
	return best


## Камень поверх воздуха: колонна (pillar: c — низ, r, h), уступ (box: c, h — полуразмеры),
## пандус (ramp: коробка c/h, верх наклонён вдоль axis от низа к верху).
func _solid(p: Vector3, s: Dictionary) -> float:
	match str(s.get("kind", "box")):
		"pillar":
			var c: Vector3 = s["c"]
			var r := float(s.get("r", 0.6))
			var h := float(s.get("height", 8.0))
			var dxz := Vector2(p.x - c.x, p.z - c.z).length() - r
			var dy := maxf(c.y - p.y, p.y - (c.y + h))
			return -maxf(dxz, dy)
		"ramp":
			var c: Vector3 = s["c"]
			var h: Vector3 = s["h"]
			var bx := _box(p - c, h)
			var ax := str(s.get("axis", "x"))
			var t := ((p.x - (c.x - h.x)) / (2.0 * h.x)) if ax == "x" else ((p.z - (c.z - h.z)) / (2.0 * h.z))
			if bool(s.get("flip", false)):
				t = 1.0 - t
			var top := c.y - h.y + clampf(t, 0.0, 1.0) * 2.0 * h.y
			return -maxf(bx, p.y - top)
		_:
			return -_box(p - (s["c"] as Vector3), s["h"])


## Верх камня (уступ, пандус) над точкой; NAN — точка не над ним.
func _solid_top(x: float, z: float, s: Dictionary) -> float:
	if str(s.get("kind", "box")) == "pillar":
		return NAN
	var c: Vector3 = s["c"]
	var h: Vector3 = s["h"]
	if absf(x - c.x) > h.x or absf(z - c.z) > h.z:
		return NAN
	if str(s.get("kind")) == "ramp":
		var ax := str(s.get("axis", "x"))
		var t := ((x - (c.x - h.x)) / (2.0 * h.x)) if ax == "x" else ((z - (c.z - h.z)) / (2.0 * h.z))
		if bool(s.get("flip", false)):
			t = 1.0 - t
		return c.y - h.y + clampf(t, 0.0, 1.0) * 2.0 * h.y
	return c.y + h.y


static func _box(q: Vector3, h: Vector3) -> float:
	var d := q.abs() - h
	return Vector3(maxf(d.x, 0.0), maxf(d.y, 0.0), maxf(d.z, 0.0)).length() + minf(maxf(d.x, maxf(d.y, d.z)), 0.0)


static func _smin(a: float, b: float, k: float) -> float:
	if k <= 0.0:
		return minf(a, b)
	var h := clampf(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
	return lerpf(b, a, h) - k * h * (1.0 - h)

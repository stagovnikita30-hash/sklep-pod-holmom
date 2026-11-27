class_name WorldTerrain
extends TerrainGen
## Рельеф мира (200×200 м, −Z — север): ровная деревня в середине, река с мостом на севере, за ней подъём на плато
## с кладбищем и входом в склеп у подножия холма; поляна лагеря на востоке; горы по краю.
## Площадки ровные (расстановка и сценарии проще). Высота — чистая функция координат, числа — в data/world.json.

var pads: Array = []          # {c: Vector2, r, y, fade}
var roads: Array = []         # [Vector2, Vector2] — отрезки дороги
var road_w := 2.2
var river_z := -34.0
var river_half := 4.5
var river_bed := -1.3
var water_y := -0.55
var bridge_x := 0.0
var hill := Vector2(0.0, -90.0)
var hill_h := 16.0
var hill_r := 13.0
var edge := 80.0
var square := Vector2.ZERO
var square_r := 7.0
var door := Vector2(INF, INF)   # вход в склеп (data/world.json → crypt_door): за его стенами склон поднят вровень с верхом
var door_y := 3.0
const DOOR_HALF := 10.5         # стены входа — до ±10 м от двери
const DOOR_TOP := 4.6           # над основанием двери: чуть выше стен (4 м), щели за стеной нет


func _init(cfg: Dictionary = {}, seed_: int = 11) -> void:
	super._init(seed_)
	var t: Dictionary = cfg.get("terrain", {})
	river_z = float(t.get("river_z", river_z))
	river_half = float(t.get("river_half", river_half))
	river_bed = float(t.get("river_bed", river_bed))
	water_y = float(t.get("water_y", water_y))
	bridge_x = float(t.get("bridge_x", bridge_x))
	edge = float(t.get("edge", edge))
	size = int(t.get("size", size))
	road_w = float(t.get("road_w", road_w))
	var hh: Array = t.get("hill", [0, -90, 16, 13])
	hill = Vector2(float(hh[0]), float(hh[1]))
	hill_h = float(hh[2])
	hill_r = float(hh[3])
	for p in t.get("pads", []):
		pads.append({"c": Vector2(float(p[0]), float(p[1])), "r": float(p[2]), "y": float(p[3]), "fade": float(p[4])})
	for r in t.get("roads", []):
		roads.append([Vector2(float(r[0]), float(r[1])), Vector2(float(r[2]), float(r[3]))])
	var sq: Array = t.get("square", [0, 0, 7])
	square = Vector2(float(sq[0]), float(sq[1]))
	square_r = float(sq[2])
	var cd: Dictionary = cfg.get("crypt_door", {})
	if cd.has("at"):
		door = Vector2(float(cd["at"][0]), float(cd["at"][1]))
		door_y = float(cd.get("y", door_y))


## Середина русла (река чуть петляет).
func river_center(x: float) -> float:
	return river_z + sin(x * 0.045) * 3.5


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


func _raw_height(x: float, z: float) -> float:
	var h := _n1.get_noise_2d(x, z) * 2.2 + 0.6
	h += _n2.get_noise_2d(x, z) * 0.15
	h = maxf(h, water_y + 0.35)          # лужи только в реке: низины выше воды (иначе блики-«шарики» по полю)
	var dh := Vector2(x, z).distance_to(hill)
	h += hill_h * exp(-dh * dh / (2.0 * hill_r * hill_r))
	var m := maxf(absf(x), absf(z))
	var e := m - edge + _n1.get_noise_2d(x * 0.7, z * 0.7) * 9.0
	if e > 0.0:
		# горы по краю: неровные, с гребнями (не плоский склон)
		h += pow(e, 1.25) * 0.7 + absf(_n2.get_noise_2d(x * 0.12, z * 0.12)) * e * 0.9
	for p in pads:
		var d := Vector2(x, z).distance_to(p["c"])
		var k := 1.0 - smoothstep(float(p["r"]), float(p["r"]) + float(p["fade"]), d)
		h = lerpf(h, float(p["y"]), k)
	# дорога сглаживает рельеф под собой (подъём на плато — пологий)
	var rd := road_distance(x, z)
	if rd < road_w + 3.0:
		h = lerpf(h, _road_y(x, z), (1.0 - smoothstep(road_w, road_w + 3.0, rd)) * 0.85)
	# подъём к плато — пологая насыпь: по бокам дороги склон не круче 0,5 м на метр, без ям, откуда не вылезти
	if rd < 14.0:
		var ry := _road_y(x, z)
		if ry > 0.05:
			h = maxf(h, ry - maxf(0.0, rd - road_w) * 0.5)
	# река: русло ниже воды, мягкие берега; у моста — та же река
	var dz := absf(z - river_center(x))
	var bank := 1.0 - smoothstep(river_half - 1.0, river_half + 2.5, dz)
	h = lerpf(h, minf(h, river_bed), bank)
	return _door_fill(x, z, h)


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


## Высота дороги: от деревни ровно, к плато — подъём.
func _road_y(x: float, z: float) -> float:
	var best := 0.0
	var bd := INF
	for p in pads:
		var d := Vector2(x, z).distance_to(p["c"]) - float(p["r"])
		if d < bd:
			bd = d
			best = float(p["y"])
	# между мостом и плато — линейный подъём
	var plateau_y := 0.0
	var plateau_z := 0.0
	for p in pads:
		if float(p["y"]) > plateau_y:
			plateau_y = float(p["y"])
			plateau_z = (p["c"] as Vector2).y + float(p["r"])
	var from_z := river_center(x) - river_half - 1.0
	if z < from_z and z >= plateau_z:
		return lerpf(0.0, plateau_y, smoothstep(from_z, plateau_z, z))
	return best if bd <= 0.0 else 0.0          # на самой границе площадки — её высота (иначе на стыке была канава)


func road_distance(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var best := INF
	for r in roads:
		var a: Vector2 = r[0]
		var b: Vector2 = r[1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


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


## Ловушки рельефа: клетки сетки 1 м, куда от start можно дойти (спуск — любой, подъём — не круче max_rise на метр),
## но откуда к start не вернуться. Нужен bake(). Возвращает мировые точки (x, z) таких клеток.
func traps(start: Vector2, max_rise: float = 0.95) -> Array:
	var n := size + 1
	var half := size * 0.5
	var sx := clampi(int(round(start.x + half)), 0, size)
	var sz := clampi(int(round(start.y + half)), 0, size)
	var s0 := sz * n + sx
	var fwd := PackedByteArray()
	var back := PackedByteArray()
	fwd.resize(n * n)
	back.resize(n * n)
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
	for pass_ in 2:
		var mark := fwd if pass_ == 0 else back
		var q := PackedInt32Array([s0])
		mark[s0] = 1
		var head := 0
		while head < q.size():
			var c := q[head]
			head += 1
			var cx := c % n
			var cz := c / n
			for d in dirs:
				var nx: int = cx + d.x
				var nz: int = cz + d.y
				if nx < 0 or nz < 0 or nx > size or nz > size:
					continue
				var nb := nz * n + nx
				if mark[nb] == 1:
					continue
				var lim := max_rise * (1.4142 if d.x != 0 and d.y != 0 else 1.0)
				var rise: float = (_grid[nb] - _grid[c]) if pass_ == 0 else (_grid[c] - _grid[nb])
				if rise <= lim:
					mark[nb] = 1
					q.append(nb)
	var out: Array = []
	for i in n * n:
		if fwd[i] == 1 and back[i] == 0:
			out.append(Vector2(i % n - half, i / n - half))
	return out


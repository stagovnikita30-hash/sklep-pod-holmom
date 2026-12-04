class_name StoneKit
extends RefCounted
## Тёсаный камень подземелий (DUNGEONS_AND_PUZZLES.md §3.2): блоки со снятыми фасками и неровными гранями, арки из
## клиньев с замковым камнем, ступени, колонны из барабанов с базой и капителью, рамы ниш, кладка, сталактиты, осыпь.
## Всё — в MeshKit (одна сетка на модуль, цвет вершин), материал — CaveLook.masonry() (тот же камень, что у скалы).
## Модули стоят по сетке 2 м (как у Mini Ninjas: площадки 2/4/6 м, лестничные пролёты 2 м, подъём ступени 0,2–0,4 м).

const STONE := Color(0.55, 0.53, 0.5)
const DARK := Color(0.4, 0.39, 0.38)
const WARM := Color(0.6, 0.52, 0.42)


## Блок со снятыми фасками: каждая грань — сетка 3×3, рёбра и углы скошены на bevel; jit — неровность граней (м).
static func block(kit: MeshKit, xf: Transform3D, size: Vector3, col: Color, rng: RandomNumberGenerator, bevel: float = 0.06, jit: float = 0.02) -> void:
	var h := size * 0.5
	var b := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.45)
	var inner := h - Vector3(b, b, b)
	var seed_ := rng.randi()
	var tone := col.lightened(rng.randf_range(-0.06, 0.06))
	for axis in 3:
		for sgn: float in [-1.0, 1.0]:
			var u_ax := (axis + 1) % 3
			var v_ax := (axis + 2) % 3
			var us := [-h[u_ax], -inner[u_ax], inner[u_ax], h[u_ax]]
			var vs := [-h[v_ax], -inner[v_ax], inner[v_ax], h[v_ax]]
			var grid: Array = []
			for iu in 4:
				var row: Array = []
				for iv in 4:
					var q := Vector3.ZERO
					q[axis] = sgn * h[axis]
					q[u_ax] = us[iu]
					q[v_ax] = vs[iv]
					var c := q.clamp(-inner, inner)
					var dv := q - c
					var p := c + (dv.normalized() * b if dv.length_squared() > 1e-10 else Vector3.ZERO)
					p += _jitter(p, seed_) * jit
					row.append(xf * p)
				grid.append(row)
			for iu in 3:
				for iv in 3:
					var a: Vector3 = grid[iu][iv]
					var bb: Vector3 = grid[iu + 1][iv]
					var cc: Vector3 = grid[iu + 1][iv + 1]
					var d: Vector3 = grid[iu][iv + 1]
					var shade := tone if (iu == 1 and iv == 1) else tone.darkened(0.04)
					if axis == 1 and sgn > 0.0:
						shade = shade.lightened(0.03)
					# обход: для лица наружу (sgn по оси) порядок зависит от знака
					var n_out := Vector3.ZERO
					n_out[axis] = sgn
					var fn := (bb - a).cross(cc - a)
					if fn.dot(xf.basis * n_out) >= 0.0:
						kit.quad(a, bb, cc, d, shade)
					else:
						kit.quad(a, d, cc, bb, shade)


static func _jitter(p: Vector3, s: int) -> Vector3:
	var hs := hash(Vector3i((p * 37.0).round()) + Vector3i(s, s * 3, s * 7))
	return Vector3(((hs & 255) / 255.0) - 0.5, (((hs >> 8) & 255) / 255.0) - 0.5, (((hs >> 16) & 255) / 255.0) - 0.5)


## Арка проёма: два столба из камней разной высоты, клинья по полуокружности и замковый камень.
## Оси xf: проём по X шириной w, высота до верха арки h, толщина d по Z, низ — y = 0.
static func arch(kit: MeshKit, xf: Transform3D, w: float, h: float, d: float, col: Color, rng: RandomNumberGenerator) -> void:
	var r := w * 0.5
	var spring := maxf(0.6, h - r)              # где начинается дуга
	for sx: float in [-1.0, 1.0]:
		var y := 0.0
		while y < spring - 0.05:
			var bh := minf(rng.randf_range(0.42, 0.62), spring - y)
			var bw := rng.randf_range(0.55, 0.7)
			block(kit, xf * Transform3D(Basis.IDENTITY, Vector3(sx * (r + bw * 0.5), y + bh * 0.5, 0)), Vector3(bw, bh - 0.03, d + rng.randf_range(0.0, 0.12)), col, rng)
			y += bh
	var n := 9
	for k in n:
		var a0 := PI * float(k) / n
		var a1 := PI * float(k + 1) / n
		var am := (a0 + a1) * 0.5
		var key := k == n / 2
		var rad := r + 0.32
		var p := Vector3(cos(am) * rad, spring + sin(am) * rad, 0)
		var len_ := rad * (a1 - a0) - 0.03
		var depth := 0.62 if not key else 0.82
		block(kit, xf * Transform3D(Basis(Vector3(0, 0, 1), am - PI * 0.5), p), Vector3(len_, depth, d + (0.16 if key else 0.04)),
			col.lightened(0.06) if key else col, rng, 0.05)


## Ступени от a к b (точки на полу внизу и наверху, ширина w): число — по подъёму rise; каждая — блок с фаской.
static func steps(kit: MeshKit, a: Vector3, b: Vector3, w: float, rise: float, col: Color, rng: RandomNumberGenerator) -> int:
	var dy := b.y - a.y
	var n := maxi(1, int(round(absf(dy) / rise)))
	var flat := Vector3(b.x - a.x, 0, b.z - a.z)
	var yaw := atan2(flat.x, flat.z)
	var run := flat.length() / n
	for i in n:
		var t := (i + 0.5) / n
		var p := a.lerp(b, t)
		var top := a.y + dy * float(i + 1) / n if dy > 0.0 else a.y + dy * float(i) / n
		var hh := 0.5
		var c := Vector3(p.x, top - hh * 0.5, p.z)
		block(kit, Transform3D(Basis(Vector3.UP, yaw), c), Vector3(w + rng.randf_range(-0.1, 0.1), hh, run + 0.06), col, rng, 0.05, 0.015)
	return n


## Колонна: база, барабаны (чуть разного тона и сдвига), капитель; низ в точке pos.
static func column(kit: MeshKit, pos: Vector3, height: float, r: float, col: Color, rng: RandomNumberGenerator) -> void:
	block(kit, Transform3D(Basis.IDENTITY, pos + Vector3(0, 0.22, 0)), Vector3(r * 2.7, 0.44, r * 2.7), col.darkened(0.05), rng, 0.08)
	var y := 0.44
	var top := height - 0.5
	while y < top - 0.05:
		var dh := minf(rng.randf_range(0.7, 1.1), top - y)
		var off := Vector3(rng.randf_range(-0.02, 0.02), 0, rng.randf_range(-0.02, 0.02))
		kit.cylinder(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), pos + off + Vector3(0, y, 0)), r, r * 0.97, dh - 0.02, 12, col.lightened(rng.randf_range(-0.05, 0.05)))
		y += dh
	block(kit, Transform3D(Basis.IDENTITY, pos + Vector3(0, height - 0.25, 0)), Vector3(r * 2.5, 0.5, r * 2.5), col.lightened(0.04), rng, 0.08)


## Рама ниши в стене: подоконник, два камня по бокам, перемычка. Оси xf: ниша по X шириной w, высотой h, низ y = 0.
static func niche_frame(kit: MeshKit, xf: Transform3D, w: float, h: float, col: Color, rng: RandomNumberGenerator) -> void:
	block(kit, xf * Transform3D(Basis.IDENTITY, Vector3(0, -0.12, 0.05)), Vector3(w + 0.5, 0.24, 0.6), col, rng)
	block(kit, xf * Transform3D(Basis.IDENTITY, Vector3(0, h + 0.17, 0.05)), Vector3(w + 0.7, 0.34, 0.55), col.lightened(0.05), rng)
	for sx: float in [-1.0, 1.0]:
		block(kit, xf * Transform3D(Basis.IDENTITY, Vector3(sx * (w * 0.5 + 0.17), h * 0.5, 0.05)), Vector3(0.34, h, 0.5), col, rng)


## Кладка (заделанный проём, стенка): ряды камней разной длины в пределах w×h; оси xf — стена в плоскости XY, лицо +Z.
static func masonry_wall(kit: MeshKit, xf: Transform3D, w: float, h: float, d: float, col: Color, rng: RandomNumberGenerator) -> void:
	var y := 0.0
	while y < h - 0.05:
		var rh := minf(rng.randf_range(0.36, 0.52), h - y)
		var x := -w * 0.5 + (rng.randf_range(0.0, 0.3) if int(y * 10.0) % 2 == 0 else 0.0)
		if x > -w * 0.5:
			block(kit, xf * Transform3D(Basis.IDENTITY, Vector3((-w * 0.5 + x) * 0.5, y + rh * 0.5, 0)), Vector3(x + w * 0.5, rh - 0.03, d), col, rng)
		while x < w * 0.5 - 0.05:
			var bw := minf(rng.randf_range(0.5, 0.95), w * 0.5 - x)
			block(kit, xf * Transform3D(Basis.IDENTITY, Vector3(x + bw * 0.5, y + rh * 0.5, rng.randf_range(-0.02, 0.03))), Vector3(bw - 0.03, rh - 0.03, d), col.lightened(rng.randf_range(-0.05, 0.05)), rng, 0.05)
			x += bw
		y += rh


## Сталактиты под сводом: n конусов вокруг точки свода top (висят вниз).
static func stalactites(kit: MeshKit, top: Vector3, n: int, spread: float, col: Color, rng: RandomNumberGenerator) -> void:
	for i in n:
		var p := top + Vector3(rng.randf_range(-spread, spread), rng.randf_range(0.0, 0.3), rng.randf_range(-spread, spread))
		var l := rng.randf_range(0.35, 1.4)
		var r := l * rng.randf_range(0.12, 0.2)
		kit.cylinder(Transform3D(Basis(Vector3(1, 0, 0), PI).rotated(Vector3.UP, rng.randf() * TAU), p + Vector3(0, 0.25, 0)), r * 1.3, r, 0.3, 7, col.darkened(0.1))
		kit.cone(Transform3D(Basis(Vector3(1, 0, 0), PI).rotated(Vector3(1, 0, 0), rng.randf_range(-0.06, 0.06)), p), r, l, 7, col.lightened(rng.randf_range(-0.05, 0.08)))


## Сталагмит/камень с пола: тупой конус на основании.
static func stalagmite(kit: MeshKit, pos: Vector3, l: float, col: Color, rng: RandomNumberGenerator) -> void:
	var r := l * rng.randf_range(0.18, 0.26)
	kit.cylinder(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), pos - Vector3(0, 0.15, 0)), r * 1.4, r, l * 0.45, 8, col.darkened(0.06))
	kit.cone(Transform3D(Basis.IDENTITY, pos + Vector3(0, l * 0.45 - 0.15, 0)), r, l * 0.6, 8, col)


## Осыпь: n камней-комков вокруг c в радиусе r (укрытия и мелочь у стен).
static func rubble(kit: MeshKit, c: Vector3, r: float, n: int, col: Color, rng: RandomNumberGenerator) -> void:
	for i in n:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * r
		var s := rng.randf_range(0.12, 0.45)
		kit.blob(c + Vector3(cos(a) * d, s * 0.35, sin(a) * d), Vector3(s, s * 0.7, s * 0.9), col.lightened(rng.randf_range(-0.12, 0.06)), rng, 2, 6)

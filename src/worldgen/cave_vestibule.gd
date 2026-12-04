class_name CaveVestibule
extends RefCounted
## Вход в пещеру — сени перед скалой (стык с этапом подземелий, FOLIAGE_AND_AMBIENCE.md §11). Вместо глухого чёрного
## ящика: каменный портал выступает из подножия обрыва на depth м, внутри — сухая кладка стен, крепь из брёвен через
## каждые ~2,2 м, бревенчатый потолок и земляной холм сверху, в глубине — окованные ворота на петлях (HingedDoor,
## заперты, пока подземелий нет: caves.open = false) и подвешенные цепи (SwingingChain). Пол — плиты на выровненной
## генератором площадке перед входом, поэтому рельеф не режем.
##
## Оси узла: начало — точка входа у скалы (cv.pos), +z — наружу. Ворота — z ≈ 0, арка снаружи — z = depth.
## Свой вид сеней: res://art/custom/cave_vestibule.glb (столкновения, ворота и цепи останутся процедурными).

const STONE := Color(0.47, 0.45, 0.42)
const TIMBER := Color(0.33, 0.23, 0.15)
const EARTH := Color(0.30, 0.27, 0.20)


static func cfg() -> Dictionary:
	return ModelOverrides.cfg().get("caves", {})


## Площадь сеней на земле (для масок травы и очистки деревьев): центр, полуширина, полудлина, поворот.
static func footprint(cv: Dictionary) -> Dictionary:
	var c := cfg()
	var depth := float(c.get("depth", 7.0))
	var w := float(c.get("width", 4.0))
	var p: Vector3 = cv["pos"]
	var fc: Vector2 = cv.get("facing", Vector2(sin(float(cv["yaw"])), cos(float(cv["yaw"]))))
	var ms := float(c.get("max_shift", 3.5))           # сени могут отойти от скалы наружу до max_shift м (см. _shift)
	var center := Vector2(p.x, p.z) + fc * (depth + ms) * 0.5
	return {"c": center, "hw": w * 0.5 + 1.6, "hd": (depth + ms) * 0.5 + 0.8, "yaw": float(cv["yaw"])}


static func build(cv: Dictionary, terrain: OverworldTerrain = null) -> Node3D:
	var c := cfg()
	var depth := float(c.get("depth", 7.0))
	var w := float(c.get("width", 4.0))
	var h := float(c.get("height", 4.4))
	var pos: Vector3 = cv["pos"]
	var body := StaticBody3D.new()
	body.name = str(cv["id"])
	body.collision_layer = Player.LAYER_WORLD
	body.collision_mask = 0
	body.position = pos
	body.rotation.y = float(cv["yaw"])
	body.position += body.basis * Vector3(0, 0, _shift(pos, float(cv["yaw"]), terrain, w, depth, float(c.get("max_shift", 3.5))))
	body.set_meta("cave", cv)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("vestibule:" + str(cv["id"]))
	var floor_y := _floor_lift(body, terrain, w, depth)
	var kit := MeshKit.new()
	_floor(kit, body, w, depth, floor_y, rng)
	_walls(kit, body, w, depth, h, floor_y, rng)
	_shoring(kit, body, w, depth, h, floor_y, rng)
	_roof(kit, body, w, depth, h, floor_y, rng)
	_arch(kit, body, w, depth, h, floor_y, rng)
	_back(kit, body, w, h, floor_y, rng)
	var custom := ModelOverrides.instance("cave_vestibule")
	if custom != null:
		body.add_child(custom)
	else:
		body.add_child(kit.instance("Вид"))
	var gate := HingedDoor.new()
	gate.leaves = 2
	gate.width = w - 0.5
	gate.height = h - 0.7
	gate.thickness = 0.12
	gate.style = "cave_gate"
	gate.swing = -1.0                                   # наружу: за воротами пока тьма и стена
	var to_dungeon := is_dungeon(cv)
	gate.locked = not (bool(c.get("open", false)) or to_dungeon)
	if to_dungeon:
		body.add_child(_descent(w, h, floor_y))
	gate.position = Vector3(0, floor_y, 0.2)
	gate.setup("Ворота")
	body.add_child(gate)
	var n_ch := int(c.get("chains", 3))
	var weights: Array = ModelOverrides.cfg().get("chains", {}).get("weights", ["hook", "shackle", "lantern"])
	for k in n_ch:
		var ch := SwingingChain.new()
		ch.name = "Цепь%d" % k
		ch.links = 13 + (k * 3) % 5                    # 2,2–2,9 м: низ цепи на уровне груди-головы героя
		ch.weight = str(weights[k % weights.size()]) if not weights.is_empty() else ""
		var z := 1.4 + (depth - 2.4) * (k + 0.5) / maxf(1.0, n_ch)
		ch.position = Vector3((0.7 if k % 2 == 0 else -0.6), floor_y + h - 0.42, z)
		ch.setup()
		body.add_child(ch)
	var lamp_e := float(c.get("lamp", 1.4))
	if lamp_e > 0.0:
		var l := OmniLight3D.new()
		l.name = "Светильник"
		l.light_color = Color(1.0, 0.7, 0.42)
		l.light_energy = lamp_e
		l.omni_range = 7.5
		l.shadow_enabled = false
		l.position = Vector3(-w * 0.5 + 0.45, floor_y + 2.3, 1.2)
		body.add_child(l)
		var lk := MeshKit.new()                        # фонарь на столбе крепи
		lk.cube(Vector3(-w * 0.5 + 0.42, floor_y + 2.3, 1.2), Vector3(0.18, 0.26, 0.18), Color(0.95, 0.75, 0.45))
		lk.cone(Transform3D(Basis.IDENTITY, Vector3(-w * 0.5 + 0.42, floor_y + 2.43, 1.2)), 0.16, 0.14, 6, Color(0.16, 0.16, 0.17))
		body.add_child(lk.instance("Фонарь"))
	var anchor := Marker3D.new()                       # стык со следующим этапом: отсюда пойдёт подземелье
	anchor.name = "Якорь"
	anchor.set_meta("cave_id", str(cv["id"]))
	anchor.position = Vector3(0, floor_y, -0.5)
	body.add_child(anchor)
	return body


## Эта пещера ведёт в подземелье «Инкубатор» (data/living_world.json → caves.dungeon — номер пещеры генератора).
static func is_dungeon(cv: Dictionary) -> bool:
	var k := int(cfg().get("dungeon", -1))
	return k >= 0 and str(cv.get("id", "")) == "cave%d" % k


## Спуск за открытыми воротами: зона у тьмы. Герой вошёл пешком — уровень уходит в подземелье ("dungeon", вход);
## верхом — подсказка спешиться (в подземелье лошадь не пройдёт).
static func _descent(w: float, h: float, fy: float) -> Area3D:
	var a := Area3D.new()
	a.name = "Спуск"
	a.collision_layer = 0
	a.collision_mask = Player.LAYER_PLAYER
	a.monitorable = false
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(w - 0.6, h - 0.8, 0.6)
	cs.shape = bs
	cs.position = Vector3(0, fy + (h - 0.8) * 0.5, -0.05)
	a.add_child(cs)
	a.body_entered.connect(func(b: Node3D) -> void:
		var p := b as Player
		if p == null:
			return
		var lvl: Node = a
		while lvl != null and not (lvl is Level):
			lvl = lvl.get_parent()
		if lvl == null:
			return
		if p.mount != null:
			if (lvl as Level).hud != null:
				(lvl as Level).hud.show_tip("Спешься — верхом в пещеру не пройти.")
			return
		(lvl as Level).go_to("dungeon", "entrance"))
	return a


## Подножие обрыва бывает пологим: склон заходит внутрь сеней и засыпает пол у ворот. Тогда сени целиком отходят от
## скалы наружу — на первое место (шаг 0,25 м, не дальше max_shift), где земля под всей их площадью не выше 0,6 м
## над входом. Ворота остаются у склона, за ними — та же тьма-заглушка.
static func _shift(pos: Vector3, yaw: float, terrain: OverworldTerrain, w: float, depth: float, max_shift: float) -> float:
	if terrain == null or max_shift <= 0.0:
		return 0.0
	var basis := Basis(Vector3.UP, yaw)
	var s := 0.0
	while s <= max_shift + 0.001:
		var top := -INF
		for iz in 6:
			for ix in 3:
				var wp := pos + basis * Vector3((ix - 1) * w * 0.45, 0, s + depth * iz / 5.0)
				top = maxf(top, terrain.height(wp.x, wp.z) - pos.y)
		if top <= 0.6:
			return s
		s += 0.25
	return max_shift


## Пол сеней — по самой высокой земле под ними (не тонет в склоне); не выше входа на 0,6 м.
static func _floor_lift(_body: Node3D, terrain: OverworldTerrain, w: float, depth: float) -> float:
	if terrain == null:
		return 0.0
	var b := _body
	var basis := Basis(Vector3.UP, b.rotation.y)
	var top := -INF
	for iz in 5:
		for ix in 3:
			var lp := Vector3((ix - 1) * w * 0.45, 0, depth * (iz + 0.25) / 5.0)
			var wp := b.position + basis * lp
			top = maxf(top, terrain.height(wp.x, wp.z) - b.position.y)
	return clampf(top + 0.04, 0.04, 0.6)


static func _floor(kit: MeshKit, body: StaticBody3D, w: float, depth: float, fy: float, rng: RandomNumberGenerator) -> void:
	var z := 0.0
	while z < depth:                                    # плиты двумя-тремя рядами, разной длины и тона
		var len_ := rng.randf_range(0.7, 1.2)
		var x := -w * 0.5
		while x < w * 0.5 - 0.05:
			var wd := minf(rng.randf_range(0.8, 1.5), w * 0.5 - x)
			var col := STONE.lightened(rng.randf_range(-0.08, 0.1))
			kit.cube(Vector3(x + wd * 0.5, fy - 0.3, z + len_ * 0.5), Vector3(wd - 0.04, 0.6 + rng.randf_range(0.0, 0.03), minf(len_, depth - z) - 0.04), col)
			x += wd
		z += len_
	_col(body, Vector3(0, fy - 0.5, depth * 0.5), Vector3(w + 0.4, 1.0, depth))
	var ground := fy                                    # порог у арки, если пол поднят
	if ground > 0.22:
		kit.cube(Vector3(0, ground * 0.5 - 0.1, depth + 0.35), Vector3(w * 0.8, ground + 0.2, 0.7), STONE.darkened(0.05))
		_col(body, Vector3(0, ground * 0.5 - 0.1, depth + 0.35), Vector3(w * 0.8, ground + 0.2, 0.7))


## Сухая кладка: ряды камней разной длины и высоты, каждый чуть утоплен или выдвинут; снизу стена уходит в землю.
static func _walls(kit: MeshKit, body: StaticBody3D, w: float, depth: float, h: float, fy: float, rng: RandomNumberGenerator) -> void:
	for sx: float in [-1.0, 1.0]:
		var y := fy - 0.8
		while y < fy + h:
			var rh := rng.randf_range(0.42, 0.62)
			var z := rng.randf_range(-0.4, 0.0)
			while z < depth:
				var sl := rng.randf_range(0.6, 1.15)
				var th := rng.randf_range(0.75, 1.0)
				var inset := rng.randf_range(-0.04, 0.06)
				var col := STONE.lightened(rng.randf_range(-0.12, 0.08)).lerp(EARTH, rng.randf_range(0.0, 0.15))
				var cx := sx * (w * 0.5 + th * 0.5 + inset)
				kit.cube(Vector3(cx, y + rh * 0.5, z + sl * 0.5), Vector3(th, rh - 0.03, minf(sl, depth + 0.3 - z) - 0.03), col)
				z += sl
			y += rh
		_col(body, Vector3(sx * (w * 0.5 + 0.5), fy + h * 0.5 - 0.4, depth * 0.5), Vector3(1.0, h + 0.8, depth + 0.4))


## Крепь: пары столбов с насадкой и подкосами через ~2,2 м (как в штольне), на насадках висят цепи.
static func _shoring(kit: MeshKit, body: StaticBody3D, w: float, depth: float, h: float, fy: float, rng: RandomNumberGenerator) -> void:
	var n := maxi(2, int(round(depth / 2.2)))
	for k in n + 1:
		var z := 0.55 + (depth - 1.0) * k / n
		var col := TIMBER.lightened(rng.randf_range(-0.05, 0.06))
		for sx: float in [-1.0, 1.0]:
			var x := sx * (w * 0.5 - 0.17)
			kit.cylinder(Transform3D(Basis(Vector3(0, 0, 1), sx * 0.03), Vector3(x, fy, z)), 0.15, 0.13, h - 0.3, 7, col)
			_col_cyl(body, Vector3(x, fy + (h - 0.3) * 0.5, z), 0.14, h - 0.3)
			kit.box(Transform3D(Basis(Vector3(0, 0, 1), sx * 0.75), Vector3(sx * (w * 0.5 - 0.48), fy + h - 0.62, z)), Vector3(0.12, 0.75, 0.12), col.darkened(0.1))   # подкос
		kit.cube(Vector3(0, fy + h - 0.2, z), Vector3(w + 0.2, 0.28, 0.28), col.darkened(0.05))   # насадка поперёк


## Потолок — накат из брёвен поперёк, сверху земляной холм с камнями (сливается со склоном за входом).
static func _roof(kit: MeshKit, body: StaticBody3D, w: float, depth: float, h: float, fy: float, rng: RandomNumberGenerator) -> void:
	var z := 0.0
	while z < depth + 0.2:
		var r := rng.randf_range(0.13, 0.17)
		kit.cylinder(Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(w * 0.5 + 1.1, fy + h + r, z + r)), r, r * 0.92, w + 2.2, 7, TIMBER.darkened(rng.randf_range(0.0, 0.15)))
		z += r * 2.0 + 0.01
	for k in 7:                                        # холм: комья земли и камни поверх наката
		var t := (k + 0.5) / 7.0
		var cz := depth * t
		var hump := 0.9 + (1.0 - t) * 1.3                # к скале холм выше
		kit.blob(Vector3(rng.randf_range(-0.3, 0.3), fy + h + 0.4 + hump * 0.45, cz), Vector3(w * 0.5 + 1.6, hump, 1.25),
			EARTH.lerp(STONE, rng.randf_range(0.0, 0.5)), rng, 3, 8)
	for k in 6:
		kit.blob(Vector3(rng.randf_range(-w * 0.6, w * 0.6), fy + h + 1.2 + rng.randf_range(0.0, 0.8), rng.randf_range(0.5, depth)),
			Vector3(0.6, 0.45, 0.55) * rng.randf_range(0.8, 1.5), STONE.darkened(rng.randf_range(0.0, 0.2)), rng, 2, 6)
	_col(body, Vector3(0, fy + h + 0.9, depth * 0.5), Vector3(w + 2.6, 1.8, depth + 0.4))


## Наружная арка: клинья-камни по полукругу с замковым, мощные опоры и осыпь вокруг.
static func _arch(kit: MeshKit, body: StaticBody3D, w: float, depth: float, h: float, fy: float, rng: RandomNumberGenerator) -> void:
	var z := depth + 0.05
	for sx: float in [-1.0, 1.0]:
		kit.cube(Vector3(sx * (w * 0.5 + 0.55), fy + h * 0.45 - 0.4, z), Vector3(1.1, h * 0.9 + 0.8, 0.9), STONE.lightened(0.04))
		_col(body, Vector3(sx * (w * 0.5 + 0.55), fy + h * 0.45 - 0.4, z), Vector3(1.1, h * 0.9 + 0.8, 0.9))
	var n := 9
	var rad := w * 0.5 + 0.35
	var y0 := fy + h * 0.9 - rad * 0.5
	for k in n:
		var a := PI * (k + 0.5) / n
		var p := Vector3(cos(a) * rad, y0 + sin(a) * rad * 0.62, z)
		var key := k == n / 2
		kit.box(Transform3D(Basis(Vector3(0, 0, 1), a - PI * 0.5), p), Vector3(0.75 if not key else 0.95, 0.62 if not key else 0.85, 1.0),
			STONE.lightened(0.1 if key else rng.randf_range(-0.05, 0.05)))
	for k in 10:                                       # осыпь у опор
		var sx := -1.0 if k % 2 == 0 else 1.0
		kit.blob(Vector3(sx * (w * 0.5 + rng.randf_range(1.0, 2.4)), fy + rng.randf_range(-0.2, 0.6), depth - rng.randf_range(0.0, depth * 0.8)),
			Vector3(0.9, 0.7, 0.8) * rng.randf_range(0.7, 1.4), STONE.darkened(rng.randf_range(0.0, 0.18)), rng, 2, 6)


## Скала вокруг ворот и тьма за ними (стена: до подземелий дальше не пройти).
static func _back(kit: MeshKit, body: StaticBody3D, w: float, h: float, fy: float, rng: RandomNumberGenerator) -> void:
	for k in 8:
		var a := PI * (k + 0.5) / 8.0
		kit.blob(Vector3(cos(a) * (w * 0.5 + 1.2), fy + sin(a) * (h * 0.7) + 0.6, -0.8 + rng.randf_range(-0.2, 0.2)),
			Vector3(1.4, 1.2, 1.4) * rng.randf_range(0.85, 1.3), STONE.darkened(rng.randf_range(0.05, 0.2)), rng, 3, 7)
	kit.cube(Vector3(0, fy + (h - 0.7) + 0.2, 0.05), Vector3(w + 0.4, 0.4, 0.4), TIMBER.darkened(0.1))     # притолока ворот
	for sx: float in [-1.0, 1.0]:
		kit.cube(Vector3(sx * (w * 0.5 - 0.05), fy + (h - 0.3) * 0.5, 0.05), Vector3(0.36, h - 0.3, 0.4), TIMBER.darkened(0.05))
	var dark := MeshInstance3D.new()                    # глубина за воротами
	dark.name = "Тьма"
	var bm := BoxMesh.new()
	bm.size = Vector3(w - 0.2, h - 0.6, 5.0)
	dark.mesh = bm
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.01, 0.01, 0.012)
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.cull_mode = BaseMaterial3D.CULL_FRONT          # видна изнутри коробки: из сеней — бездонная тьма
	dark.material_override = dm
	dark.position = Vector3(0, fy + (h - 0.6) * 0.5, -2.6)
	body.add_child(dark)
	_col(body, Vector3(0, fy + h * 0.5, -0.6), Vector3(w, h, 0.6))


static func _col(body: Node3D, center: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = center
	body.add_child(cs)


static func _col_cyl(body: Node3D, center: Vector3, r: float, hh: float) -> void:
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = hh
	cs.shape = sh
	cs.position = center
	body.add_child(cs)

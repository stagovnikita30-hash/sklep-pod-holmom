class_name BuildingKit
extends RefCounted
## Модульные постройки средневековой Европы (GAME_BIBLE §4.2, WORLD_GEN_PLAN.md §4), собранные кодом из коробок и призм:
## фахверк (белёная штукатурка и тёмные балки) или камень, каменный цоколь, крутые крыши (черепица, сланец, солома),
## трубы, ставни, ступени к двери. Размеры: модуль стены 4 м, этаж 3,2 м, дверь 2,4 м — дом на 15–20 % крупнее
## настоящего, чтобы герой с крупной головой не упирался в притолоку. Внутрь не войти (оболочки) — интерьеры не этап 5;
## за дверью на петлях (HingedDoor) — сени 1,5 м, в них можно зайти (FOLIAGE_AND_AMBIENCE.md §10).
##
## Посадка (BuildingRules.seat): пол выше самой высокой точки земли под домом, цоколь уходит ниже самой низкой;
## порог выше 0,38 м — ступени. Столкновения: коробки стен и цоколя, призма крыши, ступени — простые формы отдельно от вида.

const PLASTER := [Color(0.88, 0.84, 0.74), Color(0.86, 0.80, 0.66), Color(0.90, 0.88, 0.82), Color(0.84, 0.78, 0.70)]
const BEAM := Color(0.23, 0.15, 0.10)
const STONE := [Color(0.56, 0.54, 0.50), Color(0.50, 0.47, 0.43), Color(0.60, 0.57, 0.52)]
const PLINTH := Color(0.44, 0.42, 0.39)
const ROOF := {"tile": [Color(0.62, 0.28, 0.18), Color(0.56, 0.24, 0.16), Color(0.66, 0.34, 0.22)],
	"slate": [Color(0.27, 0.29, 0.34), Color(0.31, 0.33, 0.37)], "thatch": [Color(0.62, 0.52, 0.30), Color(0.56, 0.47, 0.27)]}
const SHUTTER := [Color(0.20, 0.36, 0.26), Color(0.42, 0.18, 0.14), Color(0.20, 0.30, 0.45), Color(0.36, 0.26, 0.16)]
const DOOR := Color(0.33, 0.20, 0.11)
const GLASS := Color(0.07, 0.08, 0.10)
const WOOD := Color(0.42, 0.30, 0.18)
const FH := 3.2                 # высота этажа
const DOOR_H := 2.4
const DOOR_W := 1.4


## Посадить постройку на землю и собрать узел. spec — из WorldGen.houses; terrain — для высот земли.
static func build_house(spec: Dictionary, t: OverworldTerrain, hcfg: Dictionary) -> Node3D:
	var c: Vector2 = spec["c"]
	var yaw := float(spec["yaw"])
	var w := float(spec["w"])
	var d := float(spec["d"])
	var ys: Array = []
	for p in BuildingRules.footprint_points(c, w, d, yaw):
		ys.append(t.height(p.x, p.y))
	var st := BuildingRules.seat(ys, hcfg)
	var floor_y := float(st["floor_y"])
	var dp := BuildingRules.door_point(c, d, yaw, 1.2)
	var steps := BuildingRules.door_steps(floor_y, t.height(dp.x, dp.y), hcfg)
	var root := StaticBody3D.new()
	root.name = "%s_%d" % [str(spec["kind"]), int(spec.get("seed", 0)) % 1000]
	root.collision_layer = Player.LAYER_WORLD
	root.collision_mask = 0
	root.position = Vector3(c.x, floor_y, c.y)
	root.rotation.y = yaw
	root.set_meta("seat", st)
	root.set_meta("steps", steps)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(spec.get("seed", 1))
	var kit := MeshKit.new()
	var plinth_h := floor_y - float(st["base_y"])
	_plinth(kit, root, w, d, plinth_h)
	var mid := house_model(spec)
	if mid != "":                                      # своя модель капитана (art/custom, этап 9)
		_model_house(kit, root, spec, mid, w, d, rng)
		if steps > 0:
			_steps(kit, root, d, floor_y - t.height(dp.x, dp.y), steps)
		root.add_child(kit.instance("Вид"))
		return root
	match str(spec["kind"]):
		"church":
			_church(kit, root, w, d, rng)
		"stable":
			_stable(kit, root, w, d, rng)
		"smithy":
			_house_body(kit, root, w, d, 1, "stone", "slate", rng, true)
			kit.cube(Vector3(-w * 0.5 - 0.9, 0.45, d * 0.2), Vector3(0.8, 0.9, 0.5), Color(0.2, 0.2, 0.22))   # наковальня у стены
		"tavern":
			_house_body(kit, root, w, d, 2, "timber", str(spec.get("roof", "tile")), rng, true)
			_sign(root, Vector3(w * 0.5 - 1.0, FH + 0.4, d * 0.5 + 1.0), "Таверна «Сытый гусь»")
		_:
			_house_body(kit, root, w, d, int(spec.get("floors", 1)), str(spec.get("style", "timber")), str(spec.get("roof", "tile")), rng, true)
	if steps > 0:
		_steps(kit, root, d, floor_y - t.height(dp.x, dp.y), steps)
	var mi := kit.instance("Вид")
	root.add_child(mi)
	return root


# ---------------------------------------------------------------- свои модели (этап 9)

## Файл своей модели для дома spec или "" (нет файла — процедурный дом). Правила — models.world.houses: первый
## подходящий по виду, стилю, крыше и этажам; id может быть списком — тогда выбор по зерну дома.
static func house_model(spec: Dictionary) -> String:
	for r in ModelFit.cfg().get("houses", []):
		var rule: Dictionary = r
		if str(rule.get("kind", "")) != str(spec.get("kind", "")):
			continue
		if rule.has("style") and str(rule["style"]) != str(spec.get("style", "")):
			continue
		if rule.has("roof") and str(rule["roof"]) != str(spec.get("roof", "")):
			continue
		if rule.has("floors") and int(rule["floors"]) != int(spec.get("floors", 1)):
			continue
		var id := str(rule["id"])
		return id if ModelOverrides.has(id) else ""
	return ""


## Дальность видимости с плавным угасанием (models.world.vis_*): 0 — видно всегда.
static func set_vis(gi: Node, vis: float) -> void:
	if vis <= 0.0:
		return
	var fade := float(ModelFit.cfg().get("vis_fade", 30.0))
	for n in _geoms(gi):
		var g := n as GeometryInstance3D
		g.visibility_range_end = vis
		g.visibility_range_end_margin = fade
		g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


## Без теней (мелкие предметы).
static func no_shadow(n: Node) -> void:
	for g in _geoms(n):
		(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _geoms(n: Node) -> Array:
	var out: Array = []
	if n is GeometryInstance3D:
		out.append(n)
	for c in n.get_children():
		out.append_array(_geoms(c))
	return out


## Дом из своей модели: модель растянута под след w × d (без сеней), столкновения — коробка стен до карниза и призма
## крыши; спереди — сени с дверью на петлях (нарисованная дверь модели — внутренняя дверь сеней).
static func _model_house(kit: MeshKit, body: StaticBody3D, spec: Dictionary, mid: String, w: float, d: float, rng: RandomNumberGenerator) -> void:
	var mc := ModelFit.cfg()
	var kind := str(spec["kind"])
	var fit: Array = mc.get("fit", {}).get(mid, [w, d])
	var porch := doors_on() and kind != "stable"
	var pc: Dictionary = mc.get("porch", {})
	var nd := float(pc.get("depth", 1.5)) if porch else 0.0
	var md := d - nd                                    # глубина самой модели; сени — спереди в пределах участка
	var sx := w / float(fit[0])
	var sz := md / float(fit[1])
	var sy := (sx + sz) * 0.5
	var box := ModelFit.aabb(mid)
	var hgt := box.size.y * sy
	var sink := float(mc.get("sink", {}).get(mid, 0.0)) * sy
	var inst := ModelOverrides.instance(mid)
	inst.scale = inst.scale * Vector3(sx, sy, sz)
	inst.position = Vector3(0, -sink, -nd * 0.5)
	set_vis(inst, float(mc.get("vis_house", 1500.0)))
	body.add_child(inst)
	var ch: Array = mc.get("chimney", {}).get(mid, [])
	if ch.size() == 3:                                  # верх трубы модели — для дыма (FoliageAmbience)
		body.set_meta("chimney", inst.position + Vector3(float(ch[0]), float(ch[1]), float(ch[2])) * inst.scale + Vector3(0, 0.15, 0))
	var zc := -nd * 0.5
	if kind == "stable":
		_stable(MeshKit.new(), body, w, d, rng, false)     # только столкновения: стены, столбы, крыша (лошадь — внутри)
		return
	var eave := (hgt - sink) * float(mc.get("eave", {}).get(mid, 0.45))
	_col_box(body, Vector3(0, eave * 0.5, zc), Vector3(w, eave, md))
	_col_roof(body, w + 0.4, md + 0.4, maxf(hgt - sink - eave, 0.5), eave, zc)
	if kind == "church":                                # колокольня: столбики выше нефа
		for a in ModelFit.columns(mid, 2.0, float(mc.get("church_tower_min_h", 11.0))):
			var ab: AABB = a
			_col_box(body, Vector3(ab.get_center().x * sx, ab.get_center().y * sy - sink, ab.get_center().z * sz + zc),
				Vector3(ab.size.x * sx, ab.size.y * sy, ab.size.z * sz))
	if kind == "tavern":
		_sign(body, Vector3(w * 0.5 - 1.6, FH + 0.4, d * 0.5 - nd + 0.5), "Таверна «Сытый гусь»")
	if kind == "smithy":
		kit.cube(Vector3(-w * 0.5 - 0.9, 0.45, d * 0.2), Vector3(0.8, 0.9, 0.5), Color(0.2, 0.2, 0.22))   # наковальня у стены
	if porch:
		var look: Array = mc.get("porch_look", {}).get(mid, ["wood", "tile"])
		_porch(kit, body, d, nd, float(pc.get("into", 0.7)), float(pc.get("width", 2.2)), float(pc.get("height", 2.95)),
			"iron" if kind == "church" else "plank", rng, str(look[0]), str(look[1]))


## Сени перед домом своей модели: две стенки, перемычка, двускатная крыша; внутри — тёмные стенки, потолок, дощатый
## пол. Спереди — наличник и дверь на петлях; сзади — стена модели с её нарисованной дверью (дальше не пройти).
static func _porch(kit: MeshKit, body: StaticBody3D, d: float, nd: float, into: float, pw: float, ph: float, door_style: String,
		rng: RandomNumberGenerator, wall_look: String = "wood", roof: String = "tile") -> void:
	var nw := DOOR_W + 0.06
	var zf := d * 0.5
	var depth := nd + into
	var zc := zf - depth * 0.5
	var wall := WOOD.darkened(0.05 + rng.randf() * 0.1)
	match wall_look:                                # под стены модели: камень, белёная штукатурка с балками, дерево
		"stone":
			wall = STONE[2].lightened(0.1)
		"plaster":
			wall = PLASTER[0]
			for sx: float in [-1.0, 1.0]:
				kit.cube(Vector3(sx * (pw * 0.5 - 0.1), ph * 0.5, zf - 0.08), Vector3(0.22, ph, 0.2), BEAM)
	var side_w := (pw - nw) * 0.5
	for sx: float in [-1.0, 1.0]:
		var c := Vector3(sx * (nw * 0.5 + side_w * 0.5), ph * 0.5, zc)
		kit.cube(c, Vector3(side_w, ph, depth), wall)
		_col_box(body, c, Vector3(side_w, ph, depth))
	var top := Vector3(0, (DOOR_H + ph) * 0.5, zc)
	kit.cube(top, Vector3(nw, ph - DOOR_H, depth), wall)
	_col_box(body, top, Vector3(nw, ph - DOOR_H, depth))
	var rc: Array = ROOF.get(roof, ROOF["tile"])
	kit.gable_roof(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, ph, zc)), depth, pw, pw * 0.5 * tan(deg_to_rad(40.0)), 0.25,
		rc[rng.randi() % rc.size()], wall)
	var inner := Color(0.12, 0.085, 0.06)
	for sx: float in [-1.0, 1.0]:
		kit.cube(Vector3(sx * (nw * 0.5 - 0.02), DOOR_H * 0.5, zf - nd * 0.5), Vector3(0.04, DOOR_H, nd), inner)
	kit.cube(Vector3(0, DOOR_H - 0.02, zf - nd * 0.5), Vector3(nw, 0.04, nd), inner.darkened(0.2))
	for k in 4:                                  # пол сеней — доски
		var px := -nw * 0.5 + nw * (k + 0.5) / 4.0
		kit.cube(Vector3(px, 0.02, zf - depth * 0.5), Vector3(nw / 4.0 - 0.015, 0.04, depth), WOOD.darkened(0.1 + 0.04 * (k % 2)))
	kit.cube(Vector3(0, 0.05, zf - 0.06), Vector3(nw + 0.2, 0.1, 0.16), PLINTH.lightened(0.08))         # порог
	_door_frame(kit, zf)
	_add_door(body, zf, door_style, false)


# ---------------------------------------------------------------- части

static func _plinth(kit: MeshKit, body: StaticBody3D, w: float, d: float, h: float) -> void:
	var size := Vector3(w + 0.3, h, d + 0.3)
	kit.cube(Vector3(0, -h * 0.5, 0), size, PLINTH, PLINTH.lightened(0.1))
	_col_box(body, Vector3(0, -h * 0.5, 0), size)


## Корпус дома: этажи, балки, окна со ставнями, дверь, крыша, труба.
static func _house_body(kit: MeshKit, body: StaticBody3D, w: float, d: float, floors: int, style: String, roof: String, rng: RandomNumberGenerator, door: bool) -> void:
	var plaster: Color = PLASTER[rng.randi() % PLASTER.size()]
	var stone: Color = STONE[rng.randi() % STONE.size()]
	var shutter: Color = SHUTTER[rng.randi() % SHUTTER.size()]
	var jetty := 0.35 if floors > 1 else 0.0
	var niche := door and doors_on()
	for f in floors:
		var fd := d + (jetty * 2.0 if f > 0 else 0.0)          # второй этаж нависает (как в старых городах Европы)
		var y0 := f * FH
		var stony := style == "stone" and f == 0
		var wall_c := stone if stony else plaster
		if f == 0 and niche:
			_niche_block(kit, body, w, fd, FH, wall_c)          # первый этаж с сенями за дверью: проход внутрь стены
		else:
			kit.cube(Vector3(0, y0 + FH * 0.5, 0), Vector3(w, FH, fd), wall_c)
		if not stony:
			_frame(kit, w, fd, y0, rng, DOOR_W * 0.5 + 0.3 if f == 0 and niche else 0.0)
		else:
			_quoins(kit, w, fd, y0, stone)
		_windows(kit, w, fd, y0, shutter, f == 0 and door, rng)
		if f > 0:
			kit.cube(Vector3(0, y0 + 0.08, 0), Vector3(w + 0.1, 0.22, fd + 0.1), BEAM)     # балка выноса
	var top := floors * FH
	var top_d := d + (jetty * 2.0 if floors > 1 else 0.0)
	if niche:
		if floors > 1:
			_col_box(body, Vector3(0, FH + (top - FH) * 0.5, 0), Vector3(w, top - FH, top_d))
		_door_frame(kit, d * 0.5)
		_add_door(body, d * 0.5, "plank", false)
	else:
		_col_box(body, Vector3(0, top * 0.5, 0), Vector3(w, top, top_d))
		if door:
			_door(kit, w, d)
	var rh := top_d * 0.5 * tan(deg_to_rad(52.0))
	var rc: Array = ROOF.get(roof, ROOF["tile"])
	var roof_c: Color = rc[rng.randi() % rc.size()]
	var over := 0.75 if roof == "thatch" else 0.5
	var xf := Transform3D(Basis.IDENTITY, Vector3(0, top, 0))
	kit.gable_roof(xf, w, top_d, rh, over, roof_c, plaster if style != "stone" or floors > 1 else stone, 0.35 if roof == "thatch" else 0.2)
	_col_roof(body, w + over * 2.0, top_d + over * 2.0, rh, top)
	if not style == "stone" or floors > 1 or w >= 10.0:
		var cx := w * (0.28 if rng.randf() < 0.5 else -0.28)
		kit.cube(Vector3(cx, top + rh * 0.55, -top_d * 0.12), Vector3(0.75, rh * 1.1 + 1.2, 0.75), stone.darkened(0.1))   # труба
		kit.cube(Vector3(cx, top + rh * 1.1 + 0.62, -top_d * 0.12), Vector3(0.9, 0.18, 0.9), stone.darkened(0.25))
		body.set_meta("chimney", Vector3(cx, top + rh * 1.1 + 0.75, -top_d * 0.12))   # для дыма (FoliageAmbience)


## Фахверк: стойки, ригели, раскосы по модулю 2 м — тёмные балки чуть выступают из штукатурки.
## gap — полуширина дверного проёма на переднем фасаде (0 — проёма нет): стойки и нижние ригели его обходят.
static func _frame(kit: MeshKit, w: float, d: float, y0: float, _rng: RandomNumberGenerator, gap: float = 0.0) -> void:
	var e := 0.07
	for face in 4:
		var length := w if face < 2 else d
		var basis := Basis(Vector3.UP, [0.0, PI, PI * 0.5, -PI * 0.5][face])
		var off := (d * 0.5 if face < 2 else w * 0.5) + e
		var n := maxi(2, int(round(length / 2.0)))
		var g := gap if face == 0 else 0.0
		for k in n + 1:
			var x := -length * 0.5 + length * k / n
			if g > 0.0 and absf(x) < g:
				continue
			kit.box(Transform3D(basis, basis * Vector3(x, y0 + FH * 0.5, off)), Vector3(0.22, FH, 0.14), BEAM)
		for y: float in [0.12, 1.05, FH - 0.12]:
			if g > 0.0 and y < DOOR_H + 0.3:            # ригель у проёма — два куска по бокам
				var half := (length * 0.5 + 0.05 - g)
				for sx: float in [-1.0, 1.0]:
					kit.box(Transform3D(basis, basis * Vector3(sx * (g + half * 0.5), y0 + y, off)), Vector3(half, 0.2, 0.14), BEAM)
				continue
			kit.box(Transform3D(basis, basis * Vector3(0, y0 + y, off)), Vector3(length + 0.1, 0.2, 0.14), BEAM)
		for k in n:                              # раскосы — в крайних пролётах
			if k != 0 and k != n - 1:
				continue
			var x0 := -length * 0.5 + length * k / n
			var x1 := -length * 0.5 + length * (k + 1) / n
			var a := Vector3((x0 + x1) * 0.5, y0 + (1.05 + FH - 0.12) * 0.5, off)
			var span := Vector2(x1 - x0, FH - 1.17)
			var ang := atan2(span.y, span.x) * (1.0 if k == 0 else -1.0)
			kit.box(Transform3D(basis * Basis(Vector3.FORWARD, -ang), basis * a), Vector3(span.length(), 0.17, 0.12), BEAM)


## Угловые камни (у каменных стен).
static func _quoins(kit: MeshKit, w: float, d: float, y0: float, stone: Color) -> void:
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var k := 0
			while k < 5:
				var y := y0 + 0.35 + k * 0.62
				var big := k % 2 == 0
				kit.cube(Vector3(sx * (w * 0.5 - (0.25 if big else 0.18)), y, sz * (d * 0.5 + 0.03)),
						Vector3(0.6 if big else 0.42, 0.5, 0.12), stone.lightened(0.12))
				k += 1


## Окна со ставнями по модулю 4 м; на первом этаже спереди — место под дверь.
static func _windows(kit: MeshKit, w: float, d: float, y0: float, shutter: Color, has_door: bool, _rng: RandomNumberGenerator) -> void:
	for face in 4:
		var length := w if face < 2 else d
		var basis := Basis(Vector3.UP, [0.0, PI, PI * 0.5, -PI * 0.5][face])
		var off := (d * 0.5 if face < 2 else w * 0.5) + 0.06
		var n := maxi(1, int(length / 4.0))
		for k in n:
			var x := -length * 0.5 + length * (k + 0.5) / n
			if face == 0 and has_door and absf(x) < DOOR_W * 1.6:
				continue
			var wy := y0 + 1.15 + 0.7
			kit.box(Transform3D(basis, basis * Vector3(x, wy, off)), Vector3(1.0, 1.35, 0.06), GLASS)
			kit.box(Transform3D(basis, basis * Vector3(x, wy, off + 0.02)), Vector3(0.08, 1.35, 0.06), WOOD)       # переплёт
			kit.box(Transform3D(basis, basis * Vector3(x, wy - 0.72, off + 0.05)), Vector3(1.25, 0.12, 0.2), WOOD)  # подоконник
			for sd: float in [-1.0, 1.0]:
				kit.box(Transform3D(basis, basis * Vector3(x + sd * 0.82, wy, off + 0.03)), Vector3(0.6, 1.4, 0.06), shutter)


## Двери (data/living_world.json → doors): house_doors — настоящие створки на петлях с сенями за ними.
static func doors_on() -> bool:
	return bool(ModelOverrides.cfg().get("doors", {}).get("house_doors", true))


## Блок стены высотой h с сенями за дверью: задняя часть, два простенка и перемычка над проёмом, внутри — тёмные
## стены, потолок и дощатый пол сеней. Столкновения — те же куски, проём свободен на глубину сеней (герой входит в
## дверь, дальше — закрытая внутренняя дверь, интерьеров пока нет).
static func _niche_block(kit: MeshKit, body: StaticBody3D, w: float, d: float, h: float, col: Color) -> void:
	var nd := float(ModelOverrides.cfg().get("doors", {}).get("house_niche", 1.5))
	var nw := DOOR_W + 0.06
	var zb := d * 0.5 - nd                       # задняя стенка сеней
	var parts := [
		[Vector3(0, h * 0.5, (-d * 0.5 + zb) * 0.5), Vector3(w, h, zb + d * 0.5)],                              # задняя часть
		[Vector3(-(w * 0.5 + nw * 0.5) * 0.5, h * 0.5, d * 0.5 - nd * 0.5), Vector3(w * 0.5 - nw * 0.5, h, nd)], # простенки
		[Vector3((w * 0.5 + nw * 0.5) * 0.5, h * 0.5, d * 0.5 - nd * 0.5), Vector3(w * 0.5 - nw * 0.5, h, nd)],
		[Vector3(0, (DOOR_H + h) * 0.5, d * 0.5 - nd * 0.5), Vector3(nw, h - DOOR_H, nd)]]                       # над проёмом
	for pp in parts:
		kit.cube(pp[0], pp[1], col)
		_col_box(body, pp[0], pp[1])
	var inner := Color(0.12, 0.085, 0.06)
	kit.cube(Vector3(0, DOOR_H * 0.5, zb + 0.03), Vector3(nw, DOOR_H, 0.06), inner.darkened(0.35))              # тьма за сенями
	kit.cube(Vector3(0, DOOR_H * 0.5 + 0.1, zb + 0.08), Vector3(DOOR_W * 0.8, DOOR_H * 0.8, 0.04), inner.lightened(0.05))   # внутренняя дверь
	for sx: float in [-1.0, 1.0]:
		kit.cube(Vector3(sx * (nw * 0.5 - 0.02), DOOR_H * 0.5, d * 0.5 - nd * 0.5), Vector3(0.04, DOOR_H, nd), inner)
	kit.cube(Vector3(0, DOOR_H - 0.02, d * 0.5 - nd * 0.5), Vector3(nw, 0.04, nd), inner.darkened(0.2))
	for k in 4:                                  # пол сеней — доски
		var px := -nw * 0.5 + nw * (k + 0.5) / 4.0
		kit.cube(Vector3(px, 0.02, d * 0.5 - nd * 0.5), Vector3(nw / 4.0 - 0.015, 0.04, nd), WOOD.darkened(0.1 + 0.04 * (k % 2)))
	kit.cube(Vector3(0, 0.05, d * 0.5 - 0.06), Vector3(nw + 0.2, 0.1, 0.16), PLINTH.lightened(0.08))         # порог


## Наличник: притолока, косяки, навес над дверью — без полотна (полотно — HingedDoor).
static func _door_frame(kit: MeshKit, z_face: float) -> void:
	var z := z_face + 0.08
	kit.cube(Vector3(0, DOOR_H + 0.12, z), Vector3(DOOR_W + 0.5, 0.24, 0.16), BEAM)       # притолока
	for sx: float in [-1.0, 1.0]:
		kit.cube(Vector3(sx * (DOOR_W * 0.5 + 0.12), DOOR_H * 0.5, z), Vector3(0.2, DOOR_H, 0.14), BEAM)
	kit.cube(Vector3(0, DOOR_H + 0.6, z + 0.33), Vector3(DOOR_W + 1.0, 0.1, 0.8), DOOR.darkened(0.2))   # навес над дверью
	for sx: float in [-1.0, 1.0]:                # кронштейны навеса
		kit.box(Transform3D(Basis(Vector3.RIGHT, 0.75), Vector3(sx * (DOOR_W * 0.5 + 0.3), DOOR_H + 0.38, z + 0.2)), Vector3(0.08, 0.5, 0.08), BEAM)


## Створка на петлях в проёме фасада z_face. locked — запертая (ориентиры: башня, мельница), иначе E открывает.
static func _add_door(body: Node3D, z_face: float, style: String, is_locked: bool) -> HingedDoor:
	var dr := HingedDoor.new()
	dr.width = DOOR_W - 0.04
	dr.height = DOOR_H - 0.02
	dr.style = style
	dr.locked = is_locked
	dr.position = Vector3(0, 0.0, z_face - (0.1 if not is_locked else -0.06))
	dr.setup("Дверь")
	body.add_child(dr)
	return dr


static func _door(kit: MeshKit, _w: float, d: float) -> void:
	var z := d * 0.5 + 0.06
	kit.cube(Vector3(0, DOOR_H * 0.5, z), Vector3(DOOR_W, DOOR_H, 0.1), DOOR)
	kit.cube(Vector3(0, DOOR_H + 0.12, z + 0.02), Vector3(DOOR_W + 0.5, 0.24, 0.16), BEAM)       # притолока
	for sx: float in [-1.0, 1.0]:
		kit.cube(Vector3(sx * (DOOR_W * 0.5 + 0.12), DOOR_H * 0.5, z + 0.02), Vector3(0.2, DOOR_H, 0.14), BEAM)
	kit.cube(Vector3(0.45, 1.1, z + 0.08), Vector3(0.08, 0.08, 0.08), Color(0.7, 0.6, 0.3))      # ручка
	kit.cube(Vector3(0, DOOR_H + 0.6, z + 0.35), Vector3(DOOR_W + 1.0, 0.1, 0.8), DOOR.darkened(0.2))   # навес над дверью


## Ступени от двери к земле: высота каждой ≤ step_h (герой поднимается без прыжка).
static func _steps(kit: MeshKit, body: StaticBody3D, d: float, rise: float, n: int) -> void:
	var hstep := rise / n
	for k in n:
		var top := -hstep * k                     # верх k-й ступени относительно пола
		var depth := 0.34
		var z := d * 0.5 + 0.15 + depth * (k + 0.5)
		var hh := rise - hstep * k + 0.2
		var size := Vector3(2.0, hh, depth)
		var center := Vector3(0, top - hh * 0.5, z)
		kit.cube(center, size, PLINTH.lightened(0.05))
		_col_box(body, center, size)


static func _church(kit: MeshKit, body: StaticBody3D, w: float, d: float, _rng: RandomNumberGenerator) -> void:
	var stone: Color = STONE[2]
	var hgt := 6.4
	if doors_on():
		_niche_block(kit, body, w, d, hgt, stone)
	else:
		kit.cube(Vector3(0, hgt * 0.5, 0), Vector3(w, hgt, d), stone)
		_col_box(body, Vector3(0, hgt * 0.5, 0), Vector3(w, hgt, d))
	for k in 4:                                    # высокие стрельчатые окна вдоль нефа
		var x := -w * 0.5 + 2.5 + k * 3.0
		for sz: float in [-1.0, 1.0]:
			kit.cube(Vector3(x, 3.4, sz * (d * 0.5 + 0.05)), Vector3(0.9, 2.6, 0.08), GLASS)
			kit.cube(Vector3(x, 4.85, sz * (d * 0.5 + 0.05)), Vector3(0.5, 0.5, 0.08), GLASS)
	if doors_on():
		_door_frame(kit, d * 0.5)
		_add_door(body, d * 0.5, "iron", false)
	else:
		_door(kit, w, d)
	var rh := d * 0.5 * tan(deg_to_rad(55.0))
	kit.gable_roof(Transform3D(Basis.IDENTITY, Vector3(0, hgt, 0)), w, d, rh, 0.4, ROOF["slate"][0], stone)
	_col_roof(body, w + 0.8, d + 0.8, rh, hgt)
	# колокольня у восточного торца: квадратная башня, проёмы звонницы, шатёр-шпиль
	var tw := 5.6
	var th := 17.5
	var tx := w * 0.5 - tw * 0.5 + 0.6
	kit.cube(Vector3(tx, th * 0.5, 0), Vector3(tw, th, tw), stone.darkened(0.04))
	_col_box(body, Vector3(tx, th * 0.5, 0), Vector3(tw, th, tw))
	for k in 3:
		kit.cube(Vector3(tx, 4.0 + k * 4.2, 0), Vector3(tw + 0.12, 0.25, tw + 0.12), stone.lightened(0.1))   # пояса
	for face in 4:
		var basis := Basis(Vector3.UP, PI * 0.5 * face)
		kit.box(Transform3D(basis, Vector3(tx, 0, 0) + basis * Vector3(0, th - 2.6, tw * 0.5 + 0.04)), Vector3(1.6, 2.6, 0.1), GLASS)
		kit.box(Transform3D(basis, Vector3(tx, 0, 0) + basis * Vector3(0, th - 1.2, tw * 0.5 + 0.06)), Vector3(1.9, 0.3, 0.1), stone.lightened(0.15))
	kit.pyramid_roof(Transform3D(Basis.IDENTITY, Vector3(tx, th, 0)), tw, tw, 7.5, 0.35, ROOF["slate"][1])
	kit.cylinder(Transform3D(Basis.IDENTITY, Vector3(tx, th + 7.3, 0)), 0.06, 0.06, 1.4, 4, Color(0.75, 0.62, 0.3))
	kit.cube(Vector3(tx, th + 8.2, 0), Vector3(0.7, 0.08, 0.08), Color(0.75, 0.62, 0.3))
	_col_box(body, Vector3(tx, th + 2.5, 0), Vector3(tw * 0.7, 5.0, tw * 0.7))


## Конюшня: навес на столбах с задней стеной и сеном, загон спереди (лошадь — отдельный узел).
static func _stable(kit: MeshKit, body: StaticBody3D, w: float, d: float, rng: RandomNumberGenerator, with_sign: bool = true) -> void:
	var h := 3.4
	kit.cube(Vector3(0, h * 0.5, -d * 0.5 + 0.15), Vector3(w, h, 0.3), WOOD)                      # задняя стена
	_col_box(body, Vector3(0, h * 0.5, -d * 0.5 + 0.15), Vector3(w, h, 0.3))
	for sx: float in [-1.0, 1.0]:
		kit.cube(Vector3(sx * (w * 0.5 - 0.15), h * 0.5, 0), Vector3(0.3, h, d), WOOD.darkened(0.08))   # бока
		_col_box(body, Vector3(sx * (w * 0.5 - 0.15), h * 0.5, 0), Vector3(0.3, h, d))
	for k in range(1, 4):                          # передние столбы — по перегородкам стойл, проходы свободны
		var x := -w * 0.5 + w * k / 4.0
		kit.cube(Vector3(x, h * 0.5, d * 0.5 - 0.2), Vector3(0.25, h, 0.25), BEAM)
		_col_box(body, Vector3(x, h * 0.5, d * 0.5 - 0.2), Vector3(0.25, h, 0.25))
	for k in 3:                                    # стойла
		var x := -w * 0.5 + w * (k + 1) / 4.0
		kit.cube(Vector3(x, 0.7, -d * 0.15), Vector3(0.12, 1.4, d * 0.6), WOOD.lightened(0.08))
	kit.cube(Vector3(-w * 0.32, 0.5, -d * 0.3), Vector3(2.2, 1.0, 1.4), Color(0.78, 0.66, 0.36))   # сено
	kit.cube(Vector3(w * 0.3, 0.35, -d * 0.32), Vector3(1.6, 0.7, 1.1), Color(0.74, 0.62, 0.33))
	var rh := d * 0.5 * tan(deg_to_rad(40.0))
	kit.gable_roof(Transform3D(Basis.IDENTITY, Vector3(0, h, 0)), w, d, rh, 0.6, ROOF["thatch"][rng.randi() % 2], WOOD)
	_col_roof(body, w + 1.2, d + 1.2, rh, h)
	if with_sign:
		_sign(body, Vector3(0, h + 0.3, d * 0.5 + 0.7), "Конюшня")


## Вывеска: доска и надпись.
static func _sign(parent: Node3D, at: Vector3, text: String) -> void:
	var lb := Label3D.new()
	lb.text = text
	lb.font_size = 56
	lb.pixel_size = 0.006
	lb.outline_size = 10
	lb.modulate = Color(1.0, 0.93, 0.78)
	lb.position = at + Vector3(0, 0, 0.08)
	parent.add_child(lb)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(maxf(1.6, text.length() * 0.17), 0.55, 0.08)
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = WOOD.darkened(0.2)
	mi.material_override = mat
	mi.position = at
	parent.add_child(mi)


# ---------------------------------------------------------------- ориентиры

## Ориентир по виду: watchtower, keep, windmill, ruin, great_tree. Узел стоит на pos (земля), поворот yaw.
static func build_landmark(lm: Dictionary, t: OverworldTerrain) -> Node3D:
	var pos: Vector3 = lm["pos"]
	var body := StaticBody3D.new()
	body.name = str(lm["id"])
	body.collision_layer = Player.LAYER_WORLD
	body.collision_mask = 0
	body.position = pos
	body.rotation.y = float(lm.get("yaw", 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(lm["id"]))
	var kit := MeshKit.new()
	var lid := str(ModelFit.cfg().get("landmarks", {}).get(str(lm["kind"]), ""))
	if lid != "" and ModelOverrides.has(lid):
		_model_landmark(kit, body, lm, lid)
		lm = {"kind": "", "name": lm.get("name", "")}
	match str(lm["kind"]):
		"watchtower":
			_watchtower(kit, body)
		"keep":
			_keep(kit, body, lm, t)
		"windmill":
			_windmill(kit, body)
		"ruin":
			_ruin(kit, body, rng)
		"great_tree":
			_great_tree(kit, body, rng)
	body.add_child(kit.instance("Вид"))
	var lb := Label3D.new()                          # подпись для проверки (видна вблизи)
	lb.text = str(lm.get("name", ""))
	lb.font_size = 48
	lb.pixel_size = 0.01
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.position = Vector3(0, 3.0, 0)
	lb.visibility_range_end = 40.0
	lb.outline_size = 12
	body.add_child(lb)
	return body


## Ориентир из своей модели: модель в узле, простые столкновения по меркам модели (ModelFit), запертая дверь у
## нарисованной двери (башня, мельница), цоколь в склон. Ворота замка смотрят на пандус, как у процедурного.
static func _model_landmark(kit: MeshKit, body: StaticBody3D, lm: Dictionary, lid: String) -> void:
	var mc := ModelFit.cfg()
	var inst := ModelOverrides.instance(lid)
	var box := ModelFit.aabb(lid)
	var kind := str(lm["kind"])
	var locked := bool(ModelOverrides.cfg().get("doors", {}).get("landmark_doors_locked", true))
	var rot := Basis.IDENTITY
	var k := 1.0
	match kind:
		"watchtower":
			var foot := ModelFit.aabb(lid, 0.5, box.size.y * 0.5)
			kit.cube(Vector3(foot.get_center().x, -1.0, foot.get_center().z), Vector3(foot.size.x + 0.5, 2.0, foot.size.z + 0.5), PLINTH)      # цоколь в склон
			_col_box(body, Vector3(foot.get_center().x, box.size.y * 0.45 - 0.5, foot.get_center().z), Vector3(foot.size.x, box.size.y * 0.9 + 1.0, foot.size.z))
			if doors_on():
				_add_door(body, ModelFit.aabb(lid, 0.3, 2.0, 0.7).end.z, "iron", locked)
		"windmill":
			var foot := ModelFit.aabb(lid, 0.3, 1.8)               # ниже концов крыльев: только башня
			kit.cube(Vector3(foot.get_center().x, -1.0, foot.get_center().z), Vector3(foot.size.x + 0.4, 2.0, foot.size.z + 0.4), PLINTH)
			_col_cyl(body, Vector3(foot.get_center().x, box.size.y * 0.3, foot.get_center().z), maxf(foot.size.x, foot.size.z) * 0.48, box.size.y * 0.6)
			if doors_on():
				_add_door(body, ModelFit.aabb(lid, 0.3, 2.0, 0.7).end.z, "plank", locked)
		"keep":
			var gate_dir := Vector2(0, 1)
			if lm.has("plateau"):
				var pl: Dictionary = lm["plateau"]
				var ra: Vector2 = pl["ramp_a"]
				var lp: Vector3 = lm["pos"]
				gate_dir = (ra - Vector2(lp.x, lp.z)).normalized().rotated(float(lm.get("yaw", 0.0)))
			rot = Basis(Vector3.UP, atan2(gate_dir.x, gate_dir.y))          # перёд модели (+z) — к пандусу
			_col_columns(body, lid, float(mc.get("castle_cell", 2.5)), 1.5, rot, 1.0)
		"ruin":
			_col_columns(body, lid, float(mc.get("ruin_cell", 1.3)), 0.8, rot, 1.0)
		"great_tree":
			k = float(mc.get("great_tree_h", 21.0)) / maxf(box.size.y, 0.1)
			var trunk := ModelFit.aabb(lid, 0.6, 2.5)
			_col_cyl(body, Vector3(trunk.get_center().x * k, 4.0, trunk.get_center().z * k), minf(trunk.size.x, trunk.size.z) * 0.4 * k, 9.0)
	inst.scale = inst.scale * k
	inst.basis = rot.scaled(inst.scale)
	set_vis(inst, float(mc.get("vis_landmark", 0.0)))
	body.add_child(inst)


## Столкновения «столбиками» по меркам модели (ModelFit.columns), повёрнутыми как модель.
static func _col_columns(body: Node3D, id: String, cell: float, min_h: float, rot: Basis, k: float) -> void:
	for a in ModelFit.columns(id, cell, min_h):
		var ab: AABB = a
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = ab.size * k
		cs.shape = bs
		cs.transform = Transform3D(rot, rot * (ab.get_center() * k))
		body.add_child(cs)


static func _watchtower(kit: MeshKit, body: StaticBody3D) -> void:
	var s: Color = STONE[1]
	var h := 15.0
	kit.cube(Vector3(0, -1.0 + 0.5, 0), Vector3(6.4, 2.0, 6.4), PLINTH)             # цоколь в склон
	kit.cube(Vector3(0, h * 0.5, 0), Vector3(5.4, h, 5.4), s)
	_col_box(body, Vector3(0, h * 0.5 - 0.5, 0), Vector3(5.4, h + 1.0, 5.4))
	kit.cube(Vector3(0, h + 0.3, 0), Vector3(6.2, 0.6, 6.2), s.lightened(0.08))     # выступ под зубцами
	for face in 4:
		var basis := Basis(Vector3.UP, PI * 0.5 * face)
		for k in 3:
			var x := -2.2 + k * 2.2
			kit.box(Transform3D(basis, basis * Vector3(x, h + 1.15, 2.9)), Vector3(1.0, 1.1, 0.5), s)
		kit.box(Transform3D(basis, basis * Vector3(0, h * 0.55, 2.72)), Vector3(0.5, 1.2, 0.06), GLASS)   # бойница
	if doors_on():
		_door_frame(kit, 2.7)
		_add_door(body, 2.7, "iron", bool(ModelOverrides.cfg().get("doors", {}).get("landmark_doors_locked", true)))
	else:
		kit.cube(Vector3(0, DOOR_H * 0.5, 2.75), Vector3(DOOR_W, DOOR_H, 0.08), DOOR)
	kit.cylinder(Transform3D(Basis.IDENTITY, Vector3(1.6, h + 0.6, 1.6)), 0.07, 0.07, 3.6, 5, WOOD)          # флагшток
	kit.cube(Vector3(2.35, h + 3.6, 1.6), Vector3(1.4, 0.8, 0.04), Color(0.62, 0.12, 0.10))


static func _keep(kit: MeshKit, body: StaticBody3D, lm: Dictionary, _t: OverworldTerrain) -> void:
	var s: Color = STONE[0]
	var kw := 11.0
	var kh := 17.0
	kit.cube(Vector3(0, kh * 0.5, 0), Vector3(kw, kh, kw), s)
	_col_box(body, Vector3(0, kh * 0.5, 0), Vector3(kw, kh, kw))
	for face in 4:
		var basis := Basis(Vector3.UP, PI * 0.5 * face)
		for k in 5:
			kit.box(Transform3D(basis, basis * Vector3(-4.4 + k * 2.2, kh + 0.6, kw * 0.5 + 0.1)), Vector3(1.1, 1.2, 0.6), s)
		for row in 2:
			kit.box(Transform3D(basis, basis * Vector3(0, 7.0 + row * 5.0, kw * 0.5 + 0.04)), Vector3(0.6, 1.6, 0.06), GLASS)
	for sx: float in [-1.0, 1.0]:                              # угловые башенки с конусами
		for sz: float in [-1.0, 1.0]:
			var p := Vector3(sx * kw * 0.5, 0, sz * kw * 0.5)
			kit.cylinder(Transform3D(Basis.IDENTITY, p), 1.6, 1.5, kh + 3.0, 10, s.darkened(0.06))
			kit.cone(Transform3D(Basis.IDENTITY, p + Vector3(0, kh + 3.0, 0)), 2.0, 4.0, 10, ROOF["slate"][0])
	# стена вокруг двора с воротами к пандусу (ворота смотрят на тропу)
	var ring := 14.5
	var wall_h := 6.0
	var gate_dir := Vector2(0, 1)
	if lm.has("plateau"):
		var pl: Dictionary = lm["plateau"]
		var ra: Vector2 = pl["ramp_a"]
		var lp: Vector3 = lm["pos"]
		gate_dir = (ra - Vector2(lp.x, lp.z)).normalized().rotated(float(lm.get("yaw", 0.0)))
	var gate_a := atan2(gate_dir.y, gate_dir.x)
	var seg := 16
	for k in seg:
		var a0 := TAU * k / seg
		var a1 := TAU * (k + 1) / seg
		var am := (a0 + a1) * 0.5
		if absf(wrapf(am - gate_a, -PI, PI)) < PI / seg * 1.1:
			for sd: float in [-1.0, 1.0]:                      # башенки у ворот
				var gp := Vector3(cos(am + sd * 0.2), 0, sin(am + sd * 0.2)) * ring
				kit.cylinder(Transform3D(Basis.IDENTITY, gp - Vector3.UP), 1.3, 1.2, wall_h + 3.0, 8, s)
				_col_box(body, gp + Vector3.UP * (wall_h * 0.5), Vector3(2.4, wall_h + 2.0, 2.4))
			continue
		var p0 := Vector3(cos(a0), 0, sin(a0)) * ring
		var p1 := Vector3(cos(a1), 0, sin(a1)) * ring
		var mid := (p0 + p1) * 0.5
		var wl := p0.distance_to(p1) + 0.4
		var basis := Basis(Vector3.UP, -am + PI * 0.5)
		kit.box(Transform3D(basis, mid + Vector3.UP * (wall_h * 0.5 - 1.0)), Vector3(wl, wall_h + 2.0, 1.4), s.darkened(0.05))
		kit.box(Transform3D(basis, mid + Vector3.UP * (wall_h + 0.4) + basis * Vector3(0, 0, 0.55)), Vector3(wl * 0.5, 0.8, 0.4), s)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(wl, wall_h + 2.0, 1.4)
		cs.shape = bs
		cs.transform = Transform3D(basis, mid + Vector3.UP * (wall_h * 0.5 - 1.0))
		body.add_child(cs)


## Мельница на холме: каменная башня, деревянная шапка, четыре крыла крутятся (Spinner).
static func _windmill(kit: MeshKit, body: StaticBody3D) -> void:
	var s: Color = PLASTER[2]
	kit.cylinder(Transform3D(Basis.IDENTITY, Vector3(0, -1.0, 0)), 3.4, 2.5, 10.5, 12, s)
	_col_cyl(body, Vector3(0, 4.0, 0), 3.0, 10.0)
	kit.cylinder(Transform3D(Basis.IDENTITY, Vector3(0, 9.5, 0)), 2.75, 2.75, 0.3, 12, BEAM)
	kit.cone(Transform3D(Basis.IDENTITY, Vector3(0, 9.8, 0)), 2.9, 3.2, 12, ROOF["thatch"][0])
	if doors_on():
		kit.cube(Vector3(0, DOOR_H * 0.5 + 0.1, 2.98), Vector3(DOOR_W + 0.6, DOOR_H + 0.4, 0.5), s.darkened(0.08))   # выступ под дверь на круглой стене
		_door_frame(kit, 3.23)
		_add_door(body, 3.23, "plank", bool(ModelOverrides.cfg().get("doors", {}).get("landmark_doors_locked", true)))
	else:
		kit.cube(Vector3(0, DOOR_H * 0.5, 3.15), Vector3(DOOR_W, DOOR_H, 0.3), DOOR)
	kit.cube(Vector3(0, 6.0, 2.85), Vector3(0.8, 1.0, 0.2), GLASS)
	var sails := Spinner.new()
	sails.name = "Крылья"
	sails.position = Vector3(0, 9.8, 3.1)
	sails.axis = Vector3(0, 0, 1)
	sails.speed = 0.55
	var sk := MeshKit.new()
	sk.cylinder(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, -0.6)), 0.35, 0.3, 1.0, 8, BEAM)
	for k in 4:
		var b := Basis(Vector3(0, 0, 1), PI * 0.5 * k)
		sk.box(Transform3D(b, b * Vector3(0, 4.6, 0.1)), Vector3(0.22, 9.0, 0.16), WOOD)
		sk.box(Transform3D(b, b * Vector3(0.75, 5.2, 0.16)), Vector3(1.3, 7.2, 0.05), PLASTER[1].darkened(0.08))
		for r in 6:
			sk.box(Transform3D(b, b * Vector3(0.75, 1.9 + r * 1.3, 0.2)), Vector3(1.4, 0.07, 0.07), WOOD)
	sails.add_child(sk.instance("Вид"))
	body.add_child(sails)


static func _ruin(kit: MeshKit, body: StaticBody3D, rng: RandomNumberGenerator) -> void:
	var s: Color = STONE[1].darkened(0.08)
	var moss := Color(0.33, 0.40, 0.22)
	var w := 13.0
	var d := 9.0
	var walls := [[Vector3(0, 0, -d * 0.5), w, 0.0], [Vector3(-w * 0.5, 0, 0), d, PI * 0.5], [Vector3(w * 0.5, 0, 1.5), d - 3.0, PI * 0.5]]
	for wl in walls:
		var base: Vector3 = wl[0]
		var length := float(wl[1])
		var basis := Basis(Vector3.UP, float(wl[2]))
		var n := int(length / 1.6)
		for k in n:
			var x := -length * 0.5 + (k + 0.5) * length / n
			var hh := rng.randf_range(1.2, 6.5) * (1.0 - absf(x) / length * 0.6)
			kit.box(Transform3D(basis, base + basis * Vector3(x, hh * 0.5 - 0.6, 0)), Vector3(length / n + 0.05, hh + 1.2, 1.1), s, moss)
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(length / n, hh + 1.2, 1.1)
			cs.shape = bs
			cs.transform = Transform3D(basis, base + basis * Vector3(x, hh * 0.5 - 0.6, 0))
			body.add_child(cs)
	# арка — главный силуэт руины
	for sx: float in [-1.0, 1.0]:
		kit.cube(Vector3(sx * 1.9, 3.0, d * 0.5), Vector3(1.2, 6.0, 1.2), s, moss)
		_col_box(body, Vector3(sx * 1.9, 3.0, d * 0.5), Vector3(1.2, 6.0, 1.2))
	for k in 7:
		var a := PI * k / 6.0
		kit.box(Transform3D(Basis(Vector3(0, 0, 1), a - PI * 0.5), Vector3(cos(a) * 1.9, 6.0 + sin(a) * 1.6, d * 0.5)), Vector3(0.9, 0.6, 1.2), s)
	for k in 9:
		var p := Vector3(rng.randf_range(-w * 0.6, w * 0.6), 0.1, rng.randf_range(-d * 0.6, d * 0.9))
		kit.blob(p, Vector3(0.6, 0.35, 0.5) * rng.randf_range(0.8, 1.8), s.darkened(0.1), rng, 2, 5)


## Старый дуб — ориентир: толстый ствол, ветви, огромная крона из «комков».
static func _great_tree(kit: MeshKit, body: StaticBody3D, rng: RandomNumberGenerator) -> void:
	var bark := Color(0.30, 0.22, 0.15)
	kit.cylinder(Transform3D(Basis.IDENTITY, Vector3(0, -0.8, 0)), 1.7, 1.0, 9.0, 10, bark)
	_col_cyl(body, Vector3(0, 3.5, 0), 1.3, 9.0)
	for k in 5:
		var a := TAU * k / 5.0 + rng.randf() * 0.5
		var tilt := Basis(Vector3(cos(a + PI * 0.5), 0, sin(a + PI * 0.5)), deg_to_rad(rng.randf_range(38.0, 55.0)))
		kit.cylinder(Transform3D(tilt, Vector3(0, 7.0, 0)), 0.65, 0.3, 7.5, 7, bark.lightened(0.05))
	var leaf := [Color(0.20, 0.34, 0.13), Color(0.25, 0.40, 0.15), Color(0.17, 0.29, 0.11)]
	for k in 16:
		var a := rng.randf() * TAU
		var r := rng.randf_range(2.0, 7.5)
		var p := Vector3(cos(a) * r, rng.randf_range(11.0, 18.0) - r * 0.35, sin(a) * r)
		kit.blob(p, Vector3(4.2, 3.0, 4.2) * rng.randf_range(0.8, 1.15), leaf[k % 3], rng, 3, 7)
	for k in 6:                                    # корни
		var a := TAU * k / 6.0
		kit.box(Transform3D(Basis(Vector3.UP, -a) * Basis(Vector3.FORWARD, 0.35), Vector3(cos(a) * 1.9, 0.1, sin(a) * 1.9)), Vector3(2.4, 0.6, 0.7), bark)


## Вход в пещеру у подножия обрыва (стык с этапом 6): каменная арка, тёмный проём, уходящий в скалу, осыпь вокруг.
## Ось +z узла — наружу. Клетка 4 м: проём 4 × 4,4 м — по сетке модулей пещер (GAME_BIBLE §7, клетка 4 м).
static func build_cave_mouth(cv: Dictionary, terrain: OverworldTerrain = null) -> Node3D:
	if not ModelOverrides.cfg().get("caves", {}).is_empty():
		return CaveVestibule.build(cv, terrain)        # сени с воротами и цепями (FOLIAGE_AND_AMBIENCE.md §11)
	var pos: Vector3 = cv["pos"]
	var body := StaticBody3D.new()
	body.name = str(cv["id"])
	body.collision_layer = Player.LAYER_WORLD
	body.collision_mask = 0
	body.position = pos
	body.rotation.y = float(cv["yaw"])
	body.set_meta("cave", cv)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(cv["id"]))
	var kit := MeshKit.new()
	var s: Color = STONE[1].darkened(0.12)
	var cell := float(cv.get("cell", 4.0))
	for sx: float in [-1.0, 1.0]:
		kit.cube(Vector3(sx * (cell * 0.5 + 0.6), 2.4, -0.4), Vector3(1.2, 5.6, 2.4), s)
		_col_box(body, Vector3(sx * (cell * 0.5 + 0.6), 2.4, -0.4), Vector3(1.2, 5.6, 2.4))
	for k in 5:
		var a := PI * k / 4.0
		kit.box(Transform3D(Basis(Vector3(0, 0, 1), a - PI * 0.5), Vector3(cos(a) * (cell * 0.5 + 0.4), 4.4 + sin(a) * 1.0, -0.3)), Vector3(1.4, 0.9, 2.6), s.lightened(0.05))
	var dark := MeshInstance3D.new()                 # проём: чёрная «глубина», уходящая в склон
	var bm := BoxMesh.new()
	bm.size = Vector3(cell, 4.6, 6.0)
	dark.mesh = bm
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.01, 0.01, 0.012)
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.material_override = dm
	dark.position = Vector3(0, 2.2, -3.4)
	body.add_child(dark)
	_col_box(body, Vector3(0, 2.3, -3.2), Vector3(cell, 4.6, 4.0))      # пока пещеры нет — проход закрыт
	for k in 12:
		var a := rng.randf_range(-PI * 0.9, PI * 0.9) + PI * 0.5
		var r := rng.randf_range(3.2, 5.5)
		kit.blob(Vector3(cos(a) * r, rng.randf_range(0.0, 3.5), -absf(sin(a)) * r * 0.5 - 0.6), Vector3(1.4, 1.1, 1.2) * rng.randf_range(0.7, 1.6), s.darkened(rng.randf() * 0.15), rng, 2, 6)
	body.add_child(kit.instance("Вид"))
	var anchor := Marker3D.new()
	anchor.name = "Якорь"
	anchor.set_meta("cave_id", str(cv["id"]))
	body.add_child(anchor)
	return body


# ---------------------------------------------------------------- столкновения

static func _col_box(body: Node3D, center: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = center
	body.add_child(cs)


static func _col_cyl(body: Node3D, center: Vector3, r: float, h: float) -> void:
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = h
	cs.shape = sh
	cs.position = center
	body.add_child(cs)


## Призма двускатной крыши — выпуклая форма (герой не провалится между скатами, если залезет).
static func _col_roof(body: Node3D, w: float, d: float, h: float, y0: float, z0: float = 0.0) -> void:
	var cs := CollisionShape3D.new()
	var sh := ConvexPolygonShape3D.new()
	var hw := w * 0.5
	var hd := d * 0.5
	sh.points = PackedVector3Array([Vector3(-hw, y0, -hd), Vector3(hw, y0, -hd), Vector3(hw, y0, hd), Vector3(-hw, y0, hd),
		Vector3(-hw, y0 + h, 0), Vector3(hw, y0 + h, 0)])
	cs.shape = sh
	cs.position.z = z0
	body.add_child(cs)

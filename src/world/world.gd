class_name World
extends TestArena
## Мир: деревня, река с мостом, плато с кладбищем и входом в склеп у подножия холма, лагерь гоблинов на востоке.
## Рельеф, трава, небо и деревья — от тренировочной арены (TestArena), высоты — WorldTerrain. Данные — data/world.json.
## В отличие от арены, мир не сбрасывает Game: флаги, ключи и магия переходят между миром и склепом.

const DATA := "res://data/world.json"

var data := {}
var wt: WorldTerrain
var _bake: TerrainBake


func build_level(spawn: String = "") -> Level:
	var t0 := Time.get_ticks_msec()
	name = "World"
	id = "world"
	data = Content.load_json(DATA)
	wt = WorldTerrain.new(data)
	_bake = TerrainBake.load_or_make(wt, data)
	terrain = wt
	init_combat()
	_rng.seed = 2026
	_build_environment()
	_build_ground()
	_build_bounds()
	_build_water()
	_build_grass()
	_build_trees()
	_build_bridge()
	_build_crypt_door()
	_build_props(data.get("props", []))
	_build_signs(data.get("signs", []))
	_build_hero_home(data.get("hero_home", {}))
	_build_far_road(data.get("far_road", {}))
	_build_lamps(data.get("lamps", []))
	_build_castle()
	_build_bell()
	_build_camp()
	_build_people()
	_sync_quest_items()
	Game.changed.connect(_sync_quest_items)
	var sp: Dictionary = data["spawns"].get(spawn, data["spawns"]["start"])
	var p := xz(sp["at"])
	add_player(p + Vector3.UP * 0.05, deg_to_rad(float(sp.get("yaw", 0))))
	if player != null and player.camera_rig != null:
		player.camera_rig.camera.far = 2600.0       # далёкие горы на горизонте
	grow_grass_now()
	Fx.prewarm(self)
	Audio.set_zone("outdoor")
	_music_zone = ""
	_music_tick(0.0)
	if not Game.has_flag("seen_world"):
		Game.set_flag("seen_world")
		hud.banner("Деревня у холма", 3.0)
		get_tree().create_timer(3.2, false).timeout.connect(func() -> void:
			if is_inside_tree():
				tip("start")
				tip("magic"))
	Trace.line("world build %d ms, grass chunks %d" % [Time.get_ticks_msec() - t0, _grass_chunks.size()])
	print("world build ms ", Time.get_ticks_msec() - t0)
	return self


## [x, z] → точка на земле.
func xz(a) -> Vector3:
	var x := float(a[0])
	var z := float(a[1])
	return Vector3(x, ground_y(x, z), z)


# ---------------------------------------------------------------- вода и мост

func _build_water() -> void:
	var mat := WaterLook.material("river")      # живая вода: data/render.json → water.river (SHADERS_AND_POLISH.md)
	if sky_cycle != null:
		sky_cycle.water_mat = mat
	var mi := MeshInstance3D.new()
	mi.name = "River"
	var plane := PlaneMesh.new()
	plane.size = Vector2(float(wt.size), wt.river_half * 2.0 + 12.0)
	plane.subdivide_width = 220                    # волны — по вершинам
	plane.subdivide_depth = 8
	mi.mesh = plane
	mi.position = Vector3(0.0, wt.water_y, wt.river_z)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	for lk in wt.lakes:
		var lm := MeshInstance3D.new()
		lm.name = "Озеро"
		var lp := PlaneMesh.new()
		var side: float = float(lk["r"]) * 2.0 + 14.0
		lp.size = Vector2(side, side)
		lp.subdivide_width = int(side / 2.0)
		lp.subdivide_depth = int(side / 2.0)
		lm.mesh = lp
		lm.position = Vector3((lk["c"] as Vector2).x, wt.water_y, (lk["c"] as Vector2).y)
		lm.material_override = mat
		lm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(lm)


## Поверхность воды над точкой (для плавания героя), −INF — суша.
func water_at(x: float, z: float) -> float:
	return wt.water_at(x, z)


## Деревянный мост через реку: настил с пологими сходами и перила. Реку можно и перейти вброд — она мелкая.
func _build_bridge() -> void:
	var b: Dictionary = data.get("bridge", {})
	var x := float(b.get("x", 0.0))
	var w := float(b.get("width", 3.4))
	var top := float(b.get("deck_y", 0.25))
	var zc := wt.river_center(x)
	var half := wt.river_half + 2.0
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.46, 0.32, 0.2)
	wood.albedo_texture = _noise_tex(0.2, 128, false)
	wood.uv1_triplanar = true
	wood.roughness = 0.9
	var body := StaticBody3D.new()
	body.name = "Мост"
	body.collision_layer = Player.LAYER_WORLD
	body.collision_mask = 0
	add_child(body)
	# своя модель моста капитана (art/custom, как мосты Дальних земель): вид — она, изогнутая по настилу и сходам;
	# столкновения — прежние ящики. Нет модели — прежний вид из досок.
	var model_id := str(b.get("model", ModelFit.cfg().get("bridges", {}).get("timber", "")))
	var model := model_id != "" and ModelOverrides.has(model_id)
	var ramp_len := 3.2
	var grounds := {}
	_slab(body, Vector3(x, top - 0.15, zc), Vector3(w, 0.3, half * 2.0), 0.0, wood, true, not model)
	for s in [-1.0, 1.0]:
		var end_z: float = zc + s * half
		var ground: float = ground_y(x, end_z + s * ramp_len)
		grounds[s] = ground
		var ang: float = atan2(top - ground, ramp_len)
		_slab(body, Vector3(x, (top + ground) * 0.5 - 0.15, end_z + s * ramp_len * 0.5), Vector3(w, 0.3, ramp_len / cos(ang) + 0.1), s * ang, wood, true, not model)
	for side in [-1.0, 1.0]:
		if not model:
			_slab(body, Vector3(x + side * (w * 0.5 - 0.08), top + 0.45, zc), Vector3(0.12, 0.12, half * 2.0), 0.0, wood, false)
		for i in 6:
			var pz: float = zc - half + i * (half * 2.0 / 5.0)
			_slab(body, Vector3(x + side * (w * 0.5 - 0.08), top + 0.2, pz), Vector3(0.16, 0.6, 0.16), 0.0, wood, true, not model)
	if model:
		# верх настила по длине: сход — от земли к настилу, настил ровный, сход — к земле (отсчёты равномерны)
		var span := half * 2.0
		var s0 := -ramp_len / span
		var s1 := 1.0 + ramp_len / span
		var n := maxi(12, int(ceil((s1 - s0) * span / 0.8)))
		var ss := PackedFloat32Array()
		var cs := PackedVector3Array()
		for k in n + 1:
			var sv := lerpf(s0, s1, float(k) / n)
			var y := top
			if sv < 0.0:
				y = lerpf(top, float(grounds[-1.0]), sv / s0)
			elif sv > 1.0:
				y = lerpf(top, float(grounds[1.0]), (sv - 1.0) / (s1 - 1.0))
			ss.append(sv)
			cs.append(Vector3(0.0, y - top, sv * span - half))
		var mi := BridgeKit._bent_model(model_id, "timber", cs, ss, Vector3(-1.0, 0.0, 0.0), w, span)
		mi.position = Vector3(x, top, zc)
		body.add_child(mi)


func _slab(body: StaticBody3D, pos: Vector3, size: Vector3, pitch: float, mat: Material, solid: bool = true, show: bool = true) -> void:
	if show:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.material_override = mat
		mi.position = pos
		mi.rotation.x = pitch
		body.add_child(mi)
	if solid:
		var c := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		c.shape = bs
		c.position = pos
		c.rotation.x = pitch
		body.add_child(c)


# ---------------------------------------------------------------- вход в склеп

## Каменный вход у подножия холма: стена с дверью, колонны, факелы, красные знамёна. E у двери — в склеп.
func _build_crypt_door() -> void:
	var cd: Dictionary = data["crypt_door"]
	var at: Array = cd["at"]
	var base := Vector3(float(at[0]), float(cd.get("y", 3.0)), float(at[1]))
	var holder := StaticBody3D.new()
	holder.name = "Вход-в-склеп"
	holder.collision_layer = Player.LAYER_WORLD
	holder.collision_mask = 0
	holder.position = base
	add_child(holder)
	var door := Prop.model("wall_doorway.glb", 1.0)
	holder.add_child(door)
	for side in [-1.0, 1.0]:
		var c := Prop.box_shape(Vector3(1.0, 4.0, 1.0))
		c.position.x = side * 1.5
		holder.add_child(c)
		for k in [1, 2]:
			var w := Prop.model("wall.gltf.glb" if k == 1 else "wall_cracked.gltf.glb", 1.0)
			w.position = Vector3(side * 4.0 * k, 0.0, 0.4 * (k - 1))
			holder.add_child(w)
			var wc := Prop.box_shape(Vector3(4.0, 4.0, 1.0))
			wc.position = Vector3(side * 4.0 * k, 2.0, 0.4 * (k - 1))
			holder.add_child(wc)
		var pil := Prop.model("pillar_decorated.gltf.glb", 1.0)
		pil.position = Vector3(side * 2.2, 0.0, 0.9)
		holder.add_child(pil)
		var pc := Prop.box_shape(Vector3(1.2, 4.0, 1.2))
		pc.position = Vector3(side * 2.2, 2.0, 0.9)
		holder.add_child(pc)
		var ban := Prop.model("banner_patternA_red.gltf.glb", 1.0)
		ban.position = Vector3(side * 4.0, 0.2, 0.55)
		holder.add_child(ban)
		var tm := Prop.model("torch_mounted.gltf.glb", 1.2)
		tm.position = Vector3(side * 6.0, 2.0, 0.55)
		holder.add_child(tm)
		lamp(base + Vector3(side * 6.0, 2.7, 1.4), Color(1.0, 0.62, 0.3), 2.0, 9.0)
		var fl := Fx.fire_trail()
		fl.amount = 10
		fl.position = Vector3(side * 6.0, 2.62, 0.95)
		holder.add_child(fl)
	var top := Prop.box_shape(Vector3(2.0, 1.2, 1.0), 3.4)
	holder.add_child(top)
	# проём двери: дальше хода нет (войти — E у двери); за аркой — темнота, а не склон холма
	var shut := Prop.box_shape(Vector3(2.2, 3.6, 1.0))
	shut.position.z = -0.1
	holder.add_child(shut)
	var dark := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(2.4, 3.6, 0.3)
	dark.mesh = dm
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.015, 0.012, 0.01)
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.material_override = dmat
	dark.position = Vector3(0.0, 1.8, -0.45)
	dark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(dark)
	var x := LevelExit.new()
	add_child(x)
	x.setup("Вход-склеп", "crypt", "door", false, "Войти в склеп")
	x.position = base + Vector3(0.0, 0.0, 0.9)


# ---------------------------------------------------------------- дома, кладбище, лес (наборы KayKit, CC0)

const KAYKIT := "res://assets/kaykit/"


## Предметы из списка: {model: "hex/…gltf", at: [x, z], yaw, scale, solid}. solid — коробка по габаритам на слое «мир».
func _build_props(list: Array) -> void:
	var holder := Node3D.new()
	holder.name = "Props"
	add_child(holder)
	for d in list:
		_prop(holder, d)


func _prop(holder: Node, d: Dictionary) -> Node3D:
	var path := KAYKIT + str(d["model"])
	if not ResourceLoader.exists(path):
		push_error("Нет модели: " + path)
		return null
	var m := (load(path) as PackedScene).instantiate() as Node3D
	m = _swap_model(m, str(d["model"]))             # своя модель капитана вместо KayKit (этап 9)
	var sc := float(d.get("scale", 1.0))
	m.scale = m.scale * sc
	var pos := xz(d["at"]) + Vector3.UP * float(d.get("dy", 0.0))     # dy — утопить в землю (поля) или приподнять
	var yaw := deg_to_rad(float(d.get("yaw", 0)))
	if not bool(d.get("solid", true)):
		m.position = pos
		m.rotation.y = yaw
		holder.add_child(m)
		return m
	var b := StaticBody3D.new()
	b.collision_layer = Player.LAYER_WORLD
	b.collision_mask = 0
	b.position = pos
	b.rotation.y = yaw
	b.add_child(m)
	var box := _bounds(m)
	var c := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(box.size.x * 0.85, box.size.y, box.size.z * 0.85) * sc
	c.shape = bs
	c.position = (box.position + box.size * 0.5) * sc
	b.add_child(c)
	holder.add_child(b)
	return b


## Своя модель вместо KayKit (data/living_world.json → models.village.swap): вписана в габарит прежней равномерным
## масштабом, низ и середина следа — как у прежней. Внутри узла-обёртки: снаружи масштаб и коробка считаются как раньше.
func _swap_model(m: Node3D, model: String) -> Node3D:
	var vc: Dictionary = ModelOverrides.cfg().get("models", {}).get("village", {})
	var id := str(vc.get("swap", {}).get(model, ""))
	if id == "" or not ModelOverrides.has(id):
		return m
	var old := _bounds(m)
	var box := ModelFit.aabb(id)
	if old.size.y <= 0.0 or box.size.y <= 0.0:
		return m
	var k := minf(old.size.y / box.size.y, minf(old.size.x / maxf(box.size.x, 0.01), old.size.z / maxf(box.size.z, 0.01)))
	var inst := ModelOverrides.instance(id)
	inst.scale = inst.scale * k
	var oc := old.get_center()
	var bc := box.get_center()
	inst.position = Vector3(oc.x - bc.x * k, old.position.y - box.position.y * k, oc.z - bc.z * k)
	var wrap := Node3D.new()
	wrap.name = m.name
	wrap.add_child(inst)
	m.free()
	if id in vc.get("small", []):
		BuildingKit.no_shadow(inst)
		BuildingKit.set_vis(inst, float(ModelFit.cfg().get("vis_prop", 120.0)))
	return wrap


static func _bounds(n: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var xf := Transform3D.IDENTITY
		var p: Node = m
		while p != null and p != n:
			if p is Node3D:
				xf = (p as Node3D).transform * xf
			p = p.get_parent()
		var b := xf * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


# ---------------------------------------------------------------- вывески и замок

## Вывески у входов (ратуша, гильдия): столб, доска, надпись с двух сторон. {text, at: [x, z], yaw}.
func _build_signs(list: Array) -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.45, 0.31, 0.19)
	wood.roughness = 0.9
	for d in list:
		var body := StaticBody3D.new()
		body.name = "Вывеска-" + str(d["text"])
		body.collision_layer = Player.LAYER_WORLD
		body.collision_mask = 0
		body.position = xz(d["at"])
		body.rotation.y = deg_to_rad(float(d.get("yaw", 0)))
		add_child(body)
		var sid := str(ModelOverrides.cfg().get("models", {}).get("village", {}).get("signpost", ""))
		if sid != "" and ModelOverrides.has(sid):     # своя модель вывески (этап 9) — как в Дальних землях
			OverworldLab._model_sign_static(body, sid, str(d["text"]))
			continue
		for sx in [-1.25, 1.25]:                  # два столба по краям — надпись не закрывают
			_slab_y(body, Vector3(sx, 1.4, 0), Vector3(0.14, 2.8, 0.14), wood, true)
		_slab_y(body, Vector3(0, 2.35, 0), Vector3(2.9, 0.8, 0.1), wood, false)
		for side in [1.0, -1.0]:
			var lb := Label3D.new()
			lb.text = str(d["text"])
			lb.font_size = 64
			lb.pixel_size = 0.0062
			lb.outline_size = 10
			lb.modulate = Color(1.0, 0.93, 0.75)
			lb.outline_modulate = Color(0.12, 0.07, 0.03)
			lb.double_sided = false              # иначе надпись с обратной стороны просвечивает зеркально
			lb.position = Vector3(0, 2.35, side * 0.12)           # перед столбами, не в них
			lb.rotation.y = 0.0 if side > 0.0 else PI
			body.add_child(lb)


## Дверь в дом героя (Home): E — войти.
func _build_hero_home(h: Dictionary) -> void:
	if h.is_empty():
		return
	var x := LevelExit.new()
	add_child(x)
	x.setup("Дверь-домой", "home", "door", false, "Войти в свой дом")
	x.position = xz(h["door"])


## Дорога в Дальние земли (новый верхний мир): за лагерем у вывески, E — переход (data/world.json → far_road).
func _build_far_road(r: Dictionary) -> void:
	if r.is_empty():
		return
	var x := LevelExit.new()
	add_child(x)
	x.setup("Дорога-в-Дальние-земли", str(r.get("to", "overworld")), str(r.get("spawn", "village")), false,
		str(r.get("prompt", "Отправиться в Дальние земли")))
	x.reach = 3.2
	x.position = xz(r["at"])


## Фонари на улицах города: столб, перекладина, фонарь со светом; зажигаются в сумерках (SkyCycle). [[x, z], …]
func _build_lamps(list: Array) -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.3, 0.21, 0.13)
	wood.roughness = 0.9
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.18, 0.18, 0.2)
	iron.metallic = 0.6
	iron.roughness = 0.5
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.8, 0.45)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.66, 0.3)
	glow.emission_energy_multiplier = 0.2
	for at in list:
		var body := StaticBody3D.new()
		body.name = "Фонарь"
		body.collision_layer = Player.LAYER_WORLD
		body.collision_mask = 0
		body.position = xz(at)
		add_child(body)
		_slab_y(body, Vector3(0, 1.5, 0), Vector3(0.16, 3.0, 0.16), wood, true)
		_slab_y(body, Vector3(0.35, 2.95, 0), Vector3(0.8, 0.1, 0.1), wood, false)
		_slab_y(body, Vector3(0.62, 2.62, 0), Vector3(0.3, 0.42, 0.3), iron, false)
		_slab_y(body, Vector3(0.62, 2.62, 0), Vector3(0.22, 0.3, 0.22), glow, false)
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.7, 0.4)
		l.light_energy = 0.0
		l.omni_range = 10.0
		l.omni_attenuation = 1.4
		l.position = Vector3(0.62, 2.45, 0)
		l.light_bake_mode = Light3D.BAKE_DISABLED
		body.add_child(l)
		if sky_cycle != null:
			sky_cycle.lamps.append([l, glow])


var castle_gate: Gate


## Замок на холме: стена по кругу (KayKit), в ней ворота-решётка. Открываются только по заданию
## (флаг castle_open; сигнал разговора open_castle). Данные — data/world.json → castle.
func _build_castle() -> void:
	var c: Dictionary = data.get("castle", {})
	if c.is_empty():
		return
	var ctr := Vector2(float(c["c"][0]), float(c["c"][1]))
	var r := float(c["r"])
	var n := int(c.get("seg", 18))
	var gate_a := deg_to_rad(float(c.get("gate_angle", 180)))
	var step := TAU / n
	var seg_len := 2.0 * r * sin(step * 0.5)
	var sc := seg_len / 2.0                      # wall_straight — 2 м в длину
	var body := StaticBody3D.new()
	body.name = "Стена-замка"
	body.collision_layer = Player.LAYER_WORLD
	body.collision_mask = 0
	add_child(body)
	for k in n:
		var a := gate_a + step * k
		var mid := ctr + Vector2(cos(a), sin(a)) * r * cos(step * 0.5)
		var tg := Vector2(-sin(a), cos(a))
		var yaw := atan2(-tg.y, tg.x)
		var base := xz([mid.x, mid.y])
		if k == 0:
			# ворота: по бокам — башенки-столбы, посередине решётка
			for sd in [-1.0, 1.0]:
				var post := (load(KAYKIT + "hex/wall_straight.gltf") as PackedScene).instantiate() as Node3D
				post.scale = Vector3(sc * 0.32, sc * 1.25, sc * 1.1)
				var off: Vector3 = Vector3(tg.x, 0, tg.y) * float(sd) * seg_len * 0.34
				post.position = base + off
				post.rotation.y = yaw
				body.add_child(post)
				var pc := CollisionShape3D.new()
				var pb := BoxShape3D.new()
				pb.size = Vector3(seg_len * 0.32, 8.0, 3.0)
				pc.shape = pb
				pc.position = base + off + Vector3.UP * 4.0
				pc.rotation.y = yaw
				body.add_child(pc)
			castle_gate = Gate.new()
			castle_gate.setup("Ворота-замка", seg_len * 0.36 / 4.0)
			castle_gate.position = base
			castle_gate.rotation.y = yaw
			add_child(castle_gate)
			if Game.has_flag("castle_open"):
				castle_gate.open_now()
			continue
		var w := (load(KAYKIT + "hex/wall_straight.gltf") as PackedScene).instantiate() as Node3D
		w.scale = Vector3.ONE * sc
		w.position = base + Vector3.DOWN * 0.3
		w.rotation.y = yaw
		body.add_child(w)
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(seg_len + 0.4, 1.1 * sc + 1.0, 0.8 * sc)
		col.shape = bs
		col.position = base + Vector3.UP * (0.55 * sc + 0.2)
		col.rotation.y = yaw
		body.add_child(col)


func open_castle() -> void:
	Game.set_flag("castle_open")
	if castle_gate != null:
		castle_gate.open()
	hud.banner("Ворота замка открыты", 3.0)


# ---------------------------------------------------------------- колокол на площади

var bell: Node3D


## Деревянная звонница с колоколом. Пока голос украден — колокол тёмный; ring() — качается и звенит.
func _build_bell() -> void:
	var d: Dictionary = data.get("bell", {})
	if d.is_empty():
		return
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.42, 0.29, 0.18)
	wood.roughness = 0.9
	var body := StaticBody3D.new()
	body.name = "Звонница"
	body.collision_layer = Player.LAYER_WORLD
	body.collision_mask = 0
	body.position = xz(d["at"])
	body.rotation.y = deg_to_rad(float(d.get("yaw", 0)))
	add_child(body)
	_slab_y(body, Vector3(-1.3, 2.0, 0), Vector3(0.3, 4.0, 0.3), wood, true)
	_slab_y(body, Vector3(1.3, 2.0, 0), Vector3(0.3, 4.0, 0.3), wood, true)
	_slab_y(body, Vector3(0, 4.1, 0), Vector3(3.2, 0.3, 0.35), wood, false)
	_slab_y(body, Vector3(0, 4.45, 0), Vector3(3.6, 0.15, 1.1), wood, false)
	bell = Node3D.new()
	bell.position = Vector3(0, 3.95, 0)
	body.add_child(bell)
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.72, 0.55, 0.25) if Game.has_flag("bell_rings") else Color(0.32, 0.3, 0.28)
	metal.metallic = 0.85
	metal.roughness = 0.6       # матовее: иначе солнце на колоколе вспыхивает белым шаром
	var cup := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.28
	cm.bottom_radius = 0.62
	cm.height = 0.95
	cup.mesh = cm
	cup.material_override = metal
	cup.position.y = -0.6
	bell.add_child(cup)
	var top := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.3
	sm.height = 0.5
	top.mesh = sm
	top.material_override = metal
	top.position.y = -0.15
	bell.add_child(top)


func _slab_y(body: StaticBody3D, pos: Vector3, size: Vector3, mat: Material, solid: bool) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	body.add_child(mi)
	if solid:
		var c := Prop.box_shape(size, pos.y)
		c.position.x = pos.x
		c.position.z = pos.z
		body.add_child(c)


func ring_bell() -> void:
	if bell == null:
		return
	var cup := bell.get_child(0) as MeshInstance3D
	(cup.material_override as StandardMaterial3D).albedo_color = Color(0.72, 0.55, 0.25)
	(bell.get_child(1) as MeshInstance3D).material_override = cup.material_override
	var tw := create_tween()
	for i in 4:
		var a := 0.45 * (1.0 - i * 0.2)
		tw.tween_property(bell, "rotation:z", a, 0.35).set_trans(Tween.TRANS_SINE)
		tw.tween_property(bell, "rotation:z", -a, 0.35).set_trans(Tween.TRANS_SINE)
	tw.tween_property(bell, "rotation:z", 0.0, 0.3)


# ---------------------------------------------------------------- лагерь гоблинов

var _camp_names: Array = []


func _build_camp() -> void:
	var c: Dictionary = data.get("camp", {})
	if c.is_empty():
		return
	var holder := Node3D.new()
	holder.name = "Camp"
	add_child(holder)
	for d in c.get("props", []):
		_prop(holder, d)
	var fire := xz(c["fire"])
	var logs := StandardMaterial3D.new()
	logs.albedo_color = Color(0.3, 0.2, 0.12)
	var fid := str(ModelOverrides.cfg().get("models", {}).get("village", {}).get("campfire", ""))
	if fid != "" and ModelOverrides.has(fid):        # свой костёр (этап 9): камни и брёвна — модель, огонь и свет — свои
		var cf := ModelOverrides.instance(fid)
		cf.position = fire
		holder.add_child(cf)
		BuildingKit.no_shadow(cf)
	for i in (0 if fid != "" and ModelOverrides.has(fid) else 4):
		var lg := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.1
		cyl.bottom_radius = 0.12
		cyl.height = 1.2
		lg.mesh = cyl
		lg.material_override = logs
		lg.position = fire + Vector3(0, 0.12, 0)
		lg.rotation = Vector3(PI * 0.5, TAU * i / 4.0, 0)
		holder.add_child(lg)
	var fl := Fx.fire_trail()
	fl.amount = 24
	fl.position = fire + Vector3.UP * 0.3
	holder.add_child(fl)
	lamp(fire + Vector3.UP * 1.2, Color(1.0, 0.6, 0.3), 2.5, 10.0)
	var rect := Rect2(fire.x - 12.0, fire.z - 12.0, 24.0, 24.0)
	for e in c.get("enemies", []):
		var nm := str(e["name"])
		if Game.has_flag("dead_" + nm):
			continue
		var en := spawn_enemy(str(e["kind"]), nm, xz(e["at"]) + Vector3.UP * 0.1, deg_to_rad(float(e.get("yaw", 180))))
		en.leash = rect
		_camp_names.append(nm)
	var ch: Dictionary = c.get("chest", {})
	if not ch.is_empty():
		var chest := Chest.new()
		add_child(chest)
		chest.setup(str(ch["item"]), str(ch.get("id", "лагерь")))
		chest.position = xz(ch["at"])
		chest.rotation.y = deg_to_rad(float(ch.get("yaw", 0)))


func _on_enemy_died(e: Enemy) -> void:
	Game.set_flag("dead_" + str(e.name))
	if str(e.name) in _camp_names and _camp_names.all(func(n): return Game.has_flag("dead_" + str(n))) and not Game.has_flag("camp_clear"):
		Game.set_flag("camp_clear")
		hud.banner("Лагерь разбит!", 3.0)
		Audio.play("win", -4.0)


# ---------------------------------------------------------------- жители, травы, разговоры

func _build_people() -> void:
	for d in data.get("npcs", []):
		if d.has("companion") and Game.has_flag("with_" + str(d["companion"])):
			continue                       # идёт с героем
		var n := Npc.new()
		n.setup(d)
		add_child(n)
		n.place(xz(d["at"]), deg_to_rad(float(d.get("yaw", 0))))
		for pt in d.get("path", []):
			n.path.append(xz(pt))
		for st in d.get("routine", []):
			var r: Dictionary = (st as Dictionary).duplicate()
			r["at"] = xz(st["at"])
			n.routine.append(r)
		if d.has("home"):
			n.home = xz(d["home"])
	for h in data.get("herbs", []):
		if Game.has_flag("herb_" + str(h["name"])):
			continue
		var hb := Herb.new()
		add_child(hb)
		hb.setup(str(h["name"]))
		hb.position = xz(h["at"])


var _qitems := {}     # вещь → узел


## Вещи для заданий жителей (quest_items): лежат, пока задание на нужном этапе и вещь не взята.
func _sync_quest_items() -> void:
	if not is_inside_tree() and not _qitems.is_empty():
		return
	for d in data.get("quest_items", []):
		var it := str(d["item"])
		var want := QuestItem.wanted(d)
		var has: bool = _qitems.has(it) and is_instance_valid(_qitems[it])
		if want and not has:
			var q := QuestItem.new()
			add_child(q)
			q.setup(d)
			q.position = xz(d["at"])
			q.rotation.y = deg_to_rad(float(d.get("yaw", 0)))
			_qitems[it] = q
		elif not want and has:
			(_qitems[it] as Node).queue_free()
			_qitems.erase(it)


func _exit_tree() -> void:
	if Game.changed.is_connected(_sync_quest_items):
		Game.changed.disconnect(_sync_quest_items)


## [signal arg="…"] из разговоров.
func on_dialogue_signal(arg: String) -> void:
	match arg:
		"ring_bell":
			Game.set_flag("bell_rings")
			ring_bell()
			Audio.play("legend", -2.0, 0.55)
			Fx.shake(0.25)
			hud.banner("Колокол снова звонит!", 4.0)
		"buy_potion", "buy_potion3":
			var n := 3 if arg == "buy_potion3" else 1
			var price := 22 if n == 3 else 8
			if Game.use_item("coin", price):
				Game.add_item("potion", n)
				Audio.play("win", -8.0, 1.3)
				Game.toast.emit("Зелье ×%d — пить на Q" % n)
		"bounty_pay":
			Game.add_item("coin", 30)
			Audio.play("win", -4.0)
			Game.toast.emit("+30 монет")
		"open_castle":
			open_castle()
		"buy_bread", "buy_pie":
			var food := "bread" if arg == "buy_bread" else "pie"
			if Game.use_item("coin", 3 if food == "bread" else 7):
				Game.add_item(food)
				Audio.play("win", -8.0, 1.3)
				Game.toast.emit(("Хлеб" if food == "bread" else "Пирог") + " — поесть дома за столом")
		_ when arg.begins_with("companion_join:"):
			var cid := arg.trim_prefix("companion_join:")
			if not Game.has_flag("with_" + cid):
				Game.set_flag("with_" + cid)
				var npc_name := str(Companion.data().get(cid, {}).get("npc", ""))
				var npc := get_node_or_null(NodePath(npc_name)) if npc_name != "" else null
				var at: Vector3 = (npc as Node3D).global_position if npc != null else player.global_position
				if npc != null:
					npc.name = "_ушёл_" + cid            # имя освободить сразу: спутник займёт его (queue_free — в конце кадра)
					npc.queue_free()
				var c := Companion.spawn_one(self, cid, "join")
				c.global_position = at + Vector3.UP * 0.2
				c.reset_physics_interpolation()
		_ when arg.begins_with("companion_leave:"):
			var cid := arg.trim_prefix("companion_leave:")
			Game.set_flag("with_" + cid, false)
			for c in get_tree().get_nodes_in_group("companion"):
				if (c as Companion).id == cid:
					Fx.dust_ring(self, (c as Node3D).global_position, 0.9)
					c.queue_free()
		"baron_reward":
			Game.add_item("coin", 50)
			Game.set_flag("knight_free")        # рыцарь Ратибор может идти с героем (спутник)
			Audio.play("win", -4.0)
			Game.toast.emit("+50 монет")
		_ when arg.begins_with("contract_pay:"):
			Contracts.pay(arg.trim_prefix("contract_pay:"))
		_ when arg.begins_with("trade:"):
			Contracts.trade(arg.trim_prefix("trade:"), player)
		"heal":
			player.heal(99)
			Fx.heal_burst(self, player.global_position + Vector3.UP * 0.9)
			Audio.play("win", -6.0, 1.2)
		_:
			push_warning("разговор: неизвестный сигнал " + arg)


# ---------------------------------------------------------------- музыка по месту

var _music_zone := ""
var _music_t := 0.0


## В деревне и на торговой площади — спокойная «The Old Tower Inn», в полях, в лесу и у кладбища — «Exploration»
## (обе — RandomMind, CC0). Граница с запасом, чтобы на краю музыка не прыгала туда-сюда.
func _music_tick(dt: float) -> void:
	_music_t -= dt
	if player == null or _music_t > 0.0:
		return
	_music_t = 0.5
	var p := player.global_position
	var margin := 6.0 if _music_zone == "village" else 0.0
	var tb: Array = data.get("town_box", [-30, -28, 30, 80])       # город на возвышенности: x0, z0, x1, z1
	var in_town := p.x > float(tb[0]) - margin and p.x < float(tb[2]) + margin and p.z > float(tb[1]) - margin \
			and p.z < float(tb[3]) + margin
	var zone := "village" if in_town else "explore"
	if zone != _music_zone:
		_music_zone = zone
		Audio.music(zone)


# ---------------------------------------------------------------- деревья

func _tree_count() -> int:
	return int(120.0 * pow(wt.edge / 82.0, 2.0))       # лес гуще не стал — больше места


func _tree_spot() -> Vector2:
	var r := wt.edge - 4.0
	return Vector2(_rng.randf_range(-r, r), _rng.randf_range(-r, r))


## Лес вокруг: не в воде, не на дороге, не на крутом, не на площадках и не в городе на возвышенности.
func _tree_ok(x: float, z: float) -> bool:
	if terrain.height(x, z) < wt.water_y + 0.7 or terrain.normal(x, z).y < 0.82 or wt.road_distance(x, z) < 4.5:
		return false
	if WorldTerrain.edge_metric(x, z) > wt.edge - 3.0:
		return false
	return not wt.on_flat_site(x, z)


## Лес пачками: одна MultiMesh на модель (сотни деревьев — несколько вызовов отрисовки), столкновения — стволы-цилиндры.
func _build_trees() -> void:
	var kinds: Array = data.get("trees", {}).get("models", ["hex/tree_single_A.gltf", "hex/tree_single_B.gltf"])
	var per_kind: Array = []
	for k in kinds:
		per_kind.append([])
	var body := StaticBody3D.new()
	body.name = "Trees"
	body.collision_layer = Player.LAYER_WORLD
	body.collision_mask = 0
	add_child(body)
	var trunk := CylinderShape3D.new()
	trunk.radius = 0.35
	trunk.height = 3.0
	var placed := 0
	var tries := 0
	var want := _tree_count()
	while placed < want and tries < want * 14:
		tries += 1
		var spot := _tree_spot()
		if not _tree_ok(spot.x, spot.y):
			continue
		var pos := Vector3(spot.x, terrain.height(spot.x, spot.y) - 0.15, spot.y)
		var ki := _rng.randi() % kinds.size()
		var s := _rng.randf_range(4.6, 6.4)
		var xf := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s), pos)
		per_kind[ki].append(xf)
		var c := CollisionShape3D.new()
		c.shape = trunk
		c.position = pos + Vector3.UP * 1.65
		body.add_child(c)
		placed += 1
	var tswap: Dictionary = ModelOverrides.cfg().get("models", {}).get("village", {}).get("trees", {})
	for ki in kinds.size():
		var scene := load(KAYKIT + str(kinds[ki])) as PackedScene
		var root := scene.instantiate() as Node3D
		var tid := str(tswap.get(str(kinds[ki]), ""))
		var tmesh: Mesh = ModelFit.mesh(tid) if tid != "" else null
		if tmesh != null:                            # своё дерево капитана (этап 9): высота — как у прежнего
			var k := _bounds(root).size.y / maxf(tmesh.get_aabb().size.y, 0.1)
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = tmesh
			mm.instance_count = per_kind[ki].size()
			for i in per_kind[ki].size():
				mm.set_instance_transform(i, (per_kind[ki][i] as Transform3D) * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * k), Vector3.ZERO))
			var tmi := MultiMeshInstance3D.new()
			tmi.multimesh = mm
			body.add_child(tmi)
			root.free()
			continue
		for mi in root.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			var local := Transform3D.IDENTITY
			var p: Node = m
			while p != null and p != root:
				if p is Node3D:
					local = (p as Node3D).transform * local
				p = p.get_parent()
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = m.mesh
			mm.instance_count = per_kind[ki].size()
			for i in per_kind[ki].size():
				mm.set_instance_transform(i, per_kind[ki][i] * local)
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			# качаются от ветра (art/shaders/tree_sway.gdshader): та же текстура KayKit, вершины сдвигаются у макушки
			var src := m.get_active_material(0) as BaseMaterial3D
			if src != null and src.albedo_texture != null:
				var sway := ShaderMaterial.new()
				sway.shader = load("res://art/shaders/tree_sway.gdshader")
				sway.set_shader_parameter("albedo_tex", src.albedo_texture)
				mmi.material_override = sway
				if sky_cycle != null:
					sky_cycle.tree_mats.append(sway)
			elif m.material_override != null:
				mmi.material_override = m.material_override
			body.add_child(mmi)
		root.free()


# ---------------------------------------------------------------- вид: земля, небо, трава, деревья

const PH := "res://assets/polyhaven/"


func _tex(id: String, kind: String) -> Texture2D:
	return load("%s%s/%s_%s_1k.jpg" % [PH, id, id, kind]) as Texture2D


## Земля: PBR-текстуры Poly Haven (CC0) по маскам — трава, тропа, площадь, камень на склонах.
## Сетка — куски из TerrainBake (вне кадра не рисуются), столкновения — таблица высот.
func _build_ground() -> void:
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.collision_layer = Player.LAYER_WORLD
	body.collision_mask = 0
	var mat := ShaderMaterial.new()
	mat.shader = load("res://art/shaders/terrain_pbr.gdshader")
	var g: Dictionary = data.get("ground", {})
	for slot in [["grass", str(g.get("grass", "leafy_grass"))], ["path", str(g.get("path", "forest_ground_04"))],
			["rock", str(g.get("rock", "mossy_rock"))], ["cobble", str(g.get("cobble", "cobblestone_floor_04"))]]:
		mat.set_shader_parameter(slot[0] + "_alb", _tex(slot[1], "diff"))
		mat.set_shader_parameter(slot[0] + "_nrm", _tex(slot[1], "nor_gl"))
		mat.set_shader_parameter(slot[0] + "_arm", _tex(slot[1], "arm"))
	mat.set_shader_parameter("macro", _noise_tex(0.05, 256, false))
	for k in ["grass_size", "path_size", "rock_size", "cobble_size", "tint_amount", "recolor"]:
		if g.has(k):
			mat.set_shader_parameter(k, float(g[k]))
	if g.has("grass_tint"):
		mat.set_shader_parameter("grass_tint", Color(str(g["grass_tint"])))
	if sky_cycle != null:
		sky_cycle.ground_mat = mat
	for ch in _bake.chunks:
		var mi := MeshInstance3D.new()
		mi.mesh = ch
		mi.material_override = mat
		body.add_child(mi)
	var col := CollisionShape3D.new()
	col.shape = wt.build_shape()
	body.add_child(col)
	add_child(body)
	add_child(FarMountains.new().build())


## Невидимые стены за отвесными скалами края — гарантия, что за край карты не выйти никак.
func _build_bounds() -> void:
	var body := StaticBody3D.new()
	body.name = "Bounds"
	body.collision_layer = Player.LAYER_WORLD
	body.collision_mask = 0
	var r := wt.edge + 16.0
	for s in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var c := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = Vector3(4.0, 600.0, r * 2.0 + 8.0) if s.x != 0.0 else Vector3(r * 2.0 + 8.0, 600.0, 4.0)
		c.shape = b
		c.position = s * (r + 2.0) + Vector3.UP * 200.0
		body.add_child(c)
	add_child(body)


## Небо: HDR-панорама Poly Haven (CC0) — облака, свет и отражения от неё; солнце — по её солнцу.
var sky_cycle: SkyCycle


## Небо и свет: день, ночь и погода — SkyCycle (своё небо с облаками вместо фотопанорамы: у той солнце стояло на месте).
func _build_environment() -> void:
	super._build_environment()
	var sk: Dictionary = data.get("sky", {})
	var fg: Dictionary = sk.get("fog", {})
	env.fog_aerial_perspective = float(fg.get("aerial", 0.25))
	env.fog_sky_affect = float(fg.get("sky_affect", 0.0))          # горизонт неба тоже в дымке — горы с ним сливаются
	env.fog_height = float(fg.get("height", 0.0))                  # низкий туман в низинах (у реки, в лесу)
	env.fog_height_density = float(fg.get("height_density", 0.0))
	# отражения экрана, насыщенность и цветокоррекция — шейдерный слой (data/render.json → places.village)
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	sky_cycle = SkyCycle.new()
	sky_cycle.name = "SkyCycle"
	add_child(sky_cycle)
	sky_cycle.setup(self, env, sun, sk)


## Трава растёт кусками вокруг героя (весь мир травой не засеять — слишком много), дальние куски убираются.
var _grass_holder: Node3D
var _grass_blade: Mesh
var _grass_mat: Material
var _grass_density := 22.0         # пучков на м² в гуще (травинки — grass.density, спрайты — grass.sprite_density)
var _grass_chunks := {}           # Vector2i → MultiMeshInstance3D (или null — пусто)
const GRASS_NEAR := 44.0         # дальше трава всё равно растаяла (grass.gdshader: fade 28–42 м)
const GRASS_BUDGET_US := 2500    # не больше ~2,5 мс травы за кадр (иначе рывки)
var _grass_all := false          # при загрузке — засеять всё сразу
const GRASS_FAR := 60.0
const GRASS_INSTANT := 30.0      # столько травы сажаем сразу при загрузке (дальше она всё равно тает — fade_start 28 м)


func _build_grass() -> void:
	var gc: Dictionary = data.get("grass", {})
	var m := ShaderMaterial.new()
	var spr := FoliageMeshes.sprite_path("grass") if bool(gc.get("sprites", true)) else ""
	if spr != "":
		# спрайт капитана (этап 9, FOLIAGE_AND_AMBIENCE.md §17): пучок-карточки вместо травинок, пучков реже
		var tex := load(spr) as Texture2D
		_grass_blade = FoliageMeshes.card_clump("grass", 0, float(tex.get_width()) / maxf(1.0, float(tex.get_height())), 1.0)
		m.shader = load("res://art/shaders/grass_card.gdshader")
		m.set_shader_parameter("sprite_tex", tex)
		m.set_shader_parameter("card_h", float(gc.get("sprite_h", 0.6)))
		_grass_density = float(gc.get("sprite_density", 5.0))
	else:
		_grass_blade = _blade_mesh()
		m.shader = load("res://art/shaders/grass.gdshader")
		_grass_density = float(gc.get("density", GRASS_DENSITY))
	if gc.has("base"):
		m.set_shader_parameter("base_color", Color(str(gc["base"])))
	if gc.has("tip"):
		m.set_shader_parameter("tip_color", Color(str(gc["tip"])))
	_grass_mat = m
	if sky_cycle != null:
		sky_cycle.grass_mat = m
	_grass_holder = Node3D.new()
	_grass_holder.name = "Grass"
	add_child(_grass_holder)


func _process(dt: float) -> void:
	super._process(dt)
	_music_tick(dt)
	if player == null or _grass_holder == null:
		return
	var hp := Vector2(player.global_position.x, player.global_position.z)
	var c := Vector2i(floori(hp.x / GRASS_CHUNK), floori(hp.y / GRASS_CHUNK))
	var r := ceili(GRASS_NEAR / GRASS_CHUNK)
	var built := 0
	var t_start := Time.get_ticks_usec()
	# ближние — сначала (по кольцам)
	for ring in r + 1:
		for dz in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dz)) != ring:
					continue
				var key := Vector2i(c.x + dx, c.y + dz)
				if _grass_chunks.has(key):
					continue
				var mid := (Vector2(key) + Vector2(0.5, 0.5)) * GRASS_CHUNK
				if mid.distance_to(hp) > GRASS_NEAR + GRASS_CHUNK * 0.7:
					continue
				if _grass_all and mid.distance_to(hp) > GRASS_INSTANT:
					continue               # при загрузке — только ближняя трава, дальняя дорастёт за пару секунд по кадрам
				var mmi := _grass_chunk(key.x * GRASS_CHUNK, key.y * GRASS_CHUNK, _grass_blade, _grass_mat, 0.0, _grass_density)
				_grass_chunks[key] = mmi
				if mmi != null:
					_grass_holder.add_child(mmi)
				built += 1
				if Time.get_ticks_usec() - t_start > GRASS_BUDGET_US and not _grass_all:
					return
	for key in _grass_chunks.keys():
		var mid := (Vector2(key) + Vector2(0.5, 0.5)) * GRASS_CHUNK
		if mid.distance_to(hp) > GRASS_FAR:
			var n = _grass_chunks[key]
			if n != null and is_instance_valid(n):
				(n as Node).queue_free()
			_grass_chunks.erase(key)


## Сразу засеять траву вокруг точки появления (не ждать кадров).
func grow_grass_now() -> void:
	_grass_all = true
	_process(0.0)
	_grass_all = false


## Деревья: стилизованные KayKit (как дома) вместо шаров-заглушек арены.
func _tree(pos: Vector3, _trunk_mat: Material, _leaf_mat: Material) -> Node3D:
	var kinds: Array = data.get("trees", {}).get("models", ["hex/tree_single_A.gltf", "hex/tree_single_B.gltf"])
	var t := StaticBody3D.new()
	t.collision_layer = Player.LAYER_WORLD
	t.position = pos
	var m := (load(KAYKIT + str(kinds[_rng.randi() % kinds.size()])) as PackedScene).instantiate() as Node3D
	var s := _rng.randf_range(4.6, 6.4)
	m.scale = Vector3.ONE * s
	m.rotation.y = _rng.randf() * TAU
	m.position.y = -0.15
	t.add_child(m)
	var col := CollisionShape3D.new()
	var cs := CylinderShape3D.new()
	cs.radius = 0.35
	cs.height = 3.0
	col.shape = cs
	col.position.y = 1.5
	t.add_child(col)
	return t


## Глобальный свет SDFGI на улице заливал тени светом неба — тени героя и жителей почти пропадали (отзыв 27.11:
## «чтобы тени на персонажей хорошо ложились»). На улице — отражённый свет экрана (SSIL), тени чёткие; и дешевле.
func wants_sdfgi() -> bool:
	return false


## Солнце деревни ведёт SkyCycle по часам — шейдерный слой не ставит ему угол.
func sun_is_static() -> bool:
	return false

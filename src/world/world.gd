class_name World
extends TestArena
## Мир: деревня, река с мостом, плато с кладбищем и входом в склеп у подножия холма, лагерь скелетов на востоке.
## Рельеф, трава, небо и деревья — от тренировочной арены (TestArena), высоты — WorldTerrain. Данные — data/world.json.
## В отличие от арены, мир не сбрасывает Game: флаги, ключи и магия переходят между миром и склепом.

const DATA := "res://data/world.json"

var data := {}
var wt: WorldTerrain


func build_level(spawn: String = "") -> Level:
	name = "World"
	id = "world"
	data = Content.load_json(DATA)
	wt = WorldTerrain.new(data)
	terrain = wt
	init_combat()
	_rng.seed = 2026
	_build_environment()
	_build_ground()
	_build_water()
	_build_grass()
	_build_trees()
	_build_bridge()
	_build_crypt_door()
	_build_props(data.get("props", []))
	_build_bell()
	_build_camp()
	_build_people()
	var sp: Dictionary = data["spawns"].get(spawn, data["spawns"]["start"])
	var p := xz(sp["at"])
	add_player(p + Vector3.UP * 0.05, deg_to_rad(float(sp.get("yaw", 0))))
	Fx.prewarm(self)
	Audio.set_zone("outdoor")
	Audio.music("calm")
	if not Game.has_flag("seen_world"):
		Game.set_flag("seen_world")
		hud.banner("Деревня у холма", 3.0)
	return self


## [x, z] → точка на земле.
func xz(a) -> Vector3:
	var x := float(a[0])
	var z := float(a[1])
	return Vector3(x, ground_y(x, z), z)


# ---------------------------------------------------------------- вода и мост

func _build_water() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "River"
	var plane := PlaneMesh.new()
	plane.size = Vector2(200.0, wt.river_half * 2.0 + 12.0)
	mi.mesh = plane
	mi.position = Vector3(0.0, wt.water_y, wt.river_z)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://art/shaders/water.gdshader")
	mat.set_shader_parameter("ripple_a", _noise_tex(0.05, 256, true))
	mat.set_shader_parameter("ripple_b", _noise_tex(0.09, 256, true))
	mat.set_shader_parameter("rough", float(data.get("terrain", {}).get("water_rough", 0.3)))
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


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
	_slab(body, Vector3(x, top - 0.15, zc), Vector3(w, 0.3, half * 2.0), 0.0, wood)
	for s in [-1.0, 1.0]:
		var ramp_len := 3.2
		var end_z: float = zc + s * half
		var ground: float = ground_y(x, end_z + s * ramp_len)
		var ang: float = atan2(top - ground, ramp_len)
		_slab(body, Vector3(x, (top + ground) * 0.5 - 0.15, end_z + s * ramp_len * 0.5), Vector3(w, 0.3, ramp_len / cos(ang) + 0.1), s * ang, wood)
		for side in [-1.0, 1.0]:
			_slab(body, Vector3(x + side * (w * 0.5 - 0.08), top + 0.45, zc), Vector3(0.12, 0.12, half * 2.0), 0.0, wood, false)
			for i in 6:
				var pz: float = zc - half + i * (half * 2.0 / 5.0)
				_slab(body, Vector3(x + side * (w * 0.5 - 0.08), top + 0.2, pz), Vector3(0.16, 0.6, 0.16), 0.0, wood)


func _slab(body: StaticBody3D, pos: Vector3, size: Vector3, pitch: float, mat: Material, solid: bool = true) -> void:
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
	var sc := float(d.get("scale", 1.0))
	m.scale = Vector3.ONE * sc
	var pos := xz(d["at"])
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
	metal.roughness = 0.35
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


# ---------------------------------------------------------------- лагерь скелетов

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
	for i in 4:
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
		var n := Npc.new()
		n.setup(d)
		add_child(n)
		n.place(xz(d["at"]), deg_to_rad(float(d.get("yaw", 0))))
	for h in data.get("herbs", []):
		if Game.has_flag("herb_" + str(h["name"])):
			continue
		var hb := Herb.new()
		add_child(hb)
		hb.setup(str(h["name"]))
		hb.position = xz(h["at"])


## [signal arg="…"] из разговоров.
func on_dialogue_signal(arg: String) -> void:
	match arg:
		"ring_bell":
			Game.set_flag("bell_rings")
			ring_bell()
			Audio.play("legend", -2.0, 0.55)
			Fx.shake(0.25)
			hud.banner("Колокол снова звонит!", 4.0)
		"heal":
			player.heal(99)
			Fx.heal_burst(self, player.global_position + Vector3.UP * 0.9)
			Audio.play("win", -6.0, 1.2)
		_:
			push_warning("разговор: неизвестный сигнал " + arg)


# ---------------------------------------------------------------- деревья

func _tree_count() -> int:
	return 120


func _tree_spot() -> Vector2:
	return Vector2(_rng.randf_range(-78.0, 78.0), _rng.randf_range(-78.0, 78.0))


## Лес вокруг: не в воде, не на дороге, не на крутом, не на площадках (деревня, плато, лагерь — по краю можно).
func _tree_ok(x: float, z: float) -> bool:
	if terrain.height(x, z) < wt.water_y + 0.7 or terrain.normal(x, z).y < 0.82 or wt.road_distance(x, z) < 4.5:
		return false
	for p in wt.pads:
		if Vector2(x, z).distance_to(p["c"]) < float(p["r"]) + 1.5:
			return false
	return true

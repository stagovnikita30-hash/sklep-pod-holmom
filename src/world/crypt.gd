class_name Crypt
extends Level
## Подземелье из данных (data/crypt.json): стены и пол по карте из букв, проходы, предметы, враги, связи «что открывает что»,
## комнаты, что запираются на бой. Набор — KayKit Dungeon (CC0), клетка 4 м.

## Какой уровень строить: "crypt" (склеп), "caves" (пещеры) … — файл data/<ключ>.json.
var level_key := "crypt"
var data := {}
var _cell := 4.0
var _origin := Vector2(10, 10)
var _links := {}            # id → узел решётки или двери
var _objs := {}             # имя → узел
var _locks: Array = []      # {room, rect, gates, enemies, boss, state: idle|fight|done}
var _late: Array = []       # предметы, что появятся после зачистки комнаты


func _init(key: String = "crypt") -> void:
	level_key = key


## Флаг этого уровня: у склепа как был ("open_X"), у остальных с приставкой уровня ("caves.open_X") — имена не пересекаются.
func fl(n: String) -> String:
	return n if level_key == "crypt" else level_key + "." + n


func wants_sdfgi() -> bool:
	return false


func build_level(spawn: String = "") -> Level:
	name = level_key.capitalize()
	id = level_key
	data = Content.load_json("res://data/%s.json" % level_key)
	_cell = float(data.get("cell", 4.0))
	_origin = Vector2(float(data["origin"][0]), float(data["origin"][1]))
	init_combat()
	_look_setup()
	_environment()
	_floor_and_walls()
	_build_ceiling()
	_build_links()
	var sps: Dictionary = data["spawns"]
	var sp: Dictionary = sps.get(spawn, sps.get("door", sps.values()[0]))
	var arrival := spawn if sps.has(spawn) else ("door" if sps.has("door") else str(sps.keys()[0]))
	if arrival in data.get("entrances", ["door"]):     # вход в подземелье: рядом с героем враги не появляются
		_guard = {"at": Vector2(float(sp["at"][0]), float(sp["at"][1])),
			"r": float(ModelOverrides.cfg().get("spawn", {}).get("dungeon_safe_r", 6.0)) / _cell}
	add_player(at(sp["at"]) + Vector3.UP * 0.1, deg_to_rad(float(sp.get("yaw", 0))))
	_lantern()
	_build_objects()
	_build_wires()
	_build_locks()
	if Game.trial.is_empty():
		Contracts.spawn_into(self, level_key)       # именные монстры по взятым заказам гильдии
		Game.set_flag("blessed", false)             # благословение жрицы — снова, когда вернёшься из подземелья
	_torches()
	_chains()
	_build_fills()
	_build_dress()
	_build_budget()
	_trial_setup()
	Fx.prewarm(self)
	Audio.set_zone(str(data.get("zone", "crypt")))
	Audio.music(str(data.get("music", "amb_cave_dark")))
	if not Game.has_flag("seen_" + level_key):
		Game.set_flag("seen_" + level_key)
		hud.banner(str(data.get("title", "Склеп под холмом")), 3.0)
	return self


## Клетка (дробная) → точка в мире.
func at(c) -> Vector3:
	return Vector3((float(c[0]) - _origin.x) * _cell, 0.0, (float(c[1]) - _origin.y) * _cell)


## Прямоугольник комнаты в метрах (xz).
func room_rect(letter: String) -> Rect2:
	var rc := DungeonRules.room_cells(data["map"], letter)
	var a := at([rc.position.x - 0.5, rc.position.y - 0.5])
	return Rect2(a.x, a.z, rc.size.x * _cell, rc.size.y * _cell)


func room_at(p: Vector3) -> String:
	return DungeonRules.cell(data["map"], int(round(p.x / _cell + _origin.x)), int(round(p.z / _cell + _origin.y)))


# ---------------------------------------------------------------- свет, пол, стены

func _environment() -> void:
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.012, 0.014, 0.024)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.42, 0.5, 0.72)
	e.ambient_light_energy = 0.42
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = 1.15
	e.glow_enabled = true
	e.glow_intensity = 0.7
	e.glow_bloom = 0.08
	e.ssao_radius = 1.6
	e.ssao_intensity = 2.2
	e.fog_enabled = true
	e.fog_light_color = Color(0.06, 0.08, 0.14)
	e.fog_density = 0.012
	e.volumetric_fog_density = 0.018
	e.volumetric_fog_albedo = Color(0.75, 0.82, 1.0)
	e.volumetric_fog_length = 40.0
	e.volumetric_fog_ambient_inject = 0.35
	e.adjustment_enabled = true
	var lk: Dictionary = data.get("look", {})
	# цвета этажа из данных: пещерам — свои (моховая подсветка, зеленоватая дымка), склепу — прежние
	if lk.has("ambient_color"):
		e.ambient_light_color = Color(str(lk["ambient_color"]))
	if lk.has("fog_color"):
		e.fog_light_color = Color(str(lk["fog_color"]))
	if lk.has("haze_color"):
		e.volumetric_fog_albedo = Color(str(lk["haze_color"]))
	e.volumetric_fog_density = float(lk.get("haze", 0.018))
	use_environment(e)
	e.ambient_light_energy = float(lk.get("ambient", 0.42))
	_motes(lk)
	if not bool(lk.get("ceiling", false)):
		# без потолка — слабый холодный свет сверху, чтобы формы читались вдали от факелов
		var moon := DirectionalLight3D.new()
		moon.rotation_degrees = Vector3(-72.0, 30.0, 0.0)
		moon.light_color = Color(0.55, 0.66, 1.0)
		moon.light_energy = 0.28
		moon.shadow_enabled = false
		add_child(moon)


## Пылинки (в склепе — тёплые) или споры (в пещерах — светятся) медленно плывут в воздухе вокруг героя.
func _motes(lk: Dictionary) -> void:
	var p := GPUParticles3D.new()
	p.name = "Motes"
	p.amount = int(lk.get("motes", 140))
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.visibility_aabb = AABB(Vector3(-14, -2, -14), Vector3(28, 8, 28))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(12.0, 2.2, 12.0)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.03
	pm.initial_velocity_max = 0.18
	pm.gravity = Vector3(0, float(lk.get("motes_rise", 0.01)), 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.4
	pm.turbulence_noise_scale = 3.0
	pm.scale_min = 0.5
	pm.scale_max = 1.2
	var g := Gradient.new()
	var col := Color(str(lk.get("motes_color", "#ffd9a0")))
	g.set_color(0, Color(col, 0.0))
	g.add_point(0.25, Color(col, 0.8))
	g.add_point(0.75, Color(col, 0.6))
	g.set_color(g.get_point_count() - 1, Color(col, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.05)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = Fx._dot_texture()
	m.albedo_color = Color(1, 1, 1, 1) * float(lk.get("motes_glow", 1.6))
	q.material = m
	p.draw_pass_1 = q
	p.position = Vector3(0, 1.8, 0)
	p.local_coords = false
	add_child(p)
	_motes_node = p


var _motes_node: GPUParticles3D


func _floor_and_walls() -> void:
	var body := StaticBody3D.new()
	body.name = "Floor"
	body.collision_layer = Player.LAYER_WORLD
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(160, 1, 160)
	col.shape = bs
	col.position.y = -0.5
	body.add_child(col)
	add_child(body)
	var spiky := {}
	for o in data["objects"]:
		if str(o["type"]) == "spikes":
			spiky[Vector2i(int(o["at"][0]), int(o["at"][1]))] = true
	var map: Array = data["map"]
	for r in map.size():
		for c in str(map[r]).length():
			if DungeonRules.cell(map, c, r) == " " or spiky.has(Vector2i(c, r)):
				continue
			var h := _hash(c, r, 1)
			var f := "floor_tile_large.gltf.glb"
			if h % 7 == 0:
				f = "floor_tile_large_rocks.gltf.glb"
			var m := Prop.model(f, _cell / 4.0)
			_skin(m, _floor_mat)
			m.position = at([c, r]) + Vector3(0, -0.05, 0)
			m.rotation.y = PI * 0.5 * (h % 4)
			add_child(m)
	var lit := {}
	for t in data.get("torches", []):
		lit["%d,%d,%s" % [int(t[0]), int(t[1]), str(t[2])]] = true
	for w in DungeonRules.walls(data):
		var pos: Vector2 = w["pos"]
		var inward: Vector2i = w["inward"]
		var yaw := atan2(float(inward.x), float(inward.y))
		var h2 := _hash(int(pos.x * 2.0), int(pos.y * 2.0), 2)
		var file := "wall.gltf.glb"
		var cell_in := Vector2i(int(round(pos.x + inward.x * 0.5)), int(round(pos.y + inward.y * 0.5)))
		var side: String = {Vector2i(0, 1): "n", Vector2i(0, -1): "s", Vector2i(1, 0): "w", Vector2i(-1, 0): "e"}[inward]
		if not lit.has("%d,%d,%s" % [cell_in.x, cell_in.y, side]):
			match h2 % 12:
				0, 1:
					file = "wall_cracked.gltf.glb"
				2:
					file = "wall_pillar.gltf.glb"
				3:
					file = "wall_shelves.gltf.glb" if bool(w["outer"]) else "wall.gltf.glb"
				4:
					file = "wall_arched.gltf.glb"
		_wall(at([pos.x, pos.y]), yaw, file)


func _wall(pos: Vector3, yaw: float, file: String) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = Player.LAYER_WORLD
	b.collision_mask = 0
	var wm := Prop.model(file, _cell / 4.0)
	_skin(wm, _wall_mat)
	b.add_child(wm)
	b.add_child(Prop.box_shape(Vector3(_cell + 0.06, _cell, 1.0)))
	b.position = pos
	b.rotation.y = yaw
	add_child(b)


## Открытый проём: дверная стена без створки, боковины и перемычка.
func _doorway(pos: Vector3, yaw: float, title: String) -> void:
	var b := StaticBody3D.new()
	b.name = title
	b.collision_layer = Player.LAYER_WORLD
	b.collision_mask = 0
	var m := Prop.model("wall_doorway.glb", _cell / 4.0)
	var leaf := Prop.find_mesh(m, "wall_doorway_door")
	if leaf != null:
		leaf.visible = false
	_skin(m, _wall_mat)
	b.add_child(m)
	for side in [-1.0, 1.0]:
		var c := Prop.box_shape(Vector3(1.0, _cell, 1.0))
		c.position.x = side * 1.5
		b.add_child(c)
	var top := Prop.box_shape(Vector3(2.0, 1.2, 1.0), 3.4)
	b.add_child(top)
	b.position = pos
	b.rotation.y = yaw
	add_child(b)


static func _hash(a: int, b: int, c: int) -> int:
	return absi((a * 73856093) ^ (b * 19349663) ^ (c * 83492791)) % 9973


# ---------------------------------------------------------------- проходы

func _build_links() -> void:
	for l in data["links"]:
		var a := DungeonRules.vec(l["a"])
		var b := DungeonRules.vec(l["b"])
		var pos := at([(a.x + b.x) * 0.5, (a.y + b.y) * 0.5])
		var d := a - b                      # от b к a: лицом к той стороне, откуда приходит игрок
		var yaw := atan2(float(d.x), float(d.y))
		var lid := str(l["id"])
		match str(l["kind"]):
			"open":
				_doorway(pos, yaw, lid)
			"gate":
				var g := Gate.new()
				add_child(g)
				g.setup(lid, _cell / 4.0)
				_stone_skin(g)
				g.position = pos
				g.rotation.y = yaw
				_links[lid] = g
				if bool(l.get("open", false)) or Game.has_flag(fl("open_" + lid)):
					g.open_now()
			"key":
				var k := KeyDoor.new()
				add_child(k)
				k.setup(lid, lid, _cell / 4.0, str(l.get("item", "key")))
				var frame := Prop.find_mesh(k, "wall_doorway")
				if frame != null:
					_stone_skin(frame)
				k.position = pos
				k.rotation.y = yaw
				_links[lid] = k
				if str(l.get("item", "key")) == "boss_key":
					for sx in [-1.0, 1.0]:
						var ban := Prop.model("banner_patternA_red.gltf.glb", 1.0)
						ban.position = pos + Vector3(sx * 2.9, 0, 0.0).rotated(Vector3.UP, yaw)
						ban.rotation.y = yaw
						add_child(ban)
			"exit":
				_doorway(pos, yaw, lid + "-арка")
				var x := LevelExit.new()
				add_child(x)
				x.setup(lid, "menu" if not Game.trial.is_empty() else str(l.get("to", "world")), str(l.get("spawn", "")), true)
				x.position = pos + Vector3(-d.x, 0, -d.y) * 0.4
				x.rotation.y = yaw
				if l.has("glow"):
					_portal_arch(pos + Vector3(-d.x, 0, -d.y) * 1.2, yaw, Color(str(l["glow"])), str(l.get("label", "")))
				else:
					_daylight(pos + Vector3(-d.x, 0, -d.y) * 1.2, yaw)
				# невидимая стена за проёмом: камера не вылетает наружу, в пустоту
				var plug := StaticBody3D.new()
				plug.name = lid + "-заслон"
				plug.collision_layer = Player.LAYER_WORLD
				plug.collision_mask = 0
				plug.add_child(Prop.box_shape(Vector3(_cell, _cell, 0.6)))
				plug.position = pos + Vector3(-d.x, 0, -d.y) * 2.0
				plug.rotation.y = yaw
				add_child(plug)


## Проём на другой этаж: цветное свечение, лампа и надпись над аркой — видно издалека, что туда можно идти.
func _portal_arch(pos: Vector3, yaw: float, col: Color, label: String) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(2.6, 3.2)
	mi.mesh = q
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(col.r * 1.4, col.g * 1.4, col.b * 1.4)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos + Vector3.UP * 1.6
	mi.rotation.y = yaw
	add_child(mi)
	var inward := Vector3(sin(yaw), 0, cos(yaw))
	lamp(pos + inward * 1.4 + Vector3.UP * 2.0, col, 4.0, 10.0)
	if label != "":
		var t := Label3D.new()
		t.text = label
		t.font_size = 64
		t.outline_size = 14
		t.modulate = col.lightened(0.35)
		t.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		t.position = pos + inward * 0.6 + Vector3.UP * 3.4
		add_child(t)


## Светлый проём наружу: плоскость дневного света и лампа.
func _daylight(pos: Vector3, yaw: float) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(2.6, 3.2)
	mi.mesh = q
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.3, 1.25, 1.1)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos + Vector3.UP * 1.6
	mi.rotation.y = yaw
	add_child(mi)
	var inward := Vector3(sin(yaw), 0, cos(yaw))
	lamp(pos + inward * 1.4 + Vector3.UP * 2.0, Color(0.95, 0.95, 0.85), 3.0, 9.0)


# ---------------------------------------------------------------- предметы и враги

func _build_objects() -> void:
	for o in data["objects"]:
		if o.has("after") and not Game.has_flag(fl("clear_" + str(o["after"]))):
			_late.append(o)
			continue
		_object(o)


func _object(o: Dictionary) -> Node3D:
	var pos := at(o["at"])
	var yaw := deg_to_rad(float(o.get("yaw", 0)))
	var nm := str(o.get("name", ""))
	var n: Node3D = null
	match str(o["type"]):
		"sign":
			var s := SignPost.new()
			add_child(s)
			s.setup(nm, str(o["text"]))
			n = s
		"barrel":
			var b := Breakable.new()
			b.name = nm
			add_child(b)
			b.setup("barrel_small.gltf.glb", 0.95, Vector3(0.9, 1.0, 0.9), str(o.get("drop", "")))
			n = b
		"torch":
			var t := Torch.new()
			add_child(t)
			t.setup(nm, Game.has_flag(fl("lit_" + nm)))
			t.lit_changed.connect(func(on: bool): Game.set_flag(fl("lit_" + nm), on))
			n = t
		"chest":
			var c := Chest.new()
			add_child(c)
			c.setup(str(o["item"]), nm.trim_prefix("Сундук-"), bool(o.get("gold", false)))
			n = c
		"block":
			var bl := PushBlock.new()
			bl.setup(nm, pos + Vector3.UP * 0.01, 1.2 if bool(o.get("big", false)) else 1.0)
			bl.room = room_rect(str(o["room"])).grow(1.0)
			add_child(bl)
			_objs[nm] = bl
			return bl
		"plate":
			var pl := PressurePlate.new()
			add_child(pl)
			pl.setup(nm, true, false)
			n = pl
		"lever":
			var lv := Lever.new()
			add_child(lv)
			lv.setup(nm)
			n = lv
		"spikes":
			var sp := SpikeTrap.new()
			add_child(sp)
			sp.setup(nm, float(o.get("phase", 0.0)))
			for tile in sp.find_children("floor_tile_big_spikes", "MeshInstance3D", true, false):
				if _floor_mat != null:
					(tile as MeshInstance3D).material_override = _floor_mat     # плита — как пол; шипы — железо
			n = sp
		"barrier":
			n = _barrier(nm)
		"pillar":
			n = _pillar(nm)
		"rest":
			var r := RestPoint.new()
			add_child(r)
			r.setup(nm)
			r.position = pos
			r.rotation.y = yaw
			var rc := room_rect(str(o["room"])).get_center()
			r.light_toward(Vector3(rc.x, 0.0, rc.y))
			n = r
		"portal":
			n = _portal(o)
		"prop":
			n = _prop(o)
		"enemy":
			if Game.has_flag(fl("dead_" + nm)):
				return null
			pos = _guarded(o, pos)
			var e := spawn_enemy(str(o["kind"]), nm, pos + Vector3.UP * 0.1, deg_to_rad(float(o.get("yaw", 180))))
			e.leash = room_rect(str(o["room"]))
			if e is Boss:
				_boss_setup(e as Boss)
			_objs[nm] = e
			return e
	if n != null:
		n.position = pos
		n.rotation.y = yaw
		_objs[nm] = n
	return n


## Низкий барьер: тело не пройдёт, а ветер, огонь и взгляд проходят (слой «тела», не «мир»).
## Зона безопасности у входа (data/living_world.json → spawn.dungeon_safe_r, ключ уровня entrances): враг, который по
## данным стоит ближе к точке входа, переносится в ближайшую точку своей комнаты вне зоны (SpawnRules.relocate) —
## привязь к комнате не ломается. Боссы не переносятся (их зал — сам по себе событие).
var _guard: Dictionary = {}
var guard_moved: Array = []


func _guarded(o: Dictionary, pos: Vector3) -> Vector3:
	if _guard.is_empty() or bool(combat.get("enemies", {}).get(str(o["kind"]), {}).get("boss", false)):
		return pos
	var c := Vector2(float(o["at"][0]), float(o["at"][1]))
	var zc: Vector2 = _guard["at"]
	var r := float(_guard["r"])
	if c.distance_to(zc) >= r:
		return pos
	var room := str(o.get("room", ""))
	var pts: Array = []
	var map: Array = data["map"]
	for row in map.size():
		for col in str(map[row]).length():
			if DungeonRules.cell(map, col, row) == room:
				for d in [Vector2.ZERO, Vector2(0.3, 0.3), Vector2(-0.3, 0.3), Vector2(0.3, -0.3), Vector2(-0.3, -0.3)]:
					pts.append(Vector2(col, row) + d)
	var nc := SpawnRules.relocate(c, zc, r, pts)
	guard_moved.append(str(o.get("name", "")))
	Trace.line("spawn guard: %s %s → %s" % [str(o.get("name", "")), str(c), str(nc)])
	return at([nc.x, nc.y])


## Подвешенные цепи (SwingingChain) из данных уровня: "chains": [[x, z, звеньев, "груз"], …] — клетки, подвес у потолка.
func _chains() -> void:
	var cy := float(data.get("look", {}).get("ceiling_y", 4.0)) - 0.05
	var k := 0
	for c in data.get("chains", []):
		var ch := SwingingChain.new()
		ch.name = "Цепь-%d" % k
		ch.links = int(c[2]) if c.size() > 2 else 14
		ch.weight = str(c[3]) if c.size() > 3 else ""
		ch.position = at([c[0], c[1]]) + Vector3.UP * cy
		ch.setup()
		add_child(ch)
		k += 1


func _barrier(title: String) -> Node3D:
	var b := StaticBody3D.new()
	b.name = title
	b.collision_layer = Player.LAYER_ACTORS
	b.collision_mask = 0
	var bm := Prop.model("barrier.gltf.glb", _cell / 4.0)
	_stone_skin(bm)
	b.add_child(bm)
	b.add_child(Prop.box_shape(Vector3(_cell + 0.1, 1.15, 0.6)))
	add_child(b)
	return b


## Украшение из набора. Мир-слой не трогает (камера и ящики его не замечают); "solid" — герой и враги не пройдут насквозь.
func _prop(o: Dictionary) -> Node3D:
	var m := Prop.model(str(o["model"]) + ".gltf.glb", float(o.get("scale", _cell / 4.0)))
	m.name = str(o["name"])
	if not bool(o.get("solid", false)):
		add_child(m)
		return m
	var b := StaticBody3D.new()
	b.name = str(o["name"])
	b.collision_layer = Player.LAYER_ACTORS
	b.collision_mask = 0
	b.add_child(m)
	var sz: Array = o.get("size", [1.0, 1.0, 1.0])
	b.add_child(Prop.box_shape(Vector3(float(sz[0]), float(sz[1]), float(sz[2]))))
	add_child(b)
	return b


func _pillar(title: String) -> Node3D:
	var b := StaticBody3D.new()
	b.name = title
	b.collision_layer = Player.LAYER_WORLD
	b.collision_mask = 0
	var pm := Prop.model("pillar_decorated.gltf.glb" if _hash(title.hash(), 3, 1) % 2 == 0 else "pillar.gltf.glb", _cell / 4.0)
	_skin(pm, _wall_mat)
	b.add_child(pm)
	b.add_child(Prop.box_shape(Vector3(1.35, 4.0, 1.35)))
	add_child(b)
	return b


## Портал наружу: светящееся кольцо, E — войти. Виден после победы над боссом (стоит в комнате награды).
func _portal(o: Dictionary) -> Node3D:
	var x := LevelExit.new()
	add_child(x)
	x.setup(str(o["name"]), "menu" if not Game.trial.is_empty() else str(o.get("to", "world")), str(o.get("spawn", "")), false, str(o.get("text", "Войти")))
	var mi := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.95
	t.outer_radius = 1.15
	mi.mesh = t
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.9, 2.0, 2.6)
	mi.material_override = mat
	mi.rotation.x = PI * 0.5
	mi.position.y = 1.35
	x.add_child(mi)
	var disc := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(2.0, 2.0)
	disc.mesh = q
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	dm.cull_mode = BaseMaterial3D.CULL_DISABLED
	dm.albedo_color = Color(0.3, 0.7, 1.0, 0.55)
	dm.albedo_texture = Fx._dot_texture()
	disc.material_override = dm
	disc.position.y = 1.35
	x.add_child(disc)
	var l := OmniLight3D.new()
	l.light_bake_mode = Light3D.BAKE_DISABLED
	l.light_color = Color(0.4, 0.8, 1.0)
	l.light_energy = 2.5
	l.omni_range = 7.0
	l.position.y = 1.5
	x.add_child(l)
	return x


func _torches() -> void:
	var dirs := {"n": Vector2i(0, -1), "s": Vector2i(0, 1), "e": Vector2i(1, 0), "w": Vector2i(-1, 0)}
	for t in data.get("torches", []):
		var dir: Vector2i = dirs[str(t[2])]
		var c := Vector2i(int(t[0]), int(t[1]))
		if DungeonRules.cell(data["map"], c.x, c.y) == DungeonRules.cell(data["map"], c.x + dir.x, c.y + dir.y) \
				or DungeonRules.link_map(data).has(DungeonRules.edge_key(c, c + dir)):
			push_warning("факел не на стене: " + str(t))
			continue
		var edge := at([c.x + dir.x * 0.5, c.y + dir.y * 0.5])
		var inward := Vector3(-dir.x, 0, -dir.y)
		var m := Prop.model("torch_mounted.gltf.glb", 1.2)
		_no_shadow(m)
		m.position = edge + inward * 0.5 + Vector3.UP * 2.0
		m.rotation.y = atan2(inward.x, inward.z)
		add_child(m)
		var lk: Dictionary = data.get("look", {})
		var tc := Color(str(lk.get("torch_color", "#ff9e4d")))
		var budgeted := lk.has("shadows")
		var tl := lamp(edge + inward * 1.3 + Vector3.UP * 2.7, tc, float(lk.get("torch_energy", 2.4)),
			float(lk.get("torch_range", 8.5)), bool(lk.get("torch_shadows", false)) and not budgeted)
		tl.light_volumetric_fog_energy = float(lk.get("torch_fog", 1.0))
		torch_lights.append(tl)
		var smoke := CaveFire.smoke_node(lk.get("torch_smoke", {}))
		if smoke != null:
			smoke.position = edge + inward * 0.95 + Vector3.UP * 2.95
			add_child(smoke)
		var flame := Fx.fire_trail()
		if data.get("look", {}).has("torch_color"):
			flame.color_ramp = Fx._ramp(Color(tc.lightened(0.45), 0.9), Color(tc.darkened(0.3), 0.0))
			flame.mesh = Fx._quad(tc)
		flame.amount = 10
		flame.position = edge + inward * 0.95 + Vector3.UP * 2.62
		add_child(flame)


var torch_lights: Array = []        # свет настенных факелов (бюджет теней, мерцание)
var fills: Array = []               # холодное заполнение комнат
var props: DungeonProps             # реквизит у стен (dress)
var budget: LightBudget
var flicker: TorchFlicker


## Холодное заполнение (Ghost of a Tale: 1–2 широких слабых холодных света на зал, без теней; тёплое — от факелов).
## look.fills: color, energy, range_k (радиус в половинах длинной стороны комнаты), height_k (доля высоты свода),
## two_from (с какого числа клеток — два света вдоль длинной стороны).
func _build_fills() -> void:
	var fc: Dictionary = data.get("look", {}).get("fills", {})
	if fc.is_empty():
		return
	var box := {}
	var map: Array = data["map"]
	for r in map.size():
		for c in str(map[r]).length():
			var me := DungeonRules.cell(map, c, r)
			if me == " ":
				continue
			if not box.has(me):
				box[me] = [Vector2(c, r), Vector2(c, r), 0]
			box[me][0] = Vector2(minf(box[me][0].x, c), minf(box[me][0].y, r))
			box[me][1] = Vector2(maxf(box[me][1].x, c), maxf(box[me][1].y, r))
			box[me][2] += 1
	var cy := float(data.get("look", {}).get("ceiling_y", 4.0))
	var rooms: Array = box.keys()
	rooms.sort()
	for rm in rooms:
		var mn: Vector2 = box[rm][0]
		var mx: Vector2 = box[rm][1]
		var size := (mx - mn + Vector2.ONE) * _cell
		var n := 2 if int(box[rm][2]) >= int(fc.get("two_from", 16)) else 1
		var along_x := size.x >= size.y
		for i in n:
			var f := 0.5 if n == 1 else 0.25 + 0.5 * i
			var cp := Vector2(lerpf(mn.x, mx.x, f if along_x else 0.5), lerpf(mn.y, mx.y, 0.5 if along_x else f))
			var l := OmniLight3D.new()
			l.name = "Заполнение_%s_%d" % [str(rm), i]
			l.light_bake_mode = Light3D.BAKE_DISABLED
			l.light_color = Color(str(fc.get("color", "#7d95c4")))
			l.light_energy = float(fc.get("energy", 0.35))
			l.omni_range = maxf(size.x, size.y) * (0.5 if n == 1 else 0.32) * float(fc.get("range_k", 1.5))
			l.omni_attenuation = float(fc.get("attenuation", 0.8))
			l.light_specular = float(fc.get("specular", 0.15))
			l.light_volumetric_fog_energy = float(fc.get("fog_energy", 0.35))
			l.shadow_enabled = false
			l.position = at([cp.x, cp.y]) + Vector3.UP * cy * float(fc.get("height_k", 0.8))
			add_child(l)
			fills.append(l)


## Реквизит у стен по правилам DressRules (data → dress): бочки и ящики в углах, кости, паутина под сводом, клетки.
## Карта, проходы, предметы сюжета и враги не меняются.
func _build_dress() -> void:
	var dc: Dictionary = data.get("dress", {})
	if dc.is_empty():
		return
	props = DungeonProps.new(self, int(dc.get("seed", 7)))
	var cy := float(data.get("look", {}).get("ceiling_y", 4.0))
	for it in DressRules.layout(data, dc):
		var pos := Vector3(float(it["x"]), float(it["y"]), float(it["z"]))
		var extra := {}
		if str(it["id"]) == "cage_hang":
			extra["ceil"] = cy - pos.y
		props.add(str(it["id"]), Transform3D(Basis(Vector3.UP, float(it["yaw"])), pos), extra)
	props.commit()


## Тени — только у 2–4 ближайших к камере факелов (LightBudget), остальные светят без теней; мерцание всех факелов.
func _build_budget() -> void:
	var lk: Dictionary = data.get("look", {})
	if lk.has("shadows"):
		budget = LightBudget.new().setup(lk["shadows"])
		add_child(budget)
		for l in torch_lights:
			budget.add_light(l)
	if lk.has("flicker"):
		flicker = TorchFlicker.new().setup(lk["flicker"])
		add_child(flicker)
		for l in torch_lights:
			flicker.add(l)


func debug_level_state() -> Dictionary:
	var st := {"dg_lights": torch_lights.size(), "dg_fills": fills.size()}
	if budget != null:
		st["dg_shadowed"] = int(budget.debug_state().get("shadowed", 0))
	if props != null:
		st["dg_props"] = int(props.stats()["props"])
	return st


## Фонарь героя: мягкий тёплый свет вокруг, чтобы в тёмных углах было видно.
func _lantern() -> void:
	var l := OmniLight3D.new()
	l.light_bake_mode = Light3D.BAKE_DISABLED
	l.light_color = Color(1.0, 0.82, 0.6)
	l.light_energy = 0.7
	l.omni_range = 7.0
	l.position = Vector3(0, 1.4, 0)       # ниже — без светлого пятна на низком потолке над головой
	player.add_child(l)


# ---------------------------------------------------------------- связи

func open_link(lid: String) -> void:
	var g = _links.get(lid)
	if g is Gate:
		Game.set_flag(fl("open_" + lid))
		(g as Gate).open()


func _build_wires() -> void:
	for w in data.get("wires", []):
		var when: Dictionary = w["when"]
		var todo: Array = w.get("open", [])
		if when.has("torches"):
			var ts: Array = []
			for nm in when["torches"]:
				ts.append(_objs[str(nm)])
			var check := func(_on: bool = true) -> void:
				if ts.all(func(t): return is_instance_valid(t) and t.lit):
					for g in todo:
						open_link(str(g))
			for t in ts:
				(t as Torch).lit_changed.connect(check)
		elif when.has("plate"):
			(_objs[str(when["plate"])] as PressurePlate).changed.connect(func(on: bool) -> void:
				if on:
					for g in todo:
						open_link(str(g)))
		elif when.has("lever"):
			(_objs[str(when["lever"])] as Lever).toggled.connect(func(on: bool) -> void:
				for g in todo:
					if on:
						open_link(str(g)))


# ---------------------------------------------------------------- комнаты, что запираются на бой

func _build_locks() -> void:
	for l in data.get("locks", []):
		var room := str(l["room"])
		_locks.append({"room": room, "rect": room_rect(room), "gates": l.get("gates", []), "enemies": l.get("enemies", []),
			"boss": str(l.get("boss", "")), "state": "done" if Game.has_flag(fl("clear_" + room)) else "idle"})
		if not Game.has_flag(fl("clear_" + room)):
			_set_dormant(l.get("enemies", []), true)


## Хозяева запертого зала спят, пока бой не начался (из-за двери их не убить).
func _set_dormant(names: Array, on: bool) -> void:
	for nm in names:
		var e := _objs.get(str(nm)) as Enemy
		if e != null and is_instance_valid(e):
			e.dormant = on


func _physics_process(_dt: float) -> void:
	if player == null:
		return
	# подсказки по комнатам (data → room_tips): лучники за барьером, ящик за барьером
	var rt: Array = data.get("room_tips", {}).get(room_at(player.global_position), [])
	for t in rt:
		if str(t) != "wind" or Game.knows("wind"):
			tip(str(t))
	for l in _locks:
		match str(l["state"]):
			"idle":
				var r: Rect2 = l["rect"]
				if player.state != Player.State.DEAD and r.grow(-2.2).has_point(Vector2(player.global_position.x, player.global_position.z)):
					_lock_start(l)
			"fight":
				if _all_dead(l["enemies"]):
					_lock_clear(l)


func _all_dead(names: Array) -> bool:
	for nm in names:
		var e = _objs.get(str(nm))
		if e != null and is_instance_valid(e) and not (e as Enemy).is_dead():
			return false
	return true


func _lock_start(l: Dictionary) -> void:
	l["state"] = "fight"
	_set_dormant(l["enemies"], false)
	for g in l["gates"]:
		(_links[str(g)] as Gate).close()
	Audio.play("wall_rise", -4.0, 0.8)
	for nm in l["enemies"]:
		var e := _objs.get(str(nm)) as Enemy
		if e == null or not is_instance_valid(e):
			continue
		e.alerted = true
		if e is Boss:
			if _wants_intro(e):
				_boss_intro(e as Boss)
			else:
				(e as Boss).wake()
			hud.show_boss(e, str(e.d.get("name", "")))
			Audio.music("boss_battle")       # «Medieval: Battle» (RandomMind, CC0) — бой с боссом
	Trace.line("lock %s start" % str(l["room"]))
	if _trial_room == str(l["room"]) and _trial_t < 0.0:
		_trial_t = 0.0


func _lock_clear(l: Dictionary) -> void:
	l["state"] = "done"
	var room := str(l["room"])
	Game.set_flag(fl("clear_" + room))
	var qa: Array = l.get("quest", [])
	if qa.size() == 3 and Game.quest(str(qa[0])) == int(qa[1]):
		Game.set_quest(str(qa[0]), int(qa[2]))
	for nm in l["enemies"]:
		Game.set_flag(fl("dead_" + str(nm)))
	for g in l["gates"]:
		(_links[str(g)] as Gate).open()
	for w in data.get("wires", []):
		if str(w["when"].get("clear", "")) == room:
			for g in w.get("open", []):
				open_link(str(g))
	for o in _late.duplicate():
		if str(o["after"]) == room:
			_late.erase(o)
			var n := _object(o)
			if n != null:
				Fx.heal_burst(self, n.global_position + Vector3.UP * 0.8)
	if str(l["boss"]) != "":
		Audio.music(str(data.get("music", "amb_cave_dark")))
		Audio.play("win", -2.0)
		var bd: Dictionary = (_objs.get(str(l["boss"])) as Enemy).d if _objs.get(str(l["boss"])) is Enemy else {}
		if data.has("after_boss_tip"):
			var tid := str(data["after_boss_tip"])
			get_tree().create_timer(4.5, false).timeout.connect(func() -> void:
				if is_inside_tree():
					tip(tid))
		hud.banner(str(bd.get("defeat_text", "Воевода повержен!")), 4.0)
		if _objs.get(str(l["boss"])) is Boss:
			_boss_say(_objs[str(l["boss"])] as Boss, "defeat_line")
		for e in enemies.duplicate():
			if is_instance_valid(e) and not e.is_dead() and str(e.name).begins_with("Помощник"):
				e.take_hit({"source": null, "damage": 99, "poise": 0, "knockback": 0.0, "kind": "script", "pos": e.global_position + Vector3.UP})
	else:
		Audio.play("win", -6.0)
	Trace.line("lock %s clear" % room)
	if room == _trial_room:
		_trial_finish()


## Герой погиб: незаконченные бои начинаются заново, ворота открыты.
# ---------------------------------------------------------------- сценка перед боссом

var _intro_boss: Boss
var _intro_t := -1.0
var _intro_cam: Camera3D
var _intro_len := 3.4
const INTRO_SEC := 3.4


## Сценка — один раз за игру на босса (флаг intro_<имя>); в прогонах ботов и сценариях — только если просили (show_intros).
func _wants_intro(e: Enemy) -> bool:
	if not Game.trial.is_empty() or Game.has_flag("intro_" + str(e.name)):
		return false
	return not Game.dev_run or Game.has_flag("show_intros")


## Камера медленно наезжает на босса, полосы, имя и реплика; герой стоит, бой — когда сценка кончится (E/ЛКМ — пропустить).
func _boss_intro(b: Boss) -> void:
	Game.set_flag("intro_" + str(b.name))
	_intro_boss = b
	_intro_t = 0.0
	b.frozen = true
	player.talking = true
	player.velocity = Vector3.ZERO
	var fwd := Vector3(-sin(b.facing_yaw), 0.0, -cos(b.facing_yaw))
	var h := float(b.d.get("height", 3.0))
	var look := b.global_position + Vector3.UP * h * 0.72
	_intro_cam = Camera3D.new()
	_intro_cam.fov = 48.0
	add_child(_intro_cam)
	_intro_cam.look_at_from_position(b.global_position + fwd * (h * 1.9) + Vector3.UP * h * 0.55 + Vector3(0.6, 0, 0), look)
	_intro_cam.current = true
	var ca := CameraAttributesPractical.new()       # фон за боссом мягко размыт, как в кино
	ca.dof_blur_far_enabled = true
	ca.dof_blur_far_distance = h * 1.9 + 3.0
	ca.dof_blur_far_transition = 6.0
	ca.dof_blur_amount = 0.12
	_intro_cam.attributes = ca
	var key := OmniLight3D.new()          # подсветить морду босса со стороны камеры
	key.light_color = Color(1.0, 0.86, 0.7)
	key.light_energy = 2.2
	key.omni_range = h * 3.0
	key.shadow_enabled = false
	_intro_cam.add_child(key)
	key.position = Vector3(0.0, -0.3, -h * 0.6)
	var tw := _intro_cam.create_tween()
	tw.tween_property(_intro_cam, "fov", 38.0, INTRO_SEC).set_trans(Tween.TRANS_SINE)
	b.view.play_from(str(b.d.get("taunt_clip", "Taunt_Longer")), 0.0, 1.0, 0.1)
	_cry_of(b)
	hud.cinema(true, str(b.d.get("name", b.name)), str(b.d.get("intro_line", "")))
	_intro_len = maxf(INTRO_SEC, VoiceLines.say(self, str(b.d.get("name", b.name)), str(b.d.get("intro_line", ""))) + 0.6)
	Trace.line("boss intro " + str(b.name))


## Босс говорит (ярость, поражение): голос и строка внизу экрана на время реплики.
func _boss_say(b: Boss, key: String) -> void:
	var text := str(b.d.get(key, ""))
	if text == "":
		return
	var who := str(b.d.get("name", b.name))
	var sec := VoiceLines.say(self, who, text)
	hud.subtitle("%s: %s" % [who, text], maxf(2.5, sec + 0.4))


func _cry_of(b: Boss) -> void:
	var ev := str(b.d.get("cries", {}).get("alert", ""))
	if ev != "":
		Audio.play_at(ev, b.global_position, 0.0, 0.85)


func _intro_tick(dt: float) -> void:
	if _intro_t < 0.0:
		return
	_intro_t += dt
	var skip := _intro_t > 0.6 and (Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("attack"))
	if _intro_t < _intro_len and not skip:
		return
	_intro_t = -1.0
	hud.cinema(false)
	if _intro_cam != null:
		_intro_cam.queue_free()
		_intro_cam = null
	if player.camera_rig != null:
		player.camera_rig.camera.current = true
		player.camera_rig.yaw = PlayerRules.yaw_of(_intro_boss.global_position - player.global_position) if is_instance_valid(_intro_boss) else player.camera_rig.yaw
	player.talking = false
	if is_instance_valid(_intro_boss):
		_intro_boss.frozen = false
		_intro_boss.wake()


func intro_playing() -> bool:
	return _intro_t >= 0.0


func on_respawn() -> void:
	for l in _locks:
		if str(l["state"]) != "fight":
			continue
		l["state"] = "idle"
		for g in l["gates"]:
			(_links[str(g)] as Gate).open()
		for nm in l["enemies"]:
			var e := _objs.get(str(nm)) as Enemy
			if e != null and is_instance_valid(e):
				e.reset_fight()
		_set_dormant(l["enemies"], true)
		if str(l["boss"]) != "":
			hud.show_boss(null, "")
			Audio.music(str(data.get("music", "amb_cave_dark")))
			for e in enemies.duplicate():
				if is_instance_valid(e) and str(e.name).begins_with("Помощник"):
					enemies.erase(e)
					e.queue_free()


# ---------------------------------------------------------------- босс

func _boss_setup(b: Boss) -> void:
	b.facing_yaw = PI
	var room := "X"
	for l in data.get("locks", []):
		if str(l.get("boss", "")) == str(b.name):
			room = str(l["room"])
	b.summoned.connect(func(count: int) -> void:
		var r := room_rect(room)
		var c := r.get_center()
		for i in count:
			var p := Vector3(c.x + (5.5 if i % 2 == 0 else -5.5), 0.1, c.y + (-4.0 if i < 2 else 4.0))
			var e := spawn_enemy(str(b.d.get("summon_kind", "minion")), "Помощник-%d" % (i + 1), p, PI)
			e.leash = r
			e.alerted = true
			e.view.play_from("Skeletons_Awaken_Floor", 0.0, 1.6, 0.0)
			e._go(Enemy.S.HIT)
			Fx.dust_ring(self, p, 1.2))
	b.phase_changed.connect(func(_ph: int) -> void:
		hud.banner(str(b.d.get("rage_text", "Воевода в ярости!")), 1.8)
		_boss_say(b, "rage_line"))


# ---------------------------------------------------------------- испытание (повторный бой с боссом из меню)

var _trial := {}
var _trial_room := ""
var _trial_t := -1.0          # часы боя (идут с запирания комнаты)
var _trial_dmg := 0
var _trial_deaths := 0
var _trial_hp := 0


func _trial_setup() -> void:
	if Game.trial.is_empty():
		return
	var all := Content.load_json("res://data/trials.json")
	_trial = all.get(str(Game.trial["id"]), {})
	if _trial.is_empty():
		return
	_trial_room = str(_trial.get("room", ""))
	var e := _objs.get(str(_trial.get("boss", ""))) as Enemy
	if e != null and bool(Game.trial.get("nightmare", false)):
		var n: Dictionary = all.get("nightmare", {})
		e.max_hp = int(round(e.max_hp * float(n.get("hp", 1.4))))
		e.hp = e.max_hp
		e.mood_bias = {"chain": float(n.get("chain", 1.3)), "rest": float(n.get("rest", 0.8))}
		e.roll_mood()
	_trial_hp = player.hp
	player.hp_changed.connect(_on_trial_hp)
	player.died.connect(_on_trial_death)
	hud.banner("Испытание: " + str(_trial.get("title", "")) + (" — Кошмар" if bool(Game.trial.get("nightmare", false)) else ""), 3.0)


func _on_trial_hp(hp: int, _max: int) -> void:
	if hp < _trial_hp and _trial_t >= 0.0:
		_trial_dmg += _trial_hp - hp
	_trial_hp = hp


func _on_trial_death() -> void:
	if _trial_t >= 0.0:
		_trial_deaths += 1


func _process(dt: float) -> void:
	super._process(dt)
	_intro_tick(dt)
	if _motes_node != null and player != null:
		_motes_node.global_position = player.global_position + Vector3.UP * 1.8
	if _trial_t >= 0.0 and _trial_room != "" and hud != null:
		_trial_t += dt
		hud.set_trial_clock(TrialRules.clock(_trial_t) + ("   урон %d" % _trial_dmg if _trial_dmg > 0 else ""))


func _trial_finish() -> void:
	var sec := _trial_t
	var grade := TrialRules.grade(sec, _trial_dmg, _trial_deaths, float(_trial.get("par", 60)))
	var key := str(Game.trial["id"]) + (":кошмар" if bool(Game.trial.get("nightmare", false)) else "")
	var best: Dictionary = (Prefs.get_value("trials") as Dictionary).duplicate(true)
	var res := {"sec": snappedf(sec, 0.1), "grade": grade, "damage": _trial_dmg, "deaths": _trial_deaths}
	var record := TrialRules.better(res, best.get(key, {}))
	if record and not Game.dev_run:
		best[key] = res
		Prefs.set_value("trials", best)
	_trial_room = ""
	hud.set_trial_clock("")
	hud.banner("Оценка %s — %s%s" % [grade, TrialRules.clock(sec), "  · новый рекорд!" if record else ""], 6.0)
	Trace.line("trial %s %s %.1f dmg %d deaths %d" % [key, grade, sec, _trial_dmg, _trial_deaths])
	get_tree().create_timer(6.0, false).timeout.connect(_trial_leave)


func _trial_leave() -> void:
	if is_inside_tree():
		go_to("menu", "")


func trial_state() -> Dictionary:
	return {"room": _trial_room, "t": _trial_t, "damage": _trial_dmg, "deaths": _trial_deaths}


# ---------------------------------------------------------------- вид: камень (Poly Haven, CC0), потолок

const PH := "res://assets/polyhaven/"
var _wall_mat: Material
var _floor_mat: Material
var _ceiling: Node3D


## PBR-материал с проекцией по миру (стыков тайлов не видно); size — метров на повтор текстуры.
func _pbr(id: String, size: float, tint: Color = Color.WHITE) -> ORMMaterial3D:
	var m := ORMMaterial3D.new()
	m.albedo_texture = load("%s%s/%s_diff_1k.jpg" % [PH, id, id])
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = load("%s%s/%s_nor_gl_1k.jpg" % [PH, id, id])
	m.orm_texture = load("%s%s/%s_arm_1k.jpg" % [PH, id, id])
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / size
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


func _look_setup() -> void:
	var lk: Dictionary = data.get("look", {})
	if lk.is_empty():
		return
	_wall_mat = _pbr(str(lk.get("wall", "castle_wall_slates")), float(lk.get("wall_size", 3.0)), Color(str(lk.get("wall_tint", "#ffffff"))))
	_floor_mat = _pbr(str(lk.get("floor", "monastery_stone_floor")), float(lk.get("floor_size", 3.0)), Color(str(lk.get("floor_tint", "#ffffff"))))
	var pb: Dictionary = lk.get("pbr", {})
	if not pb.is_empty():
		var m := CaveLook.pbr(pb)
		if m != null:                    # стены и пол — один материал: пол по маске высоты, у пола сырость и мох
			_wall_mat = m
			_floor_mat = m


var _stone_cache := {}


## Модели KayKit: серые «каменные» участки — камнем стен, остальное (дерево, железо) — как было.
func _stone_skin(n: Node) -> void:
	var lk: Dictionary = data.get("look", {})
	if lk.is_empty():
		return
	var id := str(lk.get("wall", "castle_wall_slates"))
	var meshes: Array = n.find_children("*", "MeshInstance3D", true, false)
	if n is MeshInstance3D:
		meshes.append(n)
	for mi_n in meshes:
		var mi := mi_n as MeshInstance3D
		if mi.mesh == null or mi.mesh.get_surface_count() == 0:
			continue
		var src := mi.get_active_material(0) as BaseMaterial3D
		if src == null or src.albedo_texture == null:
			continue
		var key := src.albedo_texture.get_rid()
		if not _stone_cache.has(key):
			var sm := ShaderMaterial.new()
			sm.shader = load("res://art/shaders/kaykit_stone.gdshader")
			sm.set_shader_parameter("kk", src.albedo_texture)
			sm.set_shader_parameter("st_alb", load("%s%s/%s_diff_1k.jpg" % [PH, id, id]))
			sm.set_shader_parameter("st_arm", load("%s%s/%s_arm_1k.jpg" % [PH, id, id]))
			sm.set_shader_parameter("size", float(lk.get("wall_size", 3.0)))
			sm.set_shader_parameter("tint", Color(str(lk.get("wall_tint", "#d8d2c8"))))
			_stone_cache[key] = sm
		mi.material_override = _stone_cache[key]


static func _no_shadow(n: Node) -> void:
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		(mi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Покрыть модель материалом (все её сетки).
static func _skin(n: Node, mat: Material) -> void:
	if mat == null:
		return
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = mat


## Потолок над каждой клеткой: тёмный камень, тени не отбрасывает (свет факелов внутри).
func _build_ceiling() -> void:
	var lk: Dictionary = data.get("look", {})
	if not bool(lk.get("ceiling", false)):
		return
	var mat := _pbr(str(lk.get("ceiling_tex", "dark_rock")), float(lk.get("ceiling_size", 4.0)), Color(str(lk.get("ceiling_tint", "#9a9590"))))
	var pm := PlaneMesh.new()
	pm.size = Vector2(_cell, _cell)
	pm.flip_faces = true
	var map: Array = data["map"]
	var xf: Array = []
	for r in map.size():
		for c in str(map[r]).length():
			if DungeonRules.cell(map, c, r) != " ":
				xf.append(Transform3D(Basis.IDENTITY, at([c, r]) + Vector3.UP * float(lk.get("ceiling_y", 4.0))))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = pm
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Ceiling"
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	_ceiling = mmi
	var cy := float(lk.get("ceiling_y", 4.0))
	var body := StaticBody3D.new()
	body.name = "Ceiling-тело"
	body.collision_layer = Player.LAYER_WORLD
	body.collision_mask = 0
	var w := float(str(map[0]).length()) * _cell
	var h := float(map.size()) * _cell
	var c := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(w + _cell * 2.0, 0.6, h + _cell * 2.0)
	c.shape = bs
	c.position = at([str(map[0]).length() * 0.5 - 0.5, map.size() * 0.5 - 0.5]) + Vector3.UP * (cy + 0.3)
	body.add_child(c)
	add_child(body)


func set_overview(on: bool) -> void:
	if _ceiling != null:
		_ceiling.visible = not on

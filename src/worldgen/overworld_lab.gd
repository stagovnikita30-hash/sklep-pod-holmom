class_name OverworldLab
extends Level
## Испытательный верхний мир этапа 5 (WORLD_GEN_PLAN.md): всё строится генератором из data/overworld.json.
## Открыть scenes/test/overworld_lab.tscn и нажать F6, или запустить игру с «-- --level=overworld [--seed=N]».
##
## Клавиши: F1 — новый мир (следующее зерно), F2 — +200 монет, F3 — перенестись к следующему месту
## (ориентиры, мосты, пещеры, конюшня), F4 — +1 мера овса бесплатно (проверка ускорения).
## Лошадь — в конюшне Подхолмья: E — купить (120), ларь рядом — овёс (45). Верхом: WASD, Shift — галоп, G — овёс, E — слезть.

const DATA := "res://data/overworld.json"
const HERO_KEYS := "F1 — новый мир   F2 — +200 монет   F3 — к следующему месту   F4 — +1 овёс\nE — купить/сесть/слезть   Shift — галоп   G — покормить (×2 на 60 с)"

var data: Dictionary = {}
var seed_value := 7
var gen: WorldGen
var terrain: OverworldTerrain
var world_root: Node3D
var horizon: HorizonLayers
var grass: GrassStreamer
var horse: Horse
var oat_bin: OatBin
var places: Array = []        # {name, stand: Vector3, look: Vector3}
var build_ms := 0
var _place_i := -1
var _panel: Label
var _sun: DirectionalLight3D


func build_level(_spawn: String = "") -> Level:
	name = "OverworldLab"
	id = "overworld"
	init_combat()
	data = Content.load_json(DATA)
	seed_value = int(data.get("seed", 7))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			seed_value = a.trim_prefix("--seed=").to_int()
	_build_environment()
	regenerate(seed_value)
	add_player(gen.spawn + Vector3.UP * 0.3, gen.spawn_yaw)
	camera_rig.camera.far = float(data.get("fog", {}).get("camera_far", 4200.0))
	Game.add_item("coin", int(data.get("lab", {}).get("start_coins", 400)))
	grass = GrassStreamer.new().setup(terrain, player)
	add_child(grass)
	_build_panel()
	return self


## Собрать мир заново по зерну (F1). Старый мир выбрасывается целиком — ручной сборки нет.
func regenerate(s: int) -> void:
	var t0 := Time.get_ticks_msec()
	if horse != null and horse.rider != null:
		horse.dismount()
	if world_root != null:
		world_root.queue_free()
	if horizon != null:
		horizon.queue_free()
	seed_value = s
	gen = WorldGen.generate(data, s)
	terrain = gen.t
	world_root = Node3D.new()
	world_root.name = "Мир_%d" % s
	add_child(world_root)
	_build_terrain()
	_build_water()
	_build_far_ground()
	var hcfg: Dictionary = data.get("houses", {})
	var stable_node: Node3D = null
	for spec in gen.houses:
		var n := BuildingKit.build_house(spec, terrain, hcfg)
		world_root.add_child(n)
		if str(spec["kind"]) == "stable":
			stable_node = n
	for lm in gen.landmarks:
		if str(lm["kind"]) != "church":
			world_root.add_child(BuildingKit.build_landmark(lm, terrain))
	for cv in gen.caves:
		world_root.add_child(BuildingKit.build_cave_mouth(cv))
	var bcfg: Dictionary = data.get("bridges", {})
	for br in gen.bridges:
		world_root.add_child(BridgeKit.build(br, terrain, bcfg))
	world_root.add_child(NatureKit.build_trees(gen.trees, data.get("trees", {})))
	world_root.add_child(NatureKit.build_rocks(gen.rocks))
	_add_horse(stable_node)
	horizon = HorizonLayers.new().build(data.get("horizon", {}), s)
	add_child(horizon)
	_collect_places()
	if grass != null:
		grass.queue_free()
		grass = GrassStreamer.new().setup(terrain, player)
		add_child(grass)
	if player != null:
		_teleport(gen.spawn, gen.spawn + Vector3(-sin(gen.spawn_yaw), 0, -cos(gen.spawn_yaw)))
	build_ms = Time.get_ticks_msec() - t0
	Trace.line("overworld seed %d gen %d ms build %d ms houses %d bridges %d trees %d" % [s, gen.total_ms(), build_ms,
		gen.houses.size(), gen.bridges.size(), gen.trees.size()])


# ---------------------------------------------------------------- уровень для героя

func ground_y(x: float, z: float) -> float:
	return terrain.height(x, z) if terrain != null else 0.0


func water_at(x: float, z: float) -> float:
	return terrain.water_at(x, z) if terrain != null else -INF


func wants_sdfgi() -> bool:
	return false


func apply_prefs() -> void:
	super.apply_prefs()
	if env != null:
		env.volumetric_fog_enabled = false     # дальний план — своя дымка (горизонт) + глубинный туман
		env.sdfgi_enabled = false
		env.ssil_enabled = false


# ---------------------------------------------------------------- свет, небо, туман

func _build_environment() -> void:
	var fog: Dictionary = data.get("fog", {})
	var hz: Array = data.get("horizon", {}).get("haze_color", [0.74, 0.8, 0.86])
	var haze := Color(float(hz[0]), float(hz[1]), float(hz[2]))
	var e := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.32, 0.52, 0.80)
	sky_mat.sky_horizon_color = haze
	sky_mat.ground_horizon_color = haze
	sky_mat.ground_bottom_color = haze.darkened(0.3)
	sky_mat.sun_angle_max = 20.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.85
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.ssao_enabled = true
	var fc: Array = fog.get("color", [0.72, 0.78, 0.85])
	e.fog_enabled = true
	e.fog_light_color = Color(float(fc[0]), float(fc[1]), float(fc[2]))
	e.fog_density = float(fog.get("density", 0.0011))
	e.fog_aerial_perspective = float(fog.get("aerial", 0.55))
	e.fog_sky_affect = 0.0
	e.fog_height = float(fog.get("height", 8.0))
	e.fog_height_density = float(fog.get("height_density", 0.035))
	use_environment(e)
	_sun = DirectionalLight3D.new()
	_sun.name = "Sun"
	_sun.rotation_degrees = Vector3(-38.0, 40.0, 0.0)
	_sun.light_energy = 1.35
	_sun.light_color = Color(1.0, 0.96, 0.88)
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 140.0
	add_child(_sun)
	apply_prefs()


# ---------------------------------------------------------------- земля, вода

func _build_terrain() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://art/shaders/terrain.gdshader")
	mat.set_shader_parameter("detail", _noise_tex(0.04, 512, false))
	var body := StaticBody3D.new()
	body.name = "Рельеф"
	body.collision_layer = Player.LAYER_WORLD
	body.collision_mask = 0
	world_root.add_child(body)
	var cells := int(data.get("chunk", 64))
	var iz := 0
	while iz < terrain.n - 1:
		var ix := 0
		while ix < terrain.n - 1:
			var m := terrain.chunk_mesh(ix, iz, cells)
			var mi := MeshInstance3D.new()
			mi.name = "Кусок_%d_%d" % [ix / cells, iz / cells]
			mi.mesh = m
			mi.material_override = mat
			body.add_child(mi)
			var cs := CollisionShape3D.new()
			cs.shape = OverworldTerrain.chunk_shape(m)
			body.add_child(cs)
			ix += cells
		iz += cells


## Гладь реки и озера: квадраты сетки, где хоть один угол — вода, на высоте water_y (берег прячет лишнее).
func _build_water() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://art/shaders/water.gdshader")
	mat.set_shader_parameter("ripple_a", _noise_tex(0.05, 256, true))
	mat.set_shader_parameter("ripple_b", _noise_tex(0.09, 256, true))
	var cells := int(data.get("chunk", 64))
	var y := terrain.water_y
	var iz0 := 0
	while iz0 < terrain.n - 1:
		var ix0 := 0
		while ix0 < terrain.n - 1:
			var kit := MeshKit.new()
			for iz in range(iz0, mini(iz0 + cells, terrain.n - 1)):
				for ix in range(ix0, mini(ix0 + cells, terrain.n - 1)):
					var any := terrain.water[terrain.idx(ix, iz)] != 0 or terrain.water[terrain.idx(ix + 1, iz)] != 0 \
						or terrain.water[terrain.idx(ix, iz + 1)] != 0 or terrain.water[terrain.idx(ix + 1, iz + 1)] != 0
					if not any:
						continue
					var x0 := terrain.wx(ix)
					var x1 := terrain.wx(ix + 1)
					var z0 := terrain.wx(iz)
					var z1 := terrain.wx(iz + 1)
					kit.quad(Vector3(x0, y, z0), Vector3(x0, y, z1), Vector3(x1, y, z1), Vector3(x1, y, z0), Color.WHITE)
			if not kit.is_empty():
				var mi := MeshInstance3D.new()
				mi.name = "Вода_%d_%d" % [ix0 / cells, iz0 / cells]
				mi.mesh = kit.commit()
				mi.material_override = mat
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				world_root.add_child(mi)
			ix0 += cells
		iz0 += cells


## Земля за краем карты до колец горизонта: ровная, тонет в тумане (виден только с вершин).
func _build_far_ground() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "ДальняяЗемля"
	var pm := PlaneMesh.new()
	pm.size = Vector2(9000, 9000)
	mi.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.22, 0.30, 0.18)
	mat.roughness = 1.0
	mi.material_override = mat
	mi.position = Vector3(0, -4.0, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world_root.add_child(mi)


func _noise_tex(freq: float, size: int, normal_map: bool) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.frequency = freq
	n.fractal_octaves = 3
	var tx := NoiseTexture2D.new()
	tx.width = size
	tx.height = size
	tx.seamless = true
	tx.noise = n
	tx.as_normal_map = normal_map
	tx.bump_strength = 6.0
	tx.generate_mipmaps = true
	return tx


# ---------------------------------------------------------------- лошадь и овёс

func _add_horse(stable_node: Node3D) -> void:
	var hc: Dictionary = data.get("horse", {})
	horse = Horse.new().setup(hc, terrain)
	world_root.add_child(horse)
	oat_bin = OatBin.new().setup(hc)
	world_root.add_child(oat_bin)
	if stable_node != null and not gen.stable.is_empty():
		var w := float(gen.stable["w"])
		var d := float(gen.stable["d"])
		var yaw := float(gen.stable["yaw"])
		horse.global_position = stable_node.to_global(Vector3(w * 0.125, 0.05, -d * 0.1))
		horse.facing = yaw + PI                     # мордой к выходу
		horse.rotation.y = horse.facing
		var bp := stable_node.to_global(Vector3(-w * 0.5 + 1.2, 0.0, d * 0.5 + 1.8))
		oat_bin.global_position = Vector3(bp.x, terrain.height(bp.x, bp.z), bp.z)
		oat_bin.rotation.y = yaw
	else:                                            # конюшни нет (зерно без города) — у точки появления
		var p := gen.spawn + Vector3(3, 0.3, 3)
		horse.global_position = Vector3(p.x, terrain.height(p.x, p.z) + 0.1, p.z)
		oat_bin.global_position = Vector3(p.x + 3, terrain.height(p.x + 3, p.z), p.z)


# ---------------------------------------------------------------- места для F3

func _collect_places() -> void:
	places.clear()
	if not gen.stable.is_empty():
		places.append({"name": "Конюшня", "target": horse.global_position, "near": true})
	for st in gen.settlements:
		var c: Vector2 = st["c"]
		places.append({"name": str(st["name"]), "target": Vector3(c.x, float(st["y"]), c.y), "dist": 30.0})
	for lm in gen.landmarks:
		places.append({"name": str(lm.get("name", lm["id"])), "target": lm["pos"]})
	for br in gen.bridges:
		places.append({"name": "Мост (%s, %s, %.0f м)" % [br["kind"], "через реку" if br["over"] == "river" else "через разлом", float(br["span"])],
			"target": ((br["a"] as Vector3) + (br["b"] as Vector3)) * 0.5, "from": br["a"]})
	for cv in gen.caves:
		places.append({"name": "Вход в пещеру %s" % cv["id"], "target": cv["pos"]})
	_place_i = -1


func next_place() -> String:
	if places.is_empty():
		return ""
	_place_i = (_place_i + 1) % places.size()
	var pl: Dictionary = places[_place_i]
	var target: Vector3 = pl["target"]
	var stand: Vector3
	if bool(pl.get("near", false)):
		stand = gen.spawn
	elif pl.has("from"):                            # мост: встать на дорогу перед мостом
		var a: Vector3 = pl["from"]
		var dir := Vector3(a.x - target.x, 0, a.z - target.z).normalized()
		stand = a + dir * 6.0
	else:
		stand = _stand_near(target, float(pl.get("dist", 42.0)))
	_teleport(stand, target)
	return str(pl["name"])


## Точка дороги в 25–90 м от цели (ближе всего к dist), чтобы ориентир был виден целиком; нет — сбоку на dist.
func _stand_near(target: Vector3, dist: float) -> Vector3:
	var best := Vector3.INF
	var best_err := INF
	for r in gen.roads:
		for p in (r["pts"] as PackedVector3Array):
			var d := Vector2(p.x - target.x, p.z - target.z).length()
			if d < 25.0 or d > 90.0:
				continue
			if absf(d - dist) < best_err:
				best_err = absf(d - dist)
				best = p
	if best != Vector3.INF:
		return best
	return target + Vector3(dist, 0, dist * 0.5)


func _teleport(stand: Vector3, look: Vector3) -> void:
	if player == null:
		return
	if horse != null and horse.rider != null:
		horse.dismount()
	var y := terrain.height(stand.x, stand.z)
	var to := Vector3(look.x - stand.x, 0, look.z - stand.z)
	var yaw := atan2(-to.x, -to.z) if to.length() > 0.1 else 0.0
	player.global_position = Vector3(stand.x, y + 0.6, stand.z)
	player.velocity = Vector3.ZERO
	player.facing_yaw = yaw
	player.rotation.y = yaw
	player.reset_physics_interpolation()
	if camera_rig != null:
		camera_rig.yaw = yaw
		camera_rig.snap()
	set_respawn(player.global_position, yaw)


# ---------------------------------------------------------------- панель

func _build_panel() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	_panel = Label.new()
	_panel.position = Vector2(16, 160)
	_panel.add_theme_font_size_override("font_size", 15)
	_panel.add_theme_color_override("font_outline_color", Color.BLACK)
	_panel.add_theme_constant_override("outline_size", 6)
	layer.add_child(_panel)


## Команды для сценариев проверки (tests/scenarios/overworld_*.json): флаг Game → действие, флаг снимается.
const COMMANDS := ["lab_goto_horse", "lab_goto_next", "lab_regen", "lab_road_run"]


func _commands() -> void:
	for c in COMMANDS:
		if not Game.has_flag(c):
			continue
		Game.flags.erase(c)
		match c:
			"lab_goto_horse":
				var fwd := Vector3(-sin(horse.facing), 0, -cos(horse.facing))
				_teleport(horse.global_position + fwd * 1.9, horse.global_position)
			"lab_goto_next":
				Trace.line("lab place " + next_place())
			"lab_regen":
				regenerate(seed_value + 1)
			"lab_road_run":
				_road_run()


## Лошадь (с всадником, если сидит) — в начало прямого ровного куска дороги, мордой вдоль, камера сзади.
func _road_run() -> void:
	for r in gen.roads:
		var pts: PackedVector3Array = r["pts"]
		var fixed: PackedByteArray = r["fixed"]
		for i in range(4, pts.size() - 36):
			var a := pts[i]
			var b := pts[i + 32]
			if Vector2(b.x - a.x, b.z - a.z).length() < 61.0 or absf(b.y - a.y) > 4.0:
				continue
			var clear := true
			var dir := Vector2(b.x - a.x, b.z - a.z).normalized()
			for k in range(i, i + 33):
				var off := Vector2(pts[k].x - a.x, pts[k].z - a.z)
				if fixed[k] == 2 or terrain.is_busy(pts[k].x, pts[k].z) or absf(off.cross(dir)) > 1.2:
					clear = false                    # мост, постройка или изгиб дороги больше 1,2 м от прямой
					break
			if not clear:
				continue
			var yaw := atan2(-(b.x - a.x), -(b.z - a.z))
			horse.global_position = Vector3(a.x, terrain.height(a.x, a.z) + 0.2, a.z)
			horse.facing = yaw
			horse.rotation.y = yaw
			horse.speed = 0.0
			horse.reset_physics_interpolation()
			if horse.rider != null:
				horse.rider.reset_physics_interpolation()
			if camera_rig != null:
				camera_rig.yaw = yaw
				camera_rig.snap()
			Trace.line("lab road run %s→%s at %s" % [r["a"], r["b"], str(a)])
			return


func _process(dt: float) -> void:
	super._process(dt)
	if player != null and gen != null:
		_commands()
	if _panel == null or player == null or gen == null:
		return
	var p := player.global_position
	var hs := "ничья (E в конюшне — купить)"
	if horse != null and horse.is_owned():
		hs = "твоя, " + ("верхом" if horse.rider != null else "стоит")
	var boost := "нет" if horse == null or horse.boost_left <= 0.0 else "%.1f с" % horse.boost_left
	_panel.text = "ВЕРХНИЙ МИР — испытание генератора\n%s\n\nзерно %d   генерация %d мс   сборка %d мс\nпоселений %d  ориентиров %d  мостов %d  домов %d  пещер %d  деревьев %d\nместо %.0f, %.0f   высота %.1f   уклон %.2f\nмонеты %d   овёс %d   лошадь: %s\nшаг %s   скорость %.1f м/с   ускорение %s%s" % [
		HERO_KEYS, seed_value, gen.total_ms(), build_ms, gen.settlements.size(), gen.landmarks.size(), gen.bridges.size(),
		gen.houses.size(), gen.caves.size(), gen.trees.size(), p.x, p.z, p.y, terrain.slope(p.x, p.z),
		Game.item_count("coin"), Game.item_count("horse_feed"), hs,
		["стоит", "шаг", "рысь", "галоп"][horse.gait] if horse != null else "-", horse.speed if horse != null else 0.0, boost,
		("   (%s)" % ("обрыв" if horse.blocked_reason == "ledge" else "глубоко")) if horse != null and horse.blocked_reason != "" else ""]


func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	match (ev as InputEventKey).physical_keycode:
		KEY_F1:
			regenerate(seed_value + 1)
			Game.toast.emit("Мир %d" % seed_value)
		KEY_F2:
			Game.add_item("coin", 200)
		KEY_F3:
			var n := next_place()
			if n != "":
				Game.toast.emit(n)
		KEY_F4:
			Game.add_item("horse_feed", 1)

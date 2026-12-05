class_name OverworldLab
extends Level
## Испытательный верхний мир этапа 5 (WORLD_GEN_PLAN.md): всё строится генератором из data/overworld.json.
## Открыть scenes/test/overworld_lab.tscn и нажать F6, или запустить игру с «-- --level=overworld [--seed=N]».
##
## Клавиши: F1 — новый мир (следующее зерно), F2 — +200 монет, F3 — перенестись к следующему месту
## (ориентиры, мосты, пещеры, конюшня), F4 — +1 мера овса бесплатно (проверка ускорения).
## Лошадь — в конюшне Подхолмья: E — купить (120), ларь рядом — овёс (45). Верхом: WASD, Shift — галоп, G — овёс, E — слезть.
## Трава и жизнь (FOLIAGE_AND_AMBIENCE.md): F5 — трава вкл/выкл, F7 — ветер (штиль/ветер/буря), F8 — густота.
## «-- --foliage=old» — старая трава этапа 5 для сравнения, «--foliage=off» — без травы.
## Живой мир (§10–14 того же документа): двери домов по E, сени пещер с воротами и цепями, лагеря врагов (F9 — вкл/выкл;
## «--spawn=on|off»; в сценариях по умолчанию выключены — включает команда lab_spawn_on).

const DATA := "res://data/overworld.json"
const FOLIAGE := "res://data/foliage.tres"
const HERO_KEYS := "F1 — новый мир   F2 — +200 монет   F3 — к следующему месту   F4 — +1 овёс\nE — купить/сесть/слезть, открыть дверь   Shift — галоп   G — покормить (×2 на 60 с)\nF5 — трава вкл/выкл   F7 — ветер   F8 — густота травы   F9 — враги вкл/выкл"

var data: Dictionary = {}
var seed_value := 7
var gen: WorldGen
var terrain: OverworldTerrain
var world_root: Node3D
var horizon: HorizonLayers
var grass: GrassStreamer                 # старая трава этапа 5 (только --foliage=old)
var foliage_mode := "new"                # new — новая трава (FOLIAGE_AND_AMBIENCE.md), old — старая, off — без травы
var foliage_settings: FoliageSettings
var foliage_field: FoliageField
var foliage: FoliageSystem
var ambience: FoliageAmbience
var _fol_ms := {}                        # время сборки травы: поле, деревья, кусты (мс)
var horse: Horse
var oat_bin: OatBin
var spawner: SpawnDirector               # лагеря врагов (FOLIAGE_AND_AMBIENCE.md §12)
var spawn_on := true                     # --spawn=on|off; в сценариях по умолчанию off
var far_cards: FoliageFarCards           # дальние пятна травы (силуэт лугов на 60–150 м)
var places: Array = []        # {name, stand: Vector3, look: Vector3}
var build_ms := 0
var _place_i := -1
var _panel: Label
var _sun: DirectionalLight3D
## Игровой режим «Дальние земли» (герой пришёл из деревни, INTEGRATION_AND_PLAYTEST.md): без панели испытаний, без F-клавиш
## и без стартовых монет лаборатории; у точки прибытия — дорога назад в деревню и вывески, над пещерой-подземельем — дым.
var journey := false
var _home_exit := Vector3.INF              # где дорога назад в деревню (сценарии: journey_goto_home)
var _cave_sign := Vector3.INF              # вывеска к пещере и точка дыма над ней (journey_goto_cave_sign)
var _cave_look := Vector3.INF


func build_level(_spawn: String = "") -> Level:
	name = "OverworldLab"
	id = "overworld"
	init_combat()
	data = Content.load_json(DATA)
	seed_value = int(data.get("seed", 7))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			seed_value = a.trim_prefix("--seed=").to_int()
		elif a.begins_with("--foliage="):
			foliage_mode = a.trim_prefix("--foliage=")
		elif a.begins_with("--scenario="):
			spawn_on = false                     # проверки идут по своим маршрутам — враги только по команде
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--spawn="):
			spawn_on = a.trim_prefix("--spawn=") != "off"
	if _spawn == "village":
		Game.set_flag("far_lands")           # пришёл по дороге из деревни — дальше этот мир всегда игровой
	journey = Game.has_flag("far_lands")
	if journey:
		seed_value = int(data.get("journey", {}).get("seed", seed_value))
	foliage_settings = load(FOLIAGE) as FoliageSettings
	if foliage_settings == null:
		foliage_settings = FoliageSettings.new()
	_build_environment()
	regenerate(seed_value)
	add_player(gen.spawn + Vector3.UP * 0.3, gen.spawn_yaw)
	camera_rig.camera.far = float(data.get("fog", {}).get("camera_far", 4200.0))
	if _spawn != "cave_exit" and not journey:    # из подземелья — с тем, что было; в игре монеты свои, не лабораторные
		Game.add_item("coin", int(data.get("lab", {}).get("start_coins", 400)))
	if foliage_mode == "old":
		grass = GrassStreamer.new().setup(terrain, player)
		add_child(grass)
	if foliage != null:
		foliage.target = player
	if journey:
		_build_journey()
	else:
		_build_panel()
	if _spawn == "cave_exit":
		_from_dungeon()
	return self


## Дальние земли: дорога назад в деревню (E у вывески за точкой прибытия) и вывеска к пещере с дымом.
func _build_journey() -> void:
	var jc: Dictionary = data.get("journey", {})
	var fwd := Vector3(-sin(gen.spawn_yaw), 0, -cos(gen.spawn_yaw))
	var bd := float(jc.get("back_dist", 4.0))
	var back := _clear_spot(gen.spawn, -fwd, [bd, bd + 2.0, bd + 4.0, bd + 7.0, bd + 10.0])
	add_child(_sign(str(jc.get("home_sign", "Деревня у холма")), back, _yaw_to(back, gen.spawn)))
	var x := LevelExit.new()
	add_child(x)
	x.setup("Дорога-в-деревню", "world", str(jc.get("home_spawn", "far_road")), false,
		str(jc.get("home_prompt", "Вернуться в деревню у холма")))
	x.reach = 3.2
	x.position = back
	_home_exit = back
	var cave := _dungeon_cave()
	var side := Vector3.INF
	var look_at := gen.spawn + fwd * 10.0
	if not cave.is_empty():                                # вывеска к пещере — там, откуда виден дым (не за церковью)
		look_at = _smoke_pos(cave) + Vector3.UP * float(jc.get("smoke_seen_h", 30.0))
		var d := look_at - gen.spawn
		var base := atan2(d.x, d.z)
		for dd in jc.get("cave_sign_dists", [6, 9, 12, 16, 20, 25, 30]):
			for i in 19:
				var k := floorf(float(i + 1) * 0.5) * 0.33 * (1.0 if i % 2 == 1 else -1.0)   # 0, +, −, ++, −− … по кругу
				var p := gen.spawn + Vector3(sin(base + k), 0, cos(base + k)) * float(dd)
				if not _spot_ok(p, [back]):
					continue
				p.y = terrain.height(p.x, p.z)
				var dir := Vector3(look_at.x - p.x, 0, look_at.z - p.z).normalized()
				var stand := p - dir * 4.0                     # откуда читать: вывеска и дым впереди
				if _in_house(Vector2(stand.x, stand.z), 1.5):
					continue
				if _sees(p + Vector3.UP * 1.7, look_at):
					side = p
					break
			if side != Vector3.INF:
				break
	var seen := side != Vector3.INF
	if side == Vector3.INF:
		var to := look_at - gen.spawn
		to.y = 0.0
		side = _clear_spot(gen.spawn, to.normalized(), [6.0, 9.0, 12.0, 16.0], [back])
	add_child(_sign(str(jc.get("cave_sign", "Стонущая пещера — иди на дым")), side, _yaw_to(side, look_at)))
	_cave_sign = side
	_cave_look = look_at
	Trace.line("overworld journey: back road at %s, cave sign at %s (smoke seen %s)" % [str(back), str(side), str(seen)])


## Свободное место для вывески у origin: первое по расстояниям dists, ближе к направлению dir (±80°),
## не в доме и не у его стены, не в воде, не на круче, не в дереве и камне, не у точек avoid.
func _clear_spot(origin: Vector3, dir: Vector3, dists: Array, avoid: Array = []) -> Vector3:
	var base := atan2(dir.x, dir.z)
	for dd in dists:
		for k: float in [0.0, 0.35, -0.35, 0.7, -0.7, 1.05, -1.05, 1.4, -1.4]:
			var p := origin + Vector3(sin(base + k), 0, cos(base + k)) * float(dd)
			if _spot_ok(p, avoid):
				p.y = terrain.height(p.x, p.z)
				return p
	var q := origin + dir * float(dists[0])
	q.y = terrain.height(q.x, q.z)
	Trace.line("overworld journey: no clear spot near %s" % str(origin))
	return q


func _spot_ok(p: Vector3, avoid: Array) -> bool:
	var p2 := Vector2(p.x, p.z)
	if _in_house(p2, 4.0):                     # 4 м: у стены стоят прилавки и ящики (овёс у конюшни)
		return false
	for t in gen.trees:
		var tp: Vector3 = t["p"]
		if p2.distance_to(Vector2(tp.x, tp.z)) < 3.0:
			return false
	for r in gen.rocks:
		var rp: Vector3 = r["p"]
		if p2.distance_to(Vector2(rp.x, rp.z)) < float(r["s"]) + 2.0:
			return false
	for a: Vector3 in avoid:
		if p2.distance_to(Vector2(a.x, a.z)) < 5.0:
			return false
	var y := terrain.height(p.x, p.z)
	if y < float(data.get("river", {}).get("water_y", 1.2)) + 0.5:
		return false
	for o: Vector2 in [Vector2(1.6, 0), Vector2(-1.6, 0), Vector2(0, 1.6), Vector2(0, -1.6)]:
		if absf(terrain.height(p.x + o.x, p.z + o.y) - y) > 0.8:
			return false
	return true


## Точка в доме (прямоугольник дома, расширенный на margin м).
func _in_house(p2: Vector2, margin: float) -> bool:
	for h in gen.houses:
		var rel: Vector2 = p2 - (h["c"] as Vector2)
		var yaw := float(h["yaw"])
		var lx := rel.dot(Vector2(cos(yaw), -sin(yaw)))
		var lz := rel.dot(Vector2(sin(yaw), cos(yaw)))
		if absf(lx) < float(h["w"]) * 0.5 + margin and absf(lz) < float(h["d"]) * 0.5 + margin:
			return true
	return false


## Видно ли b из a: рельеф ниже луча, и в первые 150 м луч не идёт сквозь дома (крыши не считаем — строго).
func _sees(a: Vector3, b: Vector3) -> bool:
	var flat := Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
	var n := maxi(2, int(flat / 3.0))
	for i in range(1, n):
		var t := float(i) / float(n)
		var q := a.lerp(b, t)
		if terrain.height(q.x, q.z) > q.y - 0.3:
			return false
		if flat * t < 150.0 and _in_house(Vector2(q.x, q.z), 0.5):
			return false
	return true


func _dungeon_cave() -> Dictionary:
	for cv in gen.caves:
		if CaveVestibule.is_dungeon(cv):
			return cv
	return {}


## Откуда идёт дым: вглубь холма от входа на journey.smoke.back м, у земли.
func _smoke_pos(cv: Dictionary) -> Vector3:
	var fc: Vector2 = cv["facing"]
	var p: Vector3 = cv["pos"] - Vector3(fc.x, 0, fc.y) * float(data.get("journey", {}).get("smoke", {}).get("back", 9.0))
	p.y = terrain.height(p.x, p.z) + 0.5
	return p


## Поворот вывески лицом к точке (доска — в плоскости XY узла).
func _yaw_to(from: Vector3, to: Vector3) -> float:
	return atan2(to.x - from.x, to.z - from.z)


## Столб дыма над пещерой, что ведёт в подземелье: ориентир «вижу — могу дойти» (дым жаровен Инкубатора).
func _build_cave_smoke() -> void:
	if ambience == null:
		return
	var sc: Dictionary = data.get("journey", {}).get("smoke", {})
	for cv in gen.caves:
		if not CaveVestibule.is_dungeon(cv):
			continue
		var p := _smoke_pos(cv)
		var sm := ambience._smoke()
		sm.name = "Дым-над-пещерой"
		sm.amount = int(sc.get("amount", 70))
		sm.lifetime = float(sc.get("lifetime", 16.0))
		sm.preprocess = sm.lifetime
		sm.visibility_range_end = 0.0                      # виден издалека — это ориентир
		sm.visibility_aabb = AABB(Vector3(-40, -2, -40), Vector3(80, 90, 80))
		var pm := sm.process_material as ParticleProcessMaterial
		pm.emission_sphere_radius = 1.4
		pm.initial_velocity_min = float(sc.get("speed_min", 2.6))
		pm.initial_velocity_max = float(sc.get("speed_max", 3.6))
		var s0 := float(sc.get("size_min", 9.0))
		var s1 := float(sc.get("size_max", 14.0))
		var avg := (s0 + s1) * 0.5
		(sm.draw_pass_1 as QuadMesh).size = Vector2(avg, avg)            # размер клуба — самим квадом (свой у каждого дыма)
		pm.scale_min = s0 / avg
		pm.scale_max = s1 / avg
		var wd := foliage_settings.wind_dir.normalized() if foliage_settings.wind_dir.length() > 0.01 else Vector2(1, 0)
		pm.gravity = Vector3(wd.x, 0, wd.y) * float(sc.get("drift", 0.35)) + Vector3(0, float(sc.get("lift", 0.15)), 0)   # без этого — земное притяжение, дым падает
		var col: Array = sc.get("color", [0.3, 0.28, 0.27, 0.8])          # тёмный дым жаровен: светлый тонет в дымке
		pm.color_ramp = FoliageAmbience._fade_ramp(Color(float(col[0]), float(col[1]), float(col[2]), float(col[3])))
		sm.position = p
		world_root.add_child(sm)
		Trace.line("overworld: smoke over dungeon cave %s at %s" % [str(cv.get("id", "")), str(p)])
		return
	Trace.line("overworld: no dungeon cave for smoke (%d caves)" % gen.caves.size())


## Деревянная вывеска на двух столбах с надписью с обеих сторон (как в деревне, World._build_signs).
func _sign(text: String, at: Vector3, yaw: float) -> Node3D:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.45, 0.31, 0.19)
	wood.roughness = 0.9
	var body := StaticBody3D.new()
	body.name = "Вывеска-" + text
	body.collision_layer = Player.LAYER_WORLD
	body.collision_mask = 0
	body.position = at
	body.rotation.y = yaw
	var sid := str(ModelFit.cfg().get("signpost", ""))
	if sid != "" and ModelOverrides.has(sid):         # своя модель вывески (этап 9): столбы — простые коробки, надпись — на доске
		return _model_sign(body, sid, text)
	for sx: float in [-1.25, 1.25]:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.14, 2.8, 0.14)
		post.mesh = pm
		post.material_override = wood
		post.position = Vector3(sx, 1.4, 0)
		body.add_child(post)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = pm.size
		cs.shape = bs
		cs.position = post.position
		body.add_child(cs)
	var board := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.9, 0.8, 0.1)
	board.mesh = bm
	board.material_override = wood
	board.position = Vector3(0, 2.35, 0)
	body.add_child(board)
	for s: float in [1.0, -1.0]:
		var lb := Label3D.new()
		lb.text = text
		lb.font_size = 64
		lb.pixel_size = 0.0062 if text.length() <= 18 else 0.0046
		lb.outline_size = 10
		lb.modulate = Color(1.0, 0.93, 0.75)
		lb.outline_modulate = Color(0.12, 0.07, 0.03)
		lb.double_sided = false
		lb.position = Vector3(0, 2.35, s * 0.12)
		lb.rotation.y = 0.0 if s > 0.0 else PI
		body.add_child(lb)
	return body


## Вывеска из своей модели: доска — по меркам модели (средняя полоса по ширине, выше 1,6 м), надпись с обеих сторон.
func _model_sign(body: StaticBody3D, sid: String, text: String) -> StaticBody3D:
	return _model_sign_static(body, sid, text)


static func _model_sign_static(body: StaticBody3D, sid: String, text: String) -> StaticBody3D:
	var inst := ModelOverrides.instance(sid)
	body.add_child(inst)
	BuildingKit.set_vis(inst, float(ModelFit.cfg().get("vis_prop", 120.0)))
	var full := ModelFit.aabb(sid)
	var board := ModelFit.aabb(sid, full.size.y * 0.55, INF, full.size.x * 0.3)
	for sx: float in [-1.0, 1.0]:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(0.2, full.size.y, 0.2)
		cs.shape = bs
		cs.position = Vector3(sx * (full.size.x * 0.5 - 0.25), full.size.y * 0.5, 0)
		body.add_child(cs)
	for s: float in [1.0, -1.0]:
		var lb := Label3D.new()
		lb.text = text
		lb.font_size = 64
		lb.pixel_size = 0.0062 if text.length() <= 18 else 0.0046
		lb.outline_size = 10
		lb.modulate = Color(1.0, 0.93, 0.75)
		lb.outline_modulate = Color(0.12, 0.07, 0.03)
		lb.double_sided = false
		lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART             # длинная надпись — в две строки по ширине доски
		lb.width = (full.size.x - 0.6) / lb.pixel_size
		var zf := full.end.z if s > 0.0 else full.position.z         # перед столбами (в стороны надпись не выходит)
		lb.position = Vector3(0, board.get_center().y, zf + s * 0.03)
		lb.rotation.y = 0.0 if s > 0.0 else PI
		body.add_child(lb)
	return body


## Герой вышел из подземелья: перед аркой сеней той пещеры, что ведёт вниз, лицом наружу.
func _from_dungeon() -> void:
	for cv in gen.caves:
		if not CaveVestibule.is_dungeon(cv):
			continue
		var p: Vector3 = cv["pos"]
		var fc: Vector2 = cv["facing"]
		var depth := float(CaveVestibule.cfg().get("depth", 7.0)) + float(CaveVestibule.cfg().get("max_shift", 3.5))
		var stand := p + Vector3(fc.x, 0, fc.y) * (depth + 2.5)
		_teleport(stand, stand + Vector3(fc.x, 0, fc.y) * 6.0)
		Trace.line("overworld from dungeon at %s" % str(stand))
		return


## Собрать мир заново по зерну (F1). Старый мир выбрасывается целиком — ручной сборки нет.
func regenerate(s: int) -> void:
	var t0 := Time.get_ticks_msec()
	if horse != null and horse.rider != null:
		horse.dismount()
	if world_root != null:
		world_root.queue_free()
	if horizon != null:
		horizon.queue_free()
	if foliage != null:
		foliage.queue_free()
		foliage = null
	_free_spawner()
	if far_cards != null:
		far_cards.queue_free()
		far_cards = null
	if ambience != null:
		ambience.queue_free()
		ambience = null
	seed_value = s
	gen = WorldGen.generate(data, s)
	terrain = gen.t
	foliage_field = null
	if foliage_mode == "new":
		foliage_field = FoliageField.build(gen, data, foliage_settings)
		_fol_ms["field"] = foliage_field.build_ms
		terrain.foliage = foliage_field          # подкраска земли под травой
	world_root = Node3D.new()
	world_root.name = "Мир_%d" % s
	add_child(world_root)
	_build_terrain()
	terrain.foliage = null                   # нужна только для краски земли; иначе рельеф и поле держат друг друга в памяти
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
		world_root.add_child(BuildingKit.build_cave_mouth(cv, terrain))
	var bcfg: Dictionary = data.get("bridges", {})
	for br in gen.bridges:
		world_root.add_child(BridgeKit.build(br, terrain, bcfg))
	var tt := Time.get_ticks_msec()
	if foliage_field != null:
		foliage = FoliageSystem.new().setup(foliage_field, foliage_settings, gen, data)
		add_child(foliage)
		world_root.add_child(NatureKit.build_trees(gen.trees, data.get("trees", {}), foliage.tree_material))
		_fol_ms["trees"] = Time.get_ticks_msec() - tt
		tt = Time.get_ticks_msec()
		world_root.add_child(NatureKit.build_bushes(foliage_field.bushes(), foliage.bush_material, foliage_settings.bush_range))
		_fol_ms["bushes"] = Time.get_ticks_msec() - tt
	else:
		world_root.add_child(NatureKit.build_trees(gen.trees, data.get("trees", {})))
	world_root.add_child(NatureKit.build_rocks(gen.rocks))
	_add_horse(stable_node)
	if foliage != null:
		foliage.horse = horse
		foliage.target = player
		ambience = FoliageAmbience.new().setup(foliage, world_root)
		add_child(ambience)
		far_cards = FoliageFarCards.new().setup(foliage)
		add_child(far_cards)
		_build_cave_smoke()
	spawner = SpawnDirector.new().setup(self, gen, ModelOverrides.cfg().get("spawn", {}))
	spawner.enabled = spawn_on and bool(spawner.cfg.get("enabled", true))
	add_child(spawner)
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
	Trace.line("overworld seed %d gen %d ms build %d ms houses %d bridges %d trees %d foliage %s" % [s, gen.total_ms(), build_ms,
		gen.houses.size(), gen.bridges.size(), gen.trees.size(), str(_fol_ms)])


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
		# объёмный туман и лучи солнца — только на «Шейдерпаке» (data/render.json → places.overworld.vfog);
		# дальний план — своя дымка (горизонт) и «зажатый» туман глубины
		env.volumetric_fog_enabled = bool(RenderRules.flags(str(Prefs.get_value("quality")))["outdoor_vfog"])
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
	var mat := WaterLook.material("lake")       # реки и озёра: data/render.json → water.lake (SHADERS_AND_POLISH.md)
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
const COMMANDS := ["lab_goto_horse", "lab_goto_next", "lab_regen", "lab_road_run", "lab_foliage_meadow", "lab_foliage_shore",
	"lab_foliage_forest", "lab_foliage_off", "lab_foliage_on", "lab_horse_meadow", "lab_cart", "lab_wind_storm",
	"lab_density_half", "lab_density_full", "lab_clear_here", "lab_spawn_on", "lab_spawn_off", "lab_goto_camp", "lab_goto_door",
	"lab_open_door", "lab_goto_cave", "lab_walk_chain", "lab_shoot_chain", "lab_far_view", "journey_goto_home", "journey_goto_cave_sign",
	"lab_look_bridge", "lab_look_lake"]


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
			"lab_foliage_meadow", "lab_foliage_shore", "lab_foliage_forest":
				_goto_foliage(c.trim_prefix("lab_foliage_"))
			"lab_foliage_off", "lab_foliage_on":
				if foliage != null:
					foliage.enabled = c == "lab_foliage_on"
			"lab_horse_meadow":
				_horse_meadow()
			"lab_cart":
				_spawn_cart()
			"lab_wind_storm":
				if foliage != null:
					foliage_settings.wind_strength = 1.15
					foliage_settings.gust_strength = 1.2
			"lab_density_half", "lab_density_full":     # как правка в инспекторе: трава пересоберётся через 0,5 с
				foliage_settings.density = 0.5 if c == "lab_density_half" else 1.0
			"lab_clear_here":                           # как открытие входа в пещеру: круг 4 м вокруг героя без травы
				if foliage != null:
					foliage.clear_area(player.global_position, 4.0)
			"lab_spawn_on", "lab_spawn_off":
				spawn_on = c == "lab_spawn_on"
				if spawner != null:
					spawner.enabled = spawn_on
			"lab_goto_camp":
				_goto_camp()
			"lab_goto_door":
				_goto_door()
			"lab_open_door":
				var dr := _nearest_door()
				if dr != null:
					dr.interact(player)
			"lab_goto_cave":
				_goto_cave()
			"lab_walk_chain":
				_walk_chain()
			"lab_shoot_chain":
				var ch := _nearest_chain()
				if ch != null:
					var mid := ch.global_position + Vector3.DOWN * ch.length() * 0.6
					SwingingChain.projectile_pass(get_tree(), mid + Vector3(-3, 0, 0.1), mid + Vector3(3, 0, 0.1), Vector3(24, 0, 0))
			"lab_far_view":
				_far_view()
			"lab_look_bridge":
				_look_bridge()
			"lab_look_lake":
				_look_lake()
			"journey_goto_home":                    # к вывеске «Деревня у холма», лицом к ней
				if _home_exit != Vector3.INF:
					var to := Vector3(gen.spawn.x - _home_exit.x, 0, gen.spawn.z - _home_exit.z)
					_teleport(_home_exit + to.normalized() * 2.2, _home_exit)
			"journey_goto_cave_sign":               # перед вывеской к пещере, лицом к дыму (вывеска и дым в кадре)
				if _cave_sign != Vector3.INF:
					var dir := Vector3(_cave_look.x - _cave_sign.x, 0, _cave_look.z - _cave_sign.z).normalized()
					_teleport(_cave_sign - dir * 4.0, _cave_look)


## Поле травы, по которому сейчас растёт трава (после пересборки F8 — новое).
func _field() -> FoliageField:
	return foliage.field if foliage != null else foliage_field


## Герой — на луг / к берегу / на опушку (место ищет поле травы), лицом к самой густой траве.
func _goto_foliage(kind: String) -> void:
	if _field() == null:
		return
	var near := Vector2(gen.spawn.x, gen.spawn.z)
	var p := _field().find_spot(kind, near)
	if p == Vector3.INF:
		Trace.line("lab foliage %s: места нет" % kind)
		return
	var look := p + Vector3(6, 0, 0)
	var best := -1.0
	for i in 8:
		var a := TAU * i / 8.0
		var q := p + Vector3(cos(a), 0, sin(a)) * 6.0
		var st := _field().site(q.x, q.z)
		var v := float(st.get("tall", 0.0)) + float(st.get("dens", 0.0)) if bool(st.get("ok", false)) else -1.0
		if v > best:
			best = v
			look = q
	_teleport(p, look)
	Trace.line("lab foliage %s at %s" % [kind, str(p)])


## Лошадь со всадником — на край луга, мордой через луг (галоп по высокой траве).
func _horse_meadow() -> void:
	if _field() == null or horse == null:
		return
	var p := _field().find_spot("meadow", Vector2(gen.spawn.x, gen.spawn.z))
	if p == Vector3.INF:
		return
	var yaw := 0.0
	var best := -1.0
	for i in 16:                             # направление, где впереди дольше всего трава и нет препятствий
		var a := TAU * i / 16.0
		var dir := Vector2(-sin(a), -cos(a))
		var run := 0.0
		for k in range(1, 13):
			var q := Vector2(p.x, p.z) + dir * k * 4.0
			var st := _field().site(q.x, q.y)
			if not bool(st.get("ok", false)) or terrain.is_busy(q.x, q.y) or terrain.slope(q.x, q.y) > 0.35:
				break
			run += float(st.get("tall", 0.0)) + 0.3
		if run > best:
			best = run
			yaw = a
	horse.global_position = Vector3(p.x, terrain.height(p.x, p.z) + 0.2, p.z)
	horse.facing = yaw
	horse.rotation.y = yaw
	horse.speed = 0.0
	horse.reset_physics_interpolation()
	if horse.rider != null:
		horse.rider.reset_physics_interpolation()
	if camera_rig != null:
		camera_rig.yaw = yaw
		camera_rig.snap()
	Trace.line("lab horse meadow at %s yaw %.0f" % [str(p), rad_to_deg(yaw)])


## Тележка-болванка перед камерой: едет поперёк кадра слева направо 12 с и приминает траву колёсами (FoliagePusher).
func _spawn_cart() -> void:
	var cart := LabCart.new()
	world_root.add_child(cart)
	var yaw := camera_rig.yaw if camera_rig != null else 0.0
	var f := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(-f.z, 0, f.x)
	cart.start(terrain, player.global_position + f * 7.0 - right * 6.0, right)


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


## Для сценариев (expect_game) и журнала: состояние травы вокруг героя.
func debug_level_state() -> Dictionary:
	var live := living_state() if player != null else {}
	if foliage == null:
		live["fol_enabled"] = false
		return live
	var st := foliage.debug_state()
	st.merge(live)
	if ambience != null:
		st["fol_smokes"] = ambience.smokes.size()
		st["fol_pollen"] = ambience.pollen.emitting and ambience.pollen.amount_ratio > 0.0
		st["fol_leaves"] = snappedf(ambience.leaves.amount_ratio if ambience.leaves.emitting else 0.0, 0.01)
	st["fol_density"] = foliage_settings.density
	var pt := 0.0                                # примятие под толкателями (колёса тележки и т.п.)
	for n in get_tree().get_nodes_in_group("foliage_pushers"):
		var p3 := (n as Node3D).global_position
		pt = maxf(pt, foliage.trample.strength_at(p3.x, p3.z))
	st["fol_pusher_trample"] = snappedf(pt, 0.01)
	return st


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
	if foliage != null:
		var fs := foliage.stats
		var st := _field().site(p.x, p.z)
		_panel.text += "\nтрава: кусков %d  пучков %d  в работе %d  кусок %.1f мс   густота %.2f  ветер %.2f   высокая %.2f  примято %.2f%s" % [
			int(fs["chunks"]), int(fs["instances"]), int(fs["jobs"]), float(fs["build_ms"]), foliage_settings.density,
			foliage_settings.wind_strength, float(st.get("tall", 0.0)), foliage.trample.strength_at(p.x, p.z),
			"" if foliage.enabled else "   (выключена)"]
	elif foliage_mode != "new":
		_panel.text += "\nтрава: %s" % ("старая (этап 5)" if foliage_mode == "old" else "выключена")
	var ls := living_state()
	_panel.text += "\nдвери %d (открыто %d)   цепи %d (качается %d)   дальних пятен %d" % [int(ls["doors"]), int(ls["doors_open"]),
		int(ls["chains"]), int(ls["chains_awake"]), int(ls.get("far_cards", 0))]
	if spawner != null:
		_panel.text += "\nвраги: %s   лагерей %d, бодрствует %d, разбито %d, живых %d" % ["вкл" if spawner.enabled else "выкл (F9)",
			int(ls["spawn_camps"]), int(ls["spawn_awake"]), int(ls["spawn_cleared"]), int(ls["spawn_alive"])]


func _unhandled_input(ev: InputEvent) -> void:
	if journey or not (ev is InputEventKey and ev.pressed and not ev.echo):
		return                                   # в игре F-клавиш испытаний нет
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
		KEY_F5:
			if foliage != null:
				foliage.enabled = not foliage.enabled
				Game.toast.emit("Трава " + ("есть" if foliage.enabled else "выключена"))
		KEY_F7:
			if foliage != null:
				Game.toast.emit("Ветер: " + foliage.cycle_wind())
		KEY_F9:
			spawn_on = not spawn_on
			if spawner != null:
				spawner.enabled = spawn_on
			Game.toast.emit("Враги " + ("есть" if spawn_on else "выключены"))
		KEY_F8:
			if foliage != null:
				var steps := [1.0, 0.5, 1.5]
				var i := 0
				for k in steps.size():
					if absf(foliage_settings.density - steps[k]) < 0.01:
						i = k
				foliage_settings.density = steps[(i + 1) % steps.size()]
				Game.toast.emit("Густота травы ×%.1f" % foliage_settings.density)


# ---------------------------------------------------------------- живой мир: двери, сени, цепи, враги

func _free_spawner() -> void:
	if spawner == null:
		return
	for c in spawner.camps:
		for e in c.get("nodes", []):
			if e != null and is_instance_valid(e):
				enemies.erase(e)
				(e as Node).queue_free()
	spawner.queue_free()
	spawner = null


func _doors() -> Array:
	return get_tree().get_nodes_in_group("interactable").filter(func(n: Node) -> bool: return n is HingedDoor)


func _nearest_door(only_unlocked: bool = true) -> HingedDoor:
	var best: HingedDoor = null
	var bd := INF
	for n in _doors():
		var dr := n as HingedDoor
		if only_unlocked and dr.locked:
			continue
		var d := dr.global_position.distance_to(player.global_position)
		if d < bd:
			bd = d
			best = dr
	return best


func _nearest_chain() -> SwingingChain:
	var best: SwingingChain = null
	var bd := INF
	for n in get_tree().get_nodes_in_group(SwingingChain.GROUP):
		var d := (n as Node3D).global_position.distance_to(player.global_position)
		if d < bd:
			bd = d
			best = n as SwingingChain
	return best


## Герой — перед дверью ближайшего к точке появления дома (2,6 м от проёма), лицом к ней.
func _goto_door() -> void:
	var best: HingedDoor = null
	var bd := INF
	for n in _doors():
		var dr := n as HingedDoor
		if dr.locked:
			continue
		var d := dr.global_position.distance_to(gen.spawn)
		if d < bd:
			bd = d
			best = dr
	if best == null:
		return
	var out := best.global_basis.z.normalized()
	_teleport(best.global_position + out * 2.6, best.global_position)
	Trace.line("lab door %s" % str(best.get_parent().name))


## Герой — перед аркой сеней первой пещеры (снаружи, 3 м), лицом внутрь.
func _goto_cave() -> void:
	if gen.caves.is_empty():
		return
	var cv: Dictionary = gen.caves[0]
	var p: Vector3 = cv["pos"]
	var fc: Vector2 = cv["facing"]
	var depth := float(CaveVestibule.cfg().get("depth", 7.0)) + float(CaveVestibule.cfg().get("max_shift", 3.5))
	var stand := p + Vector3(fc.x, 0, fc.y) * (depth + 3.0)
	_teleport(stand, p)
	Trace.line("lab cave %s at %s" % [str(cv["id"]), str(p)])


## Герой — в 1,3 м перед ближайшей цепью (по оси сеней), лицом к ней: дальше сценарий ведёт его сквозь цепь.
func _walk_chain() -> void:
	var ch := _nearest_chain()
	if ch == null:
		return
	var cp := ch.global_position
	var fwd: Vector3 = (ch.get_parent() as Node3D).global_basis.z.normalized() if ch.get_parent() is Node3D else Vector3.BACK
	var stand := cp + fwd * 1.3
	var floor_y := cp.y - ch.length() - 1.0
	var q := PhysicsRayQueryParameters3D.create(Vector3(stand.x, cp.y - 0.3, stand.z), Vector3(stand.x, cp.y - 8.0, stand.z), Player.LAYER_WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		floor_y = (hit["position"] as Vector3).y
	if horse != null and horse.rider != null:
		horse.dismount()
	player.global_position = Vector3(stand.x, floor_y + 0.2, stand.z)
	player.velocity = Vector3.ZERO
	var yaw := atan2(fwd.x, fwd.z)                  # спиной к выходу — лицом к цепи
	player.facing_yaw = yaw
	player.rotation.y = yaw
	player.reset_physics_interpolation()
	if camera_rig != null:
		camera_rig.yaw = yaw + 0.5
		camera_rig.snap()


## Герой — у ближайшего к точке появления лагеря: на ~0,8 activate_dist, лицом к лагерю.
func _goto_camp() -> void:
	if spawner == null or spawner.camps.is_empty():
		return
	var c := spawner.nearest_camp(Vector2(gen.spawn.x, gen.spawn.z))
	var cc: Vector2 = c["c"]
	var want := float(spawner.cfg.get("activate_dist", 55.0)) * 0.8
	var stand := _stand_near(Vector3(cc.x, float(c["y"]), cc.y), want)
	var s2 := Vector2(stand.x, stand.z)
	if SpawnRules.in_zone(s2, spawner.zones) != "" or s2.distance_to(cc) > float(spawner.cfg.get("activate_dist", 55.0)):
		var away := (s2 - cc).normalized() if s2.distance_to(cc) > 1.0 else Vector2(1, 0)
		s2 = cc + away * want
		stand = Vector3(s2.x, 0, s2.y)
	_teleport(stand, Vector3(cc.x, float(c["y"]), cc.y))
	Trace.line("lab camp %s (%s) d=%.0f" % [str(c["id"]), str(c["site"]), s2.distance_to(cc)])


## С возвышенности — на дальние луга (снимок дальних пятен травы): перебор мест через 40 м и 8 направлений; лучшее —
## где в секторе 50–150 м больше всего высокой травы и откуда смотреть сверху. Направление — по нему, камера чуть вниз.
## Вид на мост через реку с берега (снимки воды: блики, пена у опор, отражения — SHADERS_AND_POLISH.md).
func _look_bridge() -> void:
	for br in gen.bridges:
		if str(br["over"]) != "river":
			continue
		var a: Vector3 = br["a"]
		var b: Vector3 = br["b"]
		var mid := (a + b) * 0.5
		var along := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
		var side := Vector3(-along.z, 0, along.x)
		for s in [1.0, -1.0]:
			var stand: Vector3 = a - along * 3.0 + side * float(s) * 11.0      # берег у начала моста, сбоку от него
			if terrain.water_at(stand.x, stand.z) < terrain.height(stand.x, stand.z):
				_teleport(stand, mid)
				Trace.line("lab look bridge at %s" % str(stand))
				return
	Trace.line("lab look bridge: моста через реку нет")


## Вид на озеро с берега: ближайшая к городу точка суши у воды, лицом к воде.
func _look_lake() -> void:
	var best := Vector3.INF
	var best_d := INF
	var x := -gen.play
	while x <= gen.play:
		var z := -gen.play
		while z <= gen.play:
			var h := terrain.height(x, z)
			if terrain.water_at(x, z) > h + 1.0:
				for k in 8:
					var a := TAU * k / 8.0
					var q := Vector3(x + cos(a) * 14.0, 0, z + sin(a) * 14.0)
					var hq := terrain.height(q.x, q.z)
					if terrain.water_at(q.x, q.z) < hq and terrain.slope(q.x, q.z) < 0.4 and not terrain.is_busy(q.x, q.z):
						var d := Vector2(q.x - gen.spawn.x, q.z - gen.spawn.z).length()
						if d < best_d:
							best_d = d
							best = q
							best.y = hq
			z += 12.0
		x += 12.0
	if best == Vector3.INF:
		Trace.line("lab look lake: воды нет")
		return
	var look := best
	for k in 8:
		var a := TAU * k / 8.0
		var q := best + Vector3(cos(a), 0, sin(a)) * 14.0
		if terrain.water_at(q.x, q.z) > terrain.height(q.x, q.z) + 0.5:
			look = q
			break
	_teleport(best, look)
	Trace.line("lab look lake at %s" % str(best))


func _far_view() -> void:
	var f := _field()
	if f == null:
		return
	var s := foliage.settings if foliage != null else FoliageSettings.new()
	var best := Vector3.INF
	var best_dir := Vector2(0, -1)
	var best_score := -INF
	var x := -gen.play
	while x <= gen.play:
		var z := -gen.play
		while z <= gen.play:
			var h := terrain.height(x, z)
			if terrain.water_at(x, z) < h and terrain.slope(x, z) < 0.45 and not terrain.is_busy(x, z):
				for k in 8:
					var a := TAU * k / 8.0
					var d := Vector2(cos(a), sin(a))
					var tall := 0
					var drop := 0.0
					for i in 12:
						var q := Vector2(x, z) + d * lerpf(55.0, 145.0, i / 11.0)
						var si := f.site(q.x, q.y)
						if bool(si.get("ok", false)) and float(si.get("tall", 0.0)) >= s.far_min_tall:
							tall += 1
						drop += h - terrain.height(q.x, q.y)
					var score := tall + clampf(drop / 12.0, -10.0, 15.0) * 0.4
					if tall >= 4 and score > best_score:
						best_score = score
						best = Vector3(x, h, z)
						best_dir = d
			z += 40.0
		x += 40.0
	if best == Vector3.INF:
		return
	_teleport(best, best + Vector3(best_dir.x, 0, best_dir.y) * 100.0)
	if camera_rig != null:
		camera_rig.pitch = -0.22
		camera_rig.snap()
	Trace.line("lab far view %s score %.1f" % [str(best), best_score])


func living_state() -> Dictionary:
	var st := {}
	var doors := _doors()
	var open := 0
	for n in doors:
		if (n as HingedDoor).is_open:
			open += 1
	st["doors"] = doors.size()
	st["doors_open"] = open
	var nd := _nearest_door(false)
	st["door_amount"] = snappedf(nd.amount, 0.01) if nd != null else 0.0
	st["door_near_d"] = snappedf(nd.global_position.distance_to(player.global_position), 0.1) if nd != null else -1.0
	# с какой стороны проёма герой: > 0 — снаружи (ось +Z двери смотрит на улицу), < 0 — внутри сеней
	st["door_side"] = snappedf((player.global_position - nd.global_position).dot(nd.global_basis.z.normalized()), 0.01) if nd != null else 0.0
	var chains := get_tree().get_nodes_in_group(SwingingChain.GROUP)
	var awake := 0
	var hits := 0
	var swing := 0.0
	for n in chains:
		var ch := n as SwingingChain
		if not ch.asleep:
			awake += 1
		hits += ch.hits
		swing = maxf(swing, ch.swing_deg)
	st["chains"] = chains.size()
	st["chains_awake"] = awake
	st["chain_hits"] = hits
	st["chain_swing"] = snappedf(swing, 0.1)
	if spawner != null:
		var ss := spawner.debug_state()
		for k in ss:
			st["spawn_" + str(k)] = ss[k]
		st["spawn_in_zones"] = spawner.enemies_in_zones()
		st["spawn_enabled"] = spawner.enabled
	if far_cards != null:
		st["far_cards"] = far_cards.count
	return st

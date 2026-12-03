class_name CharacterLab
extends Level
## Лаборатория персонажа (CHARACTER_PIPELINE.md §9): открыть scenes/test/character_lab.tscn и нажать F6,
## или запустить игру с «-- --level=lab». Всё строится кодом на ровной площадке с сеткой 1 м.
##
##   север (−Z) ┌ враги на новых телах: лёгкий разбойник и громила (z ≈ −24)
##              │ алтарь Наследника (круг 1) и печать (круг 2) слева, z ≈ −14
##              │ возчик с тележкой стоит (z ≈ −5) и ходит поперёк с обходом бочки (z ≈ −8,5); ящики, бочки, тележка, проход 1 м
##              │ линейка тел (слева, x ≈ −9) и полоса прыжков (справа, x ≈ 5…15)
##   юг  (+Z)   └ герой (0, 0, 6)
##
## Клавиши лаборатории: F1 — открыть все ветки развития / сбросить; F2 — +100 опыта; F3 — показать формы столкновений;
## F4 — враги стоят / дерутся. Обычные клавиши героя + C прыжок, R рывок.

const SPAWN := Vector3(0.0, 0.0, 6.0)
const HERO_KEYS := "C — прыжок (в воздухе ещё раз — второй, если открыт)   R — рывок (со щитом тоже)   Пробел — перекат\nЛКМ — удар   ПКМ — щит   Tab — захват цели   E — алтарь\nF1 — все ветки / сброс   F2 — +100 опыта   F3 — формы столкновений   F4 — враги стоят/дерутся"

var _panel: Label
var _shapes_on := false
var _debug_meshes: Array = []
var _enemies_frozen := true
var carter: Npc
var altar: ArchitectAltar
var seal_altar: ArchitectAltar


func build_level(_spawn: String = "") -> Level:
	return build()


func build() -> CharacterLab:
	name = "CharacterLab"
	id = "lab"
	Game.reset(true)
	init_combat()
	_add_lab_enemy_kinds()
	_build_environment()
	_build_ground()
	_build_lineup()
	_build_jump_course()
	_build_props()
	_build_heir()
	add_player(SPAWN, 0.0)
	_spawn_enemies()
	_build_panel()
	Fx.prewarm(self)
	return self


func ground_y(_x: float, _z: float) -> float:
	return 0.0


# ---------------------------------------------------------------- свет, земля

## Без объёмного тумана и SDFGI: лаборатория — чтобы судить о силуэтах, дымка на 10–15 м их «стирает».
func wants_sdfgi() -> bool:
	return false


func apply_prefs() -> void:
	super.apply_prefs()
	if env != null:
		env.volumetric_fog_enabled = false
		env.fog_enabled = false


func _build_environment() -> void:
	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.3, 0.5, 0.82)
	sky_mat.sky_horizon_color = Color(0.78, 0.83, 0.88)
	sky_mat.ground_horizon_color = Color(0.6, 0.62, 0.6)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ssao_enabled = true
	use_environment(env)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-42.0, 32.0, 0.0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)


## Площадка 60×60 м с клеткой 1 м (силуэт и прыжки читаются по сетке).
func _build_ground() -> void:
	var body := StaticBody3D.new()
	body.name = "Площадка"
	body.collision_layer = Player.LAYER_WORLD
	add_child(body)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	mi.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _grid_texture()
	mat.uv1_scale = Vector3(60, 60, 1)
	mat.roughness = 0.95
	mi.material_override = mat
	body.add_child(mi)
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(60, 1, 60)
	col.shape = bs
	col.position.y = -0.5
	body.add_child(col)


static func _grid_texture() -> ImageTexture:
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	img.fill(Color(0.5, 0.53, 0.48))
	for i in 64:
		for w in 2:
			img.set_pixel(i, w, Color(0.36, 0.38, 0.34))
			img.set_pixel(w, i, Color(0.36, 0.38, 0.34))
	var t := ImageTexture.create_from_image(img)
	return t


func _block(pos: Vector3, size: Vector3, col: Color, title: String = "") -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = title if title != "" else "Блок"
	body.collision_layer = Player.LAYER_WORLD
	body.position = pos
	add_child(body)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.9
	mi.material_override = m
	mi.position.y = size.y * 0.5
	body.add_child(mi)
	body.add_child(Prop.box_shape(size))
	return body


func _label(text: String, pos: Vector3, size: int = 48) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.outline_size = 10
	l.pixel_size = 0.004
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position = pos
	add_child(l)


# ---------------------------------------------------------------- линейка тел

## Новые тела (герой, разбойник, громила) и прежний герой KayKit рядом; столбики — высота в головах героя.
func _build_lineup() -> void:
	var x0 := -12.0
	var who := [["hero", "Наследник"], ["grunt", "Разбойник"], ["brute", "Громила"], ["kaykit", "Прежний герой"]]
	for i in who.size():
		var v := ActorView.new()
		v.name = "Линейка_" + str(who[i][0])
		add_child(v)
		var x := x0 + i * 1.9
		if who[i][0] == "kaykit":
			v.setup("res://assets/kaykit/adventurers/characters/Knight.glb", 2.15, 180.0)
			v.show_items(["1H_Sword", "Badge_Shield"])
			v.set_proportions(ActorView.body_scales("slim", {"head": 0.85}))
		else:
			var pr := CharRig.profile(str(who[i][0]))
			v.setup("char:" + str(who[i][0]), float(pr.get("height", 1.75)), 180.0)
		v.position = Vector3(x, 0.0, 0.0)
		v.rotation.y = PI          # лицом к герою, который стоит на юге
		v.play("Sword_Idle" if v.has_clip("Sword_Idle") else "Idle", 0.0)
		_label(str(who[i][1]), Vector3(x, 2.7, 0.0), 40)
	var head := float(CharRig.profile("hero").get("shape", {}).get("head", [0, 0.6, 0])[1])
	for k in 5:
		var post := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.06, head - 0.02, 0.06)
		post.mesh = bm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.9, 0.75, 0.3) if k % 2 == 0 else Color(0.25, 0.25, 0.28)
		post.material_override = m
		post.position = Vector3(x0 - 1.0, head * k + head * 0.5, 0.0)
		add_child(post)
	_label("1 голова героя = %.2f м" % head, Vector3(x0 - 1.0, head * 5 + 0.3, 0.0), 32)


# ---------------------------------------------------------------- полоса прыжков

## Ступени 0,5 / 1,0 / 1,5 м, провал 2,5 м, уступ 1,8 м (обычный прыжок — 1,1 м, так что только вторым).
func _build_jump_course() -> void:
	var c := Color(0.62, 0.55, 0.45)
	_block(Vector3(5.0, 0, 2.0), Vector3(2, 0.5, 2), c, "Ступень_0_5")
	_block(Vector3(7.5, 0, 2.0), Vector3(2, 1.0, 2), c, "Ступень_1_0")
	_block(Vector3(10.0, 0, 2.0), Vector3(2, 1.0, 2), c.darkened(0.1), "Ступень_1_0б")
	_block(Vector3(14.0, 0, 2.0), Vector3(3, 1.0, 2), c, "За_провалом")      # провал 2,5 м между 11 и 12,5
	_block(Vector3(18.5, 0, 1.25), Vector3(3, 1.8, 3.5), c.darkened(0.2), "Уступ_1_8")   # обычный прыжок — 1,1 м
	_label("прыжки: 0,5 / 1,0 м, провал 2,5 м, уступ 1,8 м — вторым прыжком", Vector3(11.5, 3.4, 2.0), 30)
	_block(Vector3(5.0, 0, -3.0), Vector3(2, 1.5, 2), c.darkened(0.3), "Ступень_1_5")
	_block(Vector3(2.0, 0, -3.0), Vector3(2, 0.3, 2), c.lightened(0.15), "Бордюр_0_3")   # ступенька без прыжка (до 0,38 м)
	_label("бордюр 0,3 м — заходи без прыжка", Vector3(2.0, 1.2, -3.0), 26)


# ---------------------------------------------------------------- тележка, ящики, узкий проход

func _build_props() -> void:
	carter = Npc.new()
	add_child(carter)
	carter.setup({"id": "lab_carter", "name": "Возчик (проверка тележки)", "dialogue": "res://dialogue/carter.dtl", "cart": "goods",
		"model": "res://assets/kaykit/adventurers/characters/Barbarian.glb", "items": [], "body": "lean"})
	carter.place(Vector3(-7.0, 0.0, -8.5), -PI * 0.5)
	carter.path = [Vector3(-7.0, 0.0, -8.5), Vector3(9.0, 0.0, -8.5)]
	_label("житель с тележкой: тележка твёрдая, перед бочкой ждёт и обходит", Vector3(0.0, 3.0, -8.5), 28)
	# бочка прямо на пути возчика — обход
	var block_barrel := StaticBody3D.new()
	block_barrel.name = "Бочка_на_пути"
	block_barrel.collision_layer = Player.LAYER_WORLD
	block_barrel.position = Vector3(4.5, 0.0, -8.5)
	add_child(block_barrel)
	block_barrel.add_child(Prop.model("barrel_large.gltf.glb", 1.0))
	block_barrel.add_child(Prop.box_shape(Vector3(0.9, 1.1, 0.9)))
	# стоящий житель с тележкой поперёк дороги героя (проверка «тележка не проходит сквозь героя»)
	var parked := Npc.new()
	add_child(parked)
	parked.setup({"id": "lab_parked", "name": "Возчик на привале", "dialogue": "res://dialogue/carter.dtl", "cart": "logs",
		"model": "res://assets/kaykit/adventurers/characters/Barbarian.glb", "items": [], "body": "lean"})
	parked.place(Vector3(-4.5, 0.0, -5.0), -PI * 0.5)
	# стоячая тележка (без жителя) — коробка-форма по габариту
	var cart := _block(Vector3(3.0, 0, -10.5), Vector3(1.3, 0.9, 1.6), Color(0.52, 0.36, 0.22), "Тележка_стоит")
	cart.rotation.y = 0.4
	# ящики и бочки: узкий проход 1,0 м (капсула героя — 0,64 м)
	for p in [Vector3(-2.2, 0, -11.0), Vector3(-0.2, 0, -11.0)]:
		var b := Prop.model("box_large.gltf.glb", 1.0)
		var body := StaticBody3D.new()
		body.name = "Ящик"
		body.collision_layer = Player.LAYER_WORLD
		body.position = p
		add_child(body)
		body.add_child(b)
		body.add_child(Prop.box_shape(Vector3(1.0, 1.0, 1.0)))
	for p in [Vector3(1.6, 0, -12.5), Vector3(2.4, 0, -13.2)]:
		var br := Prop.model("barrel_large.gltf.glb", 1.0)
		var body2 := StaticBody3D.new()
		body2.name = "Бочка"
		body2.collision_layer = Player.LAYER_WORLD
		body2.position = p
		add_child(body2)
		body2.add_child(br)
		var cs := CollisionShape3D.new()
		var cy := CylinderShape3D.new()
		cy.radius = 0.45
		cy.height = 1.1
		cs.shape = cy
		cs.position.y = 0.55
		body2.add_child(cs)
	_label("проход 1 м", Vector3(-1.2, 1.6, -11.0), 28)


# ---------------------------------------------------------------- Наследник: алтарь и печать

func _build_heir() -> void:
	altar = ArchitectAltar.new()
	add_child(altar)
	altar.setup({"id": "lab_altar", "tier": 1, "glyphs": 4, "flag": "lab_altar_read"})
	altar.position = Vector3(-8.0, 0.0, -15.0)
	_label("алтарь архитектора (круг 1) — E", Vector3(-8.0, 2.4, -15.0), 30)
	seal_altar = ArchitectAltar.new()
	add_child(seal_altar)
	seal_altar.setup({"id": "lab_seal", "tier": 2, "glyphs": 6, "kind": "seal", "flag": "lab_seal_open"})
	seal_altar.position = Vector3(-4.0, 0.0, -15.0)
	seal_altar.door = _block(Vector3(-4.0, 0, -17.5), Vector3(3.0, 2.6, 0.5), Color(0.38, 0.4, 0.46), "Печать")
	_label("печать (круг 2: ветка «Наследие» → «Голос камня»)", Vector3(-4.0, 3.2, -16.5), 28)


# ---------------------------------------------------------------- враги на новых телах

## Типы для лаборатории — копии нынешних (поведение и тайминги из combat.json), тело — своё (char:).
func _add_lab_enemy_kinds() -> void:
	var defs: Dictionary = combat.get("enemies", {})
	var pairs := {"lab_grunt": ["swordsman", "grunt"], "lab_brute": ["brute", "brute"]}
	for k in pairs.keys():
		var base: String = pairs[k][0]
		if not defs.has(base):
			continue
		var d: Dictionary = (defs[base] as Dictionary).duplicate(true)
		var body: String = pairs[k][1]
		d.erase("look")
		d.erase("items")
		d["model"] = "char:" + body
		d["height"] = float(CharRig.profile(body).get("height", 1.75))
		defs[k] = d


func _spawn_enemies() -> void:
	spawn_enemy("lab_grunt", "Разбойник", Vector3(2.0, 0.0, -24.0), 0.0)
	spawn_enemy("lab_brute", "Громила", Vector3(-3.0, 0.0, -26.0), 0.0)
	_freeze_enemies(true)


func _freeze_enemies(on: bool) -> void:
	_enemies_frozen = on
	for e in enemies:
		if is_instance_valid(e):
			if "frozen" in e:              # штатная заморозка врага: стоит и дышит, удар принимает (Т-позы нет)
				e.set("frozen", on)


# ---------------------------------------------------------------- панель и клавиши лаборатории

func _build_panel() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	_panel = Label.new()
	_panel.position = Vector2(16, 160)    # ниже плашки подсказок (она до y≈145)
	_panel.add_theme_font_size_override("font_size", 15)
	_panel.add_theme_color_override("font_outline_color", Color.BLACK)
	_panel.add_theme_constant_override("outline_size", 6)
	layer.add_child(_panel)


func _process(dt: float) -> void:
	super._process(dt)
	if _panel == null or player == null:
		return
	var st := player.debug_state()
	var d := ProgressionRules.data()
	var pg: Dictionary = Game.progress
	_panel.text = "ЛАБОРАТОРИЯ ПЕРСОНАЖА\n%s\n\nсостояние %s   клип %s\nна земле %s   скорость %.1f   вверх %.1f   прыжок %s (в воздухе %d)\nсжатие %.2f   сальто %s   неуязвим %s\nопыт %d   уровень %d   свободных очков %d\nоткрыто: %s\nвторой прыжок %s   рывок в воздухе %s   круг Наследника %d\nвраги: %s" % [
		HERO_KEYS, st["state"], st["clip"], "да" if st["on_floor"] else "нет", float(st["speed"]), float(st["vy"]), st["jump"],
		int(st["air_jumps"]), float(st["squash"]), "да" if st["flip"] else "нет", "да" if st["invulnerable"] else "нет",
		int(pg.get("xp", 0)), ProgressionRules.level_for_xp(d, int(pg.get("xp", 0))), ProgressionRules.free_points(d, pg),
		", ".join(PackedStringArray(pg.get("unlocked", []))) if not (pg.get("unlocked", []) as Array).is_empty() else "ничего",
		"да" if int(player.stat("air_jumps", 0)) > 0 else "нет", "да" if bool(player.stat("air_dash", false)) else "нет",
		int(player.stat("heir_rank", 1)), "стоят (F4)" if _enemies_frozen else "дерутся"]


func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	match (ev as InputEventKey).physical_keycode:
		KEY_F1:
			toggle_all_branches()
		KEY_F2:
			Game.add_xp(100)
		KEY_F3:
			toggle_shapes()
		KEY_F4:
			_freeze_enemies(not _enemies_frozen)


## Все узлы всех веток (опыта хватает) — или сброс. Для проверки прыжков, рывка в воздухе и печати.
func toggle_all_branches() -> void:
	var d := ProgressionRules.data()
	if (Game.progress.get("unlocked", []) as Array).is_empty():
		Game.progress["xp"] = 99999
		for br in d.get("branches", []):
			for n in br.get("nodes", []):
				ProgressionRules.unlock(d, Game.progress, str(n["id"]))
	else:
		Game.progress = {"xp": 0, "unlocked": []}
	Game.changed.emit()


## Полупрозрачные формы столкновений всех тел площадки (капсулы героя и врагов, коробки, тележка).
func toggle_shapes() -> void:
	_shapes_on = not _shapes_on
	for m in _debug_meshes:
		if is_instance_valid(m):
			m.queue_free()
	_debug_meshes.clear()
	if not _shapes_on:
		return
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.2, 0.6, 0.28)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for cs_n in find_children("*", "CollisionShape3D", true, false):
		var cs := cs_n as CollisionShape3D
		var mesh: Mesh = null
		if cs.shape is BoxShape3D:
			var bm := BoxMesh.new()
			bm.size = (cs.shape as BoxShape3D).size
			mesh = bm
		elif cs.shape is CapsuleShape3D:
			var cm := CapsuleMesh.new()
			cm.radius = (cs.shape as CapsuleShape3D).radius
			cm.height = (cs.shape as CapsuleShape3D).height
			mesh = cm
		elif cs.shape is CylinderShape3D:
			var cy := CylinderMesh.new()
			cy.top_radius = (cs.shape as CylinderShape3D).radius
			cy.bottom_radius = cy.top_radius
			cy.height = (cs.shape as CylinderShape3D).height
			mesh = cy
		if mesh == null or (cs.shape is BoxShape3D and (cs.shape as BoxShape3D).size.x >= 50.0):
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cs.add_child(mi)
		_debug_meshes.append(mi)

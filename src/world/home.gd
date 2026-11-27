class_name Home
extends Level
## Дом героя (отзыв 27.11 ночью: «свой дом, ходить внутри, сундук, есть, спать, улучшать за деньги»).
## Комната 12×8 м из деталей KayKit Dungeon (CC0): кровать — спать до утра (сохранение игры), сундук — разложить вещи,
## стол — поесть, доска у двери — улучшить дом. Уровни дома (Game.house_level): 2 — камин, ковёр, полка для зелий;
## 3 — кладовая (каждое утро на столе свежий хлеб), трофеи на стене. Дверь — обратно в город.

const KD := "res://assets/kaykit/dungeon/"
const W := 12.0
const D := 8.0
const H := 4.0

var storage: StoragePanel


func build_level(spawn: String = "") -> Level:
	name = "Home"
	id = "home"
	init_combat()
	_environment()
	_room()
	_furniture()
	var at := Vector3(0.0, 0.05, D * 0.5 - 1.4)
	var yaw := 0.0
	if spawn == "bed":
		at = Vector3(-3.2, 0.05, -1.2)
		yaw = PI * 0.5
	add_player(at, yaw)
	var layer := CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	storage = StoragePanel.new()
	layer.add_child(storage)
	Audio.set_zone("outdoor")
	Audio.music("village")
	if not Game.has_flag("seen_home"):
		Game.set_flag("seen_home")
		hud.banner("Твой дом", 2.5)
	return self


func _environment() -> void:
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.02, 0.015, 0.01)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.45, 0.36)
	e.ambient_light_energy = 0.35
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = 1.05
	e.glow_enabled = true
	e.glow_intensity = 0.4
	e.ssao_enabled = true
	e.adjustment_enabled = true
	use_environment(e)
	lamp(Vector3(-1.0, 3.2, -1.0), Color(1.0, 0.72, 0.42), 2.2, 9.0, true)
	lamp(Vector3(3.6, 1.8, -1.6), Color(1.0, 0.7, 0.38), 1.2, 5.0)
	# дневной свет из окон (днём ярче, ночью — лунный)
	var day := 1.0 - smoothstep(18.0, 21.0, Game.clock) if Game.clock >= 6.0 else 0.0
	var win := OmniLight3D.new()
	win.light_color = Color(0.75, 0.85, 1.0) if day > 0.3 else Color(0.4, 0.5, 0.8)
	win.light_energy = lerpf(0.3, 1.6, day)
	win.omni_range = 9.0
	win.position = Vector3(W * 0.5 - 1.0, 2.6, 0.5)
	add_child(win)


func _piece(file: String, pos: Vector3, yaw_deg: float = 0.0, sc: float = 1.0) -> Node3D:
	var path := KD + file
	if not ResourceLoader.exists(path):
		push_warning("нет детали дома: " + file)
		return Node3D.new()
	var n := (load(path) as PackedScene).instantiate() as Node3D
	n.position = pos
	n.rotation.y = deg_to_rad(yaw_deg)
	n.scale = Vector3.ONE * sc
	add_child(n)
	return n


func _room() -> void:
	var body := StaticBody3D.new()
	body.name = "Стены"
	body.collision_layer = Player.LAYER_WORLD
	body.collision_mask = 0
	add_child(body)
	# пол — доски (KayKit: плитка 4×4 м)
	for ix in 3:
		for iz in 2:
			_piece("floor_wood_large.gltf.glb", Vector3(-4.0 + ix * 4.0, 0.0, -2.0 + iz * 4.0))
	body.add_child(_box_col(Vector3(W, 0.4, D), Vector3(0, -0.2, 0)))
	# стены по краю: север глухой, с окнами на восток и запад, на юге — дверь
	for ix in 3:
		_piece("wall.gltf.glb", Vector3(-4.0 + ix * 4.0, 0.0, -D * 0.5), 0.0)
	_piece("wall.gltf.glb", Vector3(-4.0, 0.0, D * 0.5), 180.0)
	_piece("wall_doorway.glb", Vector3(0.0, 0.0, D * 0.5), 180.0)
	_piece("wall.gltf.glb", Vector3(4.0, 0.0, D * 0.5), 180.0)
	for iz in 2:
		_piece("wall_window_open.gltf.glb" if iz == 0 else "wall.gltf.glb", Vector3(-W * 0.5, 0.0, -2.0 + iz * 4.0), 90.0)
		_piece("wall_window_open.gltf.glb" if iz == 1 else "wall.gltf.glb", Vector3(W * 0.5, 0.0, -2.0 + iz * 4.0), -90.0)
	body.add_child(_box_col(Vector3(W, H, 0.6), Vector3(0, H * 0.5, -D * 0.5)))
	body.add_child(_box_col(Vector3(W, H, 0.6), Vector3(0, H * 0.5, D * 0.5 + 0.2)))
	body.add_child(_box_col(Vector3(0.6, H, D), Vector3(-W * 0.5, H * 0.5, 0)))
	body.add_child(_box_col(Vector3(0.6, H, D), Vector3(W * 0.5, H * 0.5, 0)))
	# потолок-балки
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.32, 0.22, 0.14)
	wood.roughness = 0.9
	var ceil := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(W, 0.2, D)
	ceil.mesh = cm
	ceil.material_override = wood
	ceil.position = Vector3(0, H, 0)
	add_child(ceil)
	for i in 4:
		var beam := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.3, 0.3, D)
		beam.mesh = bm
		beam.material_override = wood
		beam.position = Vector3(-4.5 + i * 3.0, H - 0.25, 0)
		add_child(beam)
	# выход в город
	var x := LevelExit.new()
	add_child(x)
	x.setup("Дверь-дома", "world", "home", false, "Выйти в город")
	x.position = Vector3(0.0, 0.0, D * 0.5 - 0.6)


func _box_col(size: Vector3, pos: Vector3) -> CollisionShape3D:
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	c.shape = b
	c.position = pos
	return c


func _furniture() -> void:
	var lvl := Game.house_level
	# кровать — спать
	_piece("bed_decorated.gltf.glb", Vector3(-4.4, 0.0, -2.2), 90.0)
	var bed := HomeSpot.new()
	add_child(bed)
	bed.setup("Кровать", "Спать до утра", "sleep", Vector3(1.4, 1.0, 2.4))
	bed.position = Vector3(-4.4, 0.0, -2.2)
	# сундук — вещи
	_piece("chest.glb", Vector3(-1.6, 0.0, -3.3), 0.0)
	var ch := HomeSpot.new()
	add_child(ch)
	ch.setup("Сундук", "Сундук: разложить вещи", "chest", Vector3(1.2, 1.0, 0.8))
	ch.position = Vector3(-1.6, 0.0, -3.3)
	# стол — поесть
	_piece("table_medium.gltf.glb", Vector3(2.8, 0.0, -1.6))
	_piece("chair.gltf.glb", Vector3(2.8, 0.0, -0.4), 180.0)
	_piece("candle_triple.gltf.glb", Vector3(3.4, 0.82, -1.8))
	_piece("plate_food_A.gltf.glb" if Game.item_count("bread") + Game.item_count("pie") + Game.item_count("fish") > 0 else "plate.gltf.glb",
		Vector3(2.6, 0.82, -1.5))
	var tb := HomeSpot.new()
	add_child(tb)
	tb.setup("Стол", "Поесть", "eat", Vector3(2.0, 1.0, 1.4))
	tb.position = Vector3(2.8, 0.0, -1.6)
	# доска улучшений у двери
	_piece("banner_patternA_blue.gltf.glb", Vector3(3.0, 0.4, D * 0.5 - 0.35), 180.0)
	var up := HomeSpot.new()
	add_child(up)
	up.setup("Доска плотника", "Улучшить дом", "upgrade", Vector3(1.4, 1.0, 0.6))
	up.position = Vector3(3.0, 0.0, D * 0.5 - 0.6)
	# всегда: бочки, ящики
	_piece("barrel_small.gltf.glb", Vector3(5.2, 0.0, 3.2))
	_piece("box_stacked.gltf.glb", Vector3(-5.2, 0.0, 3.0), 20.0)
	if lvl >= 2:
		# уют: камин, ковёр, полка с зельями
		_fireplace(Vector3(W * 0.5 - 0.7, 0.0, 2.2))
		var rug := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(3.6, 0.03, 2.4)
		rug.mesh = rm
		var rmat := StandardMaterial3D.new()
		rmat.albedo_color = Color(0.55, 0.16, 0.12)
		rmat.roughness = 1.0
		rug.material_override = rmat
		rug.position = Vector3(0.0, 0.02, 0.3)
		add_child(rug)
	if lvl >= 2:
		_piece("shelf_large.gltf.glb", Vector3(1.2, 0.0, -3.5))
		var n := mini(8, int(Game.chest.get("potion", 0)))
		for i in n:
			_piece("bottle_A_labeled_green.gltf.glb" if i % 2 == 0 else "bottle_B_brown.gltf.glb",
				Vector3(0.45 + (i % 4) * 0.45, 1.05 + (i / 4) * 0.62, -3.45))
	if lvl >= 3:
		_piece("crates_stacked.gltf.glb", Vector3(-5.0, 0.0, 1.2), 90.0)
		_piece("keg_decorated.gltf.glb", Vector3(-5.2, 0.0, -0.2))
		_piece("banner_shield_red.gltf.glb", Vector3(-1.0, 0.6, -D * 0.5 + 0.35))


func _fireplace(pos: Vector3) -> void:
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.42, 0.4, 0.38)
	stone.roughness = 0.95
	var body := StaticBody3D.new()
	body.collision_layer = Player.LAYER_WORLD
	body.position = pos
	add_child(body)
	for part in [[Vector3(0, 0.6, -0.55), Vector3(0.8, 1.2, 0.2)], [Vector3(0, 0.6, 0.55), Vector3(0.8, 1.2, 0.2)],
			[Vector3(0, 1.35, 0), Vector3(0.9, 0.35, 1.5)], [Vector3(0.2, 2.6, 0), Vector3(0.6, 2.2, 0.9)]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = part[1]
		mi.mesh = bm
		mi.material_override = stone
		mi.position = part[0]
		body.add_child(mi)
	body.add_child(_box_col(Vector3(0.9, 1.5, 1.5), Vector3(0, 0.75, 0)))
	var fl := Fx.fire_trail()
	fl.amount = 18
	fl.position = pos + Vector3(-0.1, 0.25, 0.0)
	add_child(fl)
	lamp(pos + Vector3(-0.6, 0.8, 0.0), Color(1.0, 0.55, 0.25), 2.4, 7.0)


## Дела у предметов дома (HomeSpot.kind).
func home_action(kind: String) -> void:
	match kind:
		"sleep":
			_sleep()
		"chest":
			storage.open_panel(player)
		"eat":
			_eat()
		"upgrade":
			talk("res://dialogue/house.dtl")


## Сон: затемнение, утро (7:00), здоровье полное, игра сохранена. В кладовой (дом 3) утром свежий хлеб.
func _sleep() -> void:
	var fade := ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cl := CanvasLayer.new()
	cl.layer = 20
	add_child(cl)
	cl.add_child(fade)
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.6)
	tw.tween_callback(func() -> void:
		var h := Game.clock
		Game.advance((7.0 - h) if h < 7.0 else (31.0 - h))
		player.heal(99)
		if Game.house_level >= 3:
			Game.chest["bread"] = int(Game.chest.get("bread", 0)) + 1
		var ok := Game.save_game("home", "bed")
		Game.toast.emit("Утро, день %d. %s" % [Game.day, "Игра сохранена." if ok else ""]))
	tw.tween_interval(0.8)
	tw.tween_property(fade, "color:a", 0.0, 0.8)
	tw.tween_callback(cl.queue_free)


## Поесть за столом: лучшая еда из сумки, а нет — из сундука. Сытость: по сердцу раз в 15 с, пока не пройдёт.
func _eat() -> void:
	var best := ""
	for id in ["pie", "fish", "bread"]:
		if Game.item_count(id) > 0 or int(Game.chest.get(id, 0)) > 0:
			best = id
			break
	if best == "":
		Game.toast.emit("Нечего есть. Хлеб и пироги — у пекаря на рынке.")
		return
	if Game.item_count(best) == 0:
		Game.from_chest(best, 1)
	Game.use_item(best)
	var f: Dictionary = Game.FOOD[best]
	player.heal(int(f["heal"]))
	Game.fed = maxf(Game.fed, float(f["fed"]))
	Audio.play("heal", -4.0, 1.1)
	Fx.heal_burst(self, player.global_position + Vector3.UP * 0.9)
	Game.toast.emit("%s! Сытость: сердце раз в 15 секунд" % f["name"])


func on_dialogue_signal(arg: String) -> void:
	if arg.begins_with("house_up:"):
		var to := int(arg.trim_prefix("house_up:"))
		var price := {2: 40, 3: 90}.get(to, 999) as int
		if Game.house_level == to - 1 and Game.use_item("coin", price):
			Game.house_level = to
			Audio.play("win", -4.0)
			Game.toast.emit("Дом стал лучше! Загляни снова — увидишь.")
			go_to("home", "door")                 # перестроить комнату
	else:
		push_warning("дом: неизвестный сигнал " + arg)

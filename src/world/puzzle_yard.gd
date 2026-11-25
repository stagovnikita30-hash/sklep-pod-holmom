class_name PuzzleYard
extends RefCounted
## Двор головоломок на арене (этап 3; подземелье этапа 4 возьмёт те же предметы):
##   А — три факела зажги огнём → решётка → сундук с ключом;
##   Б — дверь на ключ → сундук со здоровьем;
##   В — ящик на плиту → решётка → сундук с маной;
##   Г — рычаг → решётка → бочки с добычей.
## Загоны из стен KayKit на ровной площадке (TerrainGen.YARD); имена объектов — для сценариев (Факел-1, Сундук-А, …).

const WALL := "wall.gltf.glb"
const WALL_HALF := "wall_half.gltf.glb"
const FLOOR := "floor_tile_large.gltf.glb"
const S := 0.9          # масштаб набора (клетка 4 м → 3,6 м)
const W := 4.0 * S
## Загоны: центр входа (x, z). Вход смотрит на героя (в сторону −z), размер 2 × 1 клетка.
const PENS := {"Г": Vector2(-6.0, 16.0), "В": Vector2(3.0, 16.0), "А": Vector2(11.0, 16.0), "Б": Vector2(19.0, 16.0)}
## Мощёная дорожка для ящика (загон В).
const LANE := Rect2(1.2, 7.6, 3.6, 7.2)

var arena: TestArena
var _barrels := 0


## Точка замощена (здесь не растёт трава).
static func paved(x: float, z: float) -> bool:
	for k in PENS:
		var c: Vector2 = PENS[k]
		if Rect2(c.x - W - 0.3, c.y - 0.4, W * 2.0 + 0.6, W + 0.8).has_point(Vector2(x, z)):
			return true
	return LANE.has_point(Vector2(x, z))


func build(a: TestArena) -> PuzzleYard:
	arena = a
	_torches()
	_key_door()
	_plate()
	_lever()
	_barrel(6.0, 8.5, "mana")
	_barrel(7.2, 8.0, "heart")
	_barrel(16.6, 9.0, "heart")
	return self


## Стена KayKit в точке, yaw_deg — поворот (0 — вдоль X, 90 — вдоль Z). half — половинка.
func _wall(x: float, z: float, yaw_deg: float = 0.0, half: bool = false) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = Player.LAYER_WORLD
	b.collision_mask = 0
	var m := Prop.model(WALL_HALF if half else WALL, S)
	if half:
		m.position.x = -W * 0.25      # у половинки начало отсчёта на краю
	b.add_child(m)
	# чуть шире модели: в шов между стенами не должен проходить ни луч, ни удар
	b.add_child(Prop.box_shape(Vector3((W * 0.5 if half else W) + 0.06, 4.0 * S, S)))
	b.position = Vector3(x, 0.0, z)
	b.rotation.y = deg_to_rad(yaw_deg)
	arena.add_child(b)


func _floor(x: float, z: float) -> void:
	var m := Prop.model(FLOOR, S)
	arena.add_child(m)
	m.position = Vector3(x, -0.03, z)


## Загон 7,2 × 3,6 м: стены, пол и проём шириной 3,6 м по центру.
func _pen(key: String) -> Vector2:
	var c: Vector2 = PENS[key]
	for sx in [-0.75, 0.75]:
		_wall(c.x + W * sx, c.y, 0.0, true)
		if key == "А":
			_banner(c.x + W * sx, c.y)
		else:
			_wall_torch(c.x + W * sx, c.y)
	_wall(c.x - W, c.y + W * 0.5, 90.0)
	_wall(c.x + W, c.y + W * 0.5, 90.0)
	for sx in [-0.5, 0.5]:
		_wall(c.x + W * sx, c.y + W)
		_floor(c.x + W * sx, c.y + W * 0.5)
	return c


## Горящий факел на стене: тёплый свет во дворе (вход в тени).
func _wall_torch(x: float, z: float) -> void:
	var m := Prop.model("torch_mounted.gltf.glb", 1.1)
	arena.add_child(m)
	m.position = Vector3(x, 1.75, z - S * 0.5)
	m.rotation.y = PI
	var light := OmniLight3D.new()
	light.light_bake_mode = Light3D.BAKE_DISABLED   # мимо SDFGI: дешевле и без вспышек-артефактов
	light.light_color = Color(1.0, 0.66, 0.32)
	light.light_energy = 2.2
	light.omni_range = 6.5
	light.position = Vector3(x, 2.4, z - 1.2)
	arena.add_child(light)
	var flame := Fx.fire_trail()
	flame.amount = 12
	flame.position = Vector3(x, 2.35, z - S * 0.5 - 0.42)
	arena.add_child(flame)


func _banner(x: float, z: float) -> void:
	var m := Prop.model("banner_red.gltf.glb", S)
	arena.add_child(m)
	m.position = Vector3(x, 0.0, z)
	m.rotation.y = PI


func _gate(title: String, c: Vector2) -> Gate:
	var gate := Gate.new()
	arena.add_child(gate)
	gate.setup(title, S)
	gate.position = Vector3(c.x, 0.0, c.y)
	return gate


func _chest(item: String, id: String, c: Vector2, gold: bool = false) -> void:
	var chest := Chest.new()
	arena.add_child(chest)
	chest.setup(item, id, gold)
	chest.position = Vector3(c.x, 0.0, c.y + W * 0.6)
	chest.rotation.y = PI


# ---------------------------------------------------------------- А: факелы → решётка → ключ

func _torches() -> void:
	var c := _pen("А")
	var gate := _gate("Решётка-А", c)
	_chest("key", "А", c, true)
	var torches: Array = []
	for p in [Vector2(8.5, 11.5), Vector2(11.0, 13.5), Vector2(13.5, 11.5)]:
		var t := Torch.new()
		arena.add_child(t)
		t.setup("Факел-%d" % (torches.size() + 1))
		t.position = Vector3(p.x, 0.0, p.y)
		torches.append(t)
		t.lit_changed.connect(func(_on: bool):
			if torches.all(func(x): return x.lit):
				gate.open())
	_sign("Табличка-А", 6.9, 12.4, "Решётку держат три погасших факела. Подожги их огнём (клавиша 1). Осторожно: ветер (2) их гасит.")


# ---------------------------------------------------------------- Б: дверь на ключ

func _key_door() -> void:
	var c := _pen("Б")
	var door := KeyDoor.new()
	arena.add_child(door)
	door.setup("Дверь-Б", "Б", S)
	door.position = Vector3(c.x, 0.0, c.y)
	_chest("heart", "Б", c)
	_sign("Табличка-Б", 16.4, 13.4, "Дверь заперта. Ключ лежит в сундуке за решёткой с факелами.")


# ---------------------------------------------------------------- В: ящик на плиту

func _plate() -> void:
	var c := _pen("В")
	var gate := _gate("Решётка-В", c)
	_chest("mana", "В", c)
	for z in [LANE.position.y + W * 0.5, LANE.position.y + W * 1.5]:
		_floor(c.x, z)
	var block := PushBlock.new()
	block.setup("Ящик-В", Vector3(c.x, 0.02, 9.0))
	arena.add_child(block)
	var plate := PressurePlate.new()
	arena.add_child(plate)
	plate.setup("Плита-В", true, false)
	plate.position = Vector3(c.x, 0.0, 13.0)
	plate.changed.connect(func(on: bool):
		if on:
			gate.open())
	_sign("Табличка-В", 0.2, 10.6, "Плита держит решётку. Упрись в ящик и толкай его на плиту — или сдуй ветром (клавиша 2). Застрял — отойди подальше, ящик вернётся.")


# ---------------------------------------------------------------- Г: рычаг

func _lever() -> void:
	var c := _pen("Г")
	var gate := _gate("Решётка-Г", c)
	var lever := Lever.new()
	arena.add_child(lever)
	lever.setup("Рычаг-Г")
	lever.position = Vector3(-2.6, 0.0, 13.6)
	lever.toggled.connect(func(on: bool):
		if on:
			gate.open()
		else:
			gate.close())
	for k in 3:
		_barrel(c.x - 1.6 + k * 1.6, c.y + 2.4, ["heart", "mana", ""][k])
	_sign("Табличка-Г", -9.0, 13.6, "Дёрни рычаг (E) — решётка откроется.")


# ---------------------------------------------------------------- бочки и таблички

func _barrel(x: float, z: float, drop: String) -> void:
	_barrels += 1
	var b := Breakable.new()
	b.name = "Бочка-%d" % _barrels
	arena.add_child(b)
	b.setup("barrel_small.gltf.glb", 0.9, Vector3(0.85, 0.95, 0.85), drop)
	b.position = Vector3(x, 0.0, z)


func _sign(title: String, x: float, z: float, text: String) -> void:
	var s := SignPost.new()
	arena.add_child(s)
	s.setup(title, text)
	s.position = Vector3(x, 0.0, z)
	s.rotation.y = PI

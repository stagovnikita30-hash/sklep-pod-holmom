class_name DungeonLevel
extends Level
## Подземелье «Инкубатор» (DUNGEONS_AND_PUZZLES.md; данные — data/dungeon.json). Спуск из пещеры верхнего мира:
## Спуск (вход, зона безопасности, камень отдыха) → Галерея огней (головоломка «Порядок огней», стражи) →
## Капельный грот (пустая стена, табличка на цепи, отряд на уступе) → Преддверие (отдых) → круглая дверь
## «Дешифровка» → Инкубатор (бой с «Жертвой» и выбор: ЛКМ — добить, E — снять цепи) → концовка.
## Скала — одна сетка из поля CaveSdf (залы, галереи, ниши, уступы), сеточник CaveMesher, процедурный камень
## (шейдер cave_rock); поверх — тёсаный камень (StoneKit: арки, ступени, колонны, кладки), живой огонь, капель,
## лучи света с пылью, цепи. Враги — тактическими группами по поводу (SpawnRules): у входа и в Преддверии их нет.
## Свет: тёплый огонь против холодного синего заполнения (тени глубокие, не чёрные), туман глубины.
## Тестовая сцена: scenes/test/dungeon_lab.tscn (уровень "dungeon_lab": всё с начала, F-клавиши, панель).
## Точки старта (--spawn=…): "" / entrance, fire, drip, ante, door, boss.

const DATA := "res://data/dungeon.json"
## Команды сценариев и отладки (флаги Game, как у CombatLab): флаг ставится — уровень выполняет и снимает.
const COMMANDS := ["dg_cmd_solve_fire", "dg_cmd_solve_all", "dg_cmd_spawn_off", "dg_cmd_spawn_on", "dg_cmd_wake_all",
	"dg_cmd_victim_low", "dg_cmd_slowmo", "dg_cmd_open_door", "dg_cmd_face_victim",
	"dg_cmd_reenter", "dg_cmd_victim_phase2"]

var test_mode := false
var data := {}
var sdf: CaveSdf
var mesh_stats := {}
var safe_zones: Array = []          # {c: Vector2, r, kind} — враги здесь не появляются
var encounters: Array = []          # {cfg, state: dormant|active|cleared, members: [Enemy]}
var spawn_on := true
var spawned := 0
var spawned_in_safe := 0            # проверка: должно остаться 0
var fires: Array = []
var chains: Array = []
var drips: Array = []
var shafts: Array = []
var doors := {}                     # fire_door, inc_gate → StoneDoor
var wood_door: HingedDoor
var fire_order: FireOrder
var hollow_walls: Array = []
var draft_candles: Array = []
var plaque: GlyphPlaque
var clues := {}                     # флаг → ClueStone
var decode: DecodeDoor
var victim: VictimBoss
var pods: Array = []
var binds: Array = []
var center := Vector3.ZERO
var fight := "idle"                 # idle | fight | choice | done
var ending := ""
var steles: Array = []              # стелы отскока в Инкубаторе (центры у пола)
var room := ""
var _crown_plate: Node3D
var _panel: Label
var _rng := RandomNumberGenerator.new()
var _brood_n := 0
var budget: LightBudget              # тени только у 2–4 ближайших огней (DUNGEONS_AND_PUZZLES.md §3.5)
var props: DungeonProps              # реквизит (§10)
var fills: Array = []                # холодные заполняющие огни залов
var _rock_mat: Material
var plates: DripPlates               # боковая галерея: «Капельная плита» (§5.5)
var plates_door: StoneDoor
var dark: DarkDoorPuzzle             # «Тёмная дверь» (§5.4)
var dark_door: StoneDoor


func _init(lab: bool = false) -> void:
	test_mode = lab


func build_level(spawn: String = "") -> Level:
	name = "Dungeon"
	id = "dungeon"
	if test_mode:
		Game.reset(true)             # тестовая сцена: всё с начала
	data = Content.load_json(DATA)
	init_combat()
	_rng.seed = int(data.get("seed", 11))
	for z in data.get("spawn_cfg", {}).get("safe", []):
		safe_zones.append({"c": Vector2(float(z["c"][0]), float(z["c"][1])), "r": float(z["r"]), "kind": str(z.get("kind", "safe"))})
	use_environment(CaveLook.environment(data.get("look", {})))
	_build_rock()
	_build_masonry()
	_build_fires()
	_build_drips()
	_build_pools()
	_build_shafts()
	_build_chains()
	_build_doors()
	_build_fire_puzzle()
	_build_hollow_puzzle()
	_build_plaque_puzzle()
	_build_decode()
	_build_rest()
	_build_finale()
	_build_fills()
	_build_dress()
	_build_side_puzzles()
	_build_budget()
	var sp: Dictionary = data.get("spawns", {}).get(spawn, data.get("start", {}))
	var at := CaveSdf.v3(sp.get("at", [0, 0, 0]))
	at.y = _floor_y(at) + 0.05
	add_player(at, deg_to_rad(float(sp.get("yaw", 0.0))))
	if test_mode:
		_build_panel()
	_init_encounters()
	Fx.prewarm(self)
	room = room_at(at)
	Audio.set_zone(_zone_of(room))
	Audio.music(str(data.get("music", "amb_cave_dark")))
	Trace.line("dungeon built: %s" % str(mesh_stats))
	return self


func wants_sdfgi() -> bool:
	return false


# ---------------------------------------------------------------- форма пещеры

func _build_rock() -> void:
	sdf = CaveSdf.new().setup(data)
	var c: Dictionary = data.get("cave", {})
	var m := CaveMesher.new(sdf, float(c.get("cell", 0.65)), float(c.get("chunk", 16.0)))
	var parts := m.build()
	mesh_stats = m.stats
	var body := StaticBody3D.new()
	body.name = "Скала"
	body.collision_layer = Player.LAYER_WORLD
	body.collision_mask = 0
	add_child(body)
	var mat := CaveLook.rock(data.get("look", {}))
	_rock_mat = mat
	for part in parts:
		var mi := MeshInstance3D.new()
		mi.name = "Кусок_%s" % str(part["key"])
		mi.mesh = part["mesh"]
		mi.material_override = mat
		body.add_child(mi)
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(part["faces"])
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)


## Пол под точкой (по плану пещеры, с уступами); нет пола — высота точки.
func _floor_y(p: Vector3) -> float:
	var y := sdf.floor_at(p.x, p.z, p.y)
	return p.y if is_nan(y) else y


func _on_floor(p: Vector3) -> Vector3:
	return Vector3(p.x, _floor_y(p), p.z)


## Свод над точкой пола: вверх, пока воздух.
func _ceil_y(p: Vector3) -> float:
	var y := p.y + 0.6
	while y < p.y + 24.0 and sdf.density(Vector3(p.x, y, p.z)) < 0.0:
		y += 0.08
	return y


## Камень по направлению dir от точки from: шаги по полю, пока воздух.
func _wall_hit(from: Vector3, dir: Vector3, far: float = 12.0) -> Vector3:
	var d := dir.normalized()
	var t := 0.0
	while t < far:
		if sdf.density(from + d * t) >= 0.0:
			return from + d * t
		t += 0.06
	return from + d * far


## Зал под точкой (для сюжета — StoryDirector спрашивает room_at, и для звуковой зоны).
func room_at(p: Vector3) -> String:
	for r in sdf.rooms:
		var c: Vector3 = r["c"]
		if absf(p.y - c.y) < 4.0 and sdf._room(Vector3(p.x, c.y + 0.6, p.z), r) < 0.0:
			return str(r["id"])
	return ""


func _zone_of(r: String) -> String:
	for rd in data.get("rooms", []):
		if str(rd["id"]) == r:
			return str(rd.get("zone", "crypt"))
	return "crypt"


static func _yaw_to(from: Vector3, to: Vector3) -> float:
	return atan2(to.x - from.x, to.z - from.z)


# ---------------------------------------------------------------- тёсаный камень

func _build_masonry() -> void:
	var m: Dictionary = data.get("masonry", {})
	var kit := MeshKit.new()
	var body := StaticBody3D.new()
	body.name = "Кладка"
	body.collision_layer = Player.LAYER_WORLD
	body.collision_mask = 0
	add_child(body)
	for a in m.get("arches", []):
		var at := _on_floor(CaveSdf.v3(a["at"]))
		var w := float(a.get("w", 2.6))
		var h := float(a.get("h", 2.9))
		var d := float(a.get("d", 0.9))
		var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(float(a.get("yaw", 0.0)))), at)
		StoneKit.arch(kit, xf, w, h, d, StoneKit.STONE, _rng)
		var spring := maxf(0.6, h - w * 0.5)
		for sx: float in [-1.0, 1.0]:
			_box_col(body, xf * Transform3D(Basis.IDENTITY, Vector3(sx * (w * 0.5 + 0.33), spring * 0.5, 0)), Vector3(0.66, spring, d))
	for s in m.get("steps", []):
		var a := CaveSdf.v3(s["from"])
		var b := CaveSdf.v3(s["to"])
		a.y = _floor_y(a)
		b.y = _floor_y(b)
		var rise := float(s.get("rise", 0.22))
		StoneKit.steps(kit, a, b, float(s.get("w", 3.0)), rise, StoneKit.STONE.darkened(0.04), _rng)
		# по ступеням идут по ровному скату вдоль кромок (без спотыканий на каждой)
		var top_a := a + Vector3.UP * 0.02
		var top_b := b + Vector3.UP * rise
		var mid := (top_a + top_b) * 0.5
		var basis := Basis.looking_at((top_b - top_a).normalized(), Vector3.UP)
		_box_col(body, Transform3D(basis, mid + basis.y * -0.15), Vector3(float(s.get("w", 3.0)), 0.3, (top_b - top_a).length()))
	for c in m.get("columns", []):
		var at := _on_floor(CaveSdf.v3(c["at"]))
		var r := float(c.get("r", 0.42))
		var h := minf(float(c.get("h", 7.0)), _ceil_y(at) - at.y + 0.4)
		StoneKit.column(kit, at, h, r, StoneKit.STONE, _rng)
		_cyl_col(body, at, r * 1.02, h)
	for s in m.get("stalactites", []):
		var p := _on_floor(CaveSdf.v3(s["top"]))
		var top := Vector3(p.x, _ceil_y(p) + 0.15, p.z)
		StoneKit.stalactites(kit, top, int(s.get("n", 5)), float(s.get("spread", 1.5)), StoneKit.STONE, _rng)
	for s in m.get("stalagmites", []):
		var p := _on_floor(Vector3(float(s[0]), float(s[1]), float(s[2])))
		StoneKit.stalagmite(kit, p, float(s[3]), StoneKit.STONE, _rng)
		_cyl_col(body, p, float(s[3]) * 0.2, float(s[3]) * 0.7)
	for s in m.get("rubble", []):
		var p := _on_floor(Vector3(float(s[0]), float(s[1]), float(s[2])))
		StoneKit.rubble(kit, p, float(s[3]), int(6 + float(s[3]) * 6.0), StoneKit.STONE.darkened(0.08), _rng)
	# укрытия: низкие обломки кладки по пояс — за ними прячутся от стрел (как укрытия улиц Mini Ninjas)
	for s in m.get("covers", []):
		var p := _on_floor(Vector3(float(s[0]), float(s[1]), float(s[2])))
		var k := float(s[3])
		var yaw := _rng.randf() * PI
		var xf := Transform3D(Basis(Vector3.UP, yaw), p)
		StoneKit.masonry_wall(kit, xf, 1.6 * k, 1.05, 0.55, StoneKit.WARM.darkened(0.2), _rng)
		StoneKit.rubble(kit, p + Vector3(0.0, 0.0, 0.0), 0.9 * k, 5, StoneKit.STONE.darkened(0.1), _rng)
		_box_col(body, xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.52, 0)), Vector3(1.6 * k, 1.05, 0.55))
	body.add_child(CaveLook.mason_instance(kit, "Вид"))


func _box_col(body: Node3D, xf: Transform3D, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.transform = xf
	body.add_child(cs)


func _cyl_col(body: Node3D, at: Vector3, r: float, h: float) -> void:
	var cs := CollisionShape3D.new()
	var shp := CylinderShape3D.new()
	shp.radius = r
	shp.height = h
	cs.shape = shp
	cs.position = at + Vector3.UP * h * 0.5
	body.add_child(cs)


# ---------------------------------------------------------------- огонь, капель, лучи, цепи

func _make_fire(kind: String, at: Vector3, lit: bool, shadow: bool, title: String = "") -> CaveFire:
	var f := CaveFire.new()
	f.shadow = shadow
	f.setup(kind, data.get("fire", {}), lit, title)
	f.position = at
	add_child(f)
	fires.append(f)
	return f


## Факел на стене: от точки в зале идём к стене (поле пещеры) и вешаем скобу на высоте fire.sconce.mount_h над полом
## (Ghost of a Tale: скоба 2,5–2,9 м при герое 1,4 м — у нас 2,3 м).
func _sconce(at: Vector3, wall: Vector3, lit: bool, shadow: bool, title: String = "") -> CaveFire:
	var fl := _on_floor(at)
	var from := fl + Vector3.UP * float(data.get("fire", {}).get("sconce", {}).get("mount_h", 1.9)) - wall.normalized() * 1.2
	var hit := _wall_hit(from, wall)
	var f := _make_fire("sconce", hit - wall.normalized() * 0.1, lit, shadow, title)
	f.rotation.y = atan2(wall.x, wall.z)          # +z скобы — в стену
	return f


func _build_fires() -> void:
	var cfg: Dictionary = data.get("fire", {})
	var n := 0
	for p in cfg.get("placed", []):
		n += 1
		var at := CaveSdf.v3(p["at"])
		var shadow := bool(p.get("shadow", false))
		var lit := bool(p.get("lit", true))
		match str(p["kind"]):
			"sconce":
				_sconce(at, CaveSdf.v3(p.get("wall", [0, 0, -1])), lit, shadow, "Факел-%d" % n)
			_:
				var f := _make_fire(str(p["kind"]), _on_floor(at), lit, shadow, "%s-%d" % ["Жаровня" if str(p["kind"]) == "brazier" else "Свечи", n])
				f.rotation.y = _rng.randf() * TAU


func _build_drips() -> void:
	var cfg: Dictionary = data.get("drip", {})
	var n := 0
	for a in cfg.get("at", []):
		n += 1
		var p := _on_floor(CaveSdf.v3(a))
		var d := CaveDrip.new().setup(_ceil_y(p) - p.y - 0.1, cfg)
		d.name = "Капель-%d" % n
		d.position = p
		add_child(d)
		drips.append(d)
	var wet: Array = []
	for d in drips:
		wet.append((d as Node3D).position)
	CaveLook.set_drips(_rock_mat, wet, float(cfg.get("wet_r", 1.1)))


## Подземные лужи (SHADERS_AND_POLISH.md §3): тёмная вода с бликами факелов и отражением свода, край рваный и мягкий.
## Только вид: без столкновений и плавания (water_at не трогаем), вне плит головоломок. Данные — data/dungeon.json → pools.
func _build_pools() -> void:
	var cfg: Array = data.get("pools", [])
	if cfg.is_empty():
		return
	var mat := WaterLook.material("cave")
	var n := 0
	for pl in cfg:
		n += 1
		var c := CaveSdf.v3(pl["at"])
		var r := float(pl.get("r", 2.0))
		# уровень воды — средний пол под лужей плюс h: где пол выше, воды нет (берег сам рвётся)
		var sum := 0.0
		var cnt := 0
		for k in 9:
			var a := TAU * k / 9.0
			for rr in [0.0, r * 0.5, r * 0.9]:
				sum += _floor_y(c + Vector3(cos(a) * rr, 0.5, sin(a) * rr))
				cnt += 1
		var y := sum / cnt + float(pl.get("h", 0.035))
		var kit := MeshKit.new()
		var seg := 28
		var rim: Array = []
		var mid: Array = []
		for i in seg:
			var a := TAU * i / seg
			var wob := 0.78 + 0.22 * sin(a * 3.0 + n * 1.7) * cos(a * 2.0 - n)       # рваный край, у каждой лужи свой
			rim.append(Vector3(cos(a), 0.0, sin(a)) * r * wob)
			mid.append(Vector3(cos(a), 0.0, sin(a)) * r * wob * 0.6)
		var solid := Color(1, 1, 1, 1)
		var clear := Color(1, 1, 1, 0)
		for i in seg:
			var j := (i + 1) % seg
			kit.tri(Vector3.ZERO, mid[j], mid[i], solid)
			# кольцо к краю: прозрачность вершин тает к нулю (шейдер умножает ALPHA на цвет вершины)
			_pool_quad(kit, mid[i], mid[j], rim[j], rim[i], solid, clear)
		var mi := MeshInstance3D.new()
		mi.name = "Лужа-%d" % n
		mi.mesh = kit.commit()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(c.x, y, c.z)
		add_child(mi)


## Четырёхугольник кольца лужи с разной прозрачностью вершин внутри (a, b) и на краю (c, d), лицом вверх.
static func _pool_quad(kit: MeshKit, a: Vector3, b: Vector3, c: Vector3, d: Vector3, inner: Color, outer: Color) -> void:
	var up := Vector3.UP
	for t in [[a, c, b, inner, outer, inner], [a, d, c, inner, outer, outer]]:
		var n := ((t[1] as Vector3) - (t[0] as Vector3)).cross((t[2] as Vector3) - (t[0] as Vector3))
		if n.dot(up) < 0.0:
			kit.verts.append_array([t[0], t[1], t[2]])
			kit.cols.append_array([t[3], t[4], t[5]])
		else:
			kit.verts.append_array([t[0], t[2], t[1]])
			kit.cols.append_array([t[3], t[5], t[4]])
		kit.norms.append_array([up, up, up])


func _build_shafts() -> void:
	var n := 0
	for s in data.get("shafts", []):
		n += 1
		var p := _on_floor(CaveSdf.v3(s["at"]))
		var ls := LightShaft.new().setup(_ceil_y(p) - p.y, float(s.get("r", 1.2)), Color(str(s.get("color", "#b4c8ff"))), float(s.get("energy", 3.0)))
		ls.name = "Луч-%d" % n
		ls.position = p
		add_child(ls)
		shafts.append(ls)


func _build_chains() -> void:
	var n := 0
	for c in data.get("chains", {}).get("placed", []):
		n += 1
		var p := _on_floor(CaveSdf.v3(c["at"]))
		var top := _ceil_y(p) - 0.05
		var ch := SwingingChain.new()
		ch.name = "Цепь-%d" % n
		ch.weight = str(c.get("weight", ""))
		ch.setup()
		# цепь не ложится на пол: не длиннее, чем до 1,9 м над полом (герой проходит под грузом, задевая — качает)
		var room_len := maxf(0.6, top - p.y - 1.9)
		ch.links = clampi(int(c.get("links", 12)), 3, maxi(3, int(room_len / maxf(0.05, ch.link_len))))
		ch.position = Vector3(p.x, top, p.z)
		add_child(ch)
		chains.append(ch)


# ---------------------------------------------------------------- двери

func _build_doors() -> void:
	var dc: Dictionary = data.get("doors", {})
	for key in ["fire_door", "inc_gate"]:
		var d: Dictionary = dc.get(key, {})
		if d.is_empty():
			continue
		var at := _on_floor(CaveSdf.v3(d["at"]))
		var door := StoneDoor.new().setup("Дверь_огней" if key == "fire_door" else "Ворота_Инкубатора", float(d.get("w", 3.0)), float(d.get("h", 3.2)), "lift", dc)
		door.hint = str(d.get("hint", ""))
		door.position = at
		door.rotation.y = deg_to_rad(float(d.get("yaw", 0.0)))
		add_child(door)
		doors[key] = door
	if doors.has("inc_gate"):
		(doors["inc_gate"] as StoneDoor).set_open_now(true)
	# дубовая окованная дверь в галерее к гроту: створка на петлях в каменной стенке поперёк галереи
	var wd: Dictionary = dc.get("wood", {})
	if not wd.is_empty():
		var at := _on_floor(CaveSdf.v3(wd["at"]))
		var yaw := deg_to_rad(float(wd.get("yaw", 0.0)))
		var w := float(wd.get("w", 2.3))
		var h := float(wd.get("h", 2.7))
		wood_door = HingedDoor.new()
		wood_door.width = w
		wood_door.height = h
		wood_door.style = "iron"
		wood_door.auto_radius = 0.0
		wood_door.setup("Дубовая_дверь")
		wood_door.position = at
		wood_door.rotation.y = yaw
		add_child(wood_door)
		_door_wall(at, yaw, w, h, 4.6, 4.2)


## Стенка тёсаного камня вокруг проёма w×h (до ширины full_w и высоты full_h): закрывает щели между дверью и скалой.
func _door_wall(at: Vector3, yaw: float, w: float, h: float, full_w: float, full_h: float) -> void:
	var body := StaticBody3D.new()
	body.name = "Стенка_двери"
	body.collision_layer = Player.LAYER_WORLD
	body.collision_mask = 0
	body.position = at
	body.rotation.y = yaw
	add_child(body)
	var kit := MeshKit.new()
	var side := (full_w - w) * 0.5
	for sx: float in [-1.0, 1.0]:
		var c := Vector3(sx * (w * 0.5 + side * 0.5 + 0.05), 0, 0)
		StoneKit.masonry_wall(kit, Transform3D(Basis.IDENTITY, c), side, full_h, 0.6, StoneKit.STONE.darkened(0.06), _rng)
		_box_col(body, Transform3D(Basis.IDENTITY, c + Vector3.UP * full_h * 0.5), Vector3(side, full_h, 0.6))
	StoneKit.masonry_wall(kit, Transform3D(Basis.IDENTITY, Vector3(0, h + 0.05, 0)), w + 0.1, full_h - h - 0.05, 0.6, StoneKit.STONE.darkened(0.06), _rng)
	StoneKit.block(kit, Transform3D(Basis.IDENTITY, Vector3(0, h + 0.15, 0.1)), Vector3(w + 0.6, 0.3, 0.7), StoneKit.STONE, _rng, 0.06)
	_box_col(body, Transform3D(Basis.IDENTITY, Vector3(0, h + (full_h - h) * 0.5 + 0.05, 0)), Vector3(w + 0.1, full_h - h, 0.6))
	body.add_child(CaveLook.mason_instance(kit, "Вид"))


# ---------------------------------------------------------------- головоломка 1: порядок огней

func _build_fire_puzzle() -> void:
	var pz: Dictionary = data.get("puzzles", {}).get("fire_order", {})
	if pz.is_empty():
		return
	var room_c := Vector3(0, -2.4, -27)
	for r in sdf.rooms:
		if str(r["id"]) == "fire":
			room_c = r["c"]
	var braziers: Array = []
	var n := 0
	for b in pz.get("braziers", []):
		n += 1
		var at := _on_floor(CaveSdf.v3(b["at"]))
		var f := _make_fire("brazier", at, false, n <= 2, "Жаровня_%s" % GlyphArt.NAMES.get(str(b["glyph"]), str(b["glyph"])))
		f.add_glyph(str(b["glyph"]))
		f.rotation.y = _yaw_to(at, room_c)          # знак на подставке — к середине зала
		braziers.append(f)
	# фреска в нише: четыре знака охрой с засечками порядка; прочесть — только при свете свечей ниши
	var fr: Dictionary = pz.get("fresco", {})
	var fresco := Node3D.new()
	fresco.name = "Фреска"
	fresco.position = CaveSdf.v3(fr.get("at", [-10.35, -1.0, -27.0]))
	fresco.rotation.y = deg_to_rad(float(fr.get("yaw", 90.0)))
	add_child(fresco)
	var kit := MeshKit.new()
	StoneKit.block(kit, Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.08)), Vector3(2.3, 1.8, 0.16), StoneKit.WARM.darkened(0.3), _rng, 0.04, 0.01)
	StoneKit.niche_frame(kit, Transform3D(Basis.IDENTITY, Vector3(0, -0.95, 0.05)), 2.4, 1.9, StoneKit.STONE, _rng)
	fresco.add_child(CaveLook.mason_instance(kit, "Плита"))
	var order: Array = pz.get("order", [])
	var ochre := Color(0.78, 0.46, 0.2)
	for i in order.size():
		var pl := GlyphArt.plate(str(order[i]), 0.36, ochre, 0.0, i + 1)
		pl.position = Vector3(-0.78 + 0.52 * i, 0.3, 0.02)
		fresco.add_child(pl)
	var clue_cfg: Dictionary = pz.get("clue", {})
	_crown_plate = GlyphArt.plate(str(clue_cfg.get("glyph", "crown")), 0.42, Color(0.55, 0.8, 1.0), 0.0, int(clue_cfg.get("ring", 1)))
	_crown_plate.position = Vector3(0, -0.42, 0.03)
	_crown_plate.visible = false
	fresco.add_child(_crown_plate)
	var cd: Dictionary = pz.get("candles", {})
	var candles := _make_fire("candles", _on_floor(CaveSdf.v3(cd.get("at", [-9.55, -2.4, -27.0]))), bool(cd.get("lit", false)), false, "Свечи_фрески")
	candles.rotation.y = deg_to_rad(float(cd.get("yaw", 90.0)))
	var clue := _clue(clue_cfg, _crown_plate, CaveSdf.v3(clue_cfg.get("read_at", [-8.4, -2.4, -27.0])), 2.4)
	fire_order = FireOrder.new().setup(order, braziers, doors.get("fire_door"), clue)
	fire_order.solved.connect(func() -> void:
		_crown_plate.visible = true
		if story != null:
			story.event({"on": "signal", "arg": "dg_fire_solved"}))
	add_child(fire_order)


func _clue(cfg: Dictionary, plate: Node3D, at: Vector3, reach_: float) -> ClueStone:
	var c := ClueStone.new().setup(str(cfg.get("glyph", "crown")), int(cfg.get("ring", 1)), str(cfg.get("flag", "dg_clue_1")), plate, float(cfg.get("reach", reach_)))
	c.position = _on_floor(at)
	add_child(c)
	clues[c.flag] = c
	c.read_done.connect(func(_fl: String) -> void:
		if story != null:
			story.event({"on": "signal", "arg": "dg_clue_read"}))
	return c


# ---------------------------------------------------------------- головоломка 2: пустая стена

func _build_hollow_puzzle() -> void:
	var pz: Dictionary = data.get("puzzles", {}).get("hollow", {})
	if pz.is_empty():
		return
	var hollow_wall: HollowWall = null
	for w in pz.get("walls", []):
		var hw := HollowWall.new().setup(str(w["id"]), bool(w.get("hollow", false)), float(w.get("w", 2.2)), float(w.get("h", 2.4)), pz)
		hw.position = _on_floor(CaveSdf.v3(w["at"]))
		hw.rotation.y = deg_to_rad(float(w.get("yaw", 0.0)))
		add_child(hw)
		hollow_walls.append(hw)
		if hw.hollow:
			hollow_wall = hw
	var n := 0
	for c in pz.get("candles", []):
		n += 1
		var f := _make_fire("candles", _on_floor(CaveSdf.v3(c["at"])), true, false, "Свечи_у_кладки-%d" % n)
		f.rotation.y = deg_to_rad(float(c.get("yaw", 0.0)))
		draft_candles.append(f)
	# сквозняк из-за пустой кладки клонит пламя ближних свечей к ней (у сплошных — ровное)
	if hollow_wall != null:
		var wc := hollow_wall.global_position + Vector3.UP * 0.6
		for f: CaveFire in draft_candles:
			var to := wc - f.global_position
			to.y = 0.0
			f.set_draft(to, PuzzleRules.draft(to.length(), pz))
	# находка в нише за пустой кладкой: табличка на каменной подставке
	var cc: Dictionary = pz.get("clue", {})
	var at := _on_floor(CaveSdf.v3(cc.get("at", [26.0, -2.4, -38.6])))
	var stand := Node3D.new()
	stand.name = "Подставка_таблички"
	stand.position = at
	add_child(stand)
	var kit := MeshKit.new()
	StoneKit.block(kit, Transform3D(Basis.IDENTITY, Vector3(0, 0.45, 0)), Vector3(0.7, 0.9, 0.5), StoneKit.STONE.darkened(0.08), _rng)
	StoneKit.block(kit, Transform3D(Basis(Vector3(1, 0, 0), -0.35), Vector3(0, 0.98, 0.02)), Vector3(0.82, 0.12, 0.6), StoneKit.STONE, _rng)
	stand.add_child(CaveLook.mason_instance(kit, "Вид"))
	var tablet := GlyphArt.plate(str(cc.get("glyph", "key")), 0.42, Color(0.55, 0.8, 1.0), 0.0, int(cc.get("ring", 2)))
	tablet.position = Vector3(0, 1.08, 0.05)
	tablet.rotation.x = -1.2
	stand.add_child(tablet)
	var clue := _clue(cc, tablet, at + Vector3(0, 0, 1.0), 2.0)
	if hollow_wall != null:
		hollow_wall.crumbled.connect(func() -> void:
			clue.reveal()
			for f: CaveFire in draft_candles:
				f.set_draft(Vector3.ZERO, 0.0)
			if story != null:
				story.event({"on": "signal", "arg": "dg_wall_open"}))
		if Game.has_flag("dg_wall_open"):
			hollow_wall.call_deferred("crumble")


# ---------------------------------------------------------------- головоломка 3: табличка на цепи

func _build_plaque_puzzle() -> void:
	var pz: Dictionary = data.get("puzzles", {}).get("plaque", {})
	if pz.is_empty():
		return
	var cc: Dictionary = pz.get("clue", {})
	plaque = GlyphPlaque.new().setup(str(cc.get("glyph", "wave")), int(cc.get("ring", 3)), int(pz.get("links", 6)))
	plaque.position = CaveSdf.v3(pz.get("anchor", [31.0, 2.95, -36.9]))
	add_child(plaque)
	# кронштейн подвеса: кованая балка из стены над окном
	var kit := MeshKit.new()
	kit.box(Transform3D(Basis.IDENTITY, plaque.position + Vector3(0, 0.05, -0.35)), Vector3(0.12, 0.12, 0.9), Color(0.16, 0.15, 0.15))
	StoneKit.niche_frame(kit, Transform3D(Basis.IDENTITY, plaque.position + Vector3(0, -2.75, -0.15)), 1.9, 2.6, StoneKit.STONE, _rng)
	add_child(CaveLook.mason_instance(kit, "Окно_таблички"))
	var clue := _clue(cc, plaque.plate, CaveSdf.v3(cc.get("read_at", [31.0, -2.4, -33.0])), 3.4)
	plaque.turned.connect(func() -> void:
		clue.reveal()
		if story != null:
			story.event({"on": "signal", "arg": "dg_plaque_turned"}))
	if plaque.is_turned or Game.has_flag("dg_plaque_turned"):
		clue.reveal()


# ---------------------------------------------------------------- ключевая дверь «Дешифровка»

func _build_decode() -> void:
	var cfg: Dictionary = data.get("puzzles", {}).get("decode", {})
	if cfg.is_empty():
		return
	var pz: Dictionary = data.get("puzzles", {})
	var answer := [str(pz.get("fire_order", {}).get("clue", {}).get("glyph", "crown")),
		str(pz.get("hollow", {}).get("clue", {}).get("glyph", "key")),
		str(pz.get("plaque", {}).get("clue", {}).get("glyph", "wave"))]
	var flags := [str(pz.get("fire_order", {}).get("clue", {}).get("flag", "dg_clue_1")),
		str(pz.get("hollow", {}).get("clue", {}).get("flag", "dg_clue_2")),
		str(pz.get("plaque", {}).get("clue", {}).get("flag", "dg_clue_3"))]
	decode = DecodeDoor.new().setup(answer, flags, cfg.get("start", [2, 4, 0]), cfg)
	decode.position = _on_floor(CaveSdf.v3(cfg.get("at", [0.0, -2.4, -55.2])))
	decode.rotation.y = deg_to_rad(float(cfg.get("yaw", 0.0)))
	add_child(decode)
	decode.decoded.connect(func() -> void:
		if Game.quest("q_incubator") < 3:
			Game.set_quest("q_incubator", 3)
		if story != null:
			story.event({"on": "signal", "arg": "dg_door_decoded"}))


# ---------------------------------------------------------------- отдых

func _build_rest() -> void:
	var n := 0
	for r in data.get("rest", []):
		n += 1
		var rp := RestPoint.new().setup("Камень_отдыха-%d" % n)
		rp.position = _on_floor(CaveSdf.v3(r["at"]))
		add_child(rp)


# ---------------------------------------------------------------- свет залов, реквизит, бюджет теней (§3.5, §10)

## Холодное заполнение (числа Ghost of a Tale — REFS_NOTES): 1–2 широких слабых синих огня на зал под сводом,
## без теней — формы читаются вдали от факелов; тёплые огни короткие (4–7 м), тени — у ближайших (бюджет).
func _build_fills() -> void:
	var fc: Dictionary = data.get("fills", {})
	if fc.is_empty():
		return
	for rd in data.get("rooms", []):
		var c := CaveSdf.v3(rd["c"])
		var r: Array = rd.get("r", [6, 6])
		var rad := maxf(float(r[0]), float(r[1]))
		var n := int(rd.get("fills", fc.get("per_room", 1)))
		for i in n:
			var off := Vector3.ZERO
			if n > 1:
				var a := TAU * i / n + 0.6
				off = Vector3(cos(a) * float(r[0]) * 0.45, 0, sin(a) * float(r[1]) * 0.45)
			var top := minf(float(rd.get("ceil", 6.0)) * float(fc.get("height_k", 0.7)), float(rd.get("ceil", 6.0)) - 0.8)
			var l := OmniLight3D.new()
			l.name = "Заполнение_%s_%d" % [str(rd["id"]), i]
			l.light_bake_mode = Light3D.BAKE_DISABLED
			l.light_color = Color(str(rd.get("fill_color", fc.get("color", "#7f97c4"))))
			l.light_energy = float(rd.get("fill_energy", fc.get("energy", 0.6)))
			l.omni_range = rad * float(fc.get("range_k", 1.5))
			l.omni_attenuation = float(fc.get("attenuation", 0.8))
			l.light_specular = float(fc.get("specular", 0.15))
			l.light_volumetric_fog_energy = float(fc.get("fog_energy", 0.4))
			l.shadow_enabled = false
			l.position = c + off + Vector3.UP * top
			add_child(l)
			fills.append(l)


## Реквизит по данным: dress.place — [{id, at: [x, y, z], yaw, wall: [x, y, z] (прижать к стене)}].
func _build_dress() -> void:
	props = DungeonProps.new(self, int(data.get("seed", 11)) + 3)
	for p in data.get("dress", {}).get("place", []):
		var at := CaveSdf.v3(p["at"])
		if p.has("wall"):
			var wd := CaveSdf.v3(p["wall"]).normalized()
			var fl := _on_floor(at)
			var hit := _wall_hit(fl + Vector3.UP * float(p.get("probe_y", 0.6)), wd)
			at = hit - wd * float(p.get("gap", 0.5))
			at.y = fl.y
		else:
			at = _on_floor(at) if not bool(p.get("air", false)) else at
		if bool(p.get("ceil", false)):
			at.y = _ceil_y(_on_floor(at)) - float(p.get("below", 1.9))
		var yaw := deg_to_rad(float(p.get("yaw", _rng.randf() * 360.0)))
		var xf := Transform3D(Basis(Vector3.UP, yaw), at)
		if p.has("scale"):
			xf = xf.scaled_local(Vector3.ONE * float(p["scale"]))
		var extra: Dictionary = p.get("set", {}).duplicate()
		if str(p["id"]) == "cage_hang":
			extra["ceil"] = _ceil_y(at) - at.y - 0.1          # цепь клетки — до свода над ней
		props.add(str(p["id"]), xf, extra)
	props.commit()


# ---------------------------------------------------------------- боковая галерея: «Капельная плита» и «Тёмная дверь»

## Обе головоломки — по данным (puzzles.drip_plates, puzzles.dark_door); нет записи — нет и головоломки.
func _build_side_puzzles() -> void:
	var pz: Dictionary = data.get("puzzles", {})
	var srng := RandomNumberGenerator.new()          # свой счётчик: остальной уровень (враги, реквизит) не сдвигается
	srng.seed = int(data.get("seed", 11)) + 17
	var dp: Dictionary = pz.get("drip_plates", {})
	if not dp.is_empty():
		_build_plates(dp)
	var dd: Dictionary = pz.get("dark_door", {})
	if not dd.is_empty():
		_build_dark_door(dd, srng)


func _side_door(title: String, cfg: Dictionary) -> StoneDoor:
	var door := StoneDoor.new().setup(title, float(cfg.get("w", 2.4)), float(cfg.get("h", 2.5)), "lift", data.get("doors", {}))
	door.hint = str(cfg.get("hint", ""))
	door.position = _on_floor(CaveSdf.v3(cfg.get("at", [0, 0, 0])))
	door.rotation.y = deg_to_rad(float(cfg.get("yaw", 0.0)))
	add_child(door)
	return door


func _side_chest(cfg: Dictionary) -> void:
	if cfg.is_empty():
		return
	var ch := Chest.new().setup(str(cfg.get("item", "mana")), str(cfg.get("id", "")), bool(cfg.get("gold", false)))
	ch.position = _on_floor(CaveSdf.v3(cfg["at"]))
	ch.rotation.y = deg_to_rad(float(cfg.get("yaw", 0.0)))
	add_child(ch)


func _build_plates(dp: Dictionary) -> void:
	plates = DripPlates.new().setup(dp)
	plates.position = _on_floor(CaveSdf.v3(dp["at"]))
	plates.rotation.y = deg_to_rad(float(dp.get("yaw", 0.0)))
	add_child(plates)
	plates.build(func(p: Vector3) -> float: return _floor_y(p))
	# капель — только над ловушками и чаще обычной: лужица на плите, круги, свой «кап»
	var dcfg: Dictionary = data.get("drip", {}).duplicate()
	dcfg.merge(dp.get("drip", {}), true)
	var n := 0
	for t in plates.traps:
		n += 1
		var p := plates.to_global(plates.cell_local(Vector2i(int(t[0]), int(t[1]))))
		p.y = _floor_y(p) + 0.05
		var d := CaveDrip.new().setup(_ceil_y(p) - p.y - 0.1, dcfg)
		d.name = "Капель_плиты-%d" % n
		d.position = p
		add_child(d)
		drips.append(d)
	var wet: Array = []
	for d in drips:
		wet.append((d as Node3D).position)
	CaveLook.set_drips(_rock_mat, wet, float(data.get("drip", {}).get("wet_r", 1.1)))
	plates_door = _side_door("Заслонка_галереи", dp.get("door", {}))
	var flag := str(dp.get("flag", "dg_plates_done"))
	plates.solved.connect(func() -> void:
		Game.set_flag(flag)
		plates_door.open())
	if Game.has_flag(flag):
		plates.state = "solved"
		plates_door.set_open_now(true)
	_side_chest(dp.get("chest", {}))


func _build_dark_door(dd: Dictionary, srng: RandomNumberGenerator) -> void:
	dark_door = _side_door("Тёмная_дверь", dd.get("door", {}))
	var cs: Array = []
	var n := 0
	for a in dd.get("candles", []):
		n += 1
		var f := _make_fire("candles", _on_floor(CaveSdf.v3(a)), true, false, "Свечи_у_плиты-%d" % n)
		f.rotation.y = srng.randf() * TAU
		cs.append(f)
	dark = DarkDoorPuzzle.new().setup(dark_door, cs, float(dd.get("relight", 3.0)), str(dd.get("flag", "dg_dark_open")))
	add_child(dark)
	if Game.has_flag(dark.flag):
		dark.open_now(true)
	_side_chest(dd.get("chest", {}))


func _build_budget() -> void:
	budget = LightBudget.new().setup(data.get("fire", {}))
	add_child(budget)
	for f in fires:
		budget.add_fire(f as CaveFire)


# ---------------------------------------------------------------- Инкубатор: «Жертва» и выбор

func _build_finale() -> void:
	var f: Dictionary = data.get("finale", {})
	if f.is_empty():
		return
	center = _on_floor(CaveSdf.v3(f.get("center", [0.0, -3.6, -76.0])))
	var kit := MeshKit.new()
	var body := StaticBody3D.new()
	body.name = "Колонны_Инкубатора"
	body.collision_layer = Player.LAYER_WORLD
	body.collision_mask = 0
	add_child(body)
	# кольцо колонн — укрытие и гладкие грани для рикошета кинжала в спину пленника
	var cc: Dictionary = f.get("columns", {})
	var col_pos: Array = []
	for a in cc.get("angles", []):
		var ang := deg_to_rad(float(a))
		var p := _on_floor(center + Vector3(cos(ang), 0, sin(ang)) * float(cc.get("ring_r", 8.2)))
		var h := minf(float(cc.get("height", 9.0)), _ceil_y(p) - p.y + 0.4)
		var r := float(cc.get("r", 0.62))
		StoneKit.column(kit, p, h, r, StoneKit.STONE.darkened(0.03), _rng)
		_cyl_col(body, p, r * 1.02, h)
		col_pos.append(p)
	# стелы отскока: плоские грани, чуть повёрнутые от центра, — кинжал от них уходит пленнику в спину (§6.3)
	var sc: Dictionary = f.get("steles", {})
	for it in sc.get("items", []):
		var ang := deg_to_rad(float(it[0]))
		var p := _on_floor(center + Vector3(cos(ang), 0, sin(ang)) * float(sc.get("r", 6.0)))
		var n := Vector2(-cos(ang), -sin(ang)).rotated(deg_to_rad(float(it[1])))
		var xf := Transform3D(Basis(Vector3.UP, atan2(n.x, n.y)), p)
		var w := float(sc.get("w", 2.0))
		var h := float(sc.get("h", 2.3))
		var t := float(sc.get("t", 0.5))
		StoneKit.block(kit, xf * Transform3D(Basis(), Vector3(0, h * 0.5, 0)), Vector3(w, h, t), StoneKit.STONE.darkened(0.06), _rng)
		StoneKit.block(kit, xf * Transform3D(Basis(), Vector3(0, 0.15, 0.05)), Vector3(w + 0.4, 0.3, t + 0.3), StoneKit.STONE.darkened(0.12), _rng)
		_box_col(body, xf * Transform3D(Basis(), Vector3(0, h * 0.5, 0)), Vector3(w, h, t))
		var rune := GlyphArt.plate(str(sc.get("glyph", "eye")), 0.34, Color(0.75, 1.0, 0.7), 0.35)
		rune.transform = xf * Transform3D(Basis(), Vector3(0, h * 0.62, t * 0.5 + 0.02))
		add_child(rune)
		steles.append(p)
	# коконы у стен
	var pc: Dictionary = f.get("pods", {})
	var src := center + Vector3.UP * 1.2
	for i in int(pc.get("count", 8)):
		var ang := deg_to_rad(float(pc.get("offset_deg", 22.5)) + 360.0 * i / float(pc.get("count", 8)))
		var p := _on_floor(center + Vector3(cos(ang), 0, sin(ang)) * float(pc.get("ring_r", 11.6)))
		var pod := IncubatorPod.new().setup(src)
		pod.name = "Кокон-%d" % (i + 1)
		pod.position = p
		pod.rotation.y = _yaw_to(p, center)
		add_child(pod)
		pods.append(pod)
	# жаровни по кругу и ключевой свет над пленником (как центральный свет боссовых залов — 5 м над полом)
	var bc: Dictionary = f.get("braziers", {})
	var bn := 0
	for a in bc.get("angles", []):
		bn += 1
		var ang := deg_to_rad(float(a))
		_make_fire("brazier", _on_floor(center + Vector3(cos(ang), 0, sin(ang)) * float(bc.get("ring_r", 10.2))), true, bn <= 2, "Жаровня_Инкубатора-%d" % bn)
	var kl: Dictionary = f.get("key_light", {})
	var key := lamp(center + Vector3.UP * float(kl.get("h", 5.0)), Color(str(kl.get("color", "#c8ffb0"))), float(kl.get("energy", 3.2)), float(kl.get("range", 14.0)), true)
	key.name = "Ключевой_свет"
	key.light_volumetric_fog_energy = 2.0
	# выбор уже сделан (вернулись после концовки): пленника нет — убит или ушёл, коконы в итоговом виде, ворота открыты
	var chose := "kill" if Game.has_flag("victim_killed") else ("spare" if Game.has_flag("victim_spared") else "")
	if chose != "":
		fight = "done"
		ending = str((f.get("endings", {}) as Dictionary).get(chose, {}).get("id", chose))
		for p: IncubatorPod in pods:
			p.settle("burst" if chose == "kill" else "withered")
		body.add_child(CaveLook.mason_instance(kit, "Вид"))
		return
	# пленник
	var title := str(f.get("title", "Жертва"))
	victim = spawn_enemy(str(f.get("kind", "victim")), title, center + Vector3.UP * 0.1, PI, VictimBoss.new()) as VictimBoss
	victim.dormant = true
	victim.cast_anchor = Vector3.INF
	victim.choice_ready.connect(_on_choice_ready)
	victim.chose.connect(_on_chose)
	victim.summoned.connect(_on_summon)
	victim.phase_changed.connect(func(_ph: int) -> void:
		if hud != null:
			hud.banner(str(victim.d.get("rage_text", "Цепи звенят — пленник рвётся!")), 1.8))
	# оковы: от колец в колоннах к рукам пленника
	for idx in f.get("chained", []):
		var k := int(idx)
		if k < 0 or k >= col_pos.size():
			continue
		var cp: Vector3 = col_pos[k]
		var ring_at := cp + (center - cp).normalized() * (float(cc.get("r", 0.62)) + 0.05) + Vector3.UP * float(f.get("chain_h", 2.8))
		kit.cylinder(Transform3D(Basis(Vector3(1, 0, 0), PI * 0.5).rotated(Vector3.UP, _yaw_to(cp, center)), ring_at), 0.12, 0.12, 0.05, 10, Color(0.16, 0.15, 0.15))
		var bcn := BindChain.new().setup(ring_at, victim, Vector3(0, 1.25, 0), float(f.get("chain_sag", 0.6)))
		bcn.name = "Оковы-%d" % (k + 1)
		add_child(bcn)
		binds.append(bcn)
	body.add_child(CaveLook.mason_instance(kit, "Вид"))
	var sp := SpareChains.new()
	sp.lvl = self
	sp.name = "Цепи_пленника"
	sp.position = center
	add_child(sp)


## E у пленника на коленях — снять цепи.
class SpareChains extends Interactable:
	var lvl: DungeonLevel

	func _init() -> void:
		super._init()
		prompt = "Снять цепи"
		reach = 2.8
		use_time = 0.4

	func can_interact(_p: Player) -> bool:
		return lvl != null and lvl.victim != null and is_instance_valid(lvl.victim) and lvl.victim.choosing

	func interact(_p: Player) -> void:
		if can_interact(_p):
			lvl.victim.spare()

	func _process(_dt: float) -> void:
		if lvl != null and lvl.victim != null and is_instance_valid(lvl.victim):
			global_position = lvl.victim.global_position


func _start_fight() -> void:
	if fight != "idle" or victim == null:
		return
	fight = "fight"
	victim.dormant = false
	victim.alerted = true
	victim.wake()
	if doors.has("inc_gate"):
		(doors["inc_gate"] as StoneDoor).close()
	if hud != null:
		hud.show_boss(victim, str(victim.d.get("name", victim.name)))
	Audio.music("boss_battle")
	for p: IncubatorPod in pods:
		p.feeding = true
	if Game.quest("q_incubator") < 3:
		Game.set_quest("q_incubator", 3)
	Trace.line("victim fight start")
	if story != null:
		story.event({"on": "combat", "what": "victim_wake"})


func _on_summon(count: int) -> void:
	var alive: Array = []
	for p: IncubatorPod in pods:
		if p.state == "alive":
			alive.append(p)
	alive.sort_custom(func(a: IncubatorPod, b: IncubatorPod) -> bool:
		return a.global_position.distance_to(player.global_position) > b.global_position.distance_to(player.global_position))
	for i in count:
		var pos: Vector3
		if i < alive.size():
			var pod: IncubatorPod = alive[i]
			pod.burst()
			pos = pod.global_position + (center - pod.global_position).normalized() * 0.9
		else:
			var ang := _rng.randf() * TAU
			pos = _on_floor(center + Vector3(cos(ang), 0, sin(ang)) * 7.0)
		_brood_n += 1
		var e := spawn_enemy(str(data.get("finale", {}).get("summon_kind", "brood")), "Выводок-%d" % _brood_n, pos + Vector3.UP * 0.1, _yaw_to(pos, player.global_position))
		e.alerted = true
		e.view.play_from("Skeletons_Awaken_Floor", 0.0, 1.6, 0.0)
		e._go(Enemy.S.HIT)
		Fx.dust_ring(self, pos, 1.2)


func _clear_brood() -> void:
	for e in enemies.duplicate():
		if is_instance_valid(e) and str(e.name).begins_with("Выводок"):
			enemies.erase(e)
			if not (e as Enemy).is_dead():
				Fx.dust_ring(self, (e as Enemy).global_position, 1.0)
			e.queue_free()


func _on_choice_ready() -> void:
	fight = "choice"
	_clear_brood()
	for p: IncubatorPod in pods:
		p.feeding = false
	var tipt := str(data.get("finale", {}).get("choice_tip", "ЛКМ — добить   ·   E — снять цепи"))
	if hud != null:
		hud.banner(tipt, 6.0)
		hud.show_tip(tipt, true)
	Trace.line("victim choice ready")
	if story != null:
		story.event({"on": "combat", "what": "victim_kneel"})


func _on_chose(what: String) -> void:
	fight = "done"
	var f: Dictionary = data.get("finale", {})
	var oc := VictimRules.outcome(what, {"endings": f.get("endings", {}), "quest_done_stage": 4})
	ending = str(oc["ending"])
	Game.set_flag(str(oc["flag"]))
	Game.set_flag("dg_ending_" + ending)
	Game.set_quest("q_incubator", int(oc["quest_stage"]))
	_clear_brood()
	if what == "spare":
		for b: BindChain in binds:
			b.break_apart(center.y)
		for p: IncubatorPod in pods:
			p.wither()
	else:
		for p: IncubatorPod in pods:
			p.burst()
	if hud != null:
		hud.show_boss(null, "")
		hud.clear_tips()
	if doors.has("inc_gate"):
		(doors["inc_gate"] as StoneDoor).open()
	Audio.music(str(data.get("music", "amb_cave_dark")))
	var e: Dictionary = (f.get("endings", {}) as Dictionary).get(what, {})
	get_tree().create_timer(1.6, false).timeout.connect(func() -> void:
		if is_inside_tree():
			EndingCard.show_on(self, e))
	Trace.line("victim ending %s" % ending)
	if story != null:
		story.event({"on": "signal", "arg": str(oc["signal"])})


func _finale_tick() -> void:
	if victim == null or not is_instance_valid(victim) or player == null:
		return
	match fight:
		"idle":
			var d := Vector2(player.global_position.x - center.x, player.global_position.z - center.z).length()
			if d < float(data.get("finale", {}).get("wake_r", 10.5)) and player.hp > 0 and absf(player.global_position.y - center.y) < 3.0:
				_start_fight()
		"fight":
			var fill := VictimRules.pods_fill(victim.hp_f, victim.max_hp, victim.vcfg)
			for p: IncubatorPod in pods:
				if p.state == "alive":
					p.fill = fill


func on_respawn() -> void:
	if fight == "fight":
		fight = "idle"
		_clear_brood()
		victim.reset_fight()
		victim.global_position = center + Vector3.UP * 0.1
		victim.dormant = true
		for p: IncubatorPod in pods:
			p.feeding = false
			p.fill = 0.0
		if doors.has("inc_gate"):
			(doors["inc_gate"] as StoneDoor).open()
		if hud != null:
			hud.show_boss(null, "")
		Audio.music(str(data.get("music", "amb_cave_dark")))


# ---------------------------------------------------------------- враги на тактических точках

func _init_encounters() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--dg-spawn=off":
			spawn_on = false
	for e in data.get("encounters", []):
		encounters.append({"cfg": e, "state": "dormant", "members": []})


func _physics_process(_dt: float) -> void:
	_commands()
	_finale_tick()
	_exit_tick()
	if player == null or not spawn_on:
		return
	var hp := Vector2(player.global_position.x, player.global_position.z)
	var sc: Dictionary = data.get("spawn_cfg", {})
	for enc in encounters:
		match str(enc["state"]):
			"dormant":
				if _should_wake(enc, hp, sc):
					_wake(enc)
			"active":
				var alive := 0
				for m in enc["members"]:
					if is_instance_valid(m) and not (m as Enemy).is_dead():
						alive += 1
				if alive == 0:
					enc["state"] = "cleared"
					Trace.line("dungeon encounter cleared %s" % str(enc["cfg"]["id"]))


func _process(dt: float) -> void:
	super._process(dt)
	if player == null:
		return
	var r := room_at(player.global_position)
	if r != room and r != "":
		room = r
		Audio.set_zone(_zone_of(r))


## Проснуться ли группе: trigger — герой вошёл в круг (как зоны-триггеры отрядов Mini Ninjas, в ~15–20 м перед
## ними); distance — подошёл и видит место; zone — вошёл в зону. Никогда — пока герой в безопасном круге (вход, отдых,
## место прибытия: шагнувшего из прохода не встречают ударом в спину).
func _should_wake(enc: Dictionary, hp: Vector2, sc: Dictionary) -> bool:
	if SpawnRules.in_zone(hp, safe_zones) in ["entrance", "rest", "arrival"]:
		return false
	var cfg: Dictionary = enc["cfg"]
	var at := Vector2(float(cfg["at"][0]), float(cfg["at"][1]))
	var d := hp.distance_to(at)
	match str(cfg.get("wake", "distance")):
		"trigger":
			var tr := Vector2(float(cfg["trigger"][0]), float(cfg["trigger"][1]))
			return hp.distance_to(tr) < float(cfg.get("trigger_r", 5.0)) and d >= float(sc.get("min_player_dist", 7.0)) * 0.5
		"zone":
			var z: Dictionary = cfg["zone"]
			return hp.distance_to(Vector2(float(z["c"][0]), float(z["c"][1]))) < float(z["r"])
	var y := float(cfg.get("y", player.global_position.y))
	var sight := Sight.clear(get_world_3d(), player.global_position + Vector3.UP * 1.6, Vector3(at.x, y + 1.5, at.y), [player])
	return SpawnRules.should_wake(d, sight, false, sc)


func _wake(enc: Dictionary) -> void:
	enc["state"] = "active"
	var cfg: Dictionary = enc["cfg"]
	var at := Vector2(float(cfg["at"][0]), float(cfg["at"][1]))
	var pad := float(data.get("spawn_cfg", {}).get("push_pad", 1.0))
	for m in cfg.get("members", []):
		var p := at + Vector2(float(m["off"][0]), float(m["off"][1]))
		p = SpawnRules.push_out(p, safe_zones, pad)
		if SpawnRules.in_zone(p, safe_zones) != "":
			spawned_in_safe += 1
		var y := float(m.get("y", cfg.get("y", 0.0)))
		var pos := _on_floor(Vector3(p.x, y, p.y)) + Vector3.UP * 0.1
		var e := spawn_enemy(str(m["kind"]), str(m.get("name", m["kind"])), pos, _yaw_to(pos, player.global_position))
		e.alerted = true
		(enc["members"] as Array).append(e)
		spawned += 1
		_appear_fx(pos, e._height)
	Trace.line("dungeon encounter wake %s (%d)" % [str(cfg["id"]), (enc["members"] as Array).size()])
	if story != null:
		story.event({"on": "combat", "what": "encounter_" + str(cfg["id"])})


## Появление из тени: пыль и тёмный дымок, глухой удар.
func _appear_fx(pos: Vector3, h: float) -> void:
	var p := Fx._burst(self, pos + Vector3.UP * h * 0.5, 20, 0.9, 2.0, 0.7, Color(0.25, 0.22, 0.25, 0.8), Color(0.15, 0.12, 0.15, 0.0), 0.5, false)
	p.gravity = Vector3(0, 1.2, 0)
	Fx.dust_ring(self, pos + Vector3.UP * 0.05, 1.6)
	Audio.play_at("summon_small", pos, -4.0, 0.9)


# ---------------------------------------------------------------- выход наверх

func _exit_tick() -> void:
	if player == null or player.hp <= 0:
		return
	for k in (data.get("exits", {}) as Dictionary).keys():
		var ex: Dictionary = data["exits"][k]
		var at := CaveSdf.v3(ex["at"])
		var pp := player.global_position
		if Vector2(pp.x - at.x, pp.z - at.z).length() < float(ex.get("r", 1.8)) and absf(pp.y - at.y) < 2.5:
			go_to(str(ex.get("to", "overworld")), str(ex.get("spawn", "cave_exit")))
			return


# ---------------------------------------------------------------- панель, клавиши, команды

func _build_panel() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	_panel = Label.new()
	_panel.position = Vector2(16, 200)
	_panel.add_theme_font_size_override("font_size", 14)
	_panel.add_theme_color_override("font_outline_color", Color.BLACK)
	_panel.add_theme_constant_override("outline_size", 6)
	_panel.text = str(data.get("keys", ""))
	layer.add_child(_panel)


func _commands() -> void:
	for c in COMMANDS:
		if not Game.has_flag(c):
			continue
		Game.set_flag(c, false)
		match c:
			"dg_cmd_solve_fire":
				if fire_order != null:
					fire_order.force_solve()
			"dg_cmd_solve_all":
				solve_all()
			"dg_cmd_spawn_off":
				spawn_on = false
			"dg_cmd_spawn_on":
				spawn_on = true
			"dg_cmd_wake_all":
				for enc in encounters:
					if str(enc["state"]) == "dormant":
						_wake(enc)
			"dg_cmd_victim_low":
				victim_low()
			"dg_cmd_face_victim":
				face_victim()
			"dg_cmd_victim_phase2":        # бой и вторая фаза (55 %): открыт каст вампиризма
				if victim != null and fight == "idle":
					_start_fight()
				if victim != null:
					victim.hp = int(victim.max_hp * 0.55)
					victim.hp_f = float(victim.hp)
					victim._check_phase()
			"dg_cmd_reenter":              # настоящий уровень заново, без сброса игры: что решено — остаётся решённым
				go_to("dungeon", "boss")
			"dg_cmd_slowmo":
				Engine.time_scale = 0.3 if Engine.time_scale > 0.5 else 1.0
			"dg_cmd_open_door":
				if decode != null:
					decode.solve_now()


## Отладка: все головоломки решены, находки прочитаны, дверь открыта.
func solve_all() -> void:
	if fire_order != null:
		fire_order.force_solve()
	for hw: HollowWall in hollow_walls:
		if hw.hollow:
			hw.crumble()
	if plaque != null:
		plaque.force_turn()
	for fl in clues.keys():
		var c: ClueStone = clues[fl]
		c.reveal()
		c.done = true
		Game.set_flag(str(fl))
	if decode != null:
		decode.solve_now()
	if plates != null:
		plates.force_solve()
	if dark != null:
		dark.open_now(true)


## Отладка: пленник в бою и почти на пороге выбора (12 %).
func victim_low() -> void:
	if victim == null:
		return
	if fight == "idle":
		_start_fight()
	var v := maxi(VictimRules.choice_floor(victim.max_hp, victim.vcfg) + 1, int(victim.max_hp * 0.12))
	victim.hp = v
	victim.hp_f = float(v)
	victim._check_phase()


## Встать в 1,6 м перед пленником лицом к нему (сценарии выбора: пленник ходит на цепях, точку заранее не знать).
func face_victim() -> void:
	if victim == null or player == null:
		return
	var vp := victim.global_position
	var away := Vector3(vp.x - center.x, 0, vp.z - center.z)
	if away.length() < 0.3:
		away = Vector3(0, 0, 1)
	var at := _on_floor(vp + away.normalized() * 1.6) + Vector3.UP * 0.1
	var d := vp - at
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.facing_yaw = atan2(-d.x, -d.z)
	player.reset_physics_interpolation()
	if camera_rig != null:
		camera_rig.yaw = player.facing_yaw
		camera_rig.snap()


func _unhandled_input(ev: InputEvent) -> void:
	if not test_mode or not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	match (ev as InputEventKey).physical_keycode:
		KEY_F1:
			go_to("dungeon_lab", "")
		KEY_F2:
			jump_to("fire")
		KEY_F3:
			jump_to("drip")
		KEY_F4:
			jump_to("door")
		KEY_F5:
			jump_to("boss")
		KEY_F6:
			jump_to("boss")
			victim_low()
			Game.toast.emit("Пленник — на 12 %")
		KEY_F7:
			spawn_on = not spawn_on
			Game.toast.emit("Враги " + ("появляются" if spawn_on else "не появляются"))
		KEY_F8:
			Engine.time_scale = 0.3 if Engine.time_scale > 0.5 else 1.0
			Game.toast.emit("Замедление" if Engine.time_scale < 1.0 else "Обычная скорость")
		KEY_F9:
			solve_all()
			Game.toast.emit("Головоломки решены")


func jump_to(where: String) -> void:
	var s: Dictionary = data.get("spawns", {}).get(where, {})
	if s.is_empty():
		return
	var at := _on_floor(CaveSdf.v3(s["at"])) + Vector3.UP * 0.1
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.facing_yaw = deg_to_rad(float(s.get("yaw", 0.0)))
	player.reset_physics_interpolation()
	if camera_rig != null:
		camera_rig.yaw = player.facing_yaw
		camera_rig.snap()


func debug_level_state() -> Dictionary:
	var lit := 0
	for f: CaveFire in fires:
		if f.lit:
			lit += 1
	var chain_hits := 0
	for c: SwingingChain in chains:
		chain_hits += c.hits
	var dropped := 0
	for d: CaveDrip in drips:
		dropped += d.drops
	var read := 0
	for fl in clues.keys():
		if Game.has_flag(str(fl)):
			read += 1
	var st := {"dg_room": room, "dg_spawned": spawned, "dg_spawned_in_safe": spawned_in_safe,
		"dg_fires": fires.size(), "dg_fires_lit": lit, "dg_chains": chains.size(), "dg_chain_hits": chain_hits,
		"dg_drops": dropped, "dg_mesh_tris": int(mesh_stats.get("tris", 0)), "dg_mesh_ms": int(mesh_stats.get("ms", 0)),
		"dg_fire_solved": fire_order != null and fire_order.is_solved, "dg_fire_n": int(fire_order.state["n"]) if fire_order != null else 0,
		"dg_fire_fails": fire_order.fails if fire_order != null else 0,
		"dg_fire_door_open": doors.has("fire_door") and (doors["fire_door"] as StoneDoor).is_open,
		"dg_clues_read": read, "dg_door_open": decode != null and decode.is_open,
		"dg_dials": str(decode.dials) if decode != null else "",
		"dg_plaque_turned": plaque != null and plaque.is_turned, "dg_plaque_hits": plaque.hits if plaque != null else 0,
		"dg_fight": fight, "dg_ending": ending,
		"dg_gate_open": doors.has("inc_gate") and (doors["inc_gate"] as StoneDoor).is_open,
		"dg_wood_open": wood_door != null and wood_door.is_open}
	var hollow_k := 0
	var solid_k := 0
	var broken := false
	for hw: HollowWall in hollow_walls:
		hollow_k += hw.hollow_knocks
		solid_k += hw.solid_knocks
		broken = broken or hw.broken
	st["dg_hollow_knocks"] = hollow_k
	st["dg_solid_knocks"] = solid_k
	st["dg_wall_broken"] = broken
	if budget != null:
		var b := budget.debug_state()
		st["dg_lights"] = int(b["lights"])
		st["dg_shadowed"] = int(b["shadowed"])
	if props != null:
		st["dg_props"] = int(props.stats()["props"])
	st["dg_fills"] = fills.size()
	if plates != null:
		var ps := plates.debug_state()
		st["dg_plates_state"] = str(ps["state"])
		st["dg_plates_where"] = str(ps["where"])
		st["dg_plates_fails"] = int(ps["fails"])
		st["dg_plates_door_open"] = plates_door != null and plates_door.is_open
	if dark != null:
		var ds := dark.debug_state()
		st["dg_dark_open"] = bool(ds["open"])
		st["dg_dark_lit"] = int(ds["lit"])
		st["dg_dark_gusts"] = int(ds["gusts"])
		st["dg_dark_door_open"] = dark_door != null and dark_door.is_open
	if victim != null and is_instance_valid(victim):
		st["dg_victim_hp"] = victim.hp
		st["dg_victim_choosing"] = victim.choosing
		st["dg_victim_choice"] = victim.choice
		st["dg_victim_leaked"] = snappedf(victim.leaked, 0.01)
		st["dg_victim_phase"] = victim.phase
		st["dg_victim_casts_broken"] = victim.casts_broken
	var burst := 0
	var withered := 0
	var fill := 0.0
	for p: IncubatorPod in pods:
		burst += 1 if p.state == "burst" else 0
		withered += 1 if p.state == "withered" else 0
		fill = maxf(fill, p.fill)
	st["dg_pods_burst"] = burst
	st["dg_pods_withered"] = withered
	st["dg_pod_fill"] = snappedf(fill, 0.01)
	var broke := 0
	for b: BindChain in binds:
		broke += 1 if b.broken else 0
	st["dg_binds_broken"] = broke
	return st

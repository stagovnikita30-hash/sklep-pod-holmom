class_name HingedDoor
extends Interactable
## Дверь на петлях: одна или две створки, плавный ход (пружина с лёгким перехлёстом в конце, без рывка),
## столкновения створок двигаются вместе с ними (AnimatableBody3D — герой не проходит сквозь закрытую и его не
## «телепортирует» открывающаяся), позиционный звук открывания, захлопывания и запертой двери (свой AudioStreamPlayer3D).
## Открывается по E (Interactable) или сама, когда герой ближе auto_radius. Числа — data/living_world.json → doors;
## поле с @export, заданное у узла (≥ 0 / не пустое), важнее конфига. Свои створки: res://art/custom/<model_id>.glb.
##
## Оси узла: проём в плоскости z = 0, от x = −width/2 до +width/2, от пола y = 0; −z — «внутрь» (туда открывается при
## swing = 1). Створка висит на петле у края проёма.

signal opened
signal closed

const PLANK := Color(0.36, 0.22, 0.12)
const IRON := Color(0.16, 0.16, 0.17)

@export var leaves := 1
@export var width := 1.4
@export var height := 2.4
@export var thickness := 0.08
@export var style := "plank"          ## plank — дом, iron — башня/мельница (окована), cave_gate — ворота пещеры
@export var swing := 1.0              ## 1 — внутрь (−z), −1 — наружу
@export var locked := false
@export var auto_radius := -1.0       ## < 0 — из конфига; 0 — только по E
@export var open_deg := -1.0          ## < 0 — из конфига
@export var model_id := ""            ## "" — по стилю: door_house / door_cave_gate

var cfg: Dictionary = {}
var is_open := false
var amount := 0.0                     ## 0 — закрыта, 1 — открыта на open_deg (с перехлёстом может быть чуть больше)
var moving := false
var _from := 0.0
var _to := 0.0
var _t := 0.0
var _dur := 1.0
var _leaf_bodies: Array = []
var _snd: AudioStreamPlayer3D
var _rattle := 0.0
var _idle_t := 0.0
var _check_t := 0.0
var _hint_done := false


## Собрать дверь. title — имя узла (видно в дереве сцены и в журнале).
func setup(title: String, cfg_: Dictionary = {}) -> HingedDoor:
	name = title
	cfg = cfg_ if not cfg_.is_empty() else ModelOverrides.cfg().get("doors", {})
	if open_deg < 0.0:
		open_deg = float(cfg.get("open_deg", 100.0))
	if auto_radius < 0.0:
		auto_radius = float(cfg.get("auto_radius", 0.0))
	reach = float(cfg.get("reach", 2.3))
	use_time = 0.25
	_update_prompt()
	var lw := width / float(leaves)
	for i in leaves:
		var side := -1.0 if i == 0 else 1.0           # петля левой створки — слева (x = −w/2), правой — справа
		var body := AnimatableBody3D.new()
		body.name = "Створка%d" % i
		body.collision_layer = Player.LAYER_WORLD
		body.collision_mask = 0
		body.sync_to_physics = true
		body.position = Vector3(side * width * 0.5, 0.0, 0.0)
		add_child(body)
		var look := _leaf_model(lw, side)
		body.add_child(look)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(lw - 0.02, height - 0.02, maxf(thickness, 0.08))
		cs.shape = bs
		cs.position = Vector3(-side * lw * 0.5, height * 0.5, 0.0)
		body.add_child(cs)
		_leaf_bodies.append(body)
	_snd = SfxBank.player3d(self, cfg, "Звук")
	_snd.position = Vector3(0, height * 0.6, 0)
	set_physics_process(auto_radius > 0.0 or locked)
	return self


func _update_prompt() -> void:
	prompt = "Заперто" if locked else ("Закрыть" if is_open else "Открыть")


func can_interact(_p: Player) -> bool:
	return not moving or locked


func interact(_p: Player) -> void:
	if locked:
		rattle()
		Game.toast.emit("Заперто")
		return
	if is_open:
		close()
	else:
		open()


func open() -> void:
	if locked or is_open:
		return
	is_open = true
	_start(1.0, float(cfg.get("open_sec", 0.95)))
	SfxBank.play(_snd, str(cfg.get("sound_open", "door_open")), 1.0 if style == "plank" else 0.85, 0.0, float(cfg.get("volume_db", 0.0)))
	_update_prompt()
	opened.emit()


func close() -> void:
	if not is_open:
		return
	if _someone_in_sweep():
		return                                       # не хлопать дверью по герою: подождём
	is_open = false
	_start(0.0, float(cfg.get("close_sec", 0.8)))
	_update_prompt()


## Запертая: дёрнуть створку и звякнуть засовом.
func rattle() -> void:
	_rattle = 0.45
	SfxBank.play(_snd, str(cfg.get("sound_locked", "door_rattle")), 1.0, 0.0, float(cfg.get("volume_db", 0.0)))
	set_physics_process(true)


func set_locked(v: bool) -> void:
	locked = v
	_update_prompt()
	set_physics_process(auto_radius > 0.0 or locked or moving)


## Сразу открыта/закрыта без звука (загрузка, сохранение).
func set_open_now(v: bool) -> void:
	is_open = v
	amount = 1.0 if v else 0.0
	moving = false
	_apply(0.0)
	_update_prompt()


func _start(to: float, sec: float) -> void:
	_from = amount
	_to = to
	_t = 0.0
	_dur = maxf(0.05, sec * absf(to - amount))
	moving = true
	set_physics_process(true)


## Ход створки: плавный разгон и торможение (smoothstep), в конце перехлёст overshoot и возврат — дверь «доходит»
## по инерции, а не встаёт как вкопанная. p — доля времени хода 0..1. curve(0) = 0, curve(1) = 1.
static func curve(p: float, overshoot: float) -> float:
	p = clampf(p, 0.0, 1.0)
	var base := p * p * (3.0 - 2.0 * p)
	return base + overshoot * sin(PI * p) * p * p


func _physics_process(dt: float) -> void:
	if moving:
		_t += dt
		var p := _t / _dur
		amount = lerpf(_from, _to, curve(p, float(cfg.get("overshoot", 0.07))))
		if p >= 1.0:
			amount = _to
			moving = false
			if _to <= 0.0:
				SfxBank.play(_snd, str(cfg.get("sound_close", "door_close")), 1.0 if style == "plank" else 0.8, 0.0, float(cfg.get("volume_db", 0.0)))
				closed.emit()
	var jitter := 0.0
	if _rattle > 0.0:
		_rattle -= dt
		jitter = sin(_rattle * 70.0) * float(cfg.get("locked_rattle_deg", 2.2)) * clampf(_rattle / 0.45, 0.0, 1.0)
	_apply(jitter)
	_check_t -= dt
	if _check_t <= 0.0:
		_check_t = 0.2
		_auto(0.2)
	if not moving and _rattle <= 0.0 and auto_radius <= 0.0 and not locked:
		set_physics_process(false)                  # покой: дверь не считается


func _apply(jitter_deg: float) -> void:
	var a := deg_to_rad(open_deg * amount + jitter_deg) * swing
	for i in _leaf_bodies.size():
		var b: AnimatableBody3D = _leaf_bodies[i]
		b.rotation.y = a if i == 0 else -a


## Сама открывается/закрывается по близости героя (auto_radius > 0); запертая — дребезжит один раз, когда герой
## подходит (как «звук закрытой двери» на подходе к воротам).
func _auto(step: float) -> void:
	var p := _nearest_player_d()
	if locked:
		if p < 3.2 and not _hint_done:
			_hint_done = true
			rattle()
		elif p > 6.0:
			_hint_done = false
		return
	if auto_radius <= 0.0:
		return
	if p <= auto_radius:
		_idle_t = 0.0
		if not is_open:
			open()
	elif is_open and not moving:
		_idle_t += step
		if _idle_t >= float(cfg.get("auto_close_sec", 3.5)):
			close()


func _nearest_player_d() -> float:
	var best := INF
	for n in get_tree().get_nodes_in_group("player"):
		var d := (n as Node3D).global_position.distance_to(global_position)
		best = minf(best, d)
	return best


## Кто-то стоит там, где пройдёт створка при закрытии.
func _someone_in_sweep() -> bool:
	var lw := width / float(leaves)
	for g in ["player", "enemy"]:
		for n in get_tree().get_nodes_in_group(g):
			var local := to_local((n as Node3D).global_position)
			if absf(local.x) < width * 0.5 + 0.3 and local.z * swing < 0.35 and local.z * swing > -lw - 0.35 and local.y < height:
				return true
	return false


func debug_state() -> Dictionary:
	return {"name": str(name), "open": is_open, "amount": snappedf(amount, 0.01), "locked": locked, "moving": moving}


# ---------------------------------------------------------------- вид створки

## Створка от петли (x = 0) в сторону −side; своя .glb или процедурная: доски с щелями и разным тоном, нагели,
## поперечины и раскос, кованые петли-полосы, кольцо-ручка; у ворот пещеры — железные пояса и заклёпки.
func _leaf_model(lw: float, side: float) -> Node3D:
	var id := model_id if model_id != "" else ("door_cave_gate" if style == "cave_gate" else "door_house")
	if side > 0.0 and ModelOverrides.has(id + "_r"):   # правая створка двойных ворот — своя половина, если положена
		id += "_r"
	var custom := ModelOverrides.instance(id)
	if custom != null:
		var holder := Node3D.new()
		holder.name = "Вид"
		custom.position = Vector3(-side * lw * 0.5, 0, 0)
		holder.add_child(custom)
		return holder
	var kit := MeshKit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(name)) + int(side * 7.0)
	var th := thickness
	var dir := -side                               # от петли к краю
	var n_pl := maxi(3, int(round(lw / 0.24)))
	var pw := lw / n_pl
	var wood: Color = PLANK if style == "plank" else PLANK.darkened(0.25)
	for k in n_pl:
		var c := wood.lightened(rng.randf_range(-0.06, 0.08))
		var hk := height - rng.randf_range(0.0, 0.03)
		var x := dir * (pw * (k + 0.5))
		kit.cube(Vector3(x, hk * 0.5, 0.0), Vector3(pw - 0.012, hk, th), c, c.lightened(0.05))
	var batt := wood.darkened(0.18)
	for y: float in [0.38, height - 0.42]:         # поперечины с внутренней стороны
		kit.cube(Vector3(dir * lw * 0.5, y, -th * 0.5 - 0.025 * swing), Vector3(lw - 0.08, 0.14, 0.05), batt)
	var brace_len := Vector2(lw - 0.2, height - 0.95).length()
	var brace_ang := atan2(height - 0.95, lw - 0.2)
	kit.box(Transform3D(Basis(Vector3(0, 0, 1), -brace_ang * dir), Vector3(dir * lw * 0.5, height * 0.5, -th * 0.5 - 0.025 * swing)),
		Vector3(brace_len, 0.12, 0.045), batt)
	var bands: Array = [0.42, height - 0.45]
	if style != "plank":
		bands = [0.3, height * 0.5, height - 0.3]
	for y: float in bands:                         # кованые полосы-петли снаружи, к краю сужаются
		var blen := lw * (0.7 if style == "plank" else 0.96)
		kit.cube(Vector3(dir * blen * 0.5, y, th * 0.5 + 0.008), Vector3(blen, 0.07, 0.016), IRON)
		kit.cylinder(Transform3D(Basis.IDENTITY, Vector3(0.0, y - 0.07, 0.0)), 0.035, 0.035, 0.14, 6, IRON.lightened(0.1))
		var studs := 3 if style == "plank" else 6
		for s in studs:
			var sx := dir * (blen * (s + 0.5) / studs)
			kit.cube(Vector3(sx, y, th * 0.5 + 0.02), Vector3(0.035, 0.035, 0.02), IRON.lightened(0.18))
	var hx := dir * (lw - 0.18)                    # кольцо-ручка у свободного края
	var hy := height * 0.47
	var r := 0.09 if style == "plank" else 0.13
	for s in 10:
		var a0 := TAU * s / 10.0
		var a1 := TAU * (s + 1) / 10.0
		var p0 := Vector3(hx + cos(a0) * r * 0.6, hy - r + sin(a0) * r, th * 0.5 + 0.03)
		var p1 := Vector3(hx + cos(a1) * r * 0.6, hy - r + sin(a1) * r, th * 0.5 + 0.03)
		var mid := (p0 + p1) * 0.5
		var seg := p1 - p0
		kit.box(Transform3D(Basis(Vector3(0, 0, 1), atan2(seg.y, seg.x)), mid), Vector3(seg.length() + 0.01, 0.022, 0.022), IRON)
	kit.cube(Vector3(hx, hy, th * 0.5 + 0.02), Vector3(0.06, 0.06, 0.03), IRON.lightened(0.1))
	return kit.instance("Вид")

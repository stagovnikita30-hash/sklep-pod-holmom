class_name SwingingChain
extends Node3D
## Подвешенная цепь (подземелья, сени пещер): звенья — точки маятника (Верле) с выпрямлением длины, без суставов физики.
## Толкают её тела (герой, враги — Area3D вокруг цепи), снаряды (SwingingChain.projectile_pass из стрелы), сквозняк
## (idle_sway). В покое цепь засыпает и не считается; во сне только слегка покачивается целиком, пока видна.
## Звук — свой AudioStreamPlayer3D: звон при ударе, скрип в крайних точках сильного качания.
## Числа — data/living_world.json → chains; @export ≥ 0 у узла важнее. Своё звено: res://art/custom/chain_link.glb.
##
## Узел стоит в точке подвеса; цепь висит вниз (−y узла).

const GROUP := "swing_chains"
const IRON := Color(0.22, 0.21, 0.2)

@export var links := -1                ## звеньев; < 0 — из конфига
@export var link_len := -1.0
@export var weight := ""               ## hook | shackle | lantern | "" (без груза)

var cfg: Dictionary = {}
var asleep := false
var swing_deg := 0.0                   ## отклонение нижнего конца от вертикали (для проверок и звука)
var hits := 0                          ## сколько раз цепь толкнули (тела + снаряды) — для проверок
var _p := PackedVector3Array()         ## точки в осях узла: 0 — подвес
var _q := PackedVector3Array()         ## прошлые положения (Верле)
var _mm: MultiMeshInstance3D
var _holder: Node3D
var _weight_node: Node3D
var _area: Area3D
var _snd: AudioStreamPlayer3D
var _creak_snd: AudioStreamPlayer3D
var _still := 0.0
var _clink_t := 0.0
var _creak_t := 0.0
var _impulse := 0.0
var _last_sign := 0.0
var _t := 0.0
var _phase := 0.0


func setup(cfg_: Dictionary = {}) -> SwingingChain:
	cfg = cfg_ if not cfg_.is_empty() else ModelOverrides.cfg().get("chains", {})
	if links < 0:
		links = int(cfg.get("links", 10))
	if link_len < 0.0:
		link_len = float(cfg.get("link_len", 0.17))
	_phase = randf() * TAU
	return self


func _ready() -> void:
	if cfg.is_empty():
		setup()
	add_to_group(GROUP)
	_holder = Node3D.new()
	_holder.name = "Вид"
	add_child(_holder)
	_p.resize(links + 1)
	_q.resize(links + 1)
	for i in links + 1:
		_p[i] = Vector3(0, -link_len * i, 0)
		_q[i] = _p[i]
	_build_view()
	_build_area()
	_snd = SfxBank.player3d(self, cfg, "Звон")
	_creak_snd = SfxBank.player3d(self, cfg, "Скрип")
	_creak_snd.position = Vector3.ZERO
	_sync_view()
	_sleep()


func length() -> float:
	return links * link_len


## Конец цепи в мировых координатах.
func tip_global() -> Vector3:
	return to_global(_p[links])


# ---------------------------------------------------------------- толчки

## Толкнуть точку цепи около world_pos скоростью vel (м/с). Будит цепь.
func push_at(world_pos: Vector3, vel: Vector3, from_projectile: bool = false) -> void:
	var lp := to_local(world_pos)
	var lv := global_basis.inverse() * vel
	_wake()
	var best := 1
	var best_d := INF
	for i in range(1, _p.size()):
		var d := _p[i].distance_to(lp)
		if d < best_d:
			best_d = d
			best = i
	var maxv := float(cfg.get("max_speed", 7.0))
	if lv.length() > maxv:
		lv = lv.normalized() * maxv
	for i in range(1, _p.size()):                   # соседние звенья тоже получают, слабее
		var k := exp(-absf(i - best) * 0.45)
		_q[i] -= lv * k / float(Engine.physics_ticks_per_second)
	_impulse = maxf(_impulse, lv.length() * (1.6 if from_projectile else 1.0))
	hits += 1


## Снаряд пролетел отрезком a→b со скоростью vel: если рядом с какой-то цепью — толкнуть её и звякнуть.
static func projectile_pass(tree: SceneTree, a: Vector3, b: Vector3, vel: Vector3) -> void:
	if tree == null:
		return
	for n in tree.get_nodes_in_group(GROUP):
		var ch := n as SwingingChain
		if ch == null or not ch.is_inside_tree():
			continue
		var top := ch.global_position
		var mid := top + Vector3.DOWN * ch.length() * 0.5
		if mid.distance_to((a + b) * 0.5) > ch.length() + a.distance_to(b) + 1.0:
			continue
		var r := float(ch.cfg.get("react_radius", 0.75))
		for i in range(1, ch._p.size()):
			var pw := ch.to_global(ch._p[i])
			var c := Geometry3D.get_closest_point_to_segment(pw, a, b)
			if c.distance_to(pw) < r:
				ch.push_at(pw, vel.normalized() * float(ch.cfg.get("projectile_push", 4.5)), true)
				break


## Взрыв в точке pos (огненный шар): цепи в радиусе radius отлетают от центра, тем сильнее, чем ближе звено.
static func blast_at(tree: SceneTree, pos: Vector3, radius: float, strength: float = -1.0) -> void:
	if tree == null or radius <= 0.0:
		return
	for n in tree.get_nodes_in_group(GROUP):
		var ch := n as SwingingChain
		if ch == null or not ch.is_inside_tree():
			continue
		if ch.global_position.distance_to(pos) > ch.length() + radius + 0.5:
			continue
		var k := strength if strength > 0.0 else float(ch.cfg.get("projectile_push", 4.5))
		var best := -1
		var bd := radius
		for i in range(1, ch._p.size()):
			var d := ch.to_global(ch._p[i]).distance_to(pos)
			if d < bd:
				bd = d
				best = i
		if best > 0:
			var pw := ch.to_global(ch._p[best])
			var dir := pw - pos
			dir.y = maxf(dir.y, 0.0)
			if dir.length() < 0.05:
				dir = Vector3.RIGHT
			ch.push_at(pw, dir.normalized() * k * (1.0 - bd / radius * 0.6), true)


func _body_push(dt: float) -> void:
	if _area == null:
		return
	var rr := float(cfg.get("react_radius", 0.75))
	var k := float(cfg.get("push", 1.4))
	for b in _area.get_overlapping_bodies():
		var body := b as CharacterBody3D
		if body == null:
			continue
		var bl := to_local(body.global_position)
		var bv := global_basis.inverse() * body.velocity
		var touched := false
		for i in range(1, _p.size()):
			var off := _p[i] - bl
			if off.y < -0.2 or off.y > 1.9:        # тело — столб от ног до головы
				continue
			off.y = 0.0
			var d := off.length()
			if d < rr:
				var away := off.normalized() if d > 0.001 else Vector3.RIGHT
				_p[i] += away * (rr - d) * 0.5      # раздвинуть
				_q[i] -= bv * k * dt * 0.35         # и увлечь за телом
				touched = true
		if touched:
			_impulse = maxf(_impulse, bv.length() * 0.5)
			if bv.length() > 0.4:
				hits += 1


# ---------------------------------------------------------------- маятник

func _physics_process(dt: float) -> void:
	_t += dt
	_body_push(dt)
	var g := global_basis.inverse() * Vector3(0, -float(cfg.get("gravity", 9.8)), 0)
	var damp := clampf(1.0 - float(cfg.get("damping", 0.55)) * dt, 0.0, 1.0)
	var maxv := float(cfg.get("max_speed", 7.0)) * dt
	var vmax := 0.0
	for i in range(1, _p.size()):
		var v := (_p[i] - _q[i]) * damp
		if v.length() > maxv:
			v = v.normalized() * maxv
		_q[i] = _p[i]
		_p[i] += v + g * dt * dt
		vmax = maxf(vmax, v.length() / maxf(dt, 1e-4))
	for _k in int(cfg.get("stiffness", 6)):
		_p[0] = Vector3.ZERO
		for i in range(1, _p.size()):
			var a := _p[i - 1]
			var b := _p[i]
			var d := b - a
			var l := d.length()
			if l < 1e-5:
				continue
			var corr := d * (1.0 - link_len / l)
			if i == 1:
				_p[i] -= corr
			else:
				_p[i - 1] += corr * 0.5
				_p[i] -= corr * 0.5
	_p[0] = Vector3.ZERO
	_sync_view()
	_sound(dt)
	_impulse = 0.0
	if vmax < float(cfg.get("sleep_speed", 0.03)):
		_still += dt
		if _still >= float(cfg.get("sleep_after", 1.2)):
			_sleep()
	else:
		_still = 0.0


func _sound(dt: float) -> void:
	_clink_t -= dt
	_creak_t -= dt
	var tipv := _p[links]
	swing_deg = rad_to_deg(Vector3.DOWN.angle_to(tipv.normalized())) if tipv.length() > 0.01 else 0.0
	var vol := float(cfg.get("volume_db", -3.0))
	if _impulse > float(cfg.get("clink_min_impulse", 0.6)) and _clink_t <= 0.0:
		_clink_t = float(cfg.get("clink_gap", 0.22))
		SfxBank.play(_snd, str(cfg.get("sound_clink", "chain_clink")), randf_range(0.9, 1.15), clampf(linear_to_db(clampf(_impulse / 3.0, 0.15, 1.4)), -14.0, 3.0), vol)
	var sgn := signf((_p[links] - _q[links]).x + (_p[links] - _q[links]).z)
	if sgn != 0.0 and _last_sign != 0.0 and sgn != _last_sign and swing_deg > float(cfg.get("creak_min_swing_deg", 18.0)) and _creak_t <= 0.0:
		_creak_t = 0.7
		SfxBank.play(_creak_snd, str(cfg.get("sound_creak", "chain_creak")), randf_range(0.85, 1.1), -4.0, vol)
	if sgn != 0.0:
		_last_sign = sgn


func _wake() -> void:
	if not asleep:
		_still = 0.0
		return
	asleep = false
	_still = 0.0
	_holder.rotation = Vector3.ZERO
	set_physics_process(true)
	set_process(false)


func _sleep() -> void:
	asleep = true
	set_physics_process(false)
	set_process(true)


## Во сне: вся цепь чуть качается от сквозняка (одним поворотом узла вида, без расчёта звеньев); раз в 0,2 с —
## не шевелится ли кто-то внутри зоны касания (тело могло войти, пока цепь не спала, и стоять в ней).
var _watch_t := 0.0


func _process(dt: float) -> void:
	_t += dt
	var s := float(cfg.get("idle_sway", 0.035))
	if s > 0.0:
		_holder.rotation = Vector3(sin(_t * 0.9 + _phase) * s, 0.0, sin(_t * 0.63 + _phase * 1.7) * s * 0.8)
	_watch_t -= dt
	if _watch_t > 0.0 or _area == null:
		return
	_watch_t = 0.2
	for b in _area.get_overlapping_bodies():
		var cb := b as CharacterBody3D
		if cb != null and cb.velocity.length() > 0.3:
			_wake()
			return


func _on_body_entered(_b: Node3D) -> void:
	_wake()


# ---------------------------------------------------------------- вид

func _sync_view() -> void:
	if _mm == null:
		return
	var mm := _mm.multimesh
	for i in links:
		var a := _p[i]
		var b := _p[i + 1]
		var y := (a - b)
		var yl := y.length()
		y = y / yl if yl > 1e-5 else Vector3.UP
		var x := y.cross(Vector3.FORWARD)
		if x.length() < 0.1:
			x = y.cross(Vector3.RIGHT)
		x = x.normalized()
		var z := x.cross(y).normalized()
		var bs := Basis(x, y, z)
		if i % 2 == 1:
			bs = bs * Basis(Vector3.UP, PI * 0.5)       # соседние звенья повернуты на 90°
		mm.set_instance_transform(i, Transform3D(bs, (a + b) * 0.5))
	if _weight_node != null:
		var tip := _p[links]
		var dir := (_p[links - 1] - tip).normalized()
		var xb := dir.cross(Vector3.FORWARD)
		if xb.length() < 0.1:
			xb = dir.cross(Vector3.RIGHT)
		xb = xb.normalized()
		_weight_node.transform = Transform3D(Basis(xb, dir, xb.cross(dir).normalized()), tip)


func _build_view() -> void:
	var mesh: Mesh = null
	var custom := ModelOverrides.instance("chain_link")
	if custom != null:
		for mi in custom.find_children("*", "MeshInstance3D", true, false):
			mesh = (mi as MeshInstance3D).mesh
			break
		custom.free()
	if mesh == null:
		mesh = link_mesh(link_len, float(cfg.get("link_thick", 0.022)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = links
	_mm = MultiMeshInstance3D.new()
	_mm.name = "Звенья"
	_mm.multimesh = mm
	_mm.material_override = MeshKit.material() if custom == null else null
	_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_holder.add_child(_mm)
	var ring := MeshKit.new()                     # кольцо-скоба в потолке
	ring.cylinder(Transform3D(Basis.IDENTITY, Vector3(0, -0.02, 0)), 0.07, 0.05, 0.05, 8, IRON.darkened(0.2))
	ring.cylinder(Transform3D(Basis.IDENTITY, Vector3(0, -0.06, 0)), 0.02, 0.02, 0.06, 6, IRON)
	_holder.add_child(ring.instance("Скоба"))
	if weight != "":
		_weight_node = Node3D.new()
		_weight_node.name = "Груз"
		_weight_node.add_child(_weight_mesh(weight))
		_holder.add_child(_weight_node)


func _build_area() -> void:
	_area = Area3D.new()
	_area.name = "Касание"
	_area.collision_layer = 0
	_area.collision_mask = Player.LAYER_PLAYER | Player.LAYER_ACTORS
	_area.monitorable = false
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = float(cfg.get("react_radius", 0.75)) + 0.3
	cap.height = length() + 2.2                   # +тело ростом до 1,9 м под концом цепи
	cs.shape = cap
	cs.position = Vector3(0, -length() * 0.5 - 0.6, 0)
	_area.add_child(cs)
	add_child(_area)
	_area.body_entered.connect(_on_body_entered)


## Звено: вытянутое кольцо из 10 отрезков (двойной толщины проволоки), ось — y, длина l.
static func link_mesh(l: float, th: float) -> ArrayMesh:
	var kit := MeshKit.new()
	var rx := l * 0.32
	var ry := l * 0.62
	var n := 10
	for s in n:
		var a0 := TAU * s / n
		var a1 := TAU * (s + 1) / n
		var p0 := Vector3(cos(a0) * rx, sin(a0) * ry, 0)
		var p1 := Vector3(cos(a1) * rx, sin(a1) * ry, 0)
		var seg := p1 - p0
		var c := IRON.lightened(0.06 if s % 2 == 0 else 0.0)
		kit.box(Transform3D(Basis(Vector3(0, 0, 1), atan2(seg.y, seg.x)), (p0 + p1) * 0.5), Vector3(seg.length() + th * 0.6, th, th), c)
	return kit.commit()


static func _weight_mesh(kind: String) -> MeshInstance3D:
	var kit := MeshKit.new()
	match kind:
		"hook":                                  # крюк: стержень и загнутое остриё
			kit.cylinder(Transform3D(Basis.IDENTITY, Vector3(0, -0.3, 0)), 0.025, 0.025, 0.3, 6, IRON)
			for s in 7:
				var a0 := PI * s / 7.0
				var a1 := PI * (s + 1) / 7.0
				var p0 := Vector3(cos(a0 + PI) * 0.09 + 0.09, -0.3 - sin(a0) * 0.12, 0)
				var p1 := Vector3(cos(a1 + PI) * 0.09 + 0.09, -0.3 - sin(a1) * 0.12, 0)
				var seg := p1 - p0
				kit.box(Transform3D(Basis(Vector3(0, 0, 1), atan2(seg.y, seg.x)), (p0 + p1) * 0.5), Vector3(seg.length() + 0.02, 0.045, 0.045), IRON)
			kit.cone(Transform3D(Basis(Vector3(0, 0, 1), 0.3), Vector3(0.18, -0.3, 0)), 0.03, 0.1, 5, IRON.lightened(0.1))
		"shackle":                               # кандалы: два полукольца
			for side: float in [-1.0, 1.0]:
				for s in 8:
					var a0 := TAU * s / 8.0
					var a1 := TAU * (s + 1) / 8.0
					var c := Vector3(side * 0.09, -0.12, 0)
					var p0 := c + Vector3(cos(a0) * 0.08, sin(a0) * 0.08, 0)
					var p1 := c + Vector3(cos(a1) * 0.08, sin(a1) * 0.08, 0)
					var seg := p1 - p0
					kit.box(Transform3D(Basis(Vector3(0, 0, 1), atan2(seg.y, seg.x)), (p0 + p1) * 0.5), Vector3(seg.length() + 0.02, 0.035, 0.05), IRON)
		_:                                       # фонарь: клетка, колпак, свеча
			kit.cylinder(Transform3D(Basis.IDENTITY, Vector3(0, -0.36, 0)), 0.1, 0.1, 0.03, 8, IRON)
			kit.cone(Transform3D(Basis.IDENTITY, Vector3(0, -0.12, 0)), 0.12, 0.1, 8, IRON.darkened(0.2))
			for k in 4:
				var a := TAU * k / 4.0
				kit.cube(Vector3(cos(a) * 0.09, -0.24, sin(a) * 0.09), Vector3(0.015, 0.24, 0.015), IRON)
			kit.cylinder(Transform3D(Basis.IDENTITY, Vector3(0, -0.33, 0)), 0.025, 0.025, 0.08, 6, Color(0.95, 0.9, 0.75))
	var mi := kit.instance("Груз")
	if kind == "lantern":
		var glow := OmniLight3D.new()
		glow.light_color = Color(1.0, 0.72, 0.4)
		glow.light_energy = 0.9
		glow.omni_range = 5.0
		glow.shadow_enabled = false
		glow.position = Vector3(0, -0.26, 0)
		mi.add_child(glow)
		var flame := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.03
		sm.height = 0.07
		flame.mesh = sm
		var fm := StandardMaterial3D.new()
		fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fm.albedo_color = Color(1.0, 0.8, 0.45)
		flame.material_override = fm
		flame.position = Vector3(0, -0.27, 0)
		mi.add_child(flame)
	return mi


func debug_state() -> Dictionary:
	return {"name": str(name), "asleep": asleep, "swing_deg": snappedf(swing_deg, 0.1), "hits": hits}

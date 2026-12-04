class_name ShatterProp
extends StaticBody3D
## Разбиваемый предмет (COMBAT_AND_AI.md §4.3): ящик или кувшин. Собран из заранее «нарезанных» частей (доски и
## брусья ящика, черепки кувшина); от удара части разлетаются (свой полёт с тяжестью и вращением, без лишней физики),
## через ~1,2 с уменьшаются и удаляются вместе с узлом обломков. Пыль и щепки — частицы. Подмена: art/custom/crate.glb,
## art/custom/jug.glb (тогда разлетается сам файл целиком, сжимаясь). Удар мечом попадает только в активные кадры.

var kind := "crate"
var height := 0.9
var radius := 0.45
var drop := ""
var _broken := false
var _pieces: Array = []       # MeshInstance3D — части


func setup(kind_: String, drop_: String = "") -> ShatterProp:
	kind = kind_
	drop = drop_
	collision_layer = Player.LAYER_WORLD
	collision_mask = 0
	var ov := ModelOverrides.instance(kind)
	if ov != null:
		add_child(ov)
		_pieces.append(ov)
	elif kind == "jug":
		_build_jug()
	else:
		_build_crate()
	var cs := CollisionShape3D.new()
	if kind == "jug":
		height = 0.75
		radius = 0.3
		var c := CylinderShape3D.new()
		c.radius = radius
		c.height = height
		cs.shape = c
	else:
		var b := BoxShape3D.new()
		b.size = Vector3(0.9, height, 0.9)
		cs.shape = b
	cs.position.y = height * 0.5
	add_child(cs)
	add_to_group("hurtable")
	add_to_group("flammable")
	return self


## Часть: сетка собрана в координатах предмета — оборачиваем её в узел-ось в центре части, чтобы при разлёте
## она крутилась вокруг себя и летела от центра предмета, а не вращалась вокруг его основания.
func _piece(k: MeshKit, nm: String) -> void:
	if k.is_empty():
		return
	var mi := k.instance(nm)
	var c := mi.get_aabb().get_center()
	var pivot := Node3D.new()
	pivot.name = nm
	pivot.position = c
	add_child(pivot)
	mi.position = -c
	pivot.add_child(mi)
	_pieces.append(pivot)


## Ящик: 4 стенки из 3 досок, крышка из досок, угловые брусья, диагональные распорки — каждая доска своей частью.
func _build_crate() -> void:
	var s := 0.9
	var h := height
	var t := 0.05
	var plank := [Color(0.6, 0.44, 0.26), Color(0.55, 0.39, 0.22), Color(0.64, 0.48, 0.29)]
	var post := Color(0.4, 0.28, 0.16)
	for side in 4:
		var basis := Basis(Vector3.UP, PI * 0.5 * side)
		for i in 3:
			var k := MeshKit.new()
			var y := h * (i + 0.5) / 3.0
			k.box(Transform3D(basis, basis * Vector3(0, y, s * 0.5 - t * 0.5)), Vector3(s - 0.1, h / 3.0 - 0.02, t), plank[(i + side) % 3])
			_piece(k, "Доска_%d_%d" % [side, i])
		var kd := MeshKit.new()
		var diag := Basis(Vector3.UP, PI * 0.5 * side) * Basis(Vector3.FORWARD, 0.72)
		kd.box(Transform3D(diag, Basis(Vector3.UP, PI * 0.5 * side) * Vector3(0, h * 0.5, s * 0.5 + 0.005)), Vector3(1.05, 0.08, 0.03), post)
		_piece(kd, "Распорка_%d" % side)
	for cx in [-1, 1]:
		for cz in [-1, 1]:
			var kp := MeshKit.new()
			kp.cube(Vector3(cx * (s * 0.5 - 0.04), h * 0.5, cz * (s * 0.5 - 0.04)), Vector3(0.09, h, 0.09), post)
			_piece(kp, "Брус")
	for i in 4:
		var kt := MeshKit.new()
		kt.cube(Vector3(-s * 0.375 + i * s * 0.25, h - 0.02, 0), Vector3(s * 0.24, 0.04, s - 0.06), plank[i % 3])
		_piece(kt, "Крышка_%d" % i)


## Кувшин: тело из колец-черепков по 6 секторов, горлышко и ручка. Глина с полосой.
func _build_jug() -> void:
	var clay := Color(0.66, 0.38, 0.22)
	var band := Color(0.85, 0.75, 0.55)
	var prof := [0.16, 0.26, 0.3, 0.27, 0.18, 0.11, 0.12]
	var sectors := 6
	var segs := 3
	for si in sectors:
		var k := MeshKit.new()
		for j in prof.size() - 1:
			var y0 := 0.75 * j / (prof.size() - 1)
			var y1 := 0.75 * (j + 1) / (prof.size() - 1)
			for q in segs:
				var a0 := TAU * (si * segs + q) / (sectors * segs)
				var a1 := TAU * (si * segs + q + 1) / (sectors * segs)
				var r0 := float(prof[j])
				var r1 := float(prof[j + 1])
				k.quad(Vector3(cos(a0) * r0, y0, sin(a0) * r0), Vector3(cos(a0) * r1, y1, sin(a0) * r1),
					Vector3(cos(a1) * r1, y1, sin(a1) * r1), Vector3(cos(a1) * r0, y0, sin(a1) * r0), band if j == 2 else clay)
		_piece(k, "Черепок_%d" % si)
	var kh := MeshKit.new()
	kh.box(Transform3D(Basis(Vector3.FORWARD, 0.3), Vector3(0.3, 0.5, 0)), Vector3(0.05, 0.25, 0.05), clay.darkened(0.15))
	_piece(kh, "Ручка")


func hurtbox() -> Dictionary:
	return {"base": global_position, "height": height, "radius": radius}


func can_be_grabbed() -> bool:
	return false


func is_stunned() -> bool:
	return false


func is_dead() -> bool:
	return _broken


func take_hit(hit: Dictionary) -> String:
	if _broken:
		return "ignored"
	var from: Vector3 = global_position
	var src := hit.get("source") as Node3D
	if is_instance_valid(src):
		from = src.global_position
	_break(from)
	return "hit"


func ignite() -> void:
	if not _broken:
		Fx.fire_burst(get_parent(), global_position + Vector3.UP * 0.5, 1.0)
		_break(global_position - Vector3.FORWARD)


func _break(from: Vector3) -> void:
	_broken = true
	remove_from_group("hurtable")
	remove_from_group("flammable")
	collision_layer = 0
	Audio.play_at("break_wood" if kind == "crate" else "break_stone", global_position, -1.0, randf_range(0.95, 1.15) * (1.3 if kind == "jug" else 1.0))
	var dust := Fx._burst(get_parent(), global_position + Vector3.UP * height * 0.5, 16, 0.7, 2.5, 0.8,
		Color(0.62, 0.52, 0.4, 0.6), Color(0.5, 0.45, 0.4, 0.0), 0.35, false)
	dust.gravity = Vector3(0, -1.0, 0)
	var away := global_position - from
	away.y = 0.0
	away = away.normalized() if away.length() > 0.05 else Vector3.FORWARD
	var deb := Shards.new()
	deb.name = "Обломки"
	get_parent().add_child(deb)
	deb.global_transform = global_transform
	for p in _pieces:
		var n := p as Node3D
		var xf := n.global_transform
		remove_child(n)
		deb.add_child(n)
		n.global_transform = xf
		var c := n.global_position - (global_position + Vector3.UP * height * 0.5)
		var out := Vector3(c.x, 0.0, c.z).normalized() if Vector2(c.x, c.z).length() > 0.05 else away
		deb.add_piece(n, (out * randf_range(1.5, 3.5) + away * 2.0 + Vector3.UP * randf_range(2.5, 4.5)),
			Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9)))
	if drop != "":
		var pk := Pickup.new()
		get_parent().add_child(pk)
		pk.setup(drop, global_position + Vector3.UP * 0.4, 3 if drop == "coin" else 1)
	queue_free()


func debug_state() -> Dictionary:
	return {"name": str(name), "broken": _broken}


## Узел обломков: части летят с тяжестью и вращением, ложатся на землю (луч вниз), уменьшаются и исчезают.
class Shards extends Node3D:
	var _items: Array = []
	var _t := 0.0

	func add_piece(n: Node3D, vel: Vector3, spin: Vector3) -> void:
		_items.append({"n": n, "v": vel, "w": spin, "rest": false, "s": n.scale})

	func _physics_process(dt: float) -> void:
		_t += dt
		var space := get_world_3d().direct_space_state
		for it in _items:
			var n := it["n"] as Node3D
			if not is_instance_valid(n):
				continue
			if not bool(it["rest"]):
				var v: Vector3 = it["v"]
				v.y -= 18.0 * dt
				var to := n.global_position + v * dt
				var q := PhysicsRayQueryParameters3D.create(n.global_position + Vector3.UP * 0.05, to, Player.LAYER_WORLD)
				var h := space.intersect_ray(q)
				if not h.is_empty() and v.y < 0.0:
					to = h["position"]
					v = Vector3(v.x * 0.3, -v.y * 0.25, v.z * 0.3)
					if absf(v.y) < 0.6:
						it["rest"] = true
				it["v"] = v
				n.global_position = to
				var w: Vector3 = it["w"]
				n.rotate_x(w.x * dt)
				n.rotate_y(w.y * dt)
				n.rotate_z(w.z * dt)
			if _t > 1.2:
				var k := clampf(1.0 - (_t - 1.2) / 0.6, 0.02, 1.0)
				n.scale = (it["s"] as Vector3) * k
		if _t > 1.9:
			queue_free()

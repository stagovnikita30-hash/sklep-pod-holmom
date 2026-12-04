class_name LabCart
extends Node3D
## Тележка испытательной сцены (своя модель или art/custom/cart.glb) (команда lab_cart): едет прямо по земле и приминает траву двумя
## колёсами-«толкателями» (FoliagePusher). Показывает, как подключить к траве любой движущийся объект.

var t: OverworldTerrain
var dir := Vector3.FORWARD
var speed := 2.6
var life := 12.0


func start(terrain: OverworldTerrain, at: Vector3, forward: Vector3) -> void:
	name = "Тележка"
	t = terrain
	dir = forward
	position = Vector3(at.x, t.height(at.x, at.z), at.z)
	rotation.y = atan2(-dir.x, -dir.z)
	var custom := ModelOverrides.instance("cart")
	if custom != null:
		custom.rotation.y = PI                          # у файла вперёд +Z
		add_child(custom)
	else:
		add_child(_build_view())
	for sx in [-0.75, 0.75]:
		var push := FoliagePusher.new()
		push.radius = 0.55
		push.strength = 1.1
		push.position = Vector3(sx, 0.0, 0.0)
		add_child(push)


## Своя тележка: кузов из досок с бортами и стойками, оглобли, колёса со ступицей и спицами (без коробок-болванок).
static func _build_view() -> MeshInstance3D:
	var wood := Color(0.45, 0.30, 0.17)
	var dark := Color(0.28, 0.18, 0.10)
	var iron := Color(0.2, 0.2, 0.21)
	var k := MeshKit.new()
	for i in 5:                                        # дно — доски вдоль
		k.box(Transform3D(Basis.IDENTITY, Vector3(-0.52 + i * 0.26, 0.72, 0)), Vector3(0.24, 0.06, 2.0), wood.darkened(0.04 * (i % 2)))
	for sx: float in [-1.0, 1.0]:                      # борта — по две доски и стойки
		for j in 2:
			k.box(Transform3D(Basis.IDENTITY, Vector3(sx * 0.64, 0.85 + j * 0.17, 0)), Vector3(0.05, 0.14, 2.0), wood.lightened(0.04 * j))
		for z: float in [-0.92, 0.0, 0.92]:
			k.box(Transform3D(Basis.IDENTITY, Vector3(sx * 0.68, 0.9, z)), Vector3(0.06, 0.4, 0.07), dark)
		k.cylinder(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5 + 0.12), Vector3(sx * 0.42, 0.68, -0.95)), 0.04, 0.03, 1.5, 6, dark)   # оглобля
	for z: float in [-1.0, 1.0]:                       # торцы
		k.box(Transform3D(Basis.IDENTITY, Vector3(0, 0.88, z)), Vector3(1.3, 0.26, 0.05), wood)
	var side := Basis(Vector3.FORWARD, PI * 0.5)        # ось цилиндра +Y → +X (вдоль оси колёс)
	k.cylinder(Transform3D(side, Vector3(-0.82, 0.45, 0)), 0.045, 0.045, 1.64, 6, iron)    # ось
	for sx: float in [-0.75, 0.75]:
		var c := Vector3(sx, 0.45, 0)
		var segs := 14
		for sg in segs:                                # обод — кольцо из сегментов (замкнутый объём)
			var a := TAU * sg / segs
			var rb := Basis(Vector3.RIGHT, a)
			k.box(Transform3D(rb, c + rb * Vector3(0, 0.415, 0)), Vector3(0.12, 0.07, 2.0 * 0.45 * tan(PI / segs)), dark)
		k.cylinder(Transform3D(side, c + Vector3(-0.09, 0, 0)), 0.09, 0.09, 0.18, 8, iron)                    # ступица
		for sp in 6:                                   # спицы
			var a := TAU * sp / 6.0
			k.box(Transform3D(Basis(Vector3.RIGHT, a), c), Vector3(0.05, 0.76, 0.05), wood)
	return k.instance("Вид")


func _physics_process(dt: float) -> void:
	if t == null:
		return
	life -= dt
	if life <= 0.0:
		queue_free()
		return
	var p := position + dir * speed * dt
	p.y = t.height(p.x, p.z)
	position = p

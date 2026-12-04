class_name LabCart
extends Node3D
## Тележка-болванка испытательной сцены (команда lab_cart): едет прямо по земле и приминает траву двумя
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
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.3, 0.5, 2.0)
	box.mesh = bm
	box.position.y = 0.85
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.30, 0.17)
	box.material_override = mat
	add_child(box)
	for sx in [-0.75, 0.75]:
		var w := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.45
		cm.bottom_radius = 0.45
		cm.height = 0.12
		w.mesh = cm
		w.rotation.z = PI * 0.5
		w.position = Vector3(sx, 0.45, 0.0)
		w.material_override = mat
		add_child(w)
		var push := FoliagePusher.new()
		push.radius = 0.55
		push.strength = 1.1
		push.position = Vector3(sx, 0.0, 0.0)
		add_child(push)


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

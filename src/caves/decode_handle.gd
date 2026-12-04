class_name DecodeHandle
extends Interactable
## Рукоять кольца двери «Дешифровки»: каменный столбик с бронзовым рычагом и засечками I–III. E — повернуть кольцо.

var door: DecodeDoor
var ring := 0
var _lever: Node3D


func setup(door_: DecodeDoor, ring_: int, pos: Vector3) -> DecodeHandle:
	door = door_
	ring = ring_
	name = "Рукоять%d" % (ring + 1)
	position = pos
	reach = 1.7
	use_time = 0.35
	prompt = "Повернуть кольцо %s" % ["I", "II", "III"][ring]
	var kit := MeshKit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 40 + ring
	StoneKit.block(kit, Transform3D(Basis.IDENTITY, Vector3(0, 0.5, 0)), Vector3(0.5, 1.0, 0.5), StoneKit.STONE.darkened(0.06), rng, 0.06)
	for i in ring + 1:
		kit.box(Transform3D(Basis.IDENTITY, Vector3((i - ring * 0.5) * 0.11, 0.78, 0.26)), Vector3(0.05, 0.22, 0.03), Color(0.85, 0.72, 0.45))
	add_child(CaveLook.mason_instance(kit, "Вид"))
	_lever = Node3D.new()
	_lever.position = Vector3(0, 1.0, 0)
	var lk := MeshKit.new()
	lk.cylinder(Transform3D(Basis(Vector3(1, 0, 0), -0.5), Vector3.ZERO), 0.04, 0.035, 0.55, 7, Color(0.5, 0.36, 0.2))
	lk.ellipsoid(Transform3D(Basis.IDENTITY, Vector3(0, 0.48, -0.26)), Vector3(0.07, 0.07, 0.07), Color(0.55, 0.4, 0.22))
	_lever.add_child(lk.instance("Рычаг"))
	add_child(_lever)
	add_child(Prop.box_shape(Vector3(0.5, 1.0, 0.5)))
	(get_child(get_child_count() - 1) as Node3D).position.y = 0.5
	return self


func can_interact(_p: Player) -> bool:
	return door != null and not door.is_open


func interact(_p: Player) -> void:
	door.turn(ring)
	var tw := create_tween()
	tw.tween_property(_lever, "rotation:x", 0.9, 0.12)
	tw.tween_property(_lever, "rotation:x", 0.0, 0.25)

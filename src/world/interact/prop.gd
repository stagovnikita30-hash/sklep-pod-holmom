class_name Prop
extends RefCounted
## Готовые предметы подземелья (KayKit Dungeon, CC0): загрузка, масштаб, коллизия, случайные мелочи.

const BASE := "res://assets/kaykit/dungeon/"


## Модель предмета, стоящая низом на y=0, с заданным масштабом.
static func model(file: String, scale: float = 1.0) -> Node3D:
	var path := BASE + file
	if not ResourceLoader.exists(path):
		push_error("Нет предмета: " + path)
		return Node3D.new()
	var n := (load(path) as PackedScene).instantiate() as Node3D
	n.scale = Vector3.ONE * scale
	return n


## Коллизия-коробка для предмета. size — размеры в метрах, up — высота центра.
static func box_shape(size: Vector3, up: float = -1.0) -> CollisionShape3D:
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	c.shape = b
	c.position.y = size.y * 0.5 if up < 0.0 else up
	return c


static func find_mesh(n: Node, nm: String) -> Node3D:
	if str(n.name) == nm:
		return n as Node3D
	for c in n.get_children():
		var r := find_mesh(c, nm)
		if r != null:
			return r
	return null

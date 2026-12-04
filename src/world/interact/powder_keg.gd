class_name PowderKeg
extends StaticBody3D
## Пороховая бочка (COMBAT_AND_AI.md §4.2): удар мечом, кинжал, огонь или соседний взрыв поджигают фитиль —
## бочка мигает красным, шипит, через fuse с — взрыв (Explosion.blast): урон по кругу врагам и герою, цепочка
## к соседним бочкам. Облик свой: клёпки из клиньев-досок с выпуклостью, железные обручи, красный пояс, пробка с фитилём;
## подменяется своим art/custom/powder_keg.glb. Удаляет себя после взрыва.

signal exploded(at: Vector3)

var cfg := {}
var armed := false
var _fuse := 0.0
var _t := 0.0
var _gone := false
var _model: Node3D
var _spark: CPUParticles3D
var height := 1.0
var radius := 0.42


func setup(cfg_: Dictionary) -> PowderKeg:
	cfg = cfg_
	collision_layer = Player.LAYER_WORLD
	collision_mask = 0
	var ov := ModelOverrides.instance("powder_keg")
	_model = ov if ov != null else mesh_node()
	add_child(_model)
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = height
	cs.shape = cyl
	cs.position.y = height * 0.5
	add_child(cs)
	add_to_group("hurtable")
	add_to_group("flammable")
	add_to_group("powder_keg")
	return self


## Бочка: 14 клёпок с выпуклостью по высоте, обручи, красная полоса, пробка и фитиль. Цвет вершин.
static func mesh_node() -> MeshInstance3D:
	var k := MeshKit.new()
	var wood := Color(0.46, 0.3, 0.17)
	var wood2 := Color(0.52, 0.35, 0.2)
	var iron := Color(0.22, 0.21, 0.2)
	var red := Color(0.62, 0.12, 0.08)
	var staves := 14
	var rows := 6
	for i in staves:
		var a0 := TAU * i / staves
		var a1 := TAU * (i + 1) / staves
		var col := wood if i % 2 == 0 else wood2
		for j in rows:
			var y0 := float(j) / rows
			var y1 := float(j + 1) / rows
			var r0 := 0.34 + 0.08 * sin(y0 * PI)
			var r1 := 0.34 + 0.08 * sin(y1 * PI)
			var p00 := Vector3(cos(a0) * r0, y0, sin(a0) * r0)
			var p01 := Vector3(cos(a1) * r0, y0, sin(a1) * r0)
			var p10 := Vector3(cos(a0) * r1, y1, sin(a0) * r1)
			var p11 := Vector3(cos(a1) * r1, y1, sin(a1) * r1)
			k.quad(p00, p10, p11, p01, red if j == 3 and i % 3 != 0 else col)
	for y in [0.1, 0.32, 0.68, 0.9]:
		var r := 0.345 + 0.08 * sin(y * PI) + 0.012
		k.cylinder(Transform3D(Basis(), Vector3(0, y - 0.025, 0)), r, r, 0.05, 16, iron, false)
	k.cylinder(Transform3D(Basis(), Vector3.ZERO), 0.34, 0.34, 0.012, 14, wood.darkened(0.3))      # дно
	k.cylinder(Transform3D(Basis(), Vector3(0, 0.985, 0)), 0.34, 0.34, 0.015, 14, wood.darkened(0.2))   # крышка
	k.cylinder(Transform3D(Basis(), Vector3(0.12, 1.0, 0.05)), 0.045, 0.04, 0.05, 8, Color(0.3, 0.22, 0.14))   # пробка
	k.cylinder(Transform3D(Basis(Vector3.FORWARD, 0.35), Vector3(0.12, 1.04, 0.05)), 0.008, 0.006, 0.16, 5, Color(0.12, 0.1, 0.08))
	var mi := k.instance("Бочка")
	return mi


func hurtbox() -> Dictionary:
	return {"base": global_position, "height": height, "radius": radius}


func lock_point() -> Vector3:
	return global_position + Vector3.UP * height * 0.6


func can_be_grabbed() -> bool:
	return false


func is_stunned() -> bool:
	return false


func is_dead() -> bool:
	return armed or _gone


func take_hit(_hit: Dictionary) -> String:
	if armed or _gone:
		return "ignored"
	arm_fuse(float(cfg.get("fuse", 0.8)))
	return "hit"


func ignite() -> void:
	arm_fuse(float(cfg.get("fuse_fire", 0.35)))


## Поджечь фитиль: через sec — взрыв. Уже горит — не продлевать.
func arm_fuse(sec: float) -> void:
	if _gone:
		return
	if armed:
		_fuse = minf(_fuse, sec)
		return
	armed = true
	_fuse = sec
	remove_from_group("hurtable")
	remove_from_group("flammable")
	_spark = Fx.fire_trail()
	_spark.amount = 20
	_spark.lifetime = 0.25
	add_child(_spark)
	_spark.position = Vector3(0.12, 1.12, 0.05)
	Audio.play_at("fire_hiss" if SfxBank.variants("fire_hiss").size() > 0 else "magic_fire", global_position, -6.0, 1.5)
	Trace.line("keg armed %s %.2f" % [str(name), sec])


func _physics_process(dt: float) -> void:
	if not armed or _gone:
		return
	_t += dt
	_fuse -= dt
	# мигает всё чаще — видно, что сейчас рванёт
	var blink := 0.5 + 0.5 * sin(_t * lerpf(14.0, 40.0, clampf(_t / 0.8, 0.0, 1.0)))
	_model.scale = Vector3.ONE * (1.0 + 0.04 * blink)
	if _fuse <= 0.0:
		_explode()


func _explode() -> void:
	_gone = true
	var at := global_position + Vector3.UP * 0.5
	exploded.emit(at)
	Explosion.blast(get_parent(), at, cfg.get("blast", {}), self)
	queue_free()


func debug_state() -> Dictionary:
	return {"name": str(name), "armed": armed, "gone": _gone}

class_name BindChain
extends Node3D
## Цепь-оковы пленника Инкубатора (DUNGEONS_AND_PUZZLES.md §6.2): натянута с провисом от кольца в колонне до пленника,
## звенья (то же звено, что у SwingingChain, — своя модель chain_link.glb подхватывается) пересчитываются, когда
## пленник двигается; натяжение вздрагивает от его рывков. break_apart() — звенья рассыпаются и падают со звоном.

var from_node: Node3D
var from_pos := Vector3.ZERO      ## кольцо в колонне (мир)
var to_node: Node3D               ## пленник
var to_off := Vector3(0, 2.0, 0)
var link_len := 0.2
var sag := 0.5
var broken := false
var _mm: MultiMeshInstance3D
var _n := 20
var _last_to := Vector3.INF
var _fall: Array = []             # {i, v, w}
var _fall_t := 0.0


func setup(from_: Vector3, to: Node3D, off: Vector3, sag_: float = 0.5) -> BindChain:
	from_pos = from_
	to_node = to
	to_off = off
	sag = sag_
	name = "Оковы"
	return self


func _ready() -> void:
	var d := from_pos.distance_to(_to())
	_n = clampi(int(d / link_len) + 3, 6, 80)
	var mesh: Mesh = null
	var custom := ModelOverrides.instance("chain_link")
	if custom != null:
		for mi in custom.find_children("*", "MeshInstance3D", true, false):
			mesh = (mi as MeshInstance3D).mesh
			break
		custom.free()
	if mesh == null:
		mesh = SwingingChain.link_mesh(link_len * 1.25, 0.03)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = _n
	_mm = MultiMeshInstance3D.new()
	_mm.multimesh = mm
	_mm.material_override = MeshKit.material() if custom == null else null
	add_child(_mm)
	top_level = true
	global_transform = Transform3D.IDENTITY
	_rebuild()


func _to() -> Vector3:
	return to_node.global_position + to_off if is_instance_valid(to_node) else from_pos + Vector3.DOWN


func _process(dt: float) -> void:
	if broken:
		_fall_t += dt
		var mm := _mm.multimesh
		for f in _fall:
			var i: int = f["i"]
			var xf := mm.get_instance_transform(i)
			f["v"] = (f["v"] as Vector3) + Vector3(0, -9.8, 0) * dt
			xf.origin += (f["v"] as Vector3) * dt
			if xf.origin.y < float(f["floor"]):
				xf.origin.y = float(f["floor"])
				f["v"] = Vector3.ZERO
			xf.basis = xf.basis.rotated(f["w"], dt * 6.0 * minf(1.0, (f["v"] as Vector3).length()))
			mm.set_instance_transform(i, xf)
		if _fall_t > 6.0:
			set_process(false)
		return
	var t := _to()
	if t.distance_squared_to(_last_to) > 0.0004:
		_rebuild()


func _rebuild() -> void:
	var a := from_pos
	var b := _to()
	_last_to = b
	var mm := _mm.multimesh
	var prev := a
	for i in _n:
		var t := float(i + 1) / _n
		var p := a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
		var y := (prev - p)
		var yl := y.length()
		y = y / yl if yl > 1e-5 else Vector3.UP
		var x := y.cross(Vector3.FORWARD)
		if x.length() < 0.1:
			x = y.cross(Vector3.RIGHT)
		x = x.normalized()
		var z := x.cross(y).normalized()
		var bs := Basis(x, y, z)
		if i % 2 == 1:
			bs = bs * Basis(Vector3.UP, PI * 0.5)
		mm.set_instance_transform(i, Transform3D(bs, (prev + p) * 0.5))
		prev = p


## Цепь лопается: звенья падают на пол floor_y со своим кручением.
func break_apart(floor_y: float) -> void:
	if broken:
		return
	broken = true
	_fall.clear()
	for i in _n:
		_fall.append({"i": i, "v": Vector3(randf_range(-1.5, 1.5), randf_range(0.5, 3.0), randf_range(-1.5, 1.5)),
			"w": Vector3(randf(), randf(), randf()).normalized(), "floor": floor_y + 0.03})
	Audio.play_at("chain_break", from_pos.lerp(_to(), 0.5), 0.0, randf_range(0.9, 1.1))

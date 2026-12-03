class_name GrassStreamer
extends Node3D
## Трава только вокруг игрока: куски CHUNK×CHUNK м строятся по мере движения и выбрасываются позади.
## Шейдер травы — общий проекта (art/shaders/grass.gdshader), травинка — та же форма, что в тестовой арене.
## Не растёт на дорогах, в воде, на крутизне, под постройками и выше снеговой линии.

const CHUNK := 16.0
const RADIUS := 44.0
const DENSITY := 5.0        # травинок на м² там, где трава гуще всего
const BUILD_PER_FRAME := 2

var terrain: OverworldTerrain
var target: Node3D
var _blade: ArrayMesh
var _mat: ShaderMaterial
var _chunks := {}            # Vector2i → MultiMeshInstance3D (или null — пустой)
var _noise := FastNoiseLite.new()


func setup(t: OverworldTerrain, follow: Node3D) -> GrassStreamer:
	name = "Трава"
	terrain = t
	target = follow
	_blade = _blade_mesh()
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://art/shaders/grass.gdshader")
	_mat.set_shader_parameter("fade_start", RADIUS - 14.0)
	_mat.set_shader_parameter("fade_end", RADIUS - 2.0)
	_noise.frequency = 0.04
	return self


func _process(_dt: float) -> void:
	if terrain == null or target == null or not is_instance_valid(target):
		return
	var p := target.global_position
	var c := Vector2i(int(floor(p.x / CHUNK)), int(floor(p.z / CHUNK)))
	var reach := int(ceil(RADIUS / CHUNK))
	var built := 0
	for dz in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var k := c + Vector2i(dx, dz)
			if _chunks.has(k):
				continue
			var center := Vector2((k.x + 0.5) * CHUNK, (k.y + 0.5) * CHUNK)
			if center.distance_to(Vector2(p.x, p.z)) > RADIUS + CHUNK * 0.75:
				continue
			_chunks[k] = _build(k)
			built += 1
			if built >= BUILD_PER_FRAME:
				break
		if built >= BUILD_PER_FRAME:
			break
	for k in _chunks.keys():
		var center := Vector2((k.x + 0.5) * CHUNK, (k.y + 0.5) * CHUNK)
		if center.distance_to(Vector2(p.x, p.z)) > RADIUS + CHUNK * 1.5:
			var mmi = _chunks[k]
			if mmi != null:
				(mmi as Node).queue_free()
			_chunks.erase(k)


func chunk_count() -> int:
	return _chunks.size()


## Густота травы в точке 0..1.
func density(x: float, z: float) -> float:
	if not terrain.inside(x, z) or terrain.water_kind(x, z) != 0 or terrain.is_gorge(x, z) or terrain.is_busy(x, z):
		return 0.0
	var i := terrain.near_idx(x, z)
	if terrain.road[i] > 0.25:
		return 0.0
	var h := terrain.height(x, z)
	if h > terrain.snow_line - 12.0 or h < terrain.water_y + 0.3:
		return 0.0
	var sl := terrain.slope(x, z)
	var k := clampf(1.0 - (sl - 0.35) / 0.4, 0.0, 1.0)
	return k * clampf(0.45 + _noise.get_noise_2d(x, z) * 0.9, 0.0, 1.0)


func _build(k: Vector2i) -> MultiMeshInstance3D:
	var x0 := k.x * CHUNK
	var z0 := k.y * CHUNK
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(k)
	var center := Vector3(x0 + CHUNK * 0.5, 0.0, z0 + CHUNK * 0.5)
	var xf: Array = []
	var cols: Array = []
	for n in int(CHUNK * CHUNK * DENSITY):
		var x := x0 + rng.randf() * CHUNK
		var z := z0 + rng.randf() * CHUNK
		var d := density(x, z)
		if d <= 0.0 or rng.randf() > d:
			continue
		var s := rng.randf_range(0.6, 1.05) * lerpf(0.7, 1.2, d)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.35), s))
		xf.append(Transform3D(basis, Vector3(x, terrain.height(x, z) - 0.02, z) - center))
		var v := rng.randf_range(0.82, 1.15)
		cols.append(Color(v, v * rng.randf_range(0.95, 1.05), v * 0.95))
	if xf.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _blade
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
		mm.set_instance_color(i, cols[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _mat
	mmi.position = center
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi


static func _blade_mesh() -> ArrayMesh:
	var w := 0.06
	var h := 0.45
	var verts := PackedVector3Array([Vector3(-w * 0.5, 0, 0), Vector3(w * 0.5, 0, 0), Vector3(-w * 0.32, h * 0.5, 0.01),
		Vector3(w * 0.32, h * 0.5, 0.01), Vector3(0, h, 0.03)])
	var uvs := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(0, 0.5), Vector2(1, 0.5), Vector2(0.5, 1)])
	var norms := PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	var idx := PackedInt32Array([0, 2, 1, 1, 2, 3, 2, 4, 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.custom_aabb = AABB(Vector3(-0.5, -0.1, -0.5), Vector3(1.0, 1.2, 1.0))
	return m

class_name FarMountains
extends MeshInstance3D
## Далёкие горы вокруг мира (как в больших играх: декорация, до неё не дойти): кольцо хребтов от края карты
## до горизонта, вершины до ~450 м со снегом. Цвет — по высоте и крутизне (лес у подножия, камень, снег);
## дымка мира (туман с цветом неба) делает их голубыми и далёкими. Без теней и столкновений — дёшево.

const SEG := 384               # шагов по кругу
## Кольца начинаются за скалами края карты (даже в её углах) и у края низкие — не висят в небе.
const RINGS := [262.0, 285.0, 315.0, 360.0, 420.0, 500.0, 600.0, 720.0, 860.0, 1020.0, 1200.0, 1420.0, 1700.0]


func build(seed_: int = 5) -> FarMountains:
	name = "FarMountains"
	var ridge := FastNoiseLite.new()
	ridge.seed = seed_
	ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ridge.fractal_octaves = 5
	ridge.frequency = 0.0021
	var big := FastNoiseLite.new()
	big.seed = seed_ + 3
	big.frequency = 0.0009
	var nr := RINGS.size()
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	verts.resize(SEG * nr)
	cols.resize(SEG * nr)
	for j in nr:
		var r: float = RINGS[j]
		for i in SEG:
			var a := TAU * i / SEG
			var x := cos(a) * r
			var z := sin(a) * r
			verts[j * SEG + i] = Vector3(x, _height(x, z, r, ridge, big), z)
	# нормали по соседям, цвет по высоте и крутизне
	var norms := PackedVector3Array()
	norms.resize(verts.size())
	for j in nr:
		for i in SEG:
			var p := verts[j * SEG + i]
			var pa := verts[j * SEG + (i + 1) % SEG] - verts[j * SEG + (i + SEG - 1) % SEG]
			var pb := verts[mini(j + 1, nr - 1) * SEG + i] - verts[maxi(j - 1, 0) * SEG + i]
			var n := pb.cross(pa).normalized()
			if n.y < 0.0:
				n = -n
			norms[j * SEG + i] = n
			cols[j * SEG + i] = _color(p, n, big)
	var idx := PackedInt32Array()
	for j in nr - 1:
		for i in SEG:
			var a0 := j * SEG + i
			var a1 := j * SEG + (i + 1) % SEG
			var b0 := (j + 1) * SEG + i
			var b1 := (j + 1) * SEG + (i + 1) % SEG
			idx.append_array([a0, b0, a1, a1, b0, b1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh = m
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.95
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	extra_cull_margin = 50.0
	return self


## Высота: у края карты — 20–70 м (прячется за скалами края), дальше хребты до ~500 м, к горизонту — ниже.
static func _height(x: float, z: float, r: float, ridge: FastNoiseLite, big: FastNoiseLite) -> float:
	var near := smoothstep(262.0, 620.0, r)
	var far := 1.0 - smoothstep(1200.0, 1700.0, r) * 0.5
	var rid := ridge.get_noise_2d(x, z) * 0.5 + 0.5            # хребты 0..1
	var mass := big.get_noise_2d(x, z) * 0.5 + 0.5             # где горы выше
	return 20.0 + rid * 50.0 * (1.0 - near) + near * far * (rid * 230.0 * (0.5 + mass) + 170.0 * mass)


static func _color(p: Vector3, n: Vector3, big: FastNoiseLite) -> Color:
	var forest := Color(0.17, 0.26, 0.13)
	var rock := Color(0.42, 0.40, 0.38)
	var rock2 := Color(0.33, 0.30, 0.28)
	var snow := Color(0.93, 0.95, 0.98)
	var c := rock.lerp(rock2, clampf(big.get_noise_2d(p.x * 3.0, p.z * 3.0) * 0.5 + 0.5, 0.0, 1.0))
	c = forest.lerp(c, smoothstep(120.0, 210.0, p.y + (1.0 - n.y) * 120.0))
	var snow_line := 300.0 + big.get_noise_2d(p.x * 2.0, p.z * 2.0) * 50.0
	var s := smoothstep(snow_line, snow_line + 40.0, p.y) * smoothstep(0.45, 0.75, n.y)
	return c.lerp(snow, s)

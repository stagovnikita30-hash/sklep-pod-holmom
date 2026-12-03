class_name HorizonLayers
extends Node3D
## Дальний план: три кольца силуэтов гор вокруг камеры (WORLD_GEN_PLAN.md §3). Как нарисованный задник:
## кольца идут за камерой (только по x/z), поэтому горизонт всегда на своём месте и никогда не «приближается».
## Ближнее кольцо темнее и зеленее, дальние — бледнее, синее, со снегом; низ каждого кольца тонет в дымке.
## Без столкновений и теней — дёшево. Числа — data/overworld.json → horizon.

const SEG := 256

var camera: Camera3D
var layers: Array = []      # MeshInstance3D


func build(cfg: Dictionary, seed_: int) -> HorizonLayers:
	name = "Horizon"
	var hz: Array = cfg.get("layers", [])
	var haze_c: Array = cfg.get("haze_color", [0.74, 0.8, 0.86])
	var shader := load("res://art/shaders/horizon_silhouette.gdshader")
	for li in hz.size():
		var l: Dictionary = hz[li]
		var mi := MeshInstance3D.new()
		mi.name = "Кольцо%d" % (li + 1)
		mi.mesh = _ring(float(l.get("radius", 1500.0)), l.get("h", [100.0, 300.0]), float(l.get("freq", 6.0)), seed_ + li * 31)
		var mat := ShaderMaterial.new()
		mat.shader = shader
		var bc: Array = l.get("color", [0.3, 0.36, 0.42])
		mat.set_shader_parameter("base_color", Color(float(bc[0]), float(bc[1]), float(bc[2])))
		mat.set_shader_parameter("haze_color", Color(float(haze_c[0]), float(haze_c[1]), float(haze_c[2])))
		mat.set_shader_parameter("haze", float(l.get("haze", 0.5)))
		mat.set_shader_parameter("snow", float(l.get("snow", 0.0)))
		mat.render_priority = -1 - li           # дальнее рисуется раньше
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.extra_cull_margin = 16384.0          # кольцо вокруг камеры — всегда в кадре
		add_child(mi)
		layers.append(mi)
	return self


## Кольцо-занавес: нижний край ниже горизонта, верхний — зубчатый хребет (шум по кругу, без шва).
static func _ring(r: float, hr: Array, freq: float, seed_: int) -> ArrayMesh:
	var ridge := FastNoiseLite.new()
	ridge.seed = seed_
	ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX
	ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ridge.fractal_octaves = 4
	ridge.frequency = 0.2
	var mass := FastNoiseLite.new()
	mass.seed = seed_ + 7
	mass.frequency = 0.08
	var h0 := float(hr[0])
	var h1 := float(hr[1])
	var tops := PackedFloat32Array()
	var snow := PackedFloat32Array()
	for i in SEG:
		var a := TAU * i / SEG
		var p := Vector2(cos(a), sin(a)) * freq
		var rg := ridge.get_noise_2d(p.x, p.y) * 0.5 + 0.5
		var m := mass.get_noise_2d(p.x * 2.0, p.y * 2.0) * 0.5 + 0.5
		tops.append(lerpf(h0, h1, clampf(rg * 0.65 + m * 0.55 - 0.1, 0.0, 1.0)))
		snow.append(smoothstep(0.35, 0.7, m))
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var bottom := -80.0
	var mid_k := 0.55                          # средний ряд — плечи хребтов (силуэт не «пила» из одной линии)
	for i in SEG:
		var a := TAU * i / SEG
		var dir := Vector3(cos(a), 0.0, sin(a))
		var top := tops[i]
		var hn := clampf((top - h0 * 0.6) / (h1 - h0 * 0.6), 0.0, 1.0)
		verts.append(dir * r + Vector3.UP * bottom)
		cols.append(Color(0.0, snow[i], 0.0))
		var mid := lerpf(bottom, top, mid_k) + (tops[(i + 3) % SEG] - top) * 0.15
		verts.append(dir * (r - 30.0) + Vector3.UP * mid)
		cols.append(Color(hn * mid_k, snow[i], 0.0))
		verts.append(dir * (r - 60.0) + Vector3.UP * top)
		cols.append(Color(hn, snow[i], 0.0))
	for i in SEG:
		var j := (i + 1) % SEG
		for row in 2:
			var a0 := i * 3 + row
			var a1 := j * 3 + row
			idx.append_array([a0, a0 + 1, a1, a1, a0 + 1, a1 + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m2 := ArrayMesh.new()
	m2.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m2.custom_aabb = AABB(Vector3(-r, bottom, -r), Vector3(2.0 * r, h1 - bottom + 10.0, 2.0 * r))
	return m2


func set_light(k: float) -> void:
	for l in layers:
		((l as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("light", k)


func _process(_dt: float) -> void:
	if camera == null:
		camera = get_viewport().get_camera_3d()
	if camera != null:
		var p := camera.global_position
		global_position = Vector3(p.x, 0.0, p.z)

class_name Cobweb
extends Node3D
## Паутина в углу под сводом (DUNGEONS_AND_PUZZLES.md §10.2): провисший лист из угла между двумя стенами,
## рисунок — свой (DungeonProps._web_texture). Сгорает от огня (группа flammable: огненный шар, огонь героя) —
## вспышка, искры, тает за 0,6 с. Узел стоит на ~1,4 м ниже центра паутины, чтобы проверка «виден ли огонь»
## (точка +0,8 м) попадала в саму паутину, а не в свод. Локальные оси: +Z — из угла в зал.

var mesh_node: MeshInstance3D
var burnt := false
var _mat: StandardMaterial3D


func build(size: float, tex: Texture2D, tint: Color, corner_back: float = 0.75, rise: float = 1.4) -> void:
	add_to_group("flammable")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wa := Vector3(0.7071, 0, 0.7071)
	var wb := Vector3(-0.7071, 0, 0.7071)
	var c := Vector3(0, rise + 0.45, -corner_back)
	var n := 6
	var pts := []
	for j in n + 1:
		var row := []
		for i in n + 1:
			var u := float(i) / n
			var v := float(j) / n
			var p := c + wa * size * u + wb * size * v
			p.y -= (u + v) * size * 0.28 + sin(u * PI) * sin(v * PI) * size * 0.12
			row.append(p)
		pts.append(row)
	for j in n:
		for i in n:
			var quad := [[i, j], [i + 1, j], [i + 1, j + 1], [i, j + 1]]
			var tri := [[0, 1, 2], [0, 2, 3]]
			for t in tri:
				for k in t:
					var q: Array = quad[k]
					st.set_uv(Vector2(float(q[0]) / n, float(q[1]) / n))
					st.set_normal(Vector3(0, 0.4, 1).normalized())
					st.add_vertex(pts[q[1]][q[0]])
	mesh_node = MeshInstance3D.new()
	mesh_node.name = "Сеть"
	mesh_node.mesh = st.commit()
	_mat = StandardMaterial3D.new()
	_mat.albedo_texture = tex
	_mat.albedo_color = tint
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.roughness = 0.6
	_mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	_mat.rim_enabled = true
	_mat.rim = 0.6
	_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mesh_node.material_override = _mat
	mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh_node)


func ignite() -> void:
	if burnt:
		return
	burnt = true
	remove_from_group("flammable")
	var at := mesh_node.global_position + global_basis * Vector3(0, 1.75, -0.2)
	Fx.fire_burst(get_parent(), at, 0.5)
	Audio.play_at("magic_fire", at, -8.0, 1.4)
	var own := _mat.duplicate() as StandardMaterial3D
	mesh_node.material_override = own
	var tw := create_tween()
	tw.tween_property(own, "albedo_color", Color(1.0, 0.45, 0.1, 0.9), 0.15)
	tw.tween_property(own, "albedo_color", Color(0.1, 0.08, 0.06, 0.0), 0.45)
	tw.tween_callback(queue_free)
	Trace.line("cobweb burnt " + str(name))


func debug_state() -> Dictionary:
	return {"name": str(name), "burnt": burnt}

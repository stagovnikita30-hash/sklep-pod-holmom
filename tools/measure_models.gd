extends SceneTree
## Размеры моделей: `godot --headless --path . --script res://tools/measure_models.gd -- res://папка/`
## Печатает габариты (x, y, z) каждой .gltf/.glb в папке — чтобы подобрать масштаб к герою (рост ~2 м).


func _init() -> void:
	var dir := OS.get_cmdline_user_args()[0]
	for f in DirAccess.get_files_at(dir):
		if not (f.ends_with(".gltf") or f.ends_with(".glb")):
			continue
		var ps := load(dir.path_join(f)) as PackedScene
		if ps == null:
			print(f, " — не загрузилась")
			continue
		var n := ps.instantiate() as Node3D
		var box := AABB()
		var first := true
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			var xf := Transform3D.IDENTITY
			var p: Node = m
			while p != null and p != n:
				xf = (p as Node3D).transform * xf if p is Node3D else xf
				p = p.get_parent()
			var b := xf * m.get_aabb()
			box = b if first else box.merge(b)
			first = false
		print("%s  %.2f x %.2f x %.2f  низ %.2f" % [f, box.size.x, box.size.y, box.size.z, box.position.y])
		n.free()
	quit(0)

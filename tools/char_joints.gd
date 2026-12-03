extends SceneTree
## Шаг 1 конвейера тел (CHARACTER_PIPELINE.md): профиль → суставы для Blender.
## godot --headless --path . --script res://tools/char_joints.gd -- [id ...]
## Пишет art/characters/<id>/<id>.joints.json: суставы (координаты Godot, модель смотрит на +Z, X — её левая рука),
## форма и одежда из профиля. Без id — все профили. Те же суставы ставит в игре CharRig.joints().


func _init() -> void:
	var ids: Array = []
	for a in OS.get_cmdline_user_args():
		ids.append(a)
	if ids.is_empty():
		for k in CharRig.profiles().keys():
			if not str(k).begins_with("_"):
				ids.append(k)
	var ref := CharRig.ref_rest()
	if ref.is_empty():
		push_error("нет скелета-образца")
		quit(1)
		return
	for id in ids:
		var pr := CharRig.profile(str(id))
		if pr.is_empty():
			push_error("нет профиля " + str(id))
			continue
		var j := CharRig.joints(pr.get("skeleton", {}), ref)
		var bones: Array = []
		for b in CharRig.BONES:
			if not j.has(b):
				continue
			var g: Vector3 = (j[b]["global"] as Transform3D).origin
			bones.append({"name": b, "parent": j[b]["parent"], "pos": [snappedf(g.x, 0.0001), snappedf(g.y, 0.0001), snappedf(g.z, 0.0001)]})
		var out := {"id": id, "height": pr.get("height", 1.75), "skeleton": pr.get("skeleton", {}), "shape": pr.get("shape", {}),
			"outfit": pr.get("outfit", {}), "bones": bones,
			"glb": ProjectSettings.globalize_path(str(pr.get("glb", "")))}
		var dir := "res://art/characters/%s" % id
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
		var f := FileAccess.open(dir + "/%s.joints.json" % id, FileAccess.WRITE)
		f.store_string(JSON.stringify(out, "  "))
		f.close()
		print("joints ", id, " -> ", ProjectSettings.globalize_path(dir + "/%s.joints.json" % id))
	quit(0)

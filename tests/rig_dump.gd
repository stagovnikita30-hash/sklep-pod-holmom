extends SceneTree
## Отладка переноса клипов: кости модели, привязка к AnimLib и сверка направлений рук/ног с клипом-источником.
## Godot --headless --path . -s res://tests/rig_dump.gd -- --who=student,altushka --clip=Idle_Loop --t=0.5

const LIMBS := [["upperarm_l", "lowerarm_l"], ["lowerarm_l", "hand_l"], ["upperarm_r", "lowerarm_r"], ["lowerarm_r", "hand_r"],
	["thigh_l", "calf_l"], ["calf_l", "foot_l"], ["thigh_r", "calf_r"], ["calf_r", "foot_r"], ["spine_01", "neck_01"]]


func _initialize() -> void:
	var who := "student,altushka"
	var clip := "Idle_Loop"
	var t := 0.5
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--who="):
			who = a.trim_prefix("--who=")
		elif a.begins_with("--clip="):
			clip = a.trim_prefix("--clip=")
		elif a.begins_with("--t="):
			t = a.trim_prefix("--t=").to_float()
	var lib := AnimLib.get_lib()
	print("lib ok=", lib.ok, " clips=", lib.anims.keys())
	var spos := _src_pos(lib, clip, t)
	for nm in who.split(","):
		var scene := load("res://art/models/%s.glb" % nm) as PackedScene
		var inst := scene.instantiate()
		root.add_child(inst)
		var sk := _find_sk(inst)
		var bind := lib.bind(sk)
		print(nm, " bind empty=", bind.is_empty())
		if bind.is_empty():
			continue
		var conv: Quaternion = bind["conv"]
		var w := lib.world_deltas(bind, clip, t)
		var bones := {}
		for i in sk.get_bone_count():
			var par := sk.get_bone_parent(i)
			bones[sk.get_bone_name(i)] = {"i": i, "P": sk.get_bone_global_rest(par).basis if par >= 0 else Basis.IDENTITY, "rest": sk.get_bone_rest(i).basis}
		var par_of: Dictionary = bind["parent"]
		for b in bind["order"]:
			var p: String = par_of.get(b, "")
			var wp: Quaternion = w.get(p, Quaternion.IDENTITY)
			var r := Basis(wp.inverse() * (w[b] as Quaternion))
			var d: Dictionary = bones[b]
			var local := (d["P"] as Basis).inverse() * r * (d["P"] as Basis) * (d["rest"] as Basis)
			sk.set_bone_pose_rotation(int(d["i"]), local.get_rotation_quaternion())
		var gx := {}
		for i in sk.get_bone_count():
			var pi := sk.get_bone_parent(i)
			var lx := Transform3D(Basis(sk.get_bone_pose_rotation(i)), sk.get_bone_pose_position(i))
			gx[i] = lx if pi < 0 else (gx[pi] as Transform3D) * lx
		for pair in LIMBS:
			var a: String = pair[0]
			var c: String = pair[1]
			var ia := sk.find_bone(a)
			var ic := sk.find_bone(c)
			if ia < 0 or ic < 0:
				continue
			var ours := ((gx[ic] as Transform3D).origin - (gx[ia] as Transform3D).origin).normalized()
			var sa: String = AnimLib.MAP.get(a, a)
			var sc: String = AnimLib.MAP.get(c, c)
			var src: Vector3 = conv * ((spos[sc] - spos[sa]) as Vector3).normalized()
			print("  %-12s ours=%s src=%s  angle=%.0f°" % [a, _v(ours), _v(src), rad_to_deg(ours.angle_to(src))])
	quit()


func _v(v: Vector3) -> String:
	return "(%.2f %.2f %.2f)" % [v.x, v.y, v.z]


## Позиции костей источника в клипе (в пространстве его скелета).
func _src_pos(lib: AnimLib, clip: String, t: float) -> Dictionary:
	var a: Animation = lib.anims[clip]
	var tr: Dictionary = lib.tracks[clip]
	var gr := {}
	var gp := {}
	for b in lib.parent.keys():
		_sp(lib, a, tr, t, b, gr, gp)
	return gp


func _sp(lib: AnimLib, a: Animation, tr: Dictionary, t: float, b: String, gr: Dictionary, gp: Dictionary) -> void:
	if gr.has(b):
		return
	var d: Dictionary = tr.get(b, {})
	var lr: Quaternion = a.rotation_track_interpolate(d["rot"], t) if d.has("rot") else lib.rest_rot[b]
	var lp: Vector3 = a.position_track_interpolate(d["pos"], t) if d.has("pos") else lib.rest_pos[b]
	var p: String = lib.parent[b]
	if p == "":
		gr[b] = lr
		gp[b] = lp
	else:
		_sp(lib, a, tr, t, p, gr, gp)
		gr[b] = (gr[p] as Quaternion) * lr
		gp[b] = (gp[p] as Vector3) + (gr[p] as Quaternion) * lp


func _find_sk(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var r := _find_sk(c)
		if r != null:
			return r
	return null

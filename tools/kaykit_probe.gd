extends SceneTree
## Служебно: когда в клипе KayKit самый быстрый мах оружия (чтобы поставить удар на нужное время).
## godot --headless --path . -s res://tools/kaykit_probe.gd -- 2H_Melee_Attack_Chop 2H_Melee_Attack_Spin


func _initialize() -> void:
	await process_frame
	var inst := (load("res://assets/kaykit/skeletons/characters/Skeleton_Warrior.glb") as PackedScene).instantiate()
	root.add_child(inst)
	var ap: AnimationPlayer = inst.find_children("*", "AnimationPlayer", true, false)[0]
	var skel: Skeleton3D = inst.find_children("*", "Skeleton3D", true, false)[0]
	var bone := skel.find_bone("handslot.r")
	if bone < 0:
		bone = skel.find_bone("handslot_r")
	print("кость ", bone)
	for clip in OS.get_cmdline_user_args():
		if not ap.has_animation(clip):
			print("нет клипа ", clip)
			continue
		var length := ap.get_animation(clip).length
		ap.play(clip)
		var prev := Vector3.ZERO
		var best_v := 0.0
		var best_t := 0.0
		var low_t := 0.0
		var low_y := INF
		var line := PackedStringArray()
		var t := 0.0
		while t <= length + 0.001:
			ap.seek(t, true)
			var tip := skel.get_bone_global_pose(bone) * Vector3(0, 0.6, 0)
			var v := (tip - prev).length() / 0.04 if t > 0.0 else 0.0
			if v > best_v:
				best_v = v
				best_t = t
			if tip.y < low_y:
				low_y = tip.y
				low_t = t
			line.append("%.2f:%.1f" % [t, v])
			prev = tip
			t += 0.04
		print(clip, " длина %.2f, быстрее всего %.2f с, ниже всего %.2f с" % [length, best_t, low_t])
	quit()

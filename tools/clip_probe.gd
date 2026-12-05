extends SceneTree
## Служебно: где в клипе UAL самый быстрый мах кисти (чтобы поставить активную фазу удара на нужное время).
## godot --headless --path . -s res://tools/clip_probe.gd -- Sword_Attack Punch_Cross


func _init() -> void:
	var lib := AnimLib.get_lib()
	var scene := load("res://tests/fixtures/student.glb") as PackedScene
	var inst := scene.instantiate()
	var skel := ActorView._find_skeleton(inst)
	var binding := lib.bind(skel)
	var gpos := {}
	for i in skel.get_bone_count():
		gpos[skel.get_bone_name(i)] = skel.get_bone_global_rest(i).origin
	var par: Dictionary = binding["parent"]
	for clip in OS.get_cmdline_user_args():
		var length: float = lib.lengths.get(clip, 0.0)
		var prev := Vector3.ZERO
		var line := PackedStringArray()
		var best_t := 0.0
		var best_v := 0.0
		var t := 0.0
		while t <= length + 0.001:
			var w := lib.world_deltas(binding, clip, t)
			var memo := {}
			var p := AnimBaker._posed("hand_r", w, gpos, par, memo)
			var v := (p - prev).length() / 0.05 if t > 0.0 else 0.0
			if v > best_v:
				best_v = v
				best_t = t
			line.append("%.2f:%.1f" % [t, v])
			prev = p
			t += 0.05
		print("%s (%.2f с): пик кисти на %.2f с (%.1f ед/с)" % [clip, length, best_t, best_v])
		print("  ", " ".join(line))
	inst.free()
	quit()

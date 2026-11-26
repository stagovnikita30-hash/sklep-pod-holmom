extends SceneTree
## Клипы в модели: `godot --headless --path . -s res://tools/list_clips.gd -- res://путь.glb`


func _initialize() -> void:
	await process_frame
	var inst := (load(OS.get_cmdline_user_args()[0]) as PackedScene).instantiate()
	root.add_child(inst)
	for ap in inst.find_children("*", "AnimationPlayer", true, false):
		var names: Array = (ap as AnimationPlayer).get_animation_list()
		var out := PackedStringArray()
		for n in names:
			out.append("%s(%.2f)" % [n, (ap as AnimationPlayer).get_animation(n).length])
		print(" ".join(out))
	quit(0)

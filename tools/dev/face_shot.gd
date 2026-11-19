extends Node3D
## Служебно: снимок лица 3D-модели для референса портрета.
## godot --path . res://tools/dev/face_shot.tscn -- --mesh=res://art/models/archbishop_hand.glb --out=C:/path.png [--h=1.2] [--yaw=0] [--focus=0.82]

func _ready() -> void:
	var mesh := "res://art/models/archbishop_hand.glb"
	var out := "C:/GD/shots/face.png"
	var focus := 0.82
	var yaw := 0.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mesh="): mesh = a.trim_prefix("--mesh=")
		elif a.begins_with("--out="): out = a.trim_prefix("--out=")
		elif a.begins_with("--focus="): focus = a.trim_prefix("--focus=").to_float()
		elif a.begins_with("--yaw="): yaw = a.trim_prefix("--yaw=").to_float()
	var inst: Node3D = (load(mesh) as PackedScene).instantiate()
	add_child(inst)
	await get_tree().process_frame
	var aabb := AABB()
	var first := true
	for n in inst.find_children("*", "MeshInstance3D", true, false):
		var m := n as MeshInstance3D
		var b := m.global_transform * m.get_aabb()
		aabb = b if first else aabb.merge(b)
		first = false
	var h := aabb.size.y
	var c := aabb.position + aabb.size * 0.5
	inst.rotation.y = deg_to_rad(yaw)
	var target := Vector3(c.x, aabb.position.y + h * focus, c.z)
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 28.0
	cam.position = target + Vector3(0, 0, h * 0.55 + 0.3)
	cam.look_at(target)
	var l := DirectionalLight3D.new()
	l.rotation_degrees = Vector3(-25, 20, 0)
	l.light_energy = 1.4
	add_child(l)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.5, 0.52)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	get_viewport().size = Vector2i(768, 768)
	for i in 6:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out)
	print("face: ", out, " aabb ", aabb)
	get_tree().quit()

extends Node3D
## Осмотр модели: Godot --path . res://tests/mesh_view.tscn -- --glb=res://art/models/student.glb --out=C:/x.png [--yaw=0]
## Снимает модель спереди и сзади одним кадром (слева направо).


func _ready() -> void:
	var glb := "res://art/models/student.glb"
	var out := "C:/GD/slovoplet/build/shots/mesh.png"
	var yaw := 0.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--glb="):
			glb = a.trim_prefix("--glb=")
		elif a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--yaw="):
			yaw = a.trim_prefix("--yaw=").to_float()
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.2, 0.2, 0.24)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.6, 0.6, 0.65)
	e.ambient_light_energy = 0.7
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -30, 0)
	add_child(sun)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0.55, 3.2)
	add_child(cam)
	var scene := load(glb) as PackedScene
	for k in 2:
		var inst := scene.instantiate()
		var holder := Node3D.new()
		holder.position = Vector3(-0.9 + k * 1.8, 0, 0)
		holder.rotation_degrees.y = yaw + 180.0 * k
		add_child(holder)
		var acc: Array = []
		MiniView._collect_aabb(inst, Transform3D.IDENTITY, acc)
		var box: AABB = acc[0]
		var s := 1.6 / box.size.y
		var model := Node3D.new()
		model.add_child(inst)
		model.scale = Vector3.ONE * s
		model.position = Vector3(-box.get_center().x * s, -box.position.y * s, -box.get_center().z * s)
		holder.add_child(model)
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = MiniView._find_texture(inst)
		mat.roughness = 0.8
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		MiniView._paint_vertex_colors(inst, mat)
	await get_tree().create_timer(0.8).timeout
	get_viewport().get_texture().get_image().save_png(out)
	get_tree().quit()

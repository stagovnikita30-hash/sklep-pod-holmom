extends SceneTree
## Снимок-линейка тел своего конвейера (CHARACTER_PIPELINE.md §6): спереди и сбоку, сетка в «головах», и рядом
## нынешний герой (KayKit Knight с худым телосложением этапа 2) для сравнения. Подпись — мера грузности.
## godot --path . --resolution 1920x1080 --script res://tools/char_lineup.gd -- <выход.png> [клип] [время_клипа_с]

var _vp: SubViewport


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "user://char_lineup.png"
	var clip: String = args[1] if args.size() > 1 else "T-Pose"
	var at := float(args[2]) if args.size() > 2 else 0.0
	_vp = SubViewport.new()
	_vp.size = Vector2i(1920, 1080)
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.2, 0.22, 0.26)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 3.0
	_vp.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 1.05, 30.0), Vector3(0.0, 1.05, 0.0))
	var key := DirectionalLight3D.new()
	key.light_energy = 1.4
	key.shadow_enabled = true
	key.rotation_degrees = Vector3(-35.0, 25.0, 0.0)
	_vp.add_child(key)
	_grid()
	var pl: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/player.json"))
	var who := [["hero", 0.0], ["hero", 90.0], ["grunt", 0.0], ["brute", 0.0], ["kaykit", 0.0]]
	var xs := [-2.45, -1.55, -0.55, 0.75, 2.2]
	var views: Array = []
	for i in who.size():
		var id: String = who[i][0]
		var v := ActorView.new()
		_vp.add_child(v)
		var h: float
		var txt: String
		if id == "kaykit":
			h = float(pl.get("model_height", 2.15))
			v.setup(str(pl["model"]) if not str(pl["model"]).begins_with("char:") else "res://assets/kaykit/adventurers/characters/Knight.glb", h, 0.0)
			v.show_items(["1H_Sword", "Badge_Shield"])
			v.set_proportions(ActorView.body_scales("slim", {"head": 0.85}))
			txt = "сейчас: KayKit + худое\n(этап 2)"
		else:
			var pr := CharRig.profile(id)
			h = float(pr.get("height", 1.75))
			v.setup("char:" + id, h, float(who[i][1]))
			var ratio := CharRig.torso_ratio(v.model)
			var head: Array = pr.get("shape", {}).get("head", [0.5, 0.6, 0.5])
			txt = "%s\nкорпус/рост до шеи %.2f\n%.1f головы" % [id, ratio, h / float(head[1])]
			if float(who[i][1]) != 0.0:
				txt = "сбоку"
		v.position = Vector3(xs[i], 0.0, 0.0)
		views.append(v)
		_label(txt, Vector3(xs[i], -0.25, 1.0))
	# поза — через пару кадров: только что поставленные кости тела (CharRig) обновляются в первом кадре
	for _i in 3:
		await process_frame
	for v in views:
		v.player.play(v.resolve(clip) if v.resolve(clip) != "" else clip, 0.0)
		v.player.seek(at, true)
		v.player.pause()
	for _i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	_vp.get_texture().get_image().save_png(out)
	print("линейка: ", out)
	quit(0)


## Сетка: линии каждые 0,25 м и пол.
func _grid() -> void:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1, 1, 1, 0.18)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for k in range(0, 10):
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(6.0, 0.006 if k % 4 != 0 else 0.014, 0.001)
		mi.mesh = bm
		mi.material_override = m
		mi.position = Vector3(0.0, k * 0.25, -1.5)
		_vp.add_child(mi)


func _label(t: String, pos: Vector3) -> void:
	var l := Label3D.new()
	l.text = t
	l.font_size = 22
	l.pixel_size = 0.0035
	l.outline_size = 8
	l.position = pos
	_vp.add_child(l)

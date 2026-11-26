extends SceneTree
## Проба вида: герой и модели персонажей в одном кадре на каменном полу при свете факелов.
## godot --path . --resolution 1920x1080 --script res://tools/lineup.gd -- <выход.png>

const PH := "res://assets/polyhaven/"
const ROW_A := [["golem", 2.9], ["ogre", 2.8], ["dark_knight", 2.6], ["archbishop_mind", 2.4], ["archbishop_hand", 2.4], ["bull", 2.5], ["echo", 2.5]]
const ROW_B := [["goblin", 1.4], ["gnome", 1.5], ["cultist", 2.1], ["ice_mage", 2.0], ["witch", 2.0], ["skeleton_mage", 2.1], ["mushroom", 1.6], ["imp", 1.2], ["wyrm", 1.4], ["lava_slug", 0.9]]

var _vp: SubViewport
var _views: Array = []


func _initialize() -> void:
	var out := OS.get_cmdline_user_args()[0]
	_vp = SubViewport.new()
	_vp.size = Vector2i(1920, 1080)
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.018, 0.025)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.55, 0.7)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.15
	env.ssao_enabled = true
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var floor := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 24)
	floor.mesh = pm
	var fm := ORMMaterial3D.new()
	fm.albedo_texture = load(PH + "monastery_stone_floor/monastery_stone_floor_diff_1k.jpg")
	fm.normal_enabled = true
	fm.normal_texture = load(PH + "monastery_stone_floor/monastery_stone_floor_nor_gl_1k.jpg")
	fm.orm_texture = load(PH + "monastery_stone_floor/monastery_stone_floor_arm_1k.jpg")
	fm.uv1_triplanar = true
	fm.uv1_world_triplanar = true
	fm.uv1_scale = Vector3.ONE / 3.0
	floor.material_override = fm
	_vp.add_child(floor)
	var cam := Camera3D.new()
	cam.fov = 42.0
	_vp.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 5.0, 17.5), Vector3(0.0, 1.6, 0.5))
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.86, 0.7)
	key.light_energy = 1.4
	key.shadow_enabled = true
	key.rotation_degrees = Vector3(-40.0, -25.0, 0.0)
	_vp.add_child(key)
	for x in [-9.0, 0.0, 9.0]:
		var t := OmniLight3D.new()
		t.light_color = Color(1.0, 0.6, 0.3)
		t.light_energy = 2.5
		t.omni_range = 9.0
		t.position = Vector3(x, 3.0, 2.0)
		_vp.add_child(t)
	# герой — в середине переднего ряда, остальные — облики из data/looks.json в два ряда, с подписями
	_add("res://assets/kaykit/adventurers/characters/Knight.glb", 2.15, Vector3(0.0, 0.0, 4.6), {"items": ["1H_Sword", "Badge_Shield"]}, "Герой")
	var f := FileAccess.open("res://data/looks.json", FileAccess.READ)
	var looks: Dictionary = JSON.parse_string(f.get_as_text())
	var ids: Array = []
	for k in looks.keys():
		if not str(k).begins_with("_"):
			ids.append(k)
	var big: Array = ids.filter(func(k): return float(looks[k]["height"]) >= 2.3)
	var small: Array = ids.filter(func(k): return float(looks[k]["height"]) < 2.3)
	_place(big, looks, -1.6, 3.3)
	_place(small, looks, 2.0, 2.5)
	for _i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	_vp.get_texture().get_image().save_png(out)
	print("проба: ", out)
	quit(0)


func _place(ids: Array, looks: Dictionary, z: float, step: float) -> void:
	var n := ids.size()
	for i in n:
		var x := (i - (n - 1) * 0.5) * step
		var lk: Dictionary = looks[ids[i]]
		_add(str(lk["base"]), float(lk["height"]), Vector3(x, 0.0, z), lk, str(lk.get("name", ids[i])))


func _add(path: String, h: float, pos: Vector3, look: Dictionary, title: String) -> void:
	var v := ActorView.new()
	_vp.add_child(v)
	v.setup(path, h, 0.0)
	v.apply_look(look)
	v.position = pos
	v.rotation.y = deg_to_rad(randf_range(-10.0, 10.0))
	v.play("Idle", 0.0)
	var l := Label3D.new()
	l.text = title
	l.font_size = 40
	l.outline_size = 10
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position = pos + Vector3(0.0, h + 0.45 + float(look.get("float", 0.0)), 0.0)
	_vp.add_child(l)

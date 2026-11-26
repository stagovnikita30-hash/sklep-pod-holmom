extends SceneTree
## Значок игры: рыцарь (модель героя) на тёмном медальоне с золотым кольцом, тёплый свет факела слева и холодный контур справа.
## Нужен рендер — запускать в окне (лучше «тихо»: за краем экрана, без фокуса):
##   godot --path . --position 5000,5000 --script res://tools/make_icon.gd -- <папка> [клип:время ...]
## Без клипов — варианты поз для выбора; с одним — итоговый icon_512.png и уменьшенные копии (256…16) для .ico.

const KNIGHT := "res://assets/kaykit/adventurers/characters/Knight.glb"
const KEEP := ["1H_Sword", "Badge_Shield"]
const SIZE := 512

var _vp: SubViewport
var _hero: Node3D
var _ap: AnimationPlayer


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var out := a[0] if a.size() > 0 else "user://icon"
	DirAccess.make_dir_recursive_absolute(out)
	var poses: Array = a.slice(1) if a.size() > 1 else ["1H_Melee_Attack_Chop:0.30", "1H_Melee_Attack_Chop:0.42", "Cheer:0.55", "Cheer:0.85",
		"Block:0.35", "1H_Melee_Attack_Stab:0.45", "Idle:0.2", "Spellcast_Raise:1.0"]
	_build()
	for _i in 4:
		await process_frame
	for pose in poses:
		var clip := str(pose).get_slice(":", 0)
		var t := str(pose).get_slice(":", 1).to_float()
		if str(pose).get_slice_count(":") > 2:
			_hero.rotation.y = deg_to_rad(str(pose).get_slice(":", 2).to_float())
		if _ap != null and _ap.has_animation(clip):
			_ap.play(clip)
			_ap.seek(t, true)
			_ap.pause()
		for _j in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := _vp.get_texture().get_image()
		var name := "%s_%.2f_%d.png" % [clip, t, int(rad_to_deg(_hero.rotation.y))] if poses.size() > 1 else "icon_512.png"
		img.save_png(out.path_join(name))
		print("значок: ", out.path_join(name))
		if poses.size() == 1:
			for s in [256, 128, 64, 48, 32, 24, 16]:
				var small := img.duplicate() as Image
				small.resize(s, s, Image.INTERPOLATE_LANCZOS)
				small.save_png(out.path_join("icon_%d.png" % s))
	quit(0)


func _build() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(SIZE, SIZE)
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_8X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.42, 0.5)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.1
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var cam := Camera3D.new()
	cam.fov = 26.0
	_vp.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 1.0, 6.2), Vector3(0.0, 1.0, 0.0))
	# медальон: тёмный круг с тёплой серединой
	var disc := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(2.9, 2.9)
	disc.mesh = q
	var g := Gradient.new()
	g.set_color(0, Color(0.62, 0.24, 0.09))
	g.set_color(1, Color(0.05, 0.03, 0.04))
	g.add_point(0.6, Color(0.24, 0.08, 0.05))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.45)
	gt.fill_to = Vector2(0.5, 0.0)
	gt.width = 512
	gt.height = 512
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.albedo_texture = gt
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var mask := Gradient.new()
	mask.set_color(0, Color(1, 1, 1, 1))
	mask.set_color(1, Color(1, 1, 1, 0))
	mask.add_point(0.985, Color(1, 1, 1, 1))
	var mt := GradientTexture2D.new()
	mt.gradient = mask
	mt.fill = GradientTexture2D.FILL_RADIAL
	mt.fill_from = Vector2(0.5, 0.5)
	mt.fill_to = Vector2(0.5, 0.0)
	mt.width = 512
	mt.height = 512
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode unshaded;\nuniform sampler2D col : source_color;\nuniform sampler2D msk;\nvoid fragment(){ vec4 c = texture(col, UV); ALBEDO = c.rgb; ALPHA = texture(msk, UV).a; }"
	sm.shader = sh
	sm.set_shader_parameter("col", gt)
	sm.set_shader_parameter("msk", mt)
	disc.material_override = sm
	disc.position = Vector3(0.0, 1.0, -0.6)
	_vp.add_child(disc)
	# золотое кольцо
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.36
	tm.outer_radius = 1.5
	tm.rings = 96
	tm.ring_segments = 24
	ring.mesh = tm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.95, 0.68, 0.28)
	gm.metallic = 1.0
	gm.roughness = 0.28
	gm.emission_enabled = true
	gm.emission = Color(0.55, 0.3, 0.08)
	gm.emission_energy_multiplier = 0.5
	ring.material_override = gm
	ring.rotation.x = PI * 0.5
	ring.position = Vector3(0.0, 1.0, -0.5)
	_vp.add_child(ring)
	# рыцарь
	var ps := load(KNIGHT) as PackedScene
	_hero = ps.instantiate() as Node3D
	_vp.add_child(_hero)
	for mi in _hero.find_children("*", "MeshInstance3D", true, false):
		var p := (mi as Node).get_parent()
		if p is BoneAttachment3D and str(p.name).begins_with("handslot"):
			(mi as MeshInstance3D).visible = str(mi.name) in KEEP
	var aps := _hero.find_children("*", "AnimationPlayer", true, false)
	_ap = aps[0] as AnimationPlayer if aps.size() > 0 else null
	_hero.scale = Vector3.ONE * 0.86
	_hero.rotation.y = deg_to_rad(28.0)      # модели KayKit смотрят на +Z — к камере, чуть вполоборота
	_hero.position = Vector3(0.0, 0.12, 0.0)
	# свет: факел слева спереди, холодный контур справа сзади, слабая заливка
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.93, 0.85)
	key.light_energy = 1.9
	key.rotation_degrees = Vector3(-28.0, -48.0, 0.0)
	_vp.add_child(key)
	var rim := OmniLight3D.new()
	rim.light_color = Color(0.45, 0.65, 1.0)
	rim.light_energy = 6.0
	rim.omni_range = 6.0
	rim.position = Vector3(1.6, 2.4, -1.4)
	_vp.add_child(rim)
	var fill := OmniLight3D.new()
	fill.light_color = Color(1.0, 0.48, 0.2)
	fill.light_energy = 2.2
	fill.omni_range = 5.0
	fill.position = Vector3(-1.8, 0.4, 1.6)
	_vp.add_child(fill)

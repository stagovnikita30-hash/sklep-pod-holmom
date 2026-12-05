extends SceneTree
## Лист-проверка персонажей капитана на скелете KayKit (этап 9, CHARACTER_PIPELINE.md §13): строка — персонаж,
## столбец — поза клипа (покой, стойка, шаг, удар, смерть). Тело ставится тем же путём, что в игре (ActorView «char:<id>»),
## поэтому видно: скручены ли руки и ноги, в руке ли оружие, не уходят ли ступни в пол, рост по подписи и линии.
## Вид 3/4 спереди. Запуск без кражи фокуса:
##   powershell -File tools\shot_quiet.ps1 -EngineArgs "--resolution 1920x1080 --script res://tools/custom_char_sheet.gd" -GameArgs "C:/папка/лист.png c_goblin,c_hero"
## Третий аргумент — свои клипы через запятую («Имя@доля», доля длины клипа; по умолчанию набор ниже).
## «all» вместо списка — все профили c_*.

const CLIPS := ["T-Pose@0", "Idle@0.5", "Walking_A@0.3", "Running_A@0.25", "1H_Melee_Attack_Chop@0.45",
	"2H_Melee_Attack_Chop@0.4", "Hit_A@0.3", "Death_A@1"]
const CELL_W := 2.4

var _vp: SubViewport
var _out := ""
var _frames := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else "user://custom_char_sheet.png"
	var ids: Array = []
	var want: String = args[1] if args.size() > 1 else "all"
	if want == "all":
		for k in CharRig.profiles().keys():
			if str(k).begins_with("c_"):
				ids.append(str(k))
	else:
		ids = Array(want.split(","))
	var clips: Array = Array(args[2].split(",")) if args.size() > 2 else CLIPS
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
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.light_energy = 1.3
	key.rotation_degrees = Vector3(-35.0, 30.0, 0.0)
	_vp.add_child(key)
	# строки снизу вверх; высота строки — по самому высокому + запас
	var y := 0.0
	var rows := []
	for id in ids:
		var pr := CharRig.profile(str(id))
		if pr.is_empty():
			continue
		rows.append([str(id), float(pr.get("height", 1.75))])
	rows.reverse()
	for r in rows:
		var id: String = r[0]
		var h: float = r[1]
		_label(Vector3(-1.6, y + h * 0.5, 0.0), "%s\n%.2f м" % [id, h], 0.0)
		for ci in clips.size():
			var spec: String = clips[ci]
			var clip := spec.get_slice("@", 0)
			var frac := float(spec.get_slice("@", 1)) if spec.contains("@") else 0.5
			var v := ActorView.new()
			_vp.add_child(v)
			v.position = Vector3(ci * CELL_W, y, 0.0)
			v.rotation_degrees.y = 210.0   # лицом к камере (модель после разворота смотрит на -Z), 3/4
			if not v.setup("char:" + id, h, 180.0):
				continue
			_pose(v, clip, frac)
			# линия роста
			var bar := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(1.6, 0.012, 0.012)
			bar.mesh = bm
			bar.position = Vector3(ci * CELL_W, y + h, -0.6)
			_vp.add_child(bar)
		y += h + 0.55
	for ci in clips.size():
		_label(Vector3(ci * CELL_W, y + 0.1, 0.0), str(clips[ci]).get_slice("@", 0), 0.0)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	var w := clips.size() * CELL_W + 2.0
	var hh := y + 0.6
	cam.size = maxf(hh, w * 1080.0 / 1920.0)
	_vp.add_child(cam)
	var cx := (clips.size() - 1) * CELL_W * 0.5 - 0.8
	cam.look_at_from_position(Vector3(cx, hh * 0.5 - 0.2, 40.0), Vector3(cx, hh * 0.5 - 0.2, 0.0))
	cam.current = true


func _pose(v: ActorView, clip: String, frac: float) -> void:
	var ap := v.player
	if ap == null:
		return
	var nm := ""
	for a in ap.get_animation_list():
		if str(a) == clip or str(a).ends_with("/" + clip):
			nm = str(a)
	if nm == "":
		_label(v.position + Vector3(0, 0.2, 0.5), "нет " + clip, 0.0)
		return
	ap.play(nm, 0.0)
	ap.seek(clampf(frac, 0.0, 1.0) * maxf(0.0, ap.get_animation(nm).length - 0.02), true)
	ap.speed_scale = 0.0   # pause() у смесителя оставляет кости в покое при отрисовке — держим клип «играющим» на месте


func _label(pos: Vector3, text: String, _yaw: float) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 36
	l.pixel_size = 0.004
	l.modulate = Color(0.95, 0.95, 0.85)
	l.outline_size = 8
	l.position = pos + Vector3(0, 0, 1.0)
	_vp.add_child(l)


func _process(_dt: float) -> bool:
	_frames += 1
	if _frames < 8:
		return false
	var img := _vp.get_texture().get_image()
	img.save_png(_out)
	print("SHEET saved ", _out)
	quit()
	return true

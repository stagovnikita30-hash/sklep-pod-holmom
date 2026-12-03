extends SceneTree
## Проба пропорций (ROADMAP этап 2): верхний ряд — тела как сейчас, нижний — те же тела с худым корпусом (GAME_BIBLE.md §3.1).
## Корпус сужается масштабом костей [x, y, z] (BoneScale), руки, ноги и голова сохраняют форму.
## godot --path . --resolution 1920x1080 --script res://tools/proportion_probe.gd -- <выход.png> [кадр_анимации]

const KAY := "res://assets/kaykit/adventurers/characters/"
## Худой корпус: таз, спина, грудь уже по X (вбок) и чуть тоньше по Z; руки и ноги тоньше, ноги длиннее на 18 %.
## Герою голова возвращается крупнее (0,85 вместо 0,72).
const SLIM := {
	"hips": [0.72, 1.0, 0.85], "spine": [0.68, 1.0, 0.85], "chest": [0.68, 1.0, 0.85],
	"upperleg.l": [0.82, 1.18, 0.82], "upperleg.r": [0.82, 1.18, 0.82],
	"lowerleg.l": [0.85, 1.18, 0.85], "lowerleg.r": [0.85, 1.18, 0.85],
	"upperarm.l": [0.85, 1.0, 0.85], "upperarm.r": [0.85, 1.0, 0.85],
	"lowerarm.l": [0.88, 1.0, 0.88], "lowerarm.r": [0.88, 1.0, 0.88],
}
## Кого показываем: id облика из data/looks.json или "hero" (data/player.json).
const WHO := ["hero", "elder", "baker", "granny", "girl", "priestess", "goblin"]

var _vp: SubViewport


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var clip: String = args[1] if args.size() > 1 else "Idle"
	_vp = SubViewport.new()
	_vp.size = Vector2i(1920, 1080)
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.17, 0.2)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.72, 0.8)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL   # ширины сравнимы без перспективы
	cam.size = 6.4
	_vp.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, -0.3, 30.0), Vector3(0.0, -0.3, 0.0))
	var key := DirectionalLight3D.new()
	key.light_energy = 1.3
	key.shadow_enabled = true
	key.rotation_degrees = Vector3(-35.0, 20.0, 0.0)
	_vp.add_child(key)

	var looks: Dictionary = _json("res://data/looks.json")
	var pl: Dictionary = _json("res://data/player.json")
	var n := WHO.size()
	var step := 1.6
	for i in n:
		var id: String = WHO[i]
		var path: String
		var h: float
		var lk: Dictionary
		if id == "hero":
			path = str(pl["model"])
			h = float(pl["model_height"])
			lk = {"items": pl.get("items", ["1H_Sword", "Badge_Shield"]), "proportions": pl.get("proportions", {})}
		else:
			lk = looks[id]
			path = str(lk["base"])
			h = float(lk["height"])
		var x := (i - (n - 1) * 0.5) * step
		_add(path, h, Vector3(x, 0.35, 0.0), lk, false, clip)
		_add(path, h, Vector3(x, -2.75, 0.0), lk, true, clip)
	_label("сейчас", Vector3(-5.2, 2.6, 1.0))
	_label("проба: худой корпус", Vector3(-4.3, -0.5, 1.0))
	for _i in 40:
		await process_frame
	await RenderingServer.frame_post_draw
	_vp.get_texture().get_image().save_png(out)
	print("проба пропорций: ", out)
	quit(0)


func _add(path: String, h: float, pos: Vector3, look: Dictionary, slim: bool, clip: String) -> void:
	var v := ActorView.new()
	_vp.add_child(v)
	v.setup(path, h, 0.0)
	var lk := look.duplicate(true)
	if slim:
		var pr: Dictionary = lk.get("proportions", {}).duplicate()
		if pr.has("head") and float(pr["head"]) < 0.85:
			pr["head"] = 0.85
		for b in SLIM.keys():
			pr[b] = SLIM[b]
		lk["proportions"] = pr
	v.apply_look(lk)
	v.position = pos
	v.play(clip, 0.0)


func _label(t: String, pos: Vector3) -> void:
	var l := Label3D.new()
	l.text = t
	l.font_size = 40
	l.outline_size = 12
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position = pos
	_vp.add_child(l)


func _json(p: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(p))

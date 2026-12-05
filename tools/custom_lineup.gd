extends SceneTree
## Этап 9: линейка тел капитана в игровом росте — герой, все враги и боссы (data/combat.json → enemies, рост и облик),
## лошадь (art/custom/horse.glb) и проём двери домов (BuildingKit.DOOR_H). Подпись — вид врага и рост по рамке модели (м).
## Проверка пропорций: герой проходит в дверь, враги не выше домов (дома 8–14 м), лошадь под героя.
## powershell -File tools\shot_quiet.ps1 -EngineArgs "--resolution 1920x1080 --script res://tools/custom_lineup.gd" -GameArgs "C:/GD/shots/x.png"

var _vp: SubViewport


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "user://custom_lineup.png"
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
	key.rotation_degrees = Vector3(-35.0, 25.0, 0.0)
	_vp.add_child(key)

	var combat: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/combat.json"))
	var looks: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/looks.json"))
	var pl: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/player.json"))
	var who: Array = [["герой", str(pl["model"]), float(pl.get("model_height", 1.74))]]
	var en: Dictionary = combat.get("enemies", {})
	for k in en:
		var d = en[k]
		if typeof(d) != TYPE_DICTIONARY:
			continue
		var m := str(d.get("model", ""))
		var lk := str(d.get("look", ""))
		if lk != "" and looks.has(lk):
			m = str(looks[lk].get("base", m))
		if m == "":
			continue
		who.append([str(k), m, float(d.get("height", 1.75))])

	var per_row := 9
	var gap := 2.1
	var rows := ceili(float(who.size() + 2) / per_row)
	var row_h := 5.2
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(row_h * rows + 0.6, (per_row * gap + 1.0) * 9.0 / 16.0)   # высота кадра; ширина — 16:9
	_vp.add_child(cam)
	var w := per_row * gap
	var top := row_h * (rows - 1)
	cam.look_at_from_position(Vector3(w * 0.5 - gap * 0.5, top * 0.5 + 2.0, 60.0), Vector3(w * 0.5 - gap * 0.5, top * 0.5 + 2.0, 0.0))

	var views: Array = []
	var i := 0
	for e in who:
		var x := (i % per_row) * gap
		var y := top - (i / per_row) * row_h
		var v := ActorView.new()
		_vp.add_child(v)
		v.setup(str(e[1]), float(e[2]), 0.0)
		v.position = Vector3(x, y, 0.0)
		views.append([v, e, x, y])
		i += 1
	# лошадь и дверь — в конце
	var hx := (i % per_row) * gap + 0.6
	var hy := top - (i / per_row) * row_h
	if ResourceLoader.exists("res://art/custom/horse.glb"):
		var horse: Node3D = (load("res://art/custom/horse.glb") as PackedScene).instantiate()
		_vp.add_child(horse)
		horse.rotation_degrees.y = 90.0
		horse.position = Vector3(hx, hy, -1.0)
		_label("лошадь", Vector3(hx, hy - 0.45, 1.0))
	i += 1
	var dx := (i % per_row) * gap + 0.8
	var dy := top - (i / per_row) * row_h
	_door(Vector3(dx, dy, -0.5))
	_label("дверь %.1f×%.1f" % [BuildingKit.DOOR_W, BuildingKit.DOOR_H], Vector3(dx, dy - 0.45, 1.0))
	for r in rows:
		_floor(top - r * row_h, w)

	for _k in 3:
		await process_frame
	for it in views:
		var v: ActorView = it[0]
		var c := v.resolve("Idle")
		if c != "":
			v.player.play(c, 0.0)
			v.player.seek(0.3, true)
			v.player.speed_scale = 0.0
	for _k in 20:
		await process_frame
	var lines := PackedStringArray()
	for it in views:
		var v: ActorView = it[0]
		var e: Array = it[1]
		var h := _height(v)
		_label("%s\n%.2f м" % [e[0], h], Vector3(it[2], it[3] - 0.45, 1.0))
		lines.append("%s\t%s\t%.2f\t%.2f" % [e[0], e[1], float(e[2]), h])
	for _k in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	_vp.get_texture().get_image().save_png(out)
	print("линейка: ", out)
	print("вид\tтело\tрост_данные\tрост_рамка")
	for ln in lines:
		print(ln)
	quit(0)


func _height(v: Node3D) -> float:
	var lo := INF
	var hi := -INF
	for n in _meshes(v):
		var mi := n as MeshInstance3D
		var bb := mi.global_transform * mi.get_aabb()
		lo = minf(lo, bb.position.y)
		hi = maxf(hi, bb.end.y)
	return hi - lo if hi > lo else 0.0


func _meshes(n: Node) -> Array:
	var out: Array = []
	if n is MeshInstance3D and (n as MeshInstance3D).visible:
		out.append(n)
	for c in n.get_children():
		out.append_array(_meshes(c))
	return out


func _label(t: String, p: Vector3) -> void:
	var l := Label3D.new()
	l.text = t
	l.font_size = 40
	l.pixel_size = 0.006
	l.position = p
	l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	l.modulate = Color(0.95, 0.95, 0.9)
	_vp.add_child(l)


func _door(p: Vector3) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.36, 0.2)
	for s in [[Vector3(-BuildingKit.DOOR_W * 0.5 - 0.08, BuildingKit.DOOR_H * 0.5, 0), Vector3(0.16, BuildingKit.DOOR_H, 0.16)],
			[Vector3(BuildingKit.DOOR_W * 0.5 + 0.08, BuildingKit.DOOR_H * 0.5, 0), Vector3(0.16, BuildingKit.DOOR_H, 0.16)],
			[Vector3(0, BuildingKit.DOOR_H + 0.08, 0), Vector3(BuildingKit.DOOR_W + 0.32, 0.16, 0.16)]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = s[1]
		mi.mesh = bm
		mi.material_override = m
		mi.position = p + s[0]
		_vp.add_child(mi)


func _floor(y: float, w: float) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(w + 2.0, 0.04, 3.0)
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.3, 0.32, 0.3)
	mi.material_override = m
	mi.position = Vector3(w * 0.5 - 1.0, y - 0.02, 0.0)
	_vp.add_child(mi)
	for k in 5:
		var t := MeshInstance3D.new()
		var tb := BoxMesh.new()
		tb.size = Vector3(w + 2.0, 0.015, 0.02)
		t.mesh = tb
		var tm := StandardMaterial3D.new()
		tm.albedo_color = Color(0.5, 0.5, 0.45) if k % 2 == 0 else Color(0.38, 0.38, 0.36)
		tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		t.material_override = tm
		t.position = Vector3(w * 0.5 - 1.0, y + float(k + 1), -1.6)
		_vp.add_child(t)

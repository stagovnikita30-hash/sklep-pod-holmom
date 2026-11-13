extends Node3D
## Проверка скелетной анимации: каждый персонаж в четырёх позах (стойка, шаг, замах, плетение).
## Godot --path . res://tests/anim_view.tscn -- --who=student,altushka,golem --out=C:/x.png


func _ready() -> void:
	var who := "student,altushka"
	var out := "C:/GD/slovoplet/build/shots/anim.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--who="):
			who = a.trim_prefix("--who=")
		elif a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.18, 0.17, 0.2)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.7, 0.7, 0.75)
	e.ambient_light_energy = 0.8
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -25, 0)
	add_child(sun)
	var strike := -1.0  # --strike=0.18: каждый в середине своего удара (по оружию) через столько секунд
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--strike="):
			strike = a.trim_prefix("--strike=").to_float()
	var names := who.split(",")
	if OS.get_cmdline_user_args().has("--angles"):
		await _angles(names, out)
		return
	if strike >= 0.0:
		await _strikes(names, strike, out, e)
		return
	var poses: Array = [1, 2]
	var total := names.size() * poses.size() * 1.25
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.0, 2.2 + total * 0.62)
	cam.fov = 40
	add_child(cam)
	var row := 0
	for nm in names:
		var def: Dictionary = Content.summons.get(nm, Content.enemies.get(nm, {}))
		for k in [1, 2]:
			var ent := EntityState.from_def("t", nm, def, "enemy", Vector2i.ZERO)
			if nm == "student":
				ent.mesh = Balance.PLAYER_MESH
				ent.mesh_h = 1.0
				ent.kind = "player"
				ent.weapon = "staff"
			var m := MiniView.new()
			add_child(m)
			m.setup(ent)
			m.position = Vector3(-total / 2.0 + (row * poses.size() + poses.find(k) + 0.5) * 1.25, 0, 0)
			m._t = 0.4 + k * 0.1
			match k:
				1:
					m._anim = "walk"
					m._t = 0.14
				2:
					m._arms_busy = true
					m._arm_r.rotation.x = -2.2
				3:
					m._arms_busy = true
					m._arm_l.rotation.x = -2.5
					m._arm_r.rotation.x = -2.5
		row += 1
	await get_tree().create_timer(0.8).timeout
	get_viewport().get_texture().get_image().save_png(out)
	get_tree().quit()


## Восемь углов вокруг каждого персонажа (через 45°): проверка «красив со всех сторон». --angles
func _angles(names: PackedStringArray, out: String) -> void:
	var cols := 8
	var clip := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cols="):
			cols = a.trim_prefix("--cols=").to_int()
		elif a.begins_with("--clip="):
			clip = a.trim_prefix("--clip=")
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0.6 + names.size() * 0.75, 6.4 * cols / 8.0 + 0.6 + names.size() * 0.9)
	cam.fov = 40
	add_child(cam)
	cam.look_at(Vector3(0, 0.5 + (names.size() - 1) * 0.0, 0), Vector3.UP)
	for r in names.size():
		var nm := names[r]
		var def: Dictionary = Content.summons.get(nm, Content.enemies.get(nm, {}))
		for k in cols:
			var ent := EntityState.from_def("a%d_%d" % [r, k], nm, def, "enemy", Vector2i.ZERO)
			if nm == "student":
				ent.mesh = Balance.PLAYER_MESH
				ent.mesh_h = 1.0
				ent.kind = "player"
				ent.weapon = "staff"
			var m := MiniView.new()
			add_child(m)
			m.setup(ent)
			m.position = Vector3((k - (cols - 1) / 2.0) * 1.05, 0, -r * 1.9)
			m.body.rotation.y = deg_to_rad(360.0 / cols * k)
			m.hp_label.text = "%d°" % int(360.0 / cols * k)
			if clip == "walk":
				m._anim = "walk"
			elif clip != "":
				m.play_clip(clip, true)
	await get_tree().create_timer(0.8).timeout
	get_viewport().get_texture().get_image().save_png(out)
	get_tree().quit()


## Каждый персонаж бьёт (ближний бой — lunge, стрелок — aim) в профиль к камере; снимок в момент удара.
func _strikes(names: PackedStringArray, t: float, out: String, _env: Environment) -> void:
	var total := names.size() * 1.3
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.0, 2.0 + total * 0.6)
	cam.fov = 40
	add_child(cam)
	var minis: Array = []
	for i in names.size():
		var nm := names[i]
		var def: Dictionary = Content.summons.get(nm, Content.enemies.get(nm, {}))
		var ent := EntityState.from_def("t%d" % i, nm, def, "enemy", Vector2i.ZERO)
		var m := MiniView.new()
		add_child(m)
		m.setup(ent)
		m.position = Vector3(-total / 2.0 + (i + 0.5) * 1.3, 0, 0)
		minis.append([m, str(def.get("behavior", "melee"))])
	await get_tree().create_timer(0.3).timeout
	for pair in minis:
		var m: MiniView = pair[0]
		var target := m.position + Vector3(2.0, 0, 0)  # бьют вправо — видно в профиль
		if pair[1] == "ranged":
			m.aim(target)
		else:
			m.lunge(target)
	await get_tree().create_timer(t).timeout
	get_viewport().get_texture().get_image().save_png(out)
	get_tree().quit()

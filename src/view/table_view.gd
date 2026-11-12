class_name TableView
extends Node3D
## Игровой стол при свечах: камера-миниатюра (tilt-shift), свет, поле, фишки, кубик.
## Сцена не меняет состояние игры — только проигрывает события правил.

signal event_shown(ev: Dictionary)

var board_view: BoardView
var dice_view: DiceView
var minis := {}  # id -> MiniView
var camera: Camera3D
var _candles: Array = []  # [OmniLight3D, base_energy, phase]
var _eyes: Array = []
var _time := 0.0
var _float_root := Node3D.new()


func build(board: BoardState) -> void:
	_environment()
	_camera()
	_lights()
	_dust()
	_table()
	_decor()
	_master_screen()
	board_view = BoardView.new()
	add_child(board_view)
	board_view.build(board)
	dice_view = DiceView.new()
	dice_view.position = Vector3(-5.35, 0, 2.2)
	add_child(dice_view)
	add_child(_float_root)
	rebuild_minis(board)


func rebuild_minis(board: BoardState) -> void:
	for m in minis.values():
		m.queue_free()
	minis.clear()
	for e in board.entities.values():
		var m := MiniView.new()
		add_child(m)
		m.setup(e)
		m.position = board_view.cell_pos(e.cell)
		minis[e.id] = m
	sync(board)
	face_all(board, true)


## Враги смотрят на ученика, ученик — на ближайшего врага.
func face_all(board: BoardState, instant: bool = false) -> void:
	var pl := board.player()
	if pl == null:
		return
	for id in minis.keys():
		var e := board.get_entity(id)
		var m: MiniView = minis[id]
		if e == null or not e.is_active():
			continue
		if e.kind == "enemy":
			m.face(board_view.cell_pos(pl.cell), instant)
		elif e.kind == "player":
			var near := board.nearest_enemy_to(pl.cell)
			if near != null:
				m.face(board_view.cell_pos(near.cell), instant)


func pos(c: Vector2i) -> Vector3:
	return board_view.cell_pos(c)


# ---------------------------------------------------------------- построение

func _environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.025, 0.02, 0.03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.36, 0.3)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.1
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 1.1
	env.ssao_enabled = true
	env.ssao_radius = 0.6
	env.ssao_intensity = 1.6
	# лёгкая объёмная дымка: лучи свечей и лампы видны в воздухе
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.012
	env.volumetric_fog_albedo = Color(0.9, 0.75, 0.6)
	env.volumetric_fog_emission = Color(0.05, 0.03, 0.02)
	env.volumetric_fog_length = 30.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.06
	we.environment = env
	add_child(we)


func _camera() -> void:
	camera = Camera3D.new()
	camera.fov = 35.6
	camera.position = Vector3(0, 10.9, 11.3)
	add_child(camera)
	camera.look_at(Vector3(0, 0, 1.2), Vector3.UP)
	var attr := CameraAttributesPractical.new()
	# эффект миниатюры: резкость только на поле, ближний и дальний края размыты
	attr.dof_blur_far_enabled = true
	attr.dof_blur_far_distance = 19.0
	attr.dof_blur_far_transition = 4.0
	attr.dof_blur_near_enabled = true
	attr.dof_blur_near_distance = 11.6
	attr.dof_blur_near_transition = 2.5
	attr.dof_blur_amount = 0.09
	camera.attributes = attr
	camera.current = true


func _lights() -> void:
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.55, 0.62, 0.85)
	moon.light_energy = 0.22
	moon.rotation_degrees = Vector3(-55, -30, 0)
	moon.shadow_enabled = true
	add_child(moon)
	var key := SpotLight3D.new()
	key.light_color = Color(1.0, 0.82, 0.6)
	key.light_energy = 2.4
	key.spot_range = 14.0
	key.spot_angle = 34.0
	key.spot_attenuation = 0.6
	key.shadow_enabled = true
	key.position = Vector3(0.5, 8.0, 1.5)
	add_child(key)
	key.look_at(Vector3(0, 0, 0), Vector3.FORWARD)
	for p in [Vector3(-5.6, 0, -3.3), Vector3(5.7, 0, -3.1), Vector3(-6.1, 0, 3.2), Vector3(6.5, 0, -0.4)]:
		_candle(p)


func _candle(p: Vector3) -> void:
	var h := randf_range(0.5, 0.9)
	var wax := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.09
	cm.bottom_radius = 0.1
	cm.height = h
	wax.mesh = cm
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.93, 0.88, 0.76)
	wm.roughness = 0.6
	wm.subsurf_scatter_enabled = true
	wm.subsurf_scatter_strength = 0.4
	wax.material_override = wm
	wax.position = p + Vector3(0, h / 2.0, 0)
	add_child(wax)
	var flame := MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.045
	fm.height = 0.14
	flame.mesh = fm
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.albedo_color = Color(1.0, 0.75, 0.35)
	fmat.emission_enabled = true
	fmat.emission = Color(1.0, 0.6, 0.2)
	fmat.emission_energy_multiplier = 6.0
	flame.material_override = fmat
	flame.position = p + Vector3(0, h + 0.08, 0)
	add_child(flame)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.62, 0.3)
	light.light_energy = 2.0
	light.omni_range = 7.5
	light.omni_attenuation = 1.4
	light.shadow_enabled = _candles.size() < 2
	light.position = p + Vector3(0, h + 0.25, 0)
	add_child(light)
	_candles.append([light, 2.0, randf() * 10.0, flame])
	_embers(p + Vector3(0, h + 0.1, 0))


## Искры над свечой
func _embers(at: Vector3) -> void:
	var e := CPUParticles3D.new()
	e.amount = 6
	e.lifetime = 2.2
	e.position = at
	e.direction = Vector3.UP
	e.spread = 25.0
	e.initial_velocity_min = 0.25
	e.initial_velocity_max = 0.6
	e.gravity = Vector3(0, 0.05, 0)
	e.scale_amount_min = 0.5
	e.scale_amount_max = 1.0
	var sm := SphereMesh.new()
	sm.radius = 0.012
	sm.height = 0.024
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.7, 0.3)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.55, 0.15)
	m.emission_energy_multiplier = 5.0
	sm.material = m
	e.mesh = sm
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	e.color_ramp = g
	add_child(e)


## Пылинки в луче лампы над полем
func _dust() -> void:
	var d := CPUParticles3D.new()
	d.amount = 36
	d.lifetime = 9.0
	d.preprocess = 9.0
	d.position = Vector3(0, 3.0, 0.5)
	d.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	d.emission_box_extents = Vector3(6.0, 2.6, 4.0)
	d.direction = Vector3(0.3, 0.2, 0)
	d.spread = 180.0
	d.initial_velocity_min = 0.02
	d.initial_velocity_max = 0.1
	d.gravity = Vector3.ZERO
	var sm := SphereMesh.new()
	sm.radius = 0.01
	sm.height = 0.02
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.9, 0.7, 0.3)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.material = m
	d.mesh = sm
	add_child(d)


func _table() -> void:
	var t := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(19, 0.4, 12.5)
	t.mesh = bm
	var mat := StandardMaterial3D.new()
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_PERLIN
	noise.frequency = 0.03
	noise.fractal_octaves = 3
	var tex := NoiseTexture2D.new()
	tex.width = 512
	tex.height = 512
	tex.seamless = true
	tex.noise = noise
	var grad := Gradient.new()
	grad.set_color(0, Color(0.16, 0.09, 0.05))
	grad.set_color(1, Color(0.38, 0.23, 0.12))
	tex.color_ramp = grad
	mat.albedo_texture = tex
	mat.uv1_scale = Vector3(6, 0.6, 1)
	mat.roughness = 0.75
	t.material_override = mat
	t.position = Vector3(0, -0.2, 0)
	add_child(t)


func _decor() -> void:
	# стопка книг
	var colors := [Color(0.35, 0.1, 0.08), Color(0.12, 0.2, 0.32), Color(0.2, 0.28, 0.12), Color(0.4, 0.3, 0.12)]
	var y := 0.0
	for i in 4:
		var b := MeshInstance3D.new()
		var m := BoxMesh.new()
		var th := randf_range(0.14, 0.22)
		m.size = Vector3(randf_range(1.0, 1.3), th, randf_range(0.75, 0.95))
		b.mesh = m
		var mat := StandardMaterial3D.new()
		mat.albedo_color = colors[i]
		mat.roughness = 0.7
		b.material_override = mat
		b.position = Vector3(-6.3, y + th / 2.0, -1.0)
		b.rotation.y = randf_range(-0.35, 0.35)
		y += th
		add_child(b)
	# свиток с подсказкой
	var scroll := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.08
	sm.bottom_radius = 0.08
	sm.height = 1.2
	scroll.mesh = sm
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.85, 0.78, 0.6)
	scroll.material_override = smat
	scroll.rotation_degrees = Vector3(0, 20, 90)
	scroll.position = Vector3(5.6, 0.08, 3.0)
	add_child(scroll)


func _master_screen() -> void:
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.32, 0.05, 0.05)
	red.roughness = 0.6
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.75, 0.58, 0.25)
	gold.metallic = 0.8
	gold.roughness = 0.3
	for i in [-1, 0, 1]:
		var panel := Node3D.new()
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(2.7, 1.0, 0.08)
		mi.mesh = bm
		mi.material_override = red
		mi.position = Vector3(0, 0.5, 0)
		panel.add_child(mi)
		var trim := MeshInstance3D.new()
		var tm := BoxMesh.new()
		tm.size = Vector3(2.7, 0.08, 0.1)
		trim.mesh = tm
		trim.material_override = gold
		trim.position = Vector3(0, 1.0, 0)
		panel.add_child(trim)
		panel.position = Vector3(i * 2.6, 0, -4.75 + absi(i) * 0.45)
		panel.rotation.y = -i * 0.35
		add_child(panel)
	var eye_mat := StandardMaterial3D.new()
	eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eye_mat.albedo_color = Color(1.0, 0.9, 0.45)
	eye_mat.emission_enabled = true
	eye_mat.emission = Color(1.0, 0.85, 0.3)
	eye_mat.emission_energy_multiplier = 8.0
	for x in [-0.33, 0.33]:
		var eye := MeshInstance3D.new()
		var em := SphereMesh.new()
		em.radius = 0.1
		em.height = 0.12
		eye.mesh = em
		eye.material_override = eye_mat
		eye.position = Vector3(x, 1.22, -5.05)
		add_child(eye)
		_eyes.append(eye)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.85, 0.4)
	glow.light_energy = 0.6
	glow.omni_range = 2.5
	glow.position = Vector3(0, 1.3, -4.8)
	add_child(glow)


func _process(delta: float) -> void:
	_time += delta
	for c in _candles:
		var l: OmniLight3D = c[0]
		var ph: float = c[2]
		var f := 0.82 + 0.1 * sin(_time * 7.3 + ph) + 0.08 * sin(_time * 17.1 + ph * 2.0)
		l.light_energy = float(c[1]) * f
		(c[3] as Node3D).scale = Vector3(1, 0.85 + 0.25 * f, 1)
	# Мастер моргает раз в несколько секунд
	var blink := fmod(_time, 5.3) < 0.12
	for e in _eyes:
		(e as Node3D).scale = Vector3(1, 0.08 if blink else 1.0, 1)


## Глаза Мастера вспыхивают, когда он говорит или ждёт ИИ.
func master_glow(on: bool) -> void:
	for e in _eyes:
		var m: StandardMaterial3D = (e as MeshInstance3D).material_override
		m.emission_energy_multiplier = 16.0 if on else 8.0


# ---------------------------------------------------------------- события

func sync(board: BoardState) -> void:
	board_view.sync(board)
	for id in minis.keys():
		var e := board.get_entity(id)
		var m: MiniView = minis[id]
		if e == null or not e.is_active():
			if m.visible and m.scale.x > 0.5:
				m.visible = false
			continue
		m.visible = true
		m.scale = Vector3.ONE
		m.position = board_view.cell_pos(e.cell)
		m.update_from(e)


func show_intents(intents: Dictionary) -> void:
	for id in minis.keys():
		var m: MiniView = minis[id]
		if m.kind == "enemy":
			m.set_intent(str(intents.get(id, {}).get("text", "")))


func clear_intents() -> void:
	for m in minis.values():
		if m.kind == "enemy":
			m.set_intent("")


func play_events(events: Array, board: BoardState) -> void:
	for ev in events:
		await _play(ev, board)
		event_shown.emit(ev)
	sync(board)


func _play(ev: Dictionary, board: BoardState) -> void:
	var m: MiniView = minis.get(str(ev.get("target", "")))
	match str(ev.get("type", "")):
		"damage":
			if m != null:
				var amt := int(ev.get("amount", 0))
				var school := str(ev.get("school", "physical"))
				var col := Color(Balance.SCHOOL_COLORS.get(school, "#ff5555"))
				var txt := "-%d" % amt
				if int(ev.get("absorbed", 0)) > 0:
					txt += " (щит %d)" % int(ev["absorbed"])
				float_text(m.position + Vector3(0, m.top, 0), txt, col.lerp(Color(1, 0.3, 0.3), 0.35))
				var e := board.get_entity(m.entity_id)
				if e != null and m.kind != "prop":
					m.hp_label.text = "%s  ♥%d" % [e.name, int(ev.get("hp", e.hp))]
				Audio.play("hit", -3.0)
				burst(m.position + Vector3(0, m.top * 0.6, 0), col.lerp(Color(1, 0.35, 0.3), 0.4), 12)
				if m.kind == "player":
					shake(0.1)
				await m.shake()
		"death", "remove":
			if m != null:
				Audio.play("death")
				await m.die()
		"heal":
			if m != null:
				float_text(m.position + Vector3(0, m.top, 0), "+%d" % int(ev["amount"]), Color(0.5, 1, 0.5))
				Audio.play("heal")
				await _wait(0.35)
		"ward":
			if m != null:
				float_text(m.position + Vector3(0, m.top, 0), "щит +%d" % int(ev["amount"]), Color(0.6, 0.8, 1))
				Audio.play("ward")
				await _wait(0.35)
		"status_add":
			if m != null:
				float_text(m.position + Vector3(0, m.top - 0.2, 0), Balance.status_name(str(ev["status"])), Color(0.75, 0.9, 1))
				Audio.play("status", -4.0)
				var e := board.get_entity(m.entity_id)
				if e != null:
					m.update_from(e)
				await _wait(0.25)
		"status_remove":
			var e := board.get_entity(str(ev.get("target", "")))
			if m != null and e != null:
				m.update_from(e)
		"move":
			if m != null:
				var pts: Array = []
				var path: Array = ev.get("path", [])
				for i in range(1, path.size()):
					pts.append(pos(path[i]))
				match str(ev.get("kind", "walk")):
					"push":
						Audio.play("push")
						await m.slide_path(pts)
					"teleport":
						Audio.play("teleport")
						await m.blink_to(pts[pts.size() - 1])
					_:
						await m.walk_path(pts)
		"surface_add", "surface_remove":
			board_view.sync(board)
			if ev["type"] == "surface_add":
				Audio.play("surface_" + str(ev.get("surface", "")))
			await _wait(0.06)
		"reaction":
			var c: Vector2i = ev.get("cell", Vector2i(3, 2))
			float_text(pos(c) + Vector3(0, 1.6, 0), str(ev.get("text", "")), Color(1, 0.85, 0.4), 1.6)
			Audio.play("reaction")
			await _wait(0.5)
		"prop_use":
			if m != null:
				float_text(m.position + Vector3(0, m.top, 0), str(ev.get("text", "")), Color(1, 0.8, 0.5), 1.6)
				Audio.play("prop")
				await m.shake()
		"attack":
			var src: MiniView = minis.get(str(ev.get("source", "")))
			if src != null and m != null:
				Audio.play("attack")
				await src.lunge(m.position)
		"shoot":
			var src2: MiniView = minis.get(str(ev.get("source", "")))
			if src2 != null and m != null:
				Audio.play("shoot")
				await src2.aim(m.position)
				await _projectile(src2.position + Vector3(0, 0.7, 0), m.position + Vector3(0, 0.6, 0))
		"immune":
			if m != null:
				float_text(m.position + Vector3(0, m.top, 0), "не действует: " + Balance.status_name(str(ev.get("status", ""))), Color(0.8, 0.8, 0.8))
				await _wait(0.3)
		"miss":
			if m != null:
				float_text(m.position + Vector3(0, m.top, 0), "мимо", Color(0.8, 0.8, 0.8))
				await _wait(0.3)
		"skip":
			if m != null:
				float_text(m.position + Vector3(0, m.top, 0), "пропуск: " + Balance.status_name(str(ev.get("status", ""))), Color(0.7, 0.85, 1))
				await _wait(0.35)
		"flee":
			if m != null:
				var dir := Vector3(signf(m.position.x), 0, signf(m.position.z))
				if dir == Vector3.ZERO:
					dir = Vector3(1, 0, 0)
				Audio.play("flee")
				await m.run_off(dir.normalized())
		"pay":
			var pm: MiniView = minis.get(board.player_id)
			if pm != null:
				var t := "−%d маны" % int(ev.get("mana", 0))
				if int(ev.get("hp", 0)) > 0:
					t += "  −%d кровью" % int(ev["hp"])
				float_text(pm.position + Vector3(0, pm.top + 0.3, 0), t, Color(0.55, 0.7, 1.0))
				await _wait(0.2)
		"mana":
			var pm2: MiniView = minis.get(board.player_id)
			if pm2 != null:
				float_text(pm2.position + Vector3(0, pm2.top + 0.3, 0), "+%d маны" % int(ev.get("amount", 0)), Color(0.55, 0.7, 1.0))
				await _wait(0.2)
		"roll":
			pass


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func float_text(at: Vector3, text: String, col: Color, life: float = 1.1) -> void:
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.render_priority = 10
	l.font_size = 40
	l.pixel_size = 0.006
	l.outline_size = 14
	l.outline_modulate = Color(0, 0, 0, 0.9)
	l.modulate = col
	l.position = at + Vector3(0, 0.3, 0)
	_float_root.add_child(l)
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", at.y + 1.0, life)
	tw.tween_property(l, "modulate:a", 0.0, life).set_delay(life * 0.5)
	tw.chain().tween_callback(l.queue_free)


func _projectile(from: Vector3, to: Vector3) -> void:
	var p := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.06
	sm.height = 0.12
	p.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.9, 0.9, 0.8)
	p.material_override = mat
	p.position = from
	add_child(p)
	var tw := create_tween()
	tw.tween_property(p, "position", to, 0.3)
	await tw.finished
	p.queue_free()


## Заклинание в сцене: фигурка плетёт, сгусток стихии летит к цели, вспышка и искры.
func cast_fx(caster_id: String, at: Vector3, school: String) -> void:
	var col := Color(Balance.SCHOOL_COLORS.get(school, "#ffffff"))
	var caster: MiniView = minis.get(caster_id)
	var from := at + Vector3(0, 2.2, 0)
	if caster != null and caster.visible:
		caster.cast(at)
		from = caster.position + Vector3(0, caster.top * 0.9, 0)
		await _wait(0.24)
	Audio.play("magic_" + school)
	var target := at + Vector3(0, 0.45, 0)
	if from.distance_to(target) > 0.6:
		var orb := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.11
		sm.height = 0.22
		orb.mesh = sm
		var om := StandardMaterial3D.new()
		om.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		om.albedo_color = col
		om.emission_enabled = true
		om.emission = col
		om.emission_energy_multiplier = 5.0
		orb.material_override = om
		var ol := OmniLight3D.new()
		ol.light_color = col
		ol.light_energy = 2.5
		ol.omni_range = 2.5
		orb.add_child(ol)
		orb.position = from
		add_child(orb)
		var dur := clampf(from.distance_to(target) / 14.0, 0.16, 0.4)
		var tw := create_tween()
		tw.tween_property(orb, "position", target, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		await tw.finished
		orb.queue_free()
	burst(target, col, 30)
	shake(0.07)
	var light := OmniLight3D.new()
	light.light_color = col
	light.light_energy = 6.0
	light.omni_range = 3.5
	light.position = at + Vector3(0, 1.0, 0)
	add_child(light)
	var fade := create_tween()
	fade.tween_property(light, "light_energy", 0.0, 0.6)
	fade.tween_callback(light.queue_free)


## Разлёт искр цвета стихии.
func burst(at: Vector3, col: Color, amount: int = 24) -> void:
	var bp := CPUParticles3D.new()
	bp.one_shot = true
	bp.amount = amount
	bp.lifetime = 0.7
	bp.explosiveness = 1.0
	bp.direction = Vector3.UP
	bp.spread = 180.0
	bp.gravity = Vector3(0, -4.0, 0)
	bp.initial_velocity_min = 1.2
	bp.initial_velocity_max = 3.2
	bp.scale_amount_min = 0.4
	bp.scale_amount_max = 1.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	bp.scale_amount_curve = curve
	var sm := SphereMesh.new()
	sm.radius = 0.05
	sm.height = 0.1
	sm.radial_segments = 8
	sm.rings = 4
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.albedo_color = col
	mm.emission_enabled = true
	mm.emission = col
	mm.emission_energy_multiplier = 4.0
	sm.material = mm
	bp.mesh = sm
	bp.position = at
	add_child(bp)
	bp.emitting = true
	get_tree().create_timer(1.2).timeout.connect(bp.queue_free)


## Тряска камеры.
func shake(strength: float = 0.08) -> void:
	var tw := create_tween()
	for i in 5:
		tw.tween_property(camera, "h_offset", randf_range(-strength, strength), 0.03)
		tw.parallel().tween_property(camera, "v_offset", randf_range(-strength, strength), 0.03)
	tw.tween_property(camera, "h_offset", 0.0, 0.05)
	tw.parallel().tween_property(camera, "v_offset", 0.0, 0.05)


## Точка стола под курсором мыши (плоскость верхней грани поля) или null.
func mouse_cell(mouse: Vector2) -> Vector2i:
	var from := camera.project_ray_origin(mouse)
	var dir := camera.project_ray_normal(mouse)
	if absf(dir.y) < 0.001:
		return RulesUtil.INVALID
	var t := (BoardView.TILE_H + 0.04 - from.y) / dir.y
	if t <= 0.0:
		return RulesUtil.INVALID
	return board_view.cell_at(board_view.to_local(from + dir * t))

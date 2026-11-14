class_name SpellFx
extends RefCounted
## Снаряды стихий и «трясина»: только картинка, правила не трогает.
## Земля — каменная пушка: остроконечный стержень раскручивается у руки и бьёт навылет, за ним — кольца
## ударной волны. Огонь — пламенное копьё, холод — ледяной шип, вода и ветер — сгусток в вихре колец,
## молния — ломаный разряд, остальное — светящийся шарик.


static func missile(tv: TableView, from: Vector3, to: Vector3, school: String, col: Color, vis: Dictionary = {}) -> void:
	if vis.has("shape"):
		await custom(tv, from, to, vis, col)
		return
	match school:
		"earth":
			await _stone_cannon(tv, from, to)
		"fire":
			await _lance(tv, from, to, Color(1.0, 0.86, 0.35), Color(1.0, 0.25, 0.05), 16.0, true)
		"frost":
			await _lance(tv, from, to, Color(0.85, 0.97, 1.0), Color(0.45, 0.8, 1.0), 18.0, false)
		"lightning":
			await _bolt(tv, from, to, col)
		"wind", "water":
			await _ring_shot(tv, from, to, col, school == "water")
		_:
			await _orb(tv, from, to, col)


# ---------------------------------------------------------------- общие кусочки

static func _mat(col: Color, emit: float = 0.0, alpha: float = 1.0, unshaded: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col, alpha)
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emit
	return m


static func _cone(r: float, h: float, mat: Material, segs: int = 10) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = segs
	cm.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = mat
	return mi


## Снаряд смотрит вдоль полёта: root (looking_at) → tilt (ось Y цилиндров вдоль полёта) → spin (вращение).
static func _rig(tv: TableView, from: Vector3, dir: Vector3) -> Array:
	var root := Node3D.new()
	tv.add_child(root)
	root.position = from
	var up := Vector3.UP if absf(dir.y) < 0.97 else Vector3.FORWARD
	root.basis = Basis.looking_at(dir, up)
	var tilt := Node3D.new()
	tilt.rotation.x = -PI / 2.0
	root.add_child(tilt)
	var spin := Node3D.new()
	tilt.add_child(spin)
	return [root, tilt, spin]


## Кольцо ударной волны поперёк полёта: расходится и тает.
static func _ring(tv: TableView, at: Vector3, axis_basis: Basis, col: Color, r: float, grow: float, life: float, alpha: float = 0.75) -> void:
	var tm := TorusMesh.new()
	tm.inner_radius = r * 0.82
	tm.outer_radius = r
	tm.rings = 24
	tm.ring_segments = 6
	var mi := MeshInstance3D.new()
	mi.mesh = tm
	var m := _mat(col, 2.0, alpha, true)
	mi.material_override = m
	mi.position = at
	mi.basis = axis_basis
	tv.add_child(mi)
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(grow, 1.0, grow), life).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.0, life)
	tw.chain().tween_callback(mi.queue_free)


## Белый след-полоса от точки выстрела до снаряда: держится миг и тает.
static func _streak(tv: TableView, a: Vector3, b: Vector3, col: Color, width: float, life: float) -> void:
	var d := b - a
	if d.length() < 0.05:
		return
	var bm := BoxMesh.new()
	bm.size = Vector3(width, width, d.length())
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	var m := _mat(col, 2.5, 0.55, true)
	mi.material_override = m
	var up := Vector3.UP if absf(d.normalized().y) < 0.97 else Vector3.FORWARD
	mi.transform = Transform3D(Basis.looking_at(d.normalized(), up), (a + b) / 2.0)
	tv.add_child(mi)
	var tw := mi.create_tween()
	tw.tween_property(m, "albedo_color:a", 0.0, life)
	tw.tween_callback(mi.queue_free)


## Осколки и комья: короткий разлёт кубиков с силой тяжести.
static func _debris(tv: TableView, at: Vector3, dir: Vector3, col: Color, amount: int, size: float, speed: float) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = amount
	p.lifetime = 0.9
	p.explosiveness = 0.95
	p.direction = (dir + Vector3.UP * 0.8).normalized()
	p.spread = 70.0
	p.gravity = Vector3(0, -9.0, 0)
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.angular_velocity_min = -400.0
	p.angular_velocity_max = 400.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	var bm := BoxMesh.new()
	bm.size = Vector3(size, size * 0.8, size * 0.9)
	bm.material = _mat(col)
	p.mesh = bm
	p.position = at
	tv.add_child(p)
	p.emitting = true
	tv.get_tree().create_timer(1.4).timeout.connect(p.queue_free)


## Шлейф частиц за снарядом (в мировых координатах — остаётся позади).
static func _trail(col: Color, amount: int, size: float, life: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 180.0
	p.gravity = Vector3(0, 0.6, 0)
	p.initial_velocity_min = 0.05
	p.initial_velocity_max = 0.4
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	var sm := SphereMesh.new()
	sm.radius = size
	sm.height = size * 2.0
	sm.radial_segments = 6
	sm.rings = 3
	sm.material = _mat(col, 3.0, 0.85, true)
	p.mesh = sm
	p.emitting = true
	return p


static func _flash(tv: TableView, at: Vector3, col: Color, energy: float, rng: float = 3.4) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.position = at
	tv.add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, 0.45)
	tw.tween_callback(l.queue_free)


# ---------------------------------------------------------------- земля: каменная пушка

static func _stone_cannon(tv: TableView, from: Vector3, to: Vector3) -> void:
	var dir := (to - from).normalized()
	var rig := _rig(tv, from, dir)
	var root: Node3D = rig[0]
	var tilt: Node3D = rig[1]
	var spin: Node3D = rig[2]
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.66, 0.62, 0.56)
	stone.roughness = 0.85
	stone.metallic = 0.15
	stone.emission_enabled = true
	stone.emission = Color(1.0, 0.75, 0.45)
	stone.emission_energy_multiplier = 0.45
	var tip := _cone(0.07, 0.36, stone, 8)
	tip.position.y = 0.18
	spin.add_child(tip)
	var bm := CylinderMesh.new()
	bm.top_radius = 0.07
	bm.bottom_radius = 0.058
	bm.height = 0.26
	bm.radial_segments = 8
	var body := MeshInstance3D.new()
	body.mesh = bm
	body.material_override = stone
	body.position.y = -0.13
	spin.add_child(body)
	# нарезы: тёмные кольца на корпусе — видно, что стержень крутится
	var groove := _mat(Color(0.16, 0.13, 0.1))
	for k in 3:
		var g := MeshInstance3D.new()
		var gm := TorusMesh.new()
		gm.inner_radius = 0.058
		gm.outer_radius = 0.074
		gm.rings = 10
		gm.ring_segments = 4
		g.mesh = gm
		g.material_override = groove
		g.position.y = -0.04 - k * 0.075
		g.rotation.z = 0.25
		spin.add_child(g)
	# воздушный конус вокруг острия
	var shock := _cone(0.2, 0.46, _mat(Color(1, 1, 1), 1.5, 0.07, true), 16)
	shock.position.y = 0.06
	tilt.add_child(shock)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.85, 0.6)
	glow.light_energy = 1.4
	glow.omni_range = 1.8
	root.add_child(glow)
	var ring_basis := root.basis * tilt.basis
	# раскрутка у руки: камень собирается из пыли и набирает обороты
	Audio.play("magic_earth", -2.0, 0.85)
	root.scale = Vector3(0.05, 0.05, 0.05)
	shock.visible = false
	var t := 0.0
	var dust := _trail(Color(0.65, 0.55, 0.42), 24, 0.03, 0.4)
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	dust.emission_sphere_radius = 0.35
	root.add_child(dust)
	while t < 0.32:
		var dt := tv.get_process_delta_time()
		t += dt
		root.scale = Vector3.ONE * clampf(t / 0.26, 0.05, 1.0) * 1.7
		spin.rotation.y += dt * (8.0 + t * 90.0)
		await tv.get_tree().process_frame
	dust.emitting = false
	# выстрел: сверхзвук, кольца ударной волны каждые несколько сантиметров
	shock.visible = true
	_ring(tv, from, ring_basis, Color(1, 1, 1), 0.16, 4.0, 0.35, 0.9)
	_flash(tv, from, Color(1.0, 0.9, 0.7), 3.0, 2.5)
	tv.shake(0.05)
	var dist := from.distance_to(to)
	var dur := clampf(dist / 24.0, 0.08, 0.28)
	t = 0.0
	var last_ring := from
	while t < dur:
		var dt := tv.get_process_delta_time()
		t = minf(dur, t + dt)
		root.position = from.lerp(to, t / dur)
		spin.rotation.y += dt * 60.0
		if root.position.distance_to(last_ring) > 0.3:
			_ring(tv, root.position - dir * 0.25, ring_basis, Color(0.95, 0.97, 1.0), 0.16, 3.0, 0.5, 0.75)
			last_ring = root.position
		await tv.get_tree().process_frame
	_streak(tv, from, to, Color(1, 1, 1), 0.03, 0.3)
	root.queue_free()
	# удар: каменная крошка навылет, пыль, вспышка
	Audio.play("crash", -3.0, 1.15)
	_debris(tv, to, dir, Color(0.45, 0.38, 0.3), 26, 0.06, 4.0)
	_debris(tv, to, -dir, Color(0.55, 0.48, 0.38), 12, 0.04, 2.5)
	_ring(tv, to, ring_basis, Color(0.85, 0.78, 0.66), 0.2, 3.5, 0.4, 0.7)
	_flash(tv, to, Color(1.0, 0.82, 0.55), 5.0)
	tv.shake(0.14)


# ---------------------------------------------------------------- огонь и лёд: копьё

## core — цвет сердцевины, shell — оболочки; fire — пламя (шлейф огня), иначе лёд (шестигранный шип, иней).
static func _lance(tv: TableView, from: Vector3, to: Vector3, core: Color, shell: Color, speed: float, fire: bool) -> void:
	var dir := (to - from).normalized()
	var rig := _rig(tv, from, dir)
	var root: Node3D = rig[0]
	var spin: Node3D = rig[2]
	if fire:
		var inner := _cone(0.07, 0.5, _mat(core, 6.0, 1.0, true), 10)
		inner.position.y = 0.05
		spin.add_child(inner)
		var outer := _cone(0.14, 0.62, _mat(shell, 4.0, 0.55, true), 12)
		outer.position.y = -0.02
		spin.add_child(outer)
		var tail := _trail(Color(1.0, 0.45, 0.1), 46, 0.07, 0.35)
		root.add_child(tail)
	else:
		var crystal := _mat(core, 1.4, 0.88)
		crystal.roughness = 0.05
		crystal.metallic_specular = 1.0
		var shard := _cone(0.07, 0.48, crystal, 6)
		shard.position.y = 0.12
		spin.add_child(shard)
		var back := _cone(0.07, 0.16, crystal, 6)
		back.rotation.x = PI
		back.position.y = -0.2
		spin.add_child(back)
		var frost := _trail(Color(0.85, 0.95, 1.0), 30, 0.035, 0.45)
		root.add_child(frost)
	var gl := OmniLight3D.new()
	gl.light_color = shell
	gl.light_energy = 2.5
	gl.omni_range = 2.4
	root.add_child(gl)
	root.scale = Vector3(0.2, 0.2, 0.2)
	var t := 0.0
	while t < 0.14:
		var dt := tv.get_process_delta_time()
		t += dt
		root.scale = Vector3.ONE * clampf(t / 0.14, 0.2, 1.0) * 1.5
		spin.rotation.y += dt * 14.0
		await tv.get_tree().process_frame
	var dur := clampf(from.distance_to(to) / speed, 0.12, 0.4)
	t = 0.0
	while t < dur:
		var dt := tv.get_process_delta_time()
		t = minf(dur, t + dt)
		root.position = from.lerp(to, t / dur)
		spin.rotation.y += dt * 18.0
		await tv.get_tree().process_frame
	# частицы шлейфа досыпаются уже без снаряда
	for c in root.get_children():
		if c is CPUParticles3D:
			(c as CPUParticles3D).emitting = false
	for c in spin.get_children():
		c.queue_free()
	gl.queue_free()
	tv.get_tree().create_timer(0.6).timeout.connect(root.queue_free)
	if fire:
		Audio.play("magic_fire", -4.0, 0.8)
		var ball := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.25
		sm.height = 0.5
		ball.mesh = sm
		var bm := _mat(Color(1.0, 0.55, 0.15), 5.0, 0.8, true)
		ball.material_override = bm
		ball.position = to
		tv.add_child(ball)
		var tw := ball.create_tween().set_parallel(true)
		tw.tween_property(ball, "scale", Vector3.ONE * 2.6, 0.35).set_ease(Tween.EASE_OUT)
		tw.tween_property(bm, "albedo_color:a", 0.0, 0.35)
		tw.chain().tween_callback(ball.queue_free)
		_flash(tv, to, Color(1.0, 0.5, 0.15), 7.0)
	else:
		Audio.play("break_glass", -6.0, 1.3)
		_debris(tv, to, dir, Color(0.8, 0.94, 1.0), 20, 0.045, 3.2)
		_flash(tv, to, Color(0.6, 0.85, 1.0), 4.0)


# ---------------------------------------------------------------- вода и ветер: сгусток в вихре колец

static func _ring_shot(tv: TableView, from: Vector3, to: Vector3, col: Color, water: bool) -> void:
	var dir := (to - from).normalized()
	var rig := _rig(tv, from, dir)
	var root: Node3D = rig[0]
	var tilt: Node3D = rig[1]
	var ring_basis := root.basis * tilt.basis
	if water:
		var sm := SphereMesh.new()
		sm.radius = 0.12
		sm.height = 0.24
		var core := MeshInstance3D.new()
		core.mesh = sm
		var wm := _mat(Color(0.35, 0.65, 1.0), 1.5, 0.85)
		wm.roughness = 0.03
		core.material_override = wm
		core.scale = Vector3(1.0, 1.9, 1.0)
		tilt.add_child(core)
		root.add_child(_trail(Color(0.6, 0.85, 1.0), 30, 0.035, 0.4))
	var dur := clampf(from.distance_to(to) / 15.0, 0.14, 0.42)
	var t := 0.0
	var last := from
	var k := 0
	while t < dur:
		var dt := tv.get_process_delta_time()
		t = minf(dur, t + dt)
		root.position = from.lerp(to, t / dur)
		if root.position.distance_to(last) > 0.24:
			# кольца вихрем: чуть смещены по кругу, как спираль
			var off := (ring_basis.x * cos(k * 1.3) + ring_basis.z * sin(k * 1.3)) * 0.05
			_ring(tv, root.position + off, ring_basis, col.lerp(Color.WHITE, 0.5), 0.14, 2.4, 0.4, 0.65)
			last = root.position
			k += 1
		await tv.get_tree().process_frame
	for c in root.get_children():
		if c is CPUParticles3D:
			(c as CPUParticles3D).emitting = false
	for c in tilt.get_children():
		c.queue_free()
	tv.get_tree().create_timer(0.6).timeout.connect(root.queue_free)
	_ring(tv, to, ring_basis, col.lerp(Color.WHITE, 0.4), 0.2, 3.5, 0.4, 0.8)
	if water:
		_debris(tv, to, dir, Color(0.4, 0.65, 1.0), 18, 0.04, 2.5)


# ---------------------------------------------------------------- молния и шарик

static func _bolt(tv: TableView, from: Vector3, to: Vector3, col: Color) -> void:
	var pts: Array = [from]
	for i in 4:
		var f := float(i + 1) / 5.0
		pts.append(from.lerp(to, f) + Vector3(randf_range(-0.22, 0.22), randf_range(-0.15, 0.15), randf_range(-0.22, 0.22)))
	pts.append(to)
	for i in range(pts.size() - 1):
		_streak(tv, pts[i], pts[i + 1], Color(1.0, 1.0, 0.85).lerp(col, 0.3), 0.06, 0.3)
	_flash(tv, (from + to) / 2.0, col, 6.0, 4.0)
	await tv.get_tree().create_timer(0.1).timeout


static func _orb(tv: TableView, from: Vector3, to: Vector3, col: Color) -> void:
	var orb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.11
	sm.height = 0.22
	orb.mesh = sm
	orb.material_override = _mat(col, 5.0, 1.0, true)
	var ol := OmniLight3D.new()
	ol.light_color = col
	ol.light_energy = 2.5
	ol.omni_range = 2.5
	orb.add_child(ol)
	orb.position = from
	tv.add_child(orb)
	var dur := clampf(from.distance_to(to) / 14.0, 0.16, 0.4)
	var tw := orb.create_tween()
	tw.tween_property(orb, "position", to, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tw.finished
	orb.queue_free()


# ---------------------------------------------------------------- трясина

## Пол под целью расползается болотом: волны грязи кругами от центра, комья летят вверх, стол вздрагивает.
static func quagmire(tv: TableView, center: Vector3, radius: int) -> void:
	Audio.play("magic_earth", -1.0, 0.7)
	var reach := (float(radius) + 0.6) * BoardView.TILE
	var flat := Basis(Vector3.RIGHT, 0.0)
	for i in 3:
		_ring(tv, center + Vector3(0, 0.03, 0), flat, Color(0.24, 0.2, 0.1), 0.12, reach / 0.12, 0.7, 0.85)
		var p := CPUParticles3D.new()
		p.one_shot = true
		p.amount = 34
		p.lifetime = 0.9
		p.explosiveness = 0.85
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(reach * 0.8, 0.02, reach * 0.8)
		p.direction = Vector3.UP
		p.spread = 25.0
		p.gravity = Vector3(0, -9.0, 0)
		p.initial_velocity_min = 1.2
		p.initial_velocity_max = 2.8
		var curve := Curve.new()
		curve.add_point(Vector2(0, 1))
		curve.add_point(Vector2(1, 0.3))
		p.scale_amount_curve = curve
		var sm := SphereMesh.new()
		sm.radius = 0.045
		sm.height = 0.07
		sm.radial_segments = 6
		sm.rings = 3
		var mm := _mat(Color(0.2, 0.17, 0.08))
		mm.roughness = 0.1
		sm.material = mm
		p.mesh = sm
		p.position = center + Vector3(0, 0.05, 0)
		tv.add_child(p)
		p.emitting = true
		tv.get_tree().create_timer(1.5).timeout.connect(p.queue_free)
		tv.shake(0.07)
		await tv.get_tree().create_timer(0.14).timeout
	await tv.get_tree().create_timer(0.2).timeout


# ---------------------------------------------------------------- магические круги

static var _circle_cache := {}


## Узор круга: кольца (их число — сила заклинания), между кольцами — руны-засечки, внутри — звезда (гексаграмма
## у сильных, пентаграмма у слабых). Белый по прозрачному: цвет даёт материал.
static func _circle_tex(rings: int) -> Texture2D:
	if _circle_cache.has(rings):
		return _circle_cache[rings]
	# узоры нарисованы заранее (tools/gen_fx_textures.py): рисовать их здесь по пикселю — заметная заминка
	var baked := "res://art/fx/circle_%d.png" % rings
	if ResourceLoader.exists(baked):
		_circle_cache[rings] = load(baked)
		return _circle_cache[rings]
	var n := 384
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	var c := Vector2(n / 2.0, n / 2.0)
	var r0 := n / 2.0 - 6.0
	var step := (r0 * 0.55) / maxf(1.0, float(rings))
	var radii: Array = []
	for k in rings:
		radii.append(r0 - k * step)
	for k in radii.size():
		var r: float = radii[k]
		_ring_px(img, c, r, 2.2 if k == 0 else 1.6)
		if k + 1 < radii.size() or k == 0:
			# руны между кольцами: засечки и точки по кругу
			var rr: float = r - step * 0.5 if k + 1 < radii.size() else r - 10.0
			var cnt := 12 + 6 * k
			for i in cnt:
				var a := TAU * i / cnt
				var dir := Vector2(cos(a), sin(a))
				if i % 3 == 0:
					_line_px(img, c + dir * (rr - 5.0), c + dir * (rr + 5.0), 1.4)
				else:
					_dot_px(img, c + dir * rr, 2.0)
	var inner: float = radii[radii.size() - 1] - (step * 0.6 if rings > 1 else 12.0)
	var pts := 6 if rings >= 3 else 5
	var star: Array = []
	for i in pts:
		var a := -PI / 2.0 + TAU * i / pts
		star.append(c + Vector2(cos(a), sin(a)) * inner)
	if pts == 6:
		for tri in [[0, 2, 4], [1, 3, 5]]:
			for j in 3:
				_line_px(img, star[tri[j]], star[tri[(j + 1) % 3]], 1.6)
	else:
		for i in 5:
			_line_px(img, star[i], star[(i + 2) % 5], 1.6)
	_ring_px(img, c, inner, 1.4)
	_ring_px(img, c, inner * 0.28, 1.4)
	var tex := ImageTexture.create_from_image(img)
	_circle_cache[rings] = tex
	return tex


static func _plot(img: Image, p: Vector2, w: float) -> void:
	var rad := int(ceil(w)) + 1
	for dy in range(-rad, rad + 1):
		for dx in range(-rad, rad + 1):
			var x := int(p.x) + dx
			var y := int(p.y) + dy
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			var d := Vector2(x + 0.5, y + 0.5).distance_to(p)
			var a := clampf(w - d + 0.5, 0.0, 1.0)
			if a > img.get_pixel(x, y).a:
				img.set_pixel(x, y, Color(1, 1, 1, a))


static func _ring_px(img: Image, c: Vector2, r: float, w: float) -> void:
	var steps := int(TAU * r / 1.5)
	for i in steps:
		var a := TAU * i / steps
		_plot(img, c + Vector2(cos(a), sin(a)) * r, w)


static func _line_px(img: Image, a: Vector2, b: Vector2, w: float) -> void:
	var steps := int(a.distance_to(b) / 1.2) + 1
	for i in steps + 1:
		_plot(img, a.lerp(b, float(i) / steps), w)


static func _dot_px(img: Image, p: Vector2, r: float) -> void:
	_plot(img, p, r)


## Магические круги при колдовстве: один лежит под ногами колдуна, второй стоит перед ним, лицом к цели.
## Цвет — стихии; колец тем больше, чем сильнее заклинание (might — очки силы: 1–2 → одно кольцо … 9+ → пять).
static func magic_circle(tv: TableView, feet: Vector3, toward: Vector3, col: Color, might: int, hold: float = 1.3) -> void:
	var rings := clampi(1 + might / 2, 1, 5)
	var tex := _circle_tex(rings)
	var size := 1.5 + 0.32 * rings
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = tex
	mat.albedo_color = Color(col.lerp(Color.WHITE, 0.25), 0.0)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.5 + 0.6 * rings
	var ground := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	ground.mesh = qm
	ground.material_override = mat
	ground.position = feet + Vector3(0, 0.03, 0)
	ground.rotation.x = -PI / 2.0
	tv.add_child(ground)
	var front := MeshInstance3D.new()
	var fq := QuadMesh.new()
	fq.size = Vector2(size * 0.7, size * 0.7)
	front.mesh = fq
	front.material_override = mat
	var dir := toward - feet
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	front.position = feet + dir * 0.55 + Vector3(0, 0.85, 0)
	front.basis = Basis.looking_at(dir, Vector3.UP)
	tv.add_child(front)
	var light := OmniLight3D.new()
	light.light_color = col
	light.light_energy = 0.0
	light.omni_range = 2.0 + 0.4 * rings
	light.position = feet + Vector3(0, 0.4, 0)
	tv.add_child(light)
	var tw := tv.create_tween().set_parallel(true)
	tw.tween_property(mat, "albedo_color:a", 0.95, 0.25)
	tw.tween_property(light, "light_energy", 2.0 + 0.5 * rings, 0.25)
	tw.tween_property(ground, "rotation:y", PI * 0.6, hold + 0.6)
	tw.tween_property(front, "rotation:z", -PI * 0.8, hold + 0.6)
	tw.tween_property(ground, "scale", Vector3.ONE * 1.08, hold + 0.6).from(Vector3.ONE * 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.chain().tween_interval(0.0)
	var out := tv.create_tween().set_parallel(true)
	out.tween_interval(hold)
	out.chain().tween_property(mat, "albedo_color:a", 0.0, 0.5)
	out.parallel().tween_property(light, "light_energy", 0.0, 0.5)
	out.chain().tween_callback(func():
		ground.queue_free()
		front.queue_free()
		light.queue_free())


# ---------------------------------------------------------------- вид от ИИ: снаряд из деталей

const VIS_SPEED := {"slow": 8.0, "normal": 15.0, "fast": 24.0}


## Снаряд по описанию ИИ (visual): форма, два цвета, размер, сколько штук, след, вращение, скорость, удар.
static func custom(tv: TableView, from: Vector3, to: Vector3, vis: Dictionary, col: Color) -> void:
	var shape := str(vis.get("shape", "orb"))
	var c1: Color = Color(str(vis["color"])) if vis.has("color") else col
	var c2: Color = Color(str(vis["color2"])) if vis.has("color2") else c1.lerp(Color.WHITE, 0.45)
	var size := float(vis.get("size", 1.0))
	var count := int(vis.get("count", 1))
	if shape == "swarm":
		count = maxi(count, 5)
	var dir := (to - from).normalized()
	var side := dir.cross(Vector3.UP).normalized()
	if side.length() < 0.1:
		side = Vector3.RIGHT
	Audio.play("conjure", -6.0, randf_range(0.9, 1.2))
	if shape == "beam":
		# луч — сразу, без полёта: толстый столб света и тонкая сердцевина
		_streak(tv, from, to, c1, 0.09 * size, 0.45)
		_streak(tv, from, to, c2, 0.035 * size, 0.3)
		_flash(tv, (from + to) / 2.0, c1, 5.0, 4.0)
		await tv.get_tree().create_timer(0.12).timeout
	else:
		var dur := clampf(from.distance_to(to) / float(VIS_SPEED.get(str(vis.get("speed", "normal")), 15.0)), 0.1, 0.7)
		for k in count:
			var off := Vector3.ZERO
			if count > 1:
				off = side * randf_range(-0.3, 0.3) + Vector3(0, randf_range(-0.15, 0.2), 0)
			if k == count - 1:
				await _fly_one(tv, from + off, to + off * 0.25, shape, c1, c2, size, dur, vis)
			else:
				_fly_one(tv, from + off, to + off * 0.25, shape, c1, c2, size, dur, vis)
				await tv.get_tree().create_timer(0.07 if shape == "swarm" else 0.12).timeout
	_impact(tv, to, dir, str(vis.get("impact", "burst")), c1, c2, size)


static func _fly_one(tv: TableView, from: Vector3, to: Vector3, shape: String, c1: Color, c2: Color, size: float, dur: float, vis: Dictionary) -> void:
	var dir := (to - from).normalized()
	var rig := _rig(tv, from, dir)
	var root: Node3D = rig[0]
	var tilt: Node3D = rig[1]
	var spin: Node3D = rig[2]
	_vis_body(spin, shape, c1, c2, size)
	var gl := OmniLight3D.new()
	gl.light_color = c1
	gl.light_energy = 1.6
	gl.omni_range = 2.0
	root.add_child(gl)
	var trail := str(vis.get("trail", "none"))
	match trail:
		"sparks":
			root.add_child(_trail(c2, 24, 0.025, 0.35))
		"flame":
			root.add_child(_trail(Color(1.0, 0.5, 0.15), 40, 0.06, 0.35))
		"frost":
			root.add_child(_trail(Color(0.85, 0.95, 1.0), 30, 0.03, 0.5))
		"petals":
			root.add_child(_trail(c2, 20, 0.04, 0.8))
		"smoke":
			root.add_child(_trail(Color(0.3, 0.29, 0.28), 30, 0.08, 0.9))
	var spinning := bool(vis.get("spin", shape in ["rod", "blade", "star", "ring"]))
	var ring_basis := root.basis * tilt.basis
	var t := 0.0
	var last := from
	while t < dur:
		var dt := tv.get_process_delta_time()
		t = minf(dur, t + dt)
		root.position = from.lerp(to, t / dur)
		if shape == "swarm":
			root.position += Vector3(sin(t * 40.0 + from.x * 9.0), cos(t * 33.0 + from.z * 7.0), 0) * 0.04
		if spinning:
			spin.rotation.y += dt * (14.0 if shape == "ring" else 30.0)
		if trail == "rings" and root.position.distance_to(last) > 0.3:
			_ring(tv, root.position - dir * 0.2, ring_basis, c2, 0.13 * size, 2.8, 0.45, 0.7)
			last = root.position
		await tv.get_tree().process_frame
	for c in root.get_children():
		if c is CPUParticles3D:
			(c as CPUParticles3D).emitting = false
	for c in spin.get_children():
		c.queue_free()
	gl.queue_free()
	tv.get_tree().create_timer(1.0).timeout.connect(root.queue_free)


static func _vis_add(spin: Node3D, mesh: Mesh, mat: Material, size: float, pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos * size
	mi.rotation = rot
	mi.scale = Vector3.ONE * size
	spin.add_child(mi)


static func _cone_mesh(r: float, h: float, segs: int = 10) -> CylinderMesh:
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = segs
	cm.rings = 1
	return cm


## Тело снаряда по форме (ось Y узла spin смотрит по полёту).
static func _vis_body(spin: Node3D, shape: String, c1: Color, c2: Color, size: float) -> void:
	var glow := _mat(c1, 3.5, 1.0, true)
	var soft := _mat(c2, 2.5, 0.55, true)
	match shape:
		"lance":
			_vis_add(spin, _cone_mesh(0.06, 0.55), glow, size, Vector3(0, 0.05, 0))
			_vis_add(spin, _cone_mesh(0.12, 0.66, 12), soft, size, Vector3(0, -0.02, 0))
		"spike":
			_vis_add(spin, _cone_mesh(0.035, 0.5, 6), glow, size, Vector3(0, 0.1, 0))
			_vis_add(spin, _cone_mesh(0.035, 0.12, 6), glow, size, Vector3(0, -0.2, 0), Vector3(PI, 0, 0))
		"rod":
			_vis_add(spin, _cone_mesh(0.07, 0.36, 8), glow, size, Vector3(0, 0.18, 0))
			var cm := CylinderMesh.new()
			cm.top_radius = 0.07
			cm.bottom_radius = 0.06
			cm.height = 0.26
			cm.radial_segments = 8
			_vis_add(spin, cm, glow, size, Vector3(0, -0.13, 0))
			_vis_add(spin, _cone_mesh(0.2, 0.46, 16), _mat(c2, 1.5, 0.12, true), size, Vector3(0, 0.06, 0))
		"ring":
			var tm := TorusMesh.new()
			tm.inner_radius = 0.13
			tm.outer_radius = 0.18
			tm.rings = 24
			tm.ring_segments = 8
			_vis_add(spin, tm, glow, size, Vector3.ZERO, Vector3(0, 0, PI / 2.0))
		"blade":
			_vis_add(spin, _box_mesh(0.5, 0.025, 0.11), glow, size, Vector3.ZERO, Vector3(0, 0, PI / 2.0))
			_vis_add(spin, _box_mesh(0.62, 0.012, 0.18), soft, size, Vector3.ZERO, Vector3(0, 0, PI / 2.0))
		"star":
			_vis_add(spin, _sphere_mesh(0.07), glow, size)
			for i in 5:
				var a := TAU * i / 5.0
				_vis_add(spin, _cone_mesh(0.04, 0.18, 5), glow, size, Vector3(cos(a), 0, sin(a)) * 0.12, Vector3(0, -a, -PI / 2.0))
		"skull":
			_vis_add(spin, _sphere_mesh(0.12), glow, size, Vector3(0, 0.02, 0))
			var dark := _mat(Color(0.02, 0.0, 0.03))
			_vis_add(spin, _sphere_mesh(0.03), dark, size, Vector3(0.045, 0.1, -0.09))
			_vis_add(spin, _sphere_mesh(0.03), dark, size, Vector3(-0.045, 0.1, -0.09))
			_vis_add(spin, _box_mesh(0.12, 0.05, 0.06), glow, size, Vector3(0, 0.1, 0.07))
			_vis_add(spin, _sphere_mesh(0.2), soft, size)
		"swarm":
			_vis_add(spin, _sphere_mesh(0.045), glow, size)
		_:   # orb
			_vis_add(spin, _sphere_mesh(0.1), glow, size)
			_vis_add(spin, _sphere_mesh(0.17), soft, size)


static func _sphere_mesh(r: float) -> SphereMesh:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 12
	sm.rings = 6
	return sm


static func _box_mesh(x: float, y: float, z: float) -> BoxMesh:
	var bm := BoxMesh.new()
	bm.size = Vector3(x, y, z)
	return bm


## Удар по описанию: вспышка, взрыв, осколки, брызги, воронка, столб света.
static func _impact(tv: TableView, at: Vector3, dir: Vector3, kind: String, c1: Color, c2: Color, size: float) -> void:
	match kind:
		"explosion":
			var ball := MeshInstance3D.new()
			ball.mesh = _sphere_mesh(0.25 * size)
			var bm := _mat(c1, 5.0, 0.8, true)
			ball.material_override = bm
			ball.position = at
			tv.add_child(ball)
			var tw := ball.create_tween().set_parallel(true)
			tw.tween_property(ball, "scale", Vector3.ONE * 3.0, 0.35).set_ease(Tween.EASE_OUT)
			tw.tween_property(bm, "albedo_color:a", 0.0, 0.35)
			tw.chain().tween_callback(ball.queue_free)
			_debris(tv, at, dir, c2.darkened(0.3), 18, 0.05, 3.5)
			_flash(tv, at, c1, 8.0, 4.5)
			tv.shake(0.15)
			Audio.play("crash", -4.0)
		"shatter":
			_debris(tv, at, dir, c1, 26, 0.045, 3.6)
			_flash(tv, at, c1, 4.0)
			Audio.play("break_glass", -6.0, 1.2)
		"splash":
			_debris(tv, at, Vector3.UP, c1.lerp(c2, 0.4), 22, 0.035, 2.6)
			_ring(tv, at - Vector3(0, 0.4, 0), Basis.IDENTITY, c2, 0.15, 4.0, 0.5, 0.7)
		"vortex":
			for i in 4:
				_ring(tv, at + Vector3(0, -0.3 + i * 0.25, 0), Basis(Vector3.UP, i * 0.7), c1 if i % 2 == 0 else c2, 0.5 - i * 0.07, 0.15, 0.6 + i * 0.1, 0.8)
			_flash(tv, at, c1, 5.0)
		"pillar":
			var cm := CylinderMesh.new()
			cm.top_radius = 0.22 * size
			cm.bottom_radius = 0.3 * size
			cm.height = 3.0
			var pil := MeshInstance3D.new()
			pil.mesh = cm
			var pm := _mat(c1, 4.0, 0.6, true)
			pil.material_override = pm
			pil.position = at + Vector3(0, 1.0, 0)
			tv.add_child(pil)
			var tw2 := pil.create_tween()
			tw2.tween_property(pm, "albedo_color:a", 0.0, 0.6).from(0.7)
			tw2.tween_callback(pil.queue_free)
			_flash(tv, at + Vector3(0, 1.0, 0), c1, 7.0, 4.0)
		_:
			tv.burst(at, c1, 26)
			_flash(tv, at, c1, 4.0)

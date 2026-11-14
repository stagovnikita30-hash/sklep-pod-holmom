class_name MiniExtra
extends RefCounted
## Дополнительные фигурки и предметы MiniView: помощники ученика, стены, мебель для телекинеза,
## предметы из воздуха. Всё собирается из примитивов, как и остальное на столе.


static func _mat(c: Color, rough: float = 0.5, glow: float = 0.0, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	return m


static func _sphere(r: float) -> SphereMesh:
	return MiniView._sphere(r)


static func _cone(rb: float, rt: float, h: float) -> CylinderMesh:
	return MiniView._cone(rb, rt, h)


static func _box(x: float, y: float, z: float) -> BoxMesh:
	return MiniView._box(x, y, z)


static func _capsule(r: float, h: float) -> CapsuleMesh:
	return MiniView._capsule(r, h)


static func _add(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi


static func _light(mv: MiniView, col: Color, energy: float, rng: float, y: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.position = Vector3(0, y, 0)
	mv.body.add_child(l)
	mv._orb_light = l


# ---------------------------------------------------------------- головы и оружие гуманоидов

static func head_golem(mv: MiniView, r: float, stone_m: Material, moss: Color) -> void:
	var h := mv._head
	_add(h, _box(r * 1.7, r * 1.35, r * 1.5), stone_m, Vector3.ZERO)
	_add(h, _box(r * 1.9, r * 0.35, r * 1.2), stone_m, Vector3(0, r * 0.75, -r * 0.1), Vector3(0, 0.2, 0))
	var eye := _mat(Color(1.0, 0.65, 0.2), 0.3, 4.0)
	for sx in [-1.0, 1.0]:
		_add(h, _box(r * 0.32, r * 0.18, r * 0.12), eye, Vector3(sx * r * 0.42, r * 0.12, r * 0.76))
	_add(h, _box(r * 0.8, r * 0.1, r * 0.1), _mat(Color(0.12, 0.1, 0.1)), Vector3(0, -r * 0.35, r * 0.76))
	_add(h, _sphere(r * 0.38), _mat(moss, 0.9), Vector3(r * 0.5, r * 0.62, -r * 0.1), Vector3.ZERO, Vector3(1, 0.4, 1))


static func head_knight(mv: MiniView, r: float, cloth: Color, trim: Color) -> void:
	var h := mv._head
	var steel := _mat(cloth.lightened(0.15), 0.3, 0.0, 0.85)
	_add(h, _sphere(r * 1.15), steel, Vector3.ZERO, Vector3.ZERO, Vector3(1, 1.1, 1.05))
	_add(h, _box(r * 1.5, r * 0.14, r * 0.12), _mat(Color(0.02, 0.02, 0.05)), Vector3(0, r * 0.05, r * 1.05))
	_add(h, _box(r * 0.12, r * 0.7, r * 0.12), _mat(Color(0.02, 0.02, 0.05)), Vector3(0, -r * 0.3, r * 1.05))
	_add(h, _cone(r * 0.12, r * 0.5, r * 1.1), _mat(Color(0.75, 0.18, 0.18), 0.8), Vector3(0, r * 1.2, -r * 0.2), Vector3(-0.5, 0, 0))
	_add(h, _sphere(r * 0.18), _mat(trim, 0.3, 2.5), Vector3(0, r * 0.2, r * 1.12))


static func head_imp(mv: MiniView, r: float, skin_m: Material, skin: Color, h_: float) -> void:
	var h := mv._head
	_add(h, _sphere(r), skin_m, Vector3.ZERO, Vector3.ZERO, Vector3(1.1, 0.95, 1.0))
	for sx in [-1.0, 1.0]:
		_add(h, _cone(r * 0.2, 0.0, r * 1.0), _mat(Color(0.15, 0.05, 0.05), 0.5), Vector3(sx * r * 0.6, r * 0.95, 0), Vector3(0, 0, -sx * 0.35))
		_add(h, _cone(r * 0.3, 0.0, r * 1.2), _mat(skin.darkened(0.2), 0.7), Vector3(sx * r * 1.4, r * 0.1, -r * 0.1), Vector3(0.2, 0, -sx * 1.2))
		_add(h, _sphere(r * 0.2), _mat(Color(1.0, 0.95, 0.4), 0.3, 3.0), Vector3(sx * r * 0.4, r * 0.15, r * 0.86))
		_add(h, _sphere(r * 0.09), _mat(Color(0.05, 0.02, 0.02)), Vector3(sx * r * 0.4, r * 0.15, r * 1.0))
	_add(h, _box(r * 0.7, r * 0.07, r * 0.1), _mat(Color(0.12, 0.03, 0.03)), Vector3(0, -r * 0.45, r * 0.84))
	var wing_m := _mat(skin.darkened(0.3), 0.8)
	for sx2 in [-1.0, 1.0]:
		_add(mv._hips, _box(h_ * 0.28, h_ * 0.02, h_ * 0.2), wing_m, Vector3(sx2 * h_ * 0.22, h_ * 0.34, -h_ * 0.1), Vector3(0.3, sx2 * 0.5, sx2 * 0.5))


## Альтушка: чёрное каре, розовые хвостики, подводка, чокер, заколки.
static func head_alt(mv: MiniView, r: float, skin_m: Material, pink: Color) -> void:
	var h := mv._head
	var black := _mat(Color(0.07, 0.06, 0.09), 0.5)
	var pink_m := _mat(pink, 0.4, 0.5)
	_add(h, _sphere(r), skin_m, Vector3.ZERO)
	_add(h, _sphere(r * 1.14), black, Vector3(0, r * 0.12, -r * 0.14), Vector3.ZERO, Vector3(1.0, 1.0, 0.95))
	_add(h, _box(r * 1.5, r * 0.34, r * 0.3), black, Vector3(0, r * 0.62, r * 0.78), Vector3(0.45, 0, 0))
	_add(h, _box(r * 0.22, r * 0.42, r * 0.12), pink_m, Vector3(-r * 0.45, r * 0.5, r * 0.9), Vector3(0.4, 0, 0.1))
	for sx in [-1.0, 1.0]:
		_add(h, _sphere(r * 0.13), pink_m, Vector3(sx * r * 1.0, r * 0.15, -r * 0.1))
		_add(h, _cone(r * 0.26, r * 0.04, r * 1.7), pink_m, Vector3(sx * r * 1.15, -r * 0.7, -r * 0.1), Vector3(0, 0, sx * 0.12))
		_add(h, _sphere(r * 0.2), _mat(Color(1, 1, 1), 0.3), Vector3(sx * r * 0.38, r * 0.0, r * 0.82), Vector3.ZERO, Vector3(1.0, 1.15, 0.5))
		_add(h, _sphere(r * 0.12), _mat(pink, 0.3, 2.0), Vector3(sx * r * 0.38, r * 0.0, r * 0.93))
		_add(h, _sphere(r * 0.06), _mat(Color(0.03, 0.02, 0.04)), Vector3(sx * r * 0.38, r * 0.0, r * 1.0))
		_add(h, _box(r * 0.34, r * 0.05, r * 0.05), black, Vector3(sx * r * 0.4, r * 0.2, r * 0.95), Vector3(0, 0, -sx * 0.25))
		_add(h, _sphere(r * 0.1), _mat(Color(1.0, 0.55, 0.6), 0.9), Vector3(sx * r * 0.6, -r * 0.25, r * 0.8), Vector3.ZERO, Vector3(1.0, 0.6, 0.4))
	_add(h, _box(r * 0.26, r * 0.06, r * 0.05), _mat(Color(0.55, 0.1, 0.18), 0.5), Vector3(0, -r * 0.42, r * 0.93))
	var choker := TorusMesh.new()
	choker.inner_radius = r * 0.5
	choker.outer_radius = r * 0.62
	choker.rings = 16
	choker.ring_segments = 8
	_add(h, choker, _mat(Color(0.05, 0.04, 0.06), 0.4), Vector3(0, -r * 0.92, 0), Vector3.ZERO, Vector3(1, 0.8, 1))
	_add(h, _sphere(r * 0.1), pink_m, Vector3(0, -r * 0.92, r * 0.6))


static func shoulders(mv: MiniView, kind_: String, tr: float, torso: float, skin_m: Material, cloth: Color, moss: Color) -> void:
	if kind_ == "golem":
		for side in [-1.0, 1.0]:
			_add(mv._hips, _sphere(tr * 1.0), skin_m, Vector3(side * tr * 1.25, torso * 0.98, 0), Vector3.ZERO, Vector3(1.0, 0.8, 1.0))
		_add(mv._hips, _sphere(tr * 0.7), _mat(moss, 0.9), Vector3(tr * 0.5, torso * 0.45, tr * 0.8), Vector3.ZERO, Vector3(1, 0.4, 1))
	elif kind_ == "knight":
		for side in [-1.0, 1.0]:
			_add(mv._hips, _sphere(tr * 0.8), _mat(cloth.lightened(0.15), 0.3, 0.0, 0.85), Vector3(side * tr * 1.2, torso * 0.96, 0), Vector3.ZERO, Vector3(1.1, 0.7, 1.0))


static func weapon_sword(mv: MiniView, h: float, trim: Color) -> void:
	var hand_s := mv._hand(mv._arm_r)
	_add(hand_s, _box(h * 0.03, h * 0.03, h * 0.42), _mat(Color(0.85, 0.9, 1.0), 0.2, 1.2, 0.9), Vector3(0, 0, h * 0.24))
	_add(hand_s, _box(h * 0.14, h * 0.03, h * 0.03), _mat(trim, 0.3, 0.0, 0.8), Vector3(0, 0, h * 0.04))
	var hand_l := mv._hand(mv._arm_l)
	_add(hand_l, _cone(h * 0.17, h * 0.17, h * 0.03), _mat(Color(0.7, 0.75, 0.9), 0.3, 0.0, 0.8), Vector3(0, 0, h * 0.04), Vector3(PI / 2.0, 0, 0))
	_add(hand_l, _sphere(h * 0.035), _mat(trim, 0.3, 1.8), Vector3(0, 0, h * 0.07))


# ---------------------------------------------------------------- существа без скелета (сквош-анимация MiniView._blob)

static func build_special(mv: MiniView, which: String, col: Color) -> void:
	match which:
		"beast":
			_beast(mv, col)
		"wisp":
			_wisp(mv, col)
		"torchwisp":
			_torchwisp(mv, col)
		"cloud":
			_cloud(mv, col)
		"totem":
			_totem(mv, col)
		"dragon":
			_dragon(mv, col)


static func _beast(mv: MiniView, col: Color) -> void:
	mv._base("ally", 0.32)
	mv._blob = mv._pivot(mv.body, Vector3(0, 0.05, 0))
	var b := mv._blob
	var fur := _mat(col, 0.85)
	var dark := _mat(col.darkened(0.35), 0.85)
	_add(b, _sphere(0.2), fur, Vector3(0, 0.34, -0.02), Vector3.ZERO, Vector3(0.95, 0.8, 1.55))
	_add(b, _sphere(0.13), fur, Vector3(0, 0.44, 0.3))
	_add(b, _cone(0.07, 0.03, 0.17), dark, Vector3(0, 0.4, 0.43), Vector3(PI / 2.0, 0, 0))
	for sx in [-1.0, 1.0]:
		_add(b, _cone(0.05, 0.0, 0.12), dark, Vector3(sx * 0.07, 0.56, 0.26))
		_add(b, _sphere(0.025), _mat(Color(1.0, 0.85, 0.2), 0.3, 2.5), Vector3(sx * 0.06, 0.47, 0.4))
		for fz in [0.18, -0.2]:
			_add(b, _cone(0.04, 0.05, 0.28), dark, Vector3(sx * 0.11, 0.14, fz))
	_add(b, _cone(0.06, 0.0, 0.34), fur, Vector3(0, 0.4, -0.38), Vector3(-1.0, 0, 0))
	mv._rigged = true
	mv.top = 0.78


static func _wisp(mv: MiniView, col: Color) -> void:
	mv._blob = mv._pivot(mv.body, Vector3(0, 0.45, 0))
	var b := mv._blob
	_add(b, _sphere(0.18), _mat(col, 0.2, 3.0), Vector3(0, 0.15, 0))
	_add(b, _cone(0.14, 0.0, 0.45), _mat(col, 0.4, 1.6), Vector3(0, -0.15, 0), Vector3(PI, 0, 0))
	for sx in [-1.0, 1.0]:
		_add(b, _sphere(0.04), _mat(Color(0.05, 0.05, 0.1)), Vector3(sx * 0.07, 0.2, 0.15))
	_light(mv, col, 0.9, 2.6, 0.6)
	mv._rigged = true
	mv.top = 0.95


## Блуждающий факел: парящее древко с живым пламенем и тёплый свет вокруг.
static func _torchwisp(mv: MiniView, col: Color) -> void:
	mv._blob = mv._pivot(mv.body, Vector3(0, 0.75, 0))
	var b := mv._blob
	_add(b, _cone(0.035, 0.025, 0.42), _mat(Color(0.3, 0.18, 0.09), 0.8), Vector3(0, -0.12, 0))
	_add(b, _cone(0.05, 0.035, 0.08), _mat(Color(0.15, 0.12, 0.1), 0.4), Vector3(0, 0.1, 0))
	var fire := CPUParticles3D.new()
	fire.amount = 24
	fire.lifetime = 0.5
	fire.local_coords = false
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fire.emission_sphere_radius = 0.03
	fire.direction = Vector3.UP
	fire.spread = 10.0
	fire.gravity = Vector3(0, 1.0, 0)
	fire.initial_velocity_min = 0.25
	fire.initial_velocity_max = 0.45
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.6))
	sc.add_point(Vector2(0.3, 1.0))
	sc.add_point(Vector2(1, 0.1))
	fire.scale_amount_curve = sc
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.95, 0.75, 1.0))
	ramp.add_point(0.3, Color(1.0, 0.65, 0.2, 0.9))
	ramp.set_color(ramp.get_point_count() - 1, Color(0.4, 0.1, 0.03, 0.0))
	fire.color_ramp = ramp
	var qm := QuadMesh.new()
	qm.size = Vector2(0.15, 0.2)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fm.vertex_color_use_as_albedo = true
	qm.material = fm
	fire.mesh = qm
	fire.position = Vector3(0, 0.16, 0)
	b.add_child(fire)
	_add(b, _sphere(0.04), _mat(Color(1.0, 0.9, 0.6), 0.2, 5.0), Vector3(0, 0.17, 0))
	_light(mv, Color(1.0, 0.72, 0.4), 3.2, 6.5, 1.0)
	mv._rigged = true
	mv.top = 1.15


static func _cloud(mv: MiniView, col: Color) -> void:
	mv._blob = mv._pivot(mv.body, Vector3(0, 1.45, 0))
	var b := mv._blob
	var puff := _mat(col.lerp(Color(0.55, 0.58, 0.68), 0.5), 0.95)
	var dark := _mat(col.darkened(0.5), 0.95)
	var spots := [Vector3(0, 0.1, 0), Vector3(0.28, 0.0, 0.05), Vector3(-0.28, 0.0, -0.04), Vector3(0.12, 0.17, -0.12), Vector3(-0.14, 0.15, 0.12)]
	for i in spots.size():
		_add(b, _sphere(0.24 - i * 0.015), puff if i > 1 else dark, spots[i], Vector3.ZERO, Vector3(1.1, 0.8, 1.0))
	_light(mv, col.lightened(0.3), 1.4, 3.2, 1.1)
	mv._rigged = true
	mv.top = 2.0


static func _totem(mv: MiniView, col: Color) -> void:
	mv._base("ally", 0.28)
	var wood := _mat(Color(0.4, 0.28, 0.16), 0.9)
	for i in 3:
		_add(mv.body, _cone(0.15 - i * 0.015, 0.16 - i * 0.015, 0.3), wood, Vector3(0, 0.2 + i * 0.3, 0))
	for sx in [-1.0, 1.0]:
		_add(mv.body, _box(0.08, 0.05, 0.05), _mat(col, 0.3, 3.0), Vector3(sx * 0.06, 0.55, 0.15))
	_add(mv.body, _box(0.14, 0.03, 0.05), _mat(Color(0.1, 0.06, 0.04)), Vector3(0, 0.82, 0.15))
	mv._blob = mv._pivot(mv.body, Vector3(0, 1.1, 0))
	_add(mv._blob, _sphere(0.11), _mat(col, 0.2, 4.0), Vector3.ZERO)
	_light(mv, col, 1.0, 2.6, 1.1)
	mv._rigged = true
	mv.top = 1.4


static func _dragon(mv: MiniView, col: Color) -> void:
	mv._base("ally", 0.34)
	mv._blob = mv._pivot(mv.body, Vector3(0, 0.3, 0))
	var b := mv._blob
	var scale_m := _mat(col, 0.5, 0.0, 0.2)
	var belly := _mat(col.lightened(0.35), 0.6)
	_add(b, _sphere(0.22), scale_m, Vector3(0, 0.3, 0), Vector3.ZERO, Vector3(0.9, 0.85, 1.4))
	_add(b, _sphere(0.18), belly, Vector3(0, 0.25, 0.06), Vector3.ZERO, Vector3(0.8, 0.7, 1.3))
	_add(b, _cone(0.07, 0.05, 0.4), scale_m, Vector3(0, 0.55, 0.28), Vector3(0.5, 0, 0))
	_add(b, _sphere(0.1), scale_m, Vector3(0, 0.78, 0.4))
	_add(b, _cone(0.05, 0.02, 0.16), scale_m, Vector3(0, 0.74, 0.52), Vector3(PI / 2.0, 0, 0))
	for sx in [-1.0, 1.0]:
		_add(b, _cone(0.025, 0.0, 0.14), _mat(Color(0.9, 0.85, 0.7), 0.5), Vector3(sx * 0.05, 0.9, 0.36), Vector3(-0.6, 0, sx * 0.3))
		_add(b, _sphere(0.02), _mat(Color(1.0, 0.9, 0.2), 0.3, 3.0), Vector3(sx * 0.05, 0.8, 0.48))
		_add(b, _box(0.45, 0.02, 0.32), _mat(col.darkened(0.2), 0.7), Vector3(sx * 0.4, 0.5, -0.05), Vector3(0.1, sx * 0.4, sx * 0.55))
	_add(b, _cone(0.09, 0.0, 0.55), scale_m, Vector3(0, 0.22, -0.5), Vector3(-1.35, 0, 0))
	mv._rigged = true
	mv.top = 1.1


# ---------------------------------------------------------------- предметы, стены, мебель

## Возвращает true, если предмет собран здесь.
static func build_prop(mv: MiniView, e: EntityState, col: Color) -> bool:
	var b := mv.body
	match e.def_id:
		"wardrobe":
			_add(b, _box(0.62, 1.05, 0.34), _mat(col, 0.85), Vector3(0, 0.55, 0))
			_add(b, _box(0.66, 0.06, 0.38), _mat(col.darkened(0.3), 0.85), Vector3(0, 1.1, 0))
			_add(b, _box(0.01, 0.95, 0.01), _mat(Color(0.05, 0.03, 0.02)), Vector3(0, 0.52, 0.175))
			for sx in [-1.0, 1.0]:
				_add(b, _sphere(0.025), _mat(Color(0.85, 0.7, 0.25), 0.3, 0.0, 0.8), Vector3(sx * 0.05, 0.55, 0.19))
				_add(b, _box(0.22, 0.4, 0.01), _mat(col.lightened(0.12), 0.8), Vector3(sx * 0.15, 0.7, 0.176))
			mv.top = 1.35
		"crate":
			_add(b, _box(0.5, 0.45, 0.5), _mat(col, 0.9), Vector3(0, 0.23, 0))
			for y in [0.06, 0.4]:
				_add(b, _box(0.54, 0.05, 0.54), _mat(col.darkened(0.3), 0.9), Vector3(0, y, 0))
			_add(b, _box(0.04, 0.46, 0.54), _mat(col.darkened(0.25), 0.9), Vector3(0, 0.23, 0))
			mv.top = 0.7
		"statue":
			_add(b, _box(0.5, 0.18, 0.5), _mat(col.darkened(0.15), 0.9), Vector3(0, 0.09, 0))
			_add(b, _capsule(0.12, 0.7), _mat(col, 0.85), Vector3(0, 0.62, 0))
			_add(b, _sphere(0.1), _mat(col, 0.85), Vector3(0, 1.08, 0))
			_add(b, _capsule(0.045, 0.4), _mat(col, 0.85), Vector3(0.18, 0.75, 0.05), Vector3(0, 0, -0.5))
			_add(b, _capsule(0.045, 0.4), _mat(col, 0.85), Vector3(-0.18, 0.75, 0.05), Vector3(0, 0, 0.5))
			mv.top = 1.35
		"wall_stone":
			_add(b, _box(0.76, 0.62, 0.76), _mat(col, 0.95), Vector3(0, 0.31, 0))
			for i in 4:
				var ox := -0.25 + (i % 2) * 0.5
				var oz := -0.25 + (i / 2) * 0.5
				_add(b, _box(0.34, 0.14, 0.34), _mat(col.lightened(0.05 * i), 0.95), Vector3(ox, 0.68 + (i % 3) * 0.03, oz), Vector3(0, i * 0.5, 0))
			mv.top = 0.9
		"wall_ice":
			var ice := _mat(Color(0.7, 0.92, 1.0, 0.8), 0.05, 0.6)
			ice.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			for i in 5:
				var ang := i * 1.3
				_add(b, _cone(0.17, 0.0, 0.7 + (i % 3) * 0.2), ice, Vector3(cos(ang) * 0.22, 0.38 + (i % 3) * 0.1, sin(ang) * 0.22), Vector3(sin(ang) * 0.14, 0, cos(ang) * 0.14))
			_add(b, _cone(0.25, 0.3, 0.1), ice, Vector3(0, 0.05, 0))
			mv.top = 1.0
		"wall_thorns":
			var thorn := _mat(Color(0.28, 0.5, 0.2), 0.8)
			for i in 9:
				var ang2 := i * 0.9
				var rr := 0.12 + (i % 3) * 0.1
				_add(b, _cone(0.05, 0.0, 0.55 + (i % 4) * 0.12), thorn, Vector3(cos(ang2) * rr, 0.3, sin(ang2) * rr), Vector3(sin(ang2) * 0.35, 0, -cos(ang2) * 0.35))
			_add(b, _cone(0.3, 0.32, 0.06), _mat(Color(0.2, 0.15, 0.08), 0.9), Vector3(0, 0.03, 0))
			mv.top = 0.9
		"conjured":
			if str(e.model).begins_with("icon:"):
				var pic := Label3D.new()
				pic.text = str(e.model).trim_prefix("icon:")
				pic.font_size = 200
				pic.pixel_size = 0.0042
				pic.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				pic.shaded = false
				pic.position = Vector3(0, 0.55, 0)
				b.add_child(pic)
			else:
				var node := shape_node(str(e.model).trim_prefix("shape:"), col)
				node.scale = Vector3.ONE * 2.0
				b.add_child(node)
			_add(b, _cone(0.22, 0.24, 0.04), _mat(col.darkened(0.2), 0.5, 0.8), Vector3(0, 0.02, 0))
			mv.top = 0.9
		_:
			return false
	return true


## Картинка-предмет из примитивов: кекс, бутылка, меч, череп, камень, книга, звезда, шар, ящик.
## Размер около 0.3 м; col — цвет стихии заклинания.
static func shape_node(shape: String, col: Color) -> Node3D:
	var n := Node3D.new()
	match shape:
		"cake":
			_add(n, _cone(0.13, 0.14, 0.11), _mat(Color(0.82, 0.58, 0.32), 0.8), Vector3(0, 0.06, 0))
			_add(n, _cone(0.145, 0.145, 0.05), _mat(Color(1.0, 0.62, 0.78), 0.5), Vector3(0, 0.135, 0))
			_add(n, _sphere(0.04), _mat(Color(0.9, 0.1, 0.12), 0.3, 0.4), Vector3(0, 0.2, 0))
			_add(n, _cone(0.008, 0.008, 0.07), _mat(col, 0.3, 3.0), Vector3(0.06, 0.2, 0))
		"bottle":
			_add(n, _cone(0.07, 0.07, 0.16), _mat(col.lerp(Color(0.3, 0.8, 0.5), 0.4), 0.15, 0.6), Vector3(0, 0.08, 0))
			_add(n, _cone(0.03, 0.03, 0.1), _mat(Color(0.7, 0.9, 0.85), 0.15, 0.2), Vector3(0, 0.2, 0))
			_add(n, _cone(0.035, 0.035, 0.04), _mat(Color(0.5, 0.33, 0.18), 0.8), Vector3(0, 0.27, 0))
		"blade":
			_add(n, _box(0.04, 0.34, 0.012), _mat(Color(0.85, 0.88, 0.95), 0.2, 0.3, 0.9), Vector3(0, 0.2, 0))
			_add(n, _box(0.14, 0.03, 0.03), _mat(Color(0.55, 0.4, 0.15), 0.4, 0.0, 0.7), Vector3(0, 0.02, 0))
			_add(n, _cone(0.015, 0.015, 0.1), _mat(Color(0.3, 0.2, 0.1), 0.8), Vector3(0, -0.04, 0))
		"skull":
			_add(n, _sphere(0.12), _mat(Color(0.93, 0.9, 0.82), 0.6), Vector3(0, 0.12, 0))
			_add(n, _box(0.1, 0.06, 0.09), _mat(Color(0.93, 0.9, 0.82), 0.6), Vector3(0, 0.04, 0.03))
			for sx in [-1.0, 1.0]:
				_add(n, _sphere(0.03), _mat(Color(0.02, 0.02, 0.03)), Vector3(sx * 0.045, 0.14, 0.1))
				_add(n, _sphere(0.012), _mat(col, 0.3, 4.0), Vector3(sx * 0.045, 0.14, 0.125))
		"rock":
			_add(n, _sphere(0.14), _mat(Color(0.5, 0.48, 0.45), 0.95), Vector3(0, 0.1, 0))
			_add(n, _sphere(0.08), _mat(Color(0.42, 0.4, 0.38), 0.95), Vector3(0.1, 0.06, 0.04))
			_add(n, _sphere(0.06), _mat(col.darkened(0.2), 0.9, 0.3), Vector3(-0.07, 0.17, -0.03))
		"book":
			_add(n, _box(0.2, 0.05, 0.27), _mat(Color(0.45, 0.12, 0.14), 0.7), Vector3(0, 0.03, 0))
			_add(n, _box(0.18, 0.04, 0.25), _mat(Color(0.95, 0.92, 0.8), 0.9), Vector3(0.01, 0.035, 0))
			_add(n, _box(0.04, 0.055, 0.27), _mat(Color(0.45, 0.12, 0.14), 0.7), Vector3(-0.1, 0.03, 0))
			_add(n, _sphere(0.025), _mat(col, 0.3, 3.0), Vector3(0, 0.07, 0))
		"star":
			_add(n, _sphere(0.06), _mat(Color(1.0, 0.9, 0.4), 0.3, 3.0), Vector3(0, 0.12, 0))
			for i in 5:
				var a := i * TAU / 5.0
				_add(n, _cone(0.045, 0.0, 0.16), _mat(Color(1.0, 0.85, 0.3), 0.3, 2.5), Vector3(cos(a) * 0.1, 0.12 + sin(a) * 0.1, 0), Vector3(0, 0, a - PI / 2.0))
		"ball":
			_add(n, _sphere(0.13), _mat(col.lerp(Color(0.2, 0.2, 0.25), 0.5), 0.2, 0.8), Vector3(0, 0.13, 0))
			_add(n, _cone(0.012, 0.012, 0.07), _mat(Color(0.3, 0.25, 0.2), 0.8), Vector3(0, 0.29, 0))
			_add(n, _sphere(0.02), _mat(Color(1.0, 0.7, 0.2), 0.3, 5.0), Vector3(0, 0.33, 0))
		_:
			_add(n, _box(0.22, 0.2, 0.22), _mat(Color(0.62, 0.45, 0.25), 0.85), Vector3(0, 0.1, 0))
			_add(n, _box(0.235, 0.04, 0.235), _mat(Color(0.35, 0.25, 0.14), 0.85), Vector3(0, 0.1, 0))
			_add(n, _sphere(0.025), _mat(col, 0.3, 2.5), Vector3(0, 0.22, 0))
	return n

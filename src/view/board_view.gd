class_name BoardView
extends Node3D
## Поле из каменных тайлов (по умолчанию 9×7), подписи клеток, подсветка клетки под курсором и поверхности.

const TILE := 0.86
const TILE_H := 0.12
const COLS := RulesUtil.COLS

var w := Balance.BOARD_W
var h := Balance.BOARD_H
var _surface_nodes := {}  # Vector2i -> Node3D
var _time := 0.0
var _hover: MeshInstance3D
var floor_sig := ""
var _terrain: MultiMeshInstance3D
var _reach: Array = []


## Пересобрать поле под другой размер комнаты.
func rebuild(board: BoardState, floor_cols: Array = []) -> void:
	for c in get_children():
		c.queue_free()
	_surface_nodes.clear()
	_reach.clear()
	_terrain = null
	build(board, floor_cols)


func build(board: BoardState, floor_cols: Array = []) -> void:
	w = board.width
	h = board.height
	floor_sig = str(floor_cols)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# подложка-рамка
	var frame := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(w * TILE + 0.5, 0.08, h * TILE + 0.5)
	frame.mesh = fm
	frame.position = Vector3(0, 0.04, 0)
	frame.material_override = _mat(Color(0.12, 0.11, 0.1), 0.95)
	add_child(frame)
	for y in h:
		for x in w:
			var tile := MeshInstance3D.new()
			var m := BoxMesh.new()
			m.size = Vector3(TILE * 0.94, TILE_H, TILE * 0.94)
			tile.mesh = m
			var g := rng.randf_range(0.27, 0.34) + (0.035 if (x + y) % 2 == 0 else -0.02)
			if floor_cols.size() >= 2:
				var fc := Color(str(floor_cols[(x + y) % 2])) * rng.randf_range(0.9, 1.1)
				fc.a = 1.0
				var tile_mat := _mat(fc, 0.35 if (x + y) % 2 == 1 else 0.7)
				if (x + y) % 2 == 1:
					tile_mat.emission_enabled = true
					tile_mat.emission = fc
					tile_mat.emission_energy_multiplier = 0.25
				tile.material_override = tile_mat
			else:
				tile.material_override = _mat(Color(g, g * 0.97, g * 0.9), 0.85)
			tile.position = Vector3(cx(x), TILE_H / 2.0 + 0.04, cz(y))
			tile.rotation.y = rng.randf_range(-0.02, 0.02)
			add_child(tile)
	for x in w:
		_label(COLS[x], Vector3(cx(x), 0.02, cz(h - 1) + TILE * 0.5 + 0.36))
	for y in h:
		_label(str(y + 1), Vector3(cx(0) - TILE * 0.5 - 0.36, 0.02, cz(y)))
	# подсветка клетки под курсором
	_hover = MeshInstance3D.new()
	var hp := PlaneMesh.new()
	hp.size = Vector2(TILE * 0.94, TILE * 0.94)
	_hover.mesh = hp
	var hm := StandardMaterial3D.new()
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.albedo_color = Color(1.0, 0.85, 0.45, 0.22)
	_hover.material_override = hm
	_hover.visible = false
	add_child(_hover)
	sync(board)


## Стены карты одним мешем: тёмные каменные блоки.
func set_terrain(cells: Array) -> void:
	if _terrain != null:
		_terrain.queue_free()
		_terrain = null
	if cells.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var bm := BoxMesh.new()
	bm.size = Vector3(TILE * 0.99, 0.8, TILE * 0.99)
	mm.mesh = bm
	mm.instance_count = cells.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in cells.size():
		var c: Vector2i = cells[i]
		var hh := rng.randf_range(0.8, 1.15)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(1, hh, 1)), Vector3(cx(c.x), TILE_H + 0.04 + 0.4 * hh, cz(c.y))))
		var g := rng.randf_range(0.05, 0.1)
		mm.set_instance_color(i, Color(g, g * 0.95, g * 1.15))
	_terrain = MultiMeshInstance3D.new()
	_terrain.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	_terrain.material_override = mat
	add_child(_terrain)


## Подсветка клеток, куда ученик дойдёт в этом ходу.
func show_reachable(cells: Array) -> void:
	while _reach.size() < cells.size():
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(TILE * 0.9, TILE * 0.9)
		mi.mesh = pm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(0.45, 0.8, 1.0, 0.13)
		mi.material_override = m
		add_child(mi)
		_reach.append(mi)
	for i in _reach.size():
		var node: MeshInstance3D = _reach[i]
		if i < cells.size():
			node.visible = true
			node.position = cell_pos(cells[i]) + Vector3(0, 0.01, 0)
		else:
			node.visible = false


## Клетка под точкой стола (в координатах поля) или RulesUtil.INVALID.
func cell_at(local: Vector3) -> Vector2i:
	var x := floori(local.x / TILE + w / 2.0)
	var y := floori(local.z / TILE + h / 2.0)
	if x < 0 or y < 0 or x >= w or y >= h:
		return RulesUtil.INVALID
	return Vector2i(x, y)


func set_hover(c: Vector2i) -> void:
	if c == RulesUtil.INVALID:
		_hover.visible = false
		return
	_hover.visible = true
	_hover.position = cell_pos(c) + Vector3(0, 0.012, 0)


func _mat(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _label(text: String, pos: Vector3) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 64
	l.pixel_size = 0.004
	l.modulate = Color(0.93, 0.85, 0.66, 0.85)
	l.outline_size = 0
	l.rotation_degrees = Vector3(-90, 0, 0)
	l.position = pos
	add_child(l)


func cx(x: int) -> float:
	return (x - (w - 1) / 2.0) * TILE


func cz(y: int) -> float:
	return (y - (h - 1) / 2.0) * TILE


## Точка на верхней грани тайла (локально).
func cell_pos(c: Vector2i) -> Vector3:
	return Vector3(cx(c.x), TILE_H + 0.04, cz(c.y))


func sync(board: BoardState) -> void:
	for c in _surface_nodes.keys():
		var want := board.surface_at(c)
		if want == "" or _surface_nodes[c].get_meta("type") != want:
			_surface_nodes[c].queue_free()
			_surface_nodes.erase(c)
	for c in board.surfaces.keys():
		if not _surface_nodes.has(c):
			_add_surface(c, board.surface_at(c))


func _add_surface(c: Vector2i, type: String) -> void:
	var node := MeshInstance3D.new()
	var col := Color(Balance.SURFACE_COLORS.get(type, "#ffffff"))
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(col.darkened(0.25), 0.5)
	if type == "oil":
		mat.albedo_color = Color(0.32, 0.24, 0.08, 0.82)
		mat.metallic = 0.6
	if type == "mud":
		mat.albedo_color = Color(0.33, 0.22, 0.12, 0.9)
	if type == "lava":
		mat.albedo_color = Color(0.2, 0.05, 0.02, 0.95)
	if type == "vines":
		mat.albedo_color = Color(0.12, 0.3, 0.1, 0.7)
	if type == "slime":
		# чёрная блестящая лужа слизи
		mat.albedo_color = Color(0.015, 0.008, 0.025, 0.93)
		mat.metallic = 0.35
		mat.clearcoat_enabled = true
		mat.clearcoat = 1.0
		mat.clearcoat_roughness = 0.04
	mat.roughness = 0.04 if type == "slime" else (0.08 if type in ["water", "ice", "oil", "mud"] else 0.8)
	mat.metallic_specular = 0.9
	if type in ["fire", "ice", "water", "lava"]:
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 2.2 if type in ["fire", "lava"] else 0.12
	if type == "fog" or type == "poison":
		# три мягких клуба с радиальным градиентом, лежащих слоями
		node.position = cell_pos(c)
		for i in 3:
			var puff := MeshInstance3D.new()
			var pm := PlaneMesh.new()
			pm.size = Vector2(TILE * 1.25, TILE * 1.25)
			puff.mesh = pm
			var fmat := StandardMaterial3D.new()
			fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			fmat.albedo_texture = _puff_texture()
			fmat.albedo_color = Color(0.8, 0.85, 0.92, 0.38 - i * 0.09) if type == "fog" else Color(0.62, 0.85, 0.2, 0.46 - i * 0.1)
			puff.material_override = fmat
			puff.position = Vector3(randf_range(-0.12, 0.12), 0.08 + i * 0.12, randf_range(-0.12, 0.12))
			puff.rotation.y = randf() * TAU
			node.add_child(puff)
	else:
		var plane := PlaneMesh.new()
		plane.size = Vector2(TILE * 0.9, TILE * 0.9)
		node.mesh = plane
		node.position = cell_pos(c) + Vector3(0, 0.006, 0)
	if type != "fog" and type != "poison":
		node.material_override = mat
	node.set_meta("type", type)
	if type == "fire":
		node.add_child(_flames())
	elif type == "vines":
		var green := StandardMaterial3D.new()
		green.albedo_color = Color(0.22, 0.55, 0.18)
		green.roughness = 0.8
		for i in 6:
			var cm := CylinderMesh.new()
			cm.top_radius = 0.0
			cm.bottom_radius = 0.035
			cm.height = 0.25 + randf() * 0.2
			var spike := MeshInstance3D.new()
			spike.mesh = cm
			spike.material_override = green
			spike.position = Vector3(randf_range(-0.3, 0.3), cm.height * 0.45, randf_range(-0.3, 0.3))
			spike.rotation = Vector3(randf_range(-0.4, 0.4), 0, randf_range(-0.4, 0.4))
			node.add_child(spike)
	elif type == "lava":
		var lp := _flames()
		lp.amount = 5
		lp.scale_amount_max = 0.5
		node.add_child(lp)
	node.scale = Vector3(0.2, 1, 0.2)
	add_child(node)
	create_tween().tween_property(node, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_surface_nodes[c] = node


## Язычки пламени над горящей клеткой.
func _flames() -> CPUParticles3D:
	var fp := CPUParticles3D.new()
	fp.amount = 14
	fp.lifetime = 0.7
	fp.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fp.emission_box_extents = Vector3(TILE * 0.36, 0.02, TILE * 0.36)
	fp.direction = Vector3.UP
	fp.spread = 12.0
	fp.gravity = Vector3(0, 1.2, 0)
	fp.initial_velocity_min = 0.25
	fp.initial_velocity_max = 0.6
	fp.scale_amount_min = 0.5
	fp.scale_amount_max = 1.1
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	fp.scale_amount_curve = curve
	var sm := SphereMesh.new()
	sm.radius = 0.07
	sm.height = 0.2
	sm.radial_segments = 8
	sm.rings = 4
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.albedo_color = Color(1.0, 0.62, 0.2)
	mm.emission_enabled = true
	mm.emission = Color(1.0, 0.5, 0.12)
	mm.emission_energy_multiplier = 3.0
	sm.material = mm
	fp.mesh = sm
	return fp


var _puff: GradientTexture2D


func _puff_texture() -> GradientTexture2D:
	if _puff == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 0.9))
		g.set_color(1, Color(1, 1, 1, 0.0))
		_puff = GradientTexture2D.new()
		_puff.gradient = g
		_puff.fill = GradientTexture2D.FILL_RADIAL
		_puff.fill_from = Vector2(0.5, 0.5)
		_puff.fill_to = Vector2(1.0, 0.5)
		_puff.width = 128
		_puff.height = 128
	return _puff


func _process(delta: float) -> void:
	_time += delta
	for c in _surface_nodes.keys():
		var n: MeshInstance3D = _surface_nodes[c]
		if n.get_meta("type") == "fog" or n.get_meta("type") == "poison":
			for i in n.get_child_count():
				(n.get_child(i) as Node3D).rotation.y += delta * (0.15 + i * 0.07)
		elif n.get_meta("type") == "fire" or n.get_meta("type") == "lava":
			var m: StandardMaterial3D = n.material_override
			m.emission_energy_multiplier = 1.8 + 0.8 * sin(_time * 9.0 + c.x * 1.7 + c.y * 2.3)

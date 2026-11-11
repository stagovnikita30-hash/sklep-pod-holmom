class_name BoardView
extends Node3D
## Поле 7×5 из каменных тайлов, подписи клеток и светящиеся поверхности.

const TILE := 1.0
const TILE_H := 0.12
const COLS := "ABCDEFG"

var w := Balance.BOARD_W
var h := Balance.BOARD_H
var _surface_nodes := {}  # Vector2i -> Node3D
var _time := 0.0


func build(board: BoardState) -> void:
	w = board.width
	h = board.height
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
			var g := rng.randf_range(0.26, 0.36)
			tile.material_override = _mat(Color(g, g * 0.97, g * 0.9), 0.85)
			tile.position = Vector3(cx(x), TILE_H / 2.0 + 0.04, cz(y))
			tile.rotation.y = rng.randf_range(-0.02, 0.02)
			add_child(tile)
	for x in w:
		_label(COLS[x], Vector3(cx(x), 0.02, cz(h - 1) + 0.85))
	for y in h:
		_label(str(y + 1), Vector3(cx(0) - 0.85, 0.02, cz(y)))
	sync(board)


func _mat(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _label(text: String, pos: Vector3) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 72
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
	mat.roughness = 0.15 if type in ["water", "ice", "oil"] else 0.8
	mat.metallic_specular = 0.9
	if type in ["fire", "ice", "water"]:
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 2.2 if type == "fire" else 0.12
	if type == "fog":
		var box := BoxMesh.new()
		box.size = Vector3(TILE * 0.98, 0.5, TILE * 0.98)
		node.mesh = box
		mat.albedo_color = Color(col, 0.32)
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		node.position = cell_pos(c) + Vector3(0, 0.25, 0)
	else:
		var plane := PlaneMesh.new()
		plane.size = Vector2(TILE * 0.9, TILE * 0.9)
		node.mesh = plane
		node.position = cell_pos(c) + Vector3(0, 0.006, 0)
	node.material_override = mat
	node.set_meta("type", type)
	node.scale = Vector3(0.2, 1, 0.2)
	add_child(node)
	create_tween().tween_property(node, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_surface_nodes[c] = node


func _process(delta: float) -> void:
	_time += delta
	for c in _surface_nodes.keys():
		var n: MeshInstance3D = _surface_nodes[c]
		if n.get_meta("type") == "fire":
			var m: StandardMaterial3D = n.material_override
			m.emission_energy_multiplier = 1.8 + 0.8 * sin(_time * 9.0 + c.x * 1.7 + c.y * 2.3)

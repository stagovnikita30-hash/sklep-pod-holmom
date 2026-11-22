class_name BoardView
extends Node3D
## Пещера вместо доски: неровный каменный пол без видимой сетки, скалы с гранями (передние — низкие, чтобы не закрывать
## поле), колонны, факелы с живым светом, декор биома (data/biomes.json), паутина и капли. Сетка клеток проступает
## только у курсора и при выборе цели. Подписи клеток бледные. Поверхности (лужи, огонь, слизь) — как раньше.

const TILE := 0.86
const TILE_H := 0.12
const COLS := RulesUtil.COLS
const FLOOR_Y := TILE_H + 0.04

var w := Balance.BOARD_W
var h := Balance.BOARD_H
var _surface_nodes := {}  # Vector2i -> Node3D
var _time := 0.0
var _hover: Decal
var floor_sig := ""
var _terrain: Node3D
var _reach: Array = []   # наклейки «куда шагнуть»
var _grid_mat: ShaderMaterial
var _labels: Array = []
var _grid_all := 0.0
var _grid_all_target := 0.0
var _biome := {}
## Факелы для мерцания: [OmniLight3D, базовая яркость, фаза, пламя] — их забирает TableView.
var torches: Array = []
var _wall_h := {}
const STEP := 0.2   # высота уступа
## Высота стен (все одинаковые: высокое препятствие выглядит высоким).
const WALL_H := 2.15   # капитан 23.11: «трёхметровые» стены (было 1,45); камера встаёт за спину ученика
## Материал стен: кладка или скала (тема комнаты, поле walls), «окна» вокруг фигурок.
var _wall_mat: ShaderMaterial = null
const MAX_CUTS := 24
var _heights := {}
var _nooks: Array = []
var _torch_nodes: Array = []
## Узлы декора с клеткой (meta "cell"): в непроглядной тьме прячутся вместе с полом.
var _fog_nodes: Array = []
var _decor_root: Node3D = null
var _exit_node: Node3D = null
## Туман: клетки, которые ученик когда-либо видел (помнит), и покрывала тьмы над остальными.
var _seen := {}
var _vis := {}
var _fog_box: MeshInstance3D
var _seen_img: Image
var _vis_img: Image
var _vis_tex: ImageTexture
var _seen_tex: ImageTexture  # клетка стены → высота скалы (в долях TILE), чтобы факел и паутина не висели над низкой скалой


## Пересобрать поле под другой размер комнаты или другой биом.
func rebuild(board: BoardState, theme: Dictionary = {}) -> void:
	for c in get_children():
		c.queue_free()
	_surface_nodes.clear()
	_reach.clear()
	_labels.clear()
	_terrain = null
	torches.clear()
	build(board, theme)


static func signature(board: BoardState, theme: Dictionary) -> String:
	return "%dx%d|%s|%s" % [board.width, board.height, str(theme.get("biome", "")), str(theme.get("floor", []))]


func build(board: BoardState, theme: Dictionary = {}) -> void:
	w = board.width
	h = board.height
	floor_sig = signature(board, theme)
	_biome = Content.biome(theme) if has_node("/root/Content") else {}
	_heights = board.heights.duplicate()
	_nooks = board.nooks.duplicate()
	_seen.clear()
	_vis.clear()
	_fog_box = null
	_build_floor()
	_build_ledges()
	_build_grid()
	# буквы и цифры по краю поля не рисуем (капитан 23.11): код клетки виден в подсказке при наведении
	# подсветка клетки под курсором
	_hover = _floor_decal(_square_texture(), Color(1.0, 0.85, 0.45, 0.35), TILE * 0.94)
	_hover.visible = false
	add_child(_hover)
	sync(board)


func _cols(key: String, fallback: Array) -> Array:
	var raw: Array = _biome.get(key, fallback)
	var out: Array = []
	for c in raw:
		var col := Color(str(c))
		# тёмные этажи: пол и скалы не чернее порога — издалека их должно быть видно (оттенок биома сохраняется)
		var lum := col.get_luminance()
		if lum < 0.16:
			col = col.lightened(clampf((0.16 - lum) / 0.16, 0.0, 1.0) * 0.32)
		out.append(col)
	if out.size() < 2:
		out = [Color(str(fallback[0])), Color(str(fallback[1]))]
	return out


## Каменный пол: плиты впритык, без щелей, с разбросом высоты и цвета; у шахматного пола — клетка через одну светится.
## Поверхность пола по рядам: высота — row_h, на пандусах плавно (4 полосы на клетку).
func floor_mesh(y0: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x0 := cx(0) - TILE * 0.5
	var x1 := cx(w - 1) + TILE * 0.5
	var sub := 4
	for i in h * sub:
		var ya := float(i) / sub
		var yb := float(i + 1) / sub
		var za := cz(0) - TILE * 0.5 + ya * TILE
		var zb := cz(0) - TILE * 0.5 + yb * TILE
		var ha := y0 + row_h(ya)
		var hb := y0 + row_h(yb)
		var a := Vector3(x0, ha, za)
		var b := Vector3(x1, ha, za)
		var c := Vector3(x1, hb, zb)
		var d := Vector3(x0, hb, zb)
		var n := (d - a).cross(b - a).normalized()
		if n.y < 0.0:
			n = -n
		for v in [a, b, c, a, c, d]:
			st.set_normal(n)
			st.add_vertex(v)
	return st.commit()


## Пол — одна сплошная поверхность с рисунком (плиты, доски, булыжник, земля — по уровню), не по клеткам:
## сетку видно только там, где она нужна (наведение, куда можно шагнуть).
func _build_floor() -> void:
	var cols := _cols("floor", ["#4c463e", "#3f3a33"])
	var styles := {"flagstone": 0, "planks": 1, "cobble": 2, "dirt": 3, "marble": 4}
	var style := int(styles.get(str(_biome.get("floor_style", "flagstone")), 0))
	var slab := MeshInstance3D.new()
	slab.mesh = floor_mesh(FLOOR_Y)
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = FLOOR_SHADER
	mat.shader = sh
	mat.set_shader_parameter("col_a", cols[0])
	mat.set_shader_parameter("col_b", cols[1])
	mat.set_shader_parameter("style", style)
	mat.set_shader_parameter("tex", _stone_texture())
	slab.material_override = mat
	add_child(slab)
	# земля пещеры за краем карты
	var ground := MeshInstance3D.new()
	var gm := PlaneMesh.new()
	gm.size = Vector2(w * TILE + 30.0, h * TILE + 30.0)
	ground.mesh = gm
	var gmat := StandardMaterial3D.new()
	var rc := _cols("rock", ["#2f2a26", "#3d352d"])
	gmat.albedo_color = Color(0, 0, 0)   # земля за краем карты — чёрная
	gmat.albedo_texture = _stone_texture()
	gmat.uv1_scale = Vector3(18, 18, 18)
	gmat.roughness = 0.95
	ground.material_override = gmat
	ground.position = Vector3(0, 0.02, 0)
	add_child(ground)


var _stone: NoiseTexture2D


## Шум «камня»: светлые и тёмные пятна, чтобы пол и скалы не были пластиком.
func _stone_texture() -> NoiseTexture2D:
	if _stone == null:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_CELLULAR
		n.frequency = 0.035
		n.fractal_type = FastNoiseLite.FRACTAL_FBM
		n.fractal_octaves = 3
		_stone = NoiseTexture2D.new()
		_stone.width = 256
		_stone.height = 256
		_stone.seamless = true
		_stone.noise = n
		var g := Gradient.new()
		g.set_color(0, Color(0.72, 0.72, 0.72))
		g.set_color(1, Color(1.08, 1.06, 1.04))
		_stone.color_ramp = g
	return _stone


## Сетка клеток шейдером: видна вокруг курсора и целиком — при выборе цели.
func _build_grid() -> void:
	var plane := MeshInstance3D.new()
	plane.mesh = floor_mesh(0.0)   # сетка лежит на той же поверхности, что и пол (с пандусами)
	var sh := Shader.new()
	sh.code = GRID_SHADER
	_grid_mat = ShaderMaterial.new()
	_grid_mat.shader = sh
	_grid_mat.set_shader_parameter("tile", TILE)
	_grid_mat.set_shader_parameter("size_cells", Vector2(w, h))
	plane.material_override = _grid_mat
	plane.position = Vector3(0, FLOOR_Y + 0.004, 0)
	add_child(plane)


const GRID_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform vec2 hover = vec2(-100.0, -100.0);
uniform float tile = 0.86;
uniform vec2 size_cells = vec2(11.0, 8.0);
uniform float all_strength = 0.0;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	vec2 c = lp.xz / tile + size_cells * 0.5;
	vec2 f = fract(c);
	float edge = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
	float line = 1.0 - smoothstep(0.0, 0.035, edge);
	float d = length(c - (hover + vec2(0.5)));
	float near_cursor = 1.0 - smoothstep(1.0, 2.8, d);
	ALBEDO = vec3(1.0, 0.86, 0.55);
	ALPHA = line * max(near_cursor * 0.5, all_strength * 0.3);
}
"""


## Показать сетку целиком (когда выбрана цель).
func set_grid_all(on: bool) -> void:
	_grid_all_target = 1.0 if on else 0.0


# ---------------------------------------------------------------- скалы, колонны, факелы, декор

## Скалы карты, кольцо скал вокруг поля, колонны, факелы и декор биома.
## cells — скалы, low — низкая кладка (не пройти, но выстрел пропускает: рисуется кирпичной оградкой по пояс).
func set_terrain(cells: Array, low: Array = []) -> void:
	if _terrain != null:
		_terrain.queue_free()
		_terrain = null
	for t in torches:
		if is_instance_valid(t[0]):
			(t[0] as Node).queue_free()
	torches.clear()
	_terrain = Node3D.new()
	add_child(_terrain)
	_wall_h.clear()
	_torch_nodes.clear()
	_fog_nodes.clear()
	var rock := {}
	for c in cells:
		rock[c] = true
	# кольцо снаружи поля — стены пещеры (только для вида)
	var ring := {}
	for k in [1, 2]:
		for x in range(-k, w + k):
			ring[Vector2i(x, -k)] = k
			ring[Vector2i(x, h + k - 1)] = k
		for y in range(-k, h + k):
			ring[Vector2i(-k, y)] = k
			ring[Vector2i(w + k - 1, y)] = k
	var rng := RandomNumberGenerator.new()
	rng.seed = w * 977 + h * 31 + cells.size()
	var rcols := _cols("rock", ["#2f2a26", "#3d352d"])
	var pillars: Array = []
	var all_walls := rock.duplicate()
	for c in ring.keys():
		all_walls[c] = true
	# стены — ровные блоки одной высоты, впритык друг к другу (как кладка, а не россыпь булыжников);
	# все высокие: что закрывает выстрел, то и выглядит высоким. Ближние к камере не срезаются —
	# вокруг фигурок они становятся решётчато-прозрачными (шейдер, set_cutouts).
	var blocks: Array = []
	for c in all_walls.keys():
		var lonely := rock.has(c) and not ring.has(c)
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if all_walls.has(c + d):
				lonely = false
		if lonely:
			pillars.append(c)
			continue
		_wall_h[c] = WALL_H / TILE
		blocks.append(c)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	var bm := BoxMesh.new()
	bm.size = Vector3(TILE, WALL_H, TILE)
	mm.mesh = bm
	mm.instance_count = blocks.size()
	for i in blocks.size():
		var c: Vector2i = blocks[i]
		var fh := floor_h(c)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(1, (WALL_H + 1.6) / WALL_H, 1)), Vector3(cx(c.x), FLOOR_Y - 0.02 + fh + WALL_H * 0.5 - 0.8, cz(c.y))))
		var col: Color = (rcols[0] as Color).lerp(rcols[1], rng.randf()) * rng.randf_range(0.94, 1.06)
		col.a = 1.0
		mm.set_instance_color(i, col)
		# с каких сторон к стене выходит пол: только там на верхней грани узкая кромка кладки, середина — тьма
		var mask := 0
		if _floor(rock, c + Vector2i(0, -1)):
			mask |= 1
		if _floor(rock, c + Vector2i(0, 1)):
			mask |= 2
		if _floor(rock, c + Vector2i(-1, 0)):
			mask |= 4
		if _floor(rock, c + Vector2i(1, 0)):
			mask |= 8
		# пол только по диагонали — на этом углу кромка замыкается квадратиком (иначе бурый разрыв)
		var diag := 0
		var k := 1
		for dd in [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]:
			if _floor(rock, c + dd):
				diag |= k
			k *= 2
		mm.set_instance_custom_data(i, Color(float(mask) / 15.0, float(diag) / 15.0, 0, 0))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	_wall_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = WALL_SHADER
	_wall_mat.shader = sh
	_wall_mat.set_shader_parameter("tex", _stone_texture())
	_wall_mat.set_shader_parameter("brick", 1.0 if str(_biome.get("walls", "rock")) == "brick" else 0.0)
	_wall_mat.set_shader_parameter("tile", TILE)
	_slope_params(_wall_mat)
	mi.material_override = _wall_mat
	_terrain.add_child(mi)
	_build_bricks(blocks, rock, rng, str(_biome.get("walls", "rock")) == "brick", rcols)
	for c in pillars:
		_pillar(c, rcols, rng)
	for c in low:
		_low_wall(c, low, rng)
	_torches_and_decor(rock, all_walls, rng)
	_build_ceiling()
	_ceiling_drips(rock, rng)
	# останки прежних искателей: в каждом тупике и ещё у стен по пути — чем глубже, тем больше
	var spots: Array = _nooks.duplicate()
	var floor_cells: Array = []
	for y in h:
		for x in w:
			var fc := Vector2i(x, y)
			if not rock.has(fc) and (rock.has(fc + Vector2i(1, 0)) or rock.has(fc + Vector2i(-1, 0))):
				floor_cells.append(fc)
	for i in mini(floor_cells.size(), 2 + h / 10):
		spots.append(floor_cells[rng.randi() % floor_cells.size()])
	# плоские останки на полу не рисуем (капитан 23.11): нужна нормальная 3D-модель скелета


## Потолок: виден только снизу (с высоты камеры его нет — грань смотрит вниз), для вида от первого лица.
## Повторяет пол (те же террасы и пандусы), но свой рельеф: неровный камень свода, только вверх от верха стен.
func _build_ceiling() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = w * 131 + h * 7
	noise.frequency = 0.45
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sx := 3
	var sz := 4
	var x0 := cx(0) - TILE * 0.5
	var z0 := cz(0) - TILE * 0.5
	var nx := w * sx
	var nz := h * sz
	var pt := func(i: int, j: int) -> Vector3:
		var x := x0 + float(i) / sx * TILE
		var z := z0 + float(j) / sz * TILE
		var bump := (noise.get_noise_2d(x * 2.0, z * 2.0) * 0.5 + 0.5) * 0.45
		return Vector3(x, FLOOR_Y + WALL_H + 0.01 + row_h(float(j) / sz) + bump, z)
	for j in nz:
		for i in nx:
			var a: Vector3 = pt.call(i, j)
			var b: Vector3 = pt.call(i + 1, j)
			var c: Vector3 = pt.call(i + 1, j + 1)
			var d: Vector3 = pt.call(i, j + 1)
			# обход обратный полу: лицевая сторона смотрит вниз, сверху грань отсекается — потолка не видно
			for v in [a, c, b, a, d, c]:
				st.add_vertex(v)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.16, 0.14, 0.12)
	m.albedo_texture = _stone_texture()
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.roughness = 1.0
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_terrain.add_child(mi)


## С потолка капает: редкие капли в нескольких местах комнаты, падают до пола и уходят под него.
func _ceiling_drips(rock: Dictionary, rng: RandomNumberGenerator) -> void:
	var free: Array = []
	for y in h:
		for x in w:
			if not rock.has(Vector2i(x, y)):
				free.append(Vector2i(x, y))
	var n := mini(8, free.size() / 25)
	var drop := CapsuleMesh.new()
	drop.radius = 0.012
	drop.height = 0.07
	drop.radial_segments = 6
	drop.rings = 2
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.55, 0.65, 0.75, 0.8)
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.emission_enabled = true
	dm.emission = Color(0.25, 0.3, 0.35)
	dm.roughness = 0.1
	drop.material = dm
	for i in n:
		var c: Vector2i = free[rng.randi() % free.size()]
		var p := CPUParticles3D.new()
		p.mesh = drop
		p.amount = 1
		p.lifetime = rng.randf_range(2.2, 4.0)
		p.direction = Vector3.DOWN
		p.spread = 0.0
		p.initial_velocity_min = 0.0
		p.initial_velocity_max = 0.0
		p.gravity = Vector3(0, -9.8, 0)
		p.preprocess = rng.randf() * 3.0
		p.local_coords = false
		p.position = cell_pos(c) + Vector3(rng.randf_range(-0.25, 0.25), WALL_H - 0.05, rng.randf_range(-0.25, 0.25))
		_terrain.add_child(p)


func _floor(rock: Dictionary, c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < w and c.y < h and not rock.has(c)


## Камень с гранями: сфера, искажённая шумом, с плоскими нормалями; низ срезан, чтобы стоял.
static func rock_mesh(seed_: int) -> ArrayMesh:
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 9
	sm.rings = 6
	var arr := sm.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var noise := FastNoiseLite.new()
	noise.seed = seed_
	noise.frequency = 1.4
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in idx:
		var v := verts[i]
		var p := v * (1.0 + noise.get_noise_3dv(v * 2.0) * 0.5)
		p.y = maxf(p.y, -0.12)
		st.set_uv(Vector2(p.x + p.z, p.y))
		st.add_vertex(p)
	st.generate_normals()
	return st.commit()


## Колонна на одиночной скале: ствол, база и капитель.
func _pillar(c: Vector2i, rcols: Array, rng: RandomNumberGenerator) -> void:
	var col: Color = (rcols[1] as Color).lightened(0.12)
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.albedo_texture = _stone_texture()
	m.uv1_triplanar = true
	m.roughness = 0.85
	var p := cell_pos(c)
	var hh := rng.randf_range(1.4, 1.9)
	var shaft := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = TILE * 0.26
	cm.bottom_radius = TILE * 0.3
	cm.height = hh
	cm.radial_segments = 10
	shaft.mesh = cm
	shaft.material_override = m
	shaft.position = p + Vector3(0, hh / 2.0, 0)
	_terrain.add_child(shaft)
	for yy in [0.08, hh - 0.04]:
		var cap := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(TILE * 0.78, 0.16, TILE * 0.78)
		cap.mesh = bm
		cap.material_override = m
		cap.position = p + Vector3(0, yy, 0)
		_terrain.add_child(cap)


## Низкая кладка: два ряда светлых тёсаных камней по пояс фигурке, сверху плоская плита — видно, что поверх стреляют.
func _low_wall(c: Vector2i, low: Array, rng: RandomNumberGenerator) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("#8a7a66")
	m.albedo_texture = _stone_texture()
	m.uv1_triplanar = true
	m.roughness = 0.9
	var p := cell_pos(c)
	# кладка тянется к соседней кладке, чтобы ряд выглядел одной стенкой
	var along_x := low.has(c + Vector2i(1, 0)) or low.has(c + Vector2i(-1, 0)) or not (low.has(c + Vector2i(0, 1)) or low.has(c + Vector2i(0, -1)))
	for row in 2:
		for k in 2:
			var b := MeshInstance3D.new()
			var bm := BoxMesh.new()
			var lx := TILE * rng.randf_range(0.46, 0.52)
			bm.size = Vector3(lx, 0.17, TILE * 0.42) if along_x else Vector3(TILE * 0.42, 0.17, lx)
			b.mesh = bm
			var col := m.duplicate() as StandardMaterial3D
			col.albedo_color = m.albedo_color * rng.randf_range(0.85, 1.12)
			col.albedo_color.a = 1.0
			b.material_override = col
			var shift := (k - 0.5) * TILE * 0.5 + (TILE * 0.12 if row == 1 else 0.0) - TILE * 0.06
			var off := Vector3(shift, 0, 0) if along_x else Vector3(0, 0, shift)
			b.position = p + off + Vector3(0, FLOOR_Y + 0.09 + row * 0.18, 0)
			b.rotation.y = rng.randf_range(-0.05, 0.05)
			_terrain.add_child(b)
	var cap := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(TILE * 1.0, 0.06, TILE * 0.5) if along_x else Vector3(TILE * 0.5, 0.06, TILE * 1.0)
	cap.mesh = cm
	var capm := m.duplicate() as StandardMaterial3D
	capm.albedo_color = Color("#a49480")
	cap.material_override = capm
	cap.position = p + Vector3(0, FLOOR_Y + 0.39, 0)
	_terrain.add_child(cap)
	_wall_h[c] = 0.4


## Факелы — на задних и боковых стенах, лицом к полу; декор биома — у стен; паутина — в углах; капли.
func _torches_and_decor(rock: Dictionary, walls: Dictionary, rng: RandomNumberGenerator) -> void:
	var faces: Array = []  # [клетка стены, направление к полу]
	for c in walls.keys():
		for d in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0)]:
			if _floor(rock, c + d) and _tall(c):
				faces.append([c, d])
				break
	# порядок детерминирован: по клетке
	faces.sort_custom(func(a, b): return a[0].y * 100 + a[0].x < b[0].y * 100 + b[0].x)
	var placed: Array = []
	var budget := clampi(int((w * h) / 22.0), 4, 18)
	var order := range(faces.size())
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = order[i]
		order[i] = order[j]
		order[j] = tmp
	var shadows := 0
	for k in order:
		if torches.size() >= budget:
			break
		var f: Array = faces[k]
		var c: Vector2i = f[0]
		var ok := true
		for p in placed:
			if RulesUtil.dist(p, c) < 4:
				ok = false
				break
		if not ok:
			continue
		placed.append(c)
		_torch(c, f[1], shadows < 3)
		shadows += 1
	# декор биома
	var kinds: Array = _biome.get("decor", ["stalagmites", "cobweb"])
	for k in order:
		var f2: Array = faces[k]
		if placed.has(f2[0]) or rng.randf() > 0.42:
			continue
		_decor_root = _fog_node(f2[0] + f2[1])
		_decor(str(kinds[rng.randi() % kinds.size()]), f2[0], f2[1], rng)
		_decor_root = null
	if bool(_biome.get("drips", false)):
		_drips(faces, rng)


## Высокая скала: на ней можно повесить факел и паутину (низкий передний бортик — нельзя).
func _tall(c: Vector2i) -> bool:
	return float(_wall_h.get(c, 0.0)) >= 1.0


func _face_point(c: Vector2i, d: Vector2i, inset: float) -> Vector3:
	return cell_pos(c) + Vector3(d.x, 0, d.y) * TILE * inset


var _flame_tex: GradientTexture2D


## Живое пламя факела: язычки-частицы снизу вверх (жёлто-белое ядро, оранжевое тело, красный дымный край),
## складываются светом (аддитивно), плюс редкие искры. Узел колеблется по высоте вместе со светом.
func _torch_flame(col: Color) -> Node3D:
	if _flame_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.add_point(0.45, Color(1, 1, 1, 0.55))
		g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0))
		_flame_tex = GradientTexture2D.new()
		_flame_tex.gradient = g
		_flame_tex.fill = GradientTexture2D.FILL_RADIAL
		_flame_tex.fill_from = Vector2(0.5, 0.5)
		_flame_tex.fill_to = Vector2(1.0, 0.5)
		_flame_tex.width = 64
		_flame_tex.height = 64
	var holder := Node3D.new()
	var fire := CPUParticles3D.new()
	fire.amount = 40
	fire.lifetime = 0.7
	fire.local_coords = false
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fire.emission_sphere_radius = 0.04
	fire.direction = Vector3.UP
	fire.spread = 8.0
	fire.gravity = Vector3(0, 0.9, 0)
	fire.initial_velocity_min = 0.25
	fire.initial_velocity_max = 0.45
	fire.damping_min = 0.4
	fire.damping_max = 0.8
	fire.scale_amount_min = 0.7
	fire.scale_amount_max = 1.2
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.55))
	sc.add_point(Vector2(0.25, 1.0))
	sc.add_point(Vector2(1, 0.1))
	fire.scale_amount_curve = sc
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.7, 0.3, 0.75))   # без белого ядра: свечение не раздувает пламя в пятно
	ramp.add_point(0.25, Color(1.0, 0.55, 0.15, 0.7).lerp(col, 0.4))
	ramp.add_point(0.6, Color(0.95, 0.32, 0.06, 0.7).lerp(col, 0.25))
	ramp.set_color(ramp.get_point_count() - 1, Color(0.25, 0.08, 0.04, 0.0))
	fire.color_ramp = ramp
	var qm := QuadMesh.new()
	qm.size = Vector2(0.2, 0.27)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fm.vertex_color_use_as_albedo = true
	fm.albedo_texture = _flame_tex
	fm.cull_mode = BaseMaterial3D.CULL_DISABLED
	qm.material = fm
	fire.mesh = qm
	holder.add_child(fire)
	# яркое ядро у фитиля
	var core := MeshInstance3D.new()
	var cm := SphereMesh.new()
	cm.radius = 0.028
	cm.height = 0.07
	core.mesh = cm
	var corem := StandardMaterial3D.new()
	corem.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	corem.albedo_color = Color(1.0, 0.93, 0.7)
	corem.emission_enabled = true
	corem.emission = Color(1.0, 0.75, 0.35)
	corem.emission_energy_multiplier = 5.0
	core.material_override = corem
	core.position.y = 0.02
	core.visible = false   # яркий шарик у фитиля выглядел жёлтой точкой — пламя без него
	# искры
	var sparks := CPUParticles3D.new()
	sparks.amount = 5
	sparks.lifetime = 1.1
	sparks.local_coords = false
	sparks.direction = Vector3.UP
	sparks.spread = 25.0
	sparks.initial_velocity_min = 0.3
	sparks.initial_velocity_max = 0.7
	sparks.gravity = Vector3(0, 0.3, 0)
	var spm := SphereMesh.new()
	spm.radius = 0.008
	spm.height = 0.016
	var spmat := StandardMaterial3D.new()
	spmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spmat.albedo_color = Color(1.0, 0.7, 0.3)
	spmat.emission_enabled = true
	spmat.emission = Color(1.0, 0.6, 0.2)
	spmat.emission_energy_multiplier = 4.0
	spm.material = spmat
	sparks.mesh = spm
	sparks.position.y = 0.12
	holder.add_child(sparks)
	return holder


## Факел: древко из стены, пламя, искры и живой свет (у первых трёх — тени).
func _torch(c: Vector2i, d: Vector2i, shadow: bool) -> void:
	var col := Color(str(_biome.get("torch", "#ffa04a")))
	var holder := Node3D.new()   # весь факел одним узлом: в непроглядной тьме его прячет туман
	holder.set_meta("cell", c + d)
	holder.set_meta("wall", c)
	_terrain.add_child(holder)
	var base := _face_point(c, d, 0.56) + Vector3(0, 0.62, 0)
	# железный кронштейн: от глубины скалы до факела — факел всегда держится за камень
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.12, 0.11, 0.1)
	iron.metallic = 0.7
	iron.roughness = 0.5
	var arm_from := _face_point(c, d, 0.18) + Vector3(0, 0.55, 0)
	var arm_to := base + Vector3(0, -0.12, 0)
	var arm := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(0.035, 0.035, arm_from.distance_to(arm_to))
	arm.mesh = am
	arm.material_override = iron
	arm.transform = Transform3D(Basis.looking_at((arm_to - arm_from).normalized(), Vector3.UP), (arm_from + arm_to) / 2.0)
	holder.add_child(arm)
	var cup := MeshInstance3D.new()
	var cupm := CylinderMesh.new()
	cupm.top_radius = 0.05
	cupm.bottom_radius = 0.03
	cupm.height = 0.07
	cup.mesh = cupm
	cup.material_override = iron
	cup.position = arm_to + Vector3(0, 0.02, 0)
	holder.add_child(cup)
	var stick := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.035
	cm.bottom_radius = 0.025
	cm.height = 0.38
	stick.mesh = cm
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.25, 0.15, 0.08)
	stick.material_override = wood
	stick.position = base
	stick.rotation = Vector3(d.y * 0.5, 0, -d.x * 0.5)
	holder.add_child(stick)
	var tip := base + Vector3(d.x * 0.1, 0.2, d.y * 0.1)
	var flame := _torch_flame(col)
	flame.position = tip
	holder.add_child(flame)
	var light := OmniLight3D.new()
	light.light_color = col
	light.light_energy = 1.7
	light.omni_range = 4.2
	light.omni_attenuation = 1.3
	light.shadow_enabled = shadow
	light.position = tip + Vector3(d.x * 0.25, 0.1, d.y * 0.25)
	holder.add_child(light)
	_torch_nodes.append(holder)
	torches.append([light, 1.7, randf() * 10.0, flame])


func _m(col: Color, rough: float = 0.8, glow: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = glow
	return m


## Узел для декора одной клетки: прячется туманом, пока ученик её не видел.
func _fog_node(c: Vector2i) -> Node3D:
	var n := Node3D.new()
	n.set_meta("cell", c)
	_terrain.add_child(n)
	_fog_nodes.append(n)
	return n


func _piece(mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	(_decor_root if _decor_root != null else _terrain).add_child(mi)
	return mi


func _box(sx: float, sy: float, sz: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(sx, sy, sz)
	return b


func _cyl(r0: float, r1: float, hh: float, seg: int = 8) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r0
	c.bottom_radius = r1
	c.height = hh
	c.radial_segments = seg
	return c


func _ball(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 10
	s.rings = 6
	return s


## Декор у стены (на полу у её подножия, со стороны клетки пола).
func _decor(kind: String, c: Vector2i, d: Vector2i, rng: RandomNumberGenerator) -> void:
	var foot := _face_point(c, d, 0.42)
	var side := Vector3(d.y, 0, d.x) * rng.randf_range(-0.2, 0.2)
	var p := foot + side
	match kind:
		"stalagmites":
			var rm := _m(Color(str((_biome.get("rock", ["#3d352d"]) as Array)[-1])).lightened(0.1), 0.9)
			for i in rng.randi_range(1, 3):
				var hh := rng.randf_range(0.25, 0.7)
				_piece(_cyl(0.0, rng.randf_range(0.06, 0.12), hh, 6), rm, p + Vector3(rng.randf_range(-0.15, 0.15), hh / 2.0, rng.randf_range(-0.1, 0.1)))
		"barrels":
			var wm := _m(Color(0.36, 0.22, 0.1), 0.8)
			_piece(_cyl(0.13, 0.13, 0.32, 10), wm, p + Vector3(0, 0.16, 0))
			if rng.randf() < 0.5:
				_piece(_cyl(0.11, 0.11, 0.28, 10), wm, p + Vector3(0.22, 0.14, 0.05))
		"sacks":
			var sm := _m(Color(0.55, 0.47, 0.32), 0.95)
			for i in 2:
				var s := _piece(_ball(0.13), sm, p + Vector3(i * 0.2 - 0.1, 0.1, 0))
				s.scale = Vector3(1, 0.75, 1)
		"supports":
			# деревянная крепь: две стойки и перекладина вдоль стены
			var wm2 := _m(Color(0.33, 0.21, 0.11), 0.85)
			var along := Vector3(d.y, 0, d.x).abs() if d.y != 0 else Vector3(0, 0, 1)
			if d.y != 0:
				along = Vector3(1, 0, 0)
			var base := _face_point(c, d, 0.46)
			for sgn in [-1.0, 1.0]:
				_piece(_box(0.08, 1.1, 0.08), wm2, base + along * sgn * TILE * 0.42 + Vector3(0, 0.55, 0))
			var beam := _piece(_box(0.08, 0.08, 0.08), wm2, base + Vector3(0, 1.08, 0))
			beam.scale = Vector3(1, 1, 1) + along * (TILE * 0.95 / 0.08 - 1.0)
		"shelves":
			var sh := _m(Color(0.3, 0.19, 0.1), 0.8)
			var base2 := _face_point(c, d, 0.48)
			var shelf := _piece(_box(TILE * 0.85, 1.0, 0.18), sh, base2 + Vector3(0, 0.5, 0))
			if d.x != 0:
				shelf.rotation.y = PI / 2.0
			for row in 3:
				for b in 5:
					var bc := Color.from_hsv(rng.randf(), 0.5, rng.randf_range(0.25, 0.5))
					var book := _piece(_box(0.07, 0.2, 0.12), _m(bc, 0.7), base2 + Vector3(0, 0.18 + row * 0.3, 0))
					var offs := (b - 2) * 0.13
					book.position += Vector3(offs, 0, 0) if d.y != 0 else Vector3(0, 0, offs)
					book.position += Vector3(d.x, 0, d.y) * 0.05
		"books":
			for i in rng.randi_range(2, 4):
				var bc2 := Color.from_hsv(rng.randf(), 0.45, rng.randf_range(0.3, 0.55))
				_piece(_box(0.26, 0.06, 0.18), _m(bc2, 0.7), p + Vector3(0, 0.03 + i * 0.06, 0), Vector3(0, rng.randf() * 0.6, 0))
		"candles":
			for i in rng.randi_range(2, 4):
				var hh2 := rng.randf_range(0.12, 0.3)
				var cp := p + Vector3(rng.randf_range(-0.18, 0.18), 0, rng.randf_range(-0.1, 0.1))
				_piece(_cyl(0.03, 0.035, hh2), _m(Color(0.9, 0.85, 0.72), 0.6), cp + Vector3(0, hh2 / 2.0, 0))
				_piece(_ball(0.025), _m(Color(1.0, 0.7, 0.3), 0.2, 6.0), cp + Vector3(0, hh2 + 0.03, 0))
		"banners":
			var bm := _m(Color(0.45, 0.06, 0.08), 0.9)
			var ban := _piece(_box(0.4, 0.9, 0.02), bm, _face_point(c, d, 0.5) + Vector3(0, 0.75, 0))
			if d.x != 0:
				ban.rotation.y = PI / 2.0
		"bones":
			var bone := _m(Color(0.86, 0.83, 0.74), 0.7)
			_piece(_ball(0.08), bone, p + Vector3(0, 0.07, 0))
			for i in 3:
				_piece(_cyl(0.015, 0.015, 0.22), bone, p + Vector3(rng.randf_range(-0.2, 0.2), 0.02, rng.randf_range(-0.12, 0.12)), Vector3(PI / 2.0, rng.randf() * TAU, 0))
		"coffins":
			var cm2 := _m(Color(0.2, 0.13, 0.08), 0.8)
			var cof := _piece(_box(0.32, 0.18, 0.7), cm2, p + Vector3(0, 0.09, 0))
			if d.y != 0:
				cof.rotation.y = PI / 2.0
		"mushrooms":
			var glow := Color.from_hsv(rng.randf_range(0.35, 0.55), 0.7, 1.0)
			for i in rng.randi_range(2, 4):
				var hh3 := rng.randf_range(0.1, 0.3)
				var mp := p + Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.12, 0.12))
				_piece(_cyl(0.025, 0.035, hh3), _m(Color(0.85, 0.82, 0.7), 0.8), mp + Vector3(0, hh3 / 2.0, 0))
				var cap := _piece(_ball(rng.randf_range(0.06, 0.11)), _m(glow, 0.4, 2.2), mp + Vector3(0, hh3, 0))
				cap.scale = Vector3(1, 0.45, 1)
		"roots":
			var rm2 := _m(Color(0.25, 0.18, 0.1), 0.9)
			for i in 3:
				_piece(_cyl(0.015, 0.03, rng.randf_range(0.5, 1.0)), rm2, _face_point(c, d, 0.5) + Vector3(rng.randf_range(-0.3, 0.3), 0.5, 0), Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4)))
		"crystals":
			var cc := Color.from_hsv(rng.randf_range(0.72, 0.85), 0.6, 1.0)
			for i in rng.randi_range(2, 4):
				var hh4 := rng.randf_range(0.2, 0.6)
				_piece(_cyl(0.0, rng.randf_range(0.04, 0.08), hh4, 5), _m(cc, 0.15, 2.5), p + Vector3(rng.randf_range(-0.15, 0.15), hh4 / 2.0, 0), Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4)))
		"eyes":
			var ep := _face_point(c, d, 0.5) + Vector3(0, rng.randf_range(0.5, 1.0), 0)
			_piece(_ball(0.07), _m(Color(1.0, 0.85, 0.4), 0.2, 5.0), ep)
			_piece(_ball(0.03), _m(Color(0.02, 0.0, 0.03), 0.2), ep + Vector3(d.x, 0, d.y) * 0.06)
		"cracks":
			var lc := _m(Color(1.0, 0.4, 0.1), 0.5, 4.0)
			_piece(_box(0.5, 0.02, 0.05), lc, p + Vector3(0, 0.01, 0), Vector3(0, rng.randf() * TAU, 0))
			_piece(_box(0.3, 0.02, 0.04), lc, p + Vector3(0.1, 0.01, 0.1), Vector3(0, rng.randf() * TAU, 0))
		"anvils":
			var am := _m(Color(0.22, 0.22, 0.24), 0.35)
			am.metallic = 0.8
			_piece(_box(0.18, 0.2, 0.18), am, p + Vector3(0, 0.1, 0))
			_piece(_box(0.4, 0.1, 0.18), am, p + Vector3(0, 0.25, 0))
		"cobweb":
			pass   # паутину не рисуем (капитан 23.11: некрасивая)
		"wall_crystals":
			_wall_crystals(c, d, rng)


## Кристаллы света растут из стены пучком в разные стороны, светятся цветом уровня и чуть освещают проход.
func _wall_crystals(c: Vector2i, d: Vector2i, rng: RandomNumberGenerator) -> void:
	var col := Color(str(_biome.get("torch", "#c8a0ff"))).lerp(Color(0.6, 0.85, 1.0), 0.35)
	var base := _face_point(c, d, 0.02) + Vector3(0, rng.randf_range(0.35, 0.85), 0)
	var out := Vector3(d.x, 0, d.y)
	for i in rng.randi_range(3, 6):
		var hh := rng.randf_range(0.12, 0.34)
		var dir := (out * rng.randf_range(0.5, 1.0) + Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.2, 0.9), rng.randf_range(-0.6, 0.6))).normalized()
		var tip := MeshInstance3D.new()
		tip.mesh = _cyl(0.0, rng.randf_range(0.025, 0.05), hh, 6)
		var m := _m(col, 0.1, 2.2)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color.a = 0.85
		tip.material_override = m
		var up := Vector3.UP
		var basis := Basis.looking_at(dir, up if absf(dir.dot(up)) < 0.95 else Vector3.FORWARD).rotated(Basis.looking_at(dir, up if absf(dir.dot(up)) < 0.95 else Vector3.FORWARD).x, -PI / 2.0)
		tip.transform = Transform3D(basis, base + dir * hh * 0.5)
		(_decor_root if _decor_root != null else _terrain).add_child(tip)
	var light := OmniLight3D.new()
	light.light_color = col
	light.light_energy = 0.9
	light.omni_range = 2.0
	light.position = base + out * 0.25
	(_decor_root if _decor_root != null else _terrain).add_child(light)


## Останки искателя: череп, рёбра, кости, ржавый меч или топор, щит, шлем, дорожный мешок — лежат на полу.
func _remains(c: Vector2i, rng: RandomNumberGenerator) -> void:
	var p := cell_pos(c) + Vector3(rng.randf_range(-0.15, 0.15), 0.0, rng.randf_range(-0.15, 0.15))
	var bone := _m(Color(0.78, 0.74, 0.62), 0.75)
	var rust := _m(Color(0.36, 0.24, 0.16), 0.6)
	rust.metallic = 0.5
	var cloth := _m(Color(0.25, 0.2, 0.15), 0.95)
	var yaw := rng.randf() * TAU
	var root := Node3D.new()
	root.position = p
	root.rotation.y = yaw
	_terrain.add_child(root)
	root.set_meta("cell", c)
	_fog_nodes.append(root)
	var put := func(mesh: Mesh, mat: Material, at: Vector3, rot: Vector3 = Vector3.ZERO) -> void:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.position = at
		mi.rotation = rot
		root.add_child(mi)
	# скелет лежит на боку: череп, позвоночник, рёбра, кости рук и ног
	put.call(_ball(0.065), bone, Vector3(0.22, 0.06, 0.0))
	put.call(_ball(0.03), _m(Color(0.05, 0.04, 0.03)), Vector3(0.27, 0.075, 0.035))
	put.call(_cyl(0.015, 0.015, 0.3, 5), bone, Vector3(0.03, 0.03, 0.0), Vector3(0, 0, PI / 2.0))
	for i in 4:
		put.call(_box(0.012, 0.012, 0.13), bone, Vector3(0.12 - i * 0.045, 0.045, 0.0), Vector3(0.25, 0, 0))
	for s in [-1.0, 1.0]:
		put.call(_cyl(0.012, 0.01, 0.22, 5), bone, Vector3(-0.2, 0.015, s * 0.06), Vector3(0, rng.randf_range(-0.4, 0.4), PI / 2.0))
		put.call(_cyl(0.01, 0.009, 0.17, 5), bone, Vector3(0.12, 0.015, s * 0.14), Vector3(PI / 2.0, rng.randf_range(-0.8, 0.8), 0))
	match rng.randi() % 3:
		0:   # ржавый меч
			put.call(_box(0.04, 0.01, 0.42), rust, Vector3(0.0, 0.012, 0.22), Vector3(0, 0.7, 0))
			put.call(_box(0.13, 0.02, 0.02), rust, Vector3(-0.12, 0.015, 0.08), Vector3(0, 0.7, 0))
		1:   # топор
			put.call(_cyl(0.012, 0.012, 0.42, 5), _m(Color(0.3, 0.2, 0.11)), Vector3(-0.05, 0.014, 0.2), Vector3(PI / 2.0, 0.4, 0))
			put.call(_box(0.12, 0.015, 0.09), rust, Vector3(0.03, 0.018, 0.37), Vector3(0, 0.4, 0))
		_:   # круглый щит
			put.call(_cyl(0.15, 0.15, 0.025, 12), _m(Color(0.33, 0.22, 0.12)), Vector3(-0.05, 0.015, -0.2))
			put.call(_ball(0.03), rust, Vector3(-0.05, 0.03, -0.2))
	if rng.randf() < 0.6:   # шлем откатился
		var hm := SphereMesh.new()
		hm.radius = 0.08
		hm.height = 0.08
		hm.is_hemisphere = true
		put.call(hm, rust, Vector3(0.33, 0.0, -0.15), Vector3(0.3, 0, 0.4))
	if rng.randf() < 0.5:   # дорожный мешок
		put.call(_ball(0.1), cloth, Vector3(-0.3, 0.07, -0.12))
		put.call(_box(0.12, 0.02, 0.03), cloth, Vector3(-0.3, 0.15, -0.12))


## Паутина — только в углу между двумя высокими скалами, натянута наискось от одной к другой.
func _corner_web(c: Vector2i, d: Vector2i) -> bool:
	for side in [Vector2i(d.y, d.x), Vector2i(-d.y, -d.x)]:
		var n: Vector2i = c + d + side
		if _tall(n) and _tall(c):
			return true
	return false


## Паутина в проёме стены: полупрозрачная плоскость с нарисованной сетью.
func _cobweb(c: Vector2i, d: Vector2i) -> void:
	var side := Vector2i.ZERO
	for sd in [Vector2i(d.y, d.x), Vector2i(-d.y, -d.x)]:
		if _tall(c + d + sd):
			side = sd
	if side == Vector2i.ZERO or not _tall(c):
		return  # нет угла — паутине не за что держаться
	var web := MeshInstance3D.new()
	var pm := QuadMesh.new()
	pm.size = Vector2(0.8, 0.8)
	web.mesh = pm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_texture = _web_texture()
	m.albedo_color = Color(0.9, 0.9, 0.9, 0.55)
	web.material_override = m
	# угол: между гранью стены c (к полу d) и гранью соседней стены (c + d + side), сеть — по диагонали
	var corner := cell_pos(c) + Vector3(d.x + side.x, 0, d.y + side.y) * TILE * 0.5
	var out := Vector3(d.x - side.x, 0, d.y - side.y).normalized()   # из угла к середине клетки пола
	web.position = corner + Vector3(0, 0.8, 0) + out * 0.2
	web.basis = Basis.looking_at(out, Vector3.UP)
	_terrain.add_child(web)
	web.set_meta("cell", c + d)
	_fog_nodes.append(web)


var _web: ImageTexture


func _web_texture() -> ImageTexture:
	if _web != null:
		return _web
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var center := Vector2(4, 4)
	for k in 7:
		var ang := k * PI / 12.0
		var dir := Vector2(cos(ang), sin(ang))
		for t in 160:
			var q: Vector2 = center + dir * t
			if q.x < 128 and q.y < 128:
				img.set_pixelv(Vector2i(q), Color(1, 1, 1, 0.9))
	for r in [20, 38, 58, 80, 104]:
		for s in 200:
			var a := s / 200.0 * PI / 2.0
			var q2: Vector2 = center + Vector2(cos(a), sin(a)) * (float(r) + sin(a * 6.0) * 2.0)
			if q2.x < 128 and q2.y < 128:
				img.set_pixelv(Vector2i(q2), Color(1, 1, 1, 0.75))
	_web = ImageTexture.create_from_image(img)
	return _web


## Капли с потолка у стен.
func _drips(faces: Array, rng: RandomNumberGenerator) -> void:
	var n := mini(6, faces.size())
	for i in n:
		var f: Array = faces[rng.randi() % faces.size()]
		var e := CPUParticles3D.new()
		e.amount = 2
		e.lifetime = 1.6
		e.explosiveness = 0.0
		e.randomness = 0.8
		e.position = _face_point(f[0], f[1], 0.35) + Vector3(0, 2.4, 0)
		e.direction = Vector3.DOWN
		e.spread = 2.0
		e.initial_velocity_min = 0.1
		e.initial_velocity_max = 0.3
		e.gravity = Vector3(0, -3.2, 0)
		var sm := _ball(0.018)
		sm.material = _m(Color(0.6, 0.75, 0.9), 0.05, 0.6)
		e.mesh = sm
		_terrain.add_child(e)


# ---------------------------------------------------------------- ходьба, курсор, клетки

## Тьма пещеры: видно то, что видит ученик; где он уже был — в полутьме; остальное — чёрное.
## Покрывало — чёрный ящик высотой со скалу (над полом — тонкий), чтобы не заслонять видимое спереди.
## Туман войны как в стратегиях: вокруг ученика мягкий круг обзора (сквозь стены), снаружи — серая пелена
## (цвета блёклые и темнее); где ученик уже был — пелена светлее. Одна «коробка» над всем полем со шейдером:
## по глубине кадра шейдер находит, где на столе этот пиксель, и сереет его по расстоянию до ученика.
func set_fog(visible: Dictionary, from: Vector2i = Vector2i(-99, -99)) -> void:
	_vis = visible
	for c in visible.keys():
		_seen[c] = true
	if _fog_box == null:
		_build_fog_box()
	# маска «где был»: клетка поля — пиксель; линейная выборка размывает края
	for c in _seen.keys():
		var cc: Vector2i = c
		if cc.x >= 0 and cc.y >= 0 and cc.x < w and cc.y < h:
			_seen_img.set_pixel(cc.x, cc.y, Color(1, 1, 1, 1))
	_seen_tex.update(_seen_img)
	# маска «видно сейчас»: только то, до чего прямая линия взгляда (за стенами — темнота)
	_vis_img.fill(Color(0, 0, 0, 1))
	for c in visible.keys():
		var vc: Vector2i = c
		if vc.x >= 0 and vc.y >= 0 and vc.x < w and vc.y < h:
			_vis_img.set_pixel(vc.x, vc.y, Color(1, 1, 1, 1))
	_vis_tex.update(_vis_img)
	# факелы и декор там, где ученик ещё не был, не светятся сквозь тьму и не выдают планировку
	for n in _torch_nodes + _fog_nodes:
		if is_instance_valid(n) and n.has_meta("cell"):
			n.visible = _seen.has(n.get_meta("cell"))
	# туман, лужи, огонь на полу светятся сами — показываем только то, что видно сейчас
	for sc in _surface_nodes.keys():
		if is_instance_valid(_surface_nodes[sc]):
			_surface_nodes[sc].visible = _vis.has(sc)
	if _exit_node != null and is_instance_valid(_exit_node):
		_exit_node.visible = _seen.has(_exit_node.get_meta("cell", Vector2i(-1, -1)))
	if from.x > -50:
		set_fog_center(to_global(cell_pos(from)))


## Радиус круга обзора в клетках (блуждающий факел расширяет): плавно растёт и сжимается.
func set_fog_radius(cells: int) -> void:
	if _fog_box == null:
		return
	var m := _fog_box.material_override as ShaderMaterial
	var want := (float(cells) + 0.5) * TILE
	var cur := float(m.get_shader_parameter("radius"))
	if absf(cur - want) > 0.01:
		create_tween().tween_method(func(v: float): m.set_shader_parameter("radius", v), cur, want, 0.8)


## Центр круга обзора (в мире): стол двигает его вслед за фигуркой ученика плавно.
func set_fog_center(p: Vector3) -> void:
	if _fog_box != null:
		(_fog_box.material_override as ShaderMaterial).set_shader_parameter("center", p)


func _build_fog_box() -> void:
	_seen_img = Image.create(maxi(1, w), maxi(1, h), false, Image.FORMAT_L8)
	_seen_img.fill(Color(0, 0, 0, 1))
	_seen_tex = ImageTexture.create_from_image(_seen_img)
	_vis_img = Image.create(maxi(1, w), maxi(1, h), false, Image.FORMAT_L8)
	_vis_img.fill(Color(0, 0, 0, 1))
	_vis_tex = ImageTexture.create_from_image(_vis_img)
	var sh := Shader.new()
	sh.code = FOG_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.render_priority = -10   # раньше подписей и огня: они остаются яркими поверх пелены
	var corner := to_global(Vector3(cx(0) - TILE * 0.5, 0.0, cz(0) - TILE * 0.5))
	m.set_shader_parameter("rect", Vector4(corner.x, corner.z, w * TILE, h * TILE))
	m.set_shader_parameter("radius", (Balance.SIGHT_RADIUS + 0.5) * TILE)
	m.set_shader_parameter("soft", 1.3 * TILE)
	m.set_shader_parameter("seen_tex", _seen_tex)
	m.set_shader_parameter("vis_tex", _vis_tex)
	var bm := BoxMesh.new()
	bm.size = Vector3((w + 120) * TILE, 8.0, (h + 120) * TILE)   # за картой — чернота при любом отдалении
	_fog_box = MeshInstance3D.new()
	_fog_box.mesh = bm
	_fog_box.material_override = m
	_fog_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fog_box.position = Vector3(0, 3.0 - 0.2, 0)
	add_child(_fog_box)


func is_visible_cell(c: Vector2i) -> bool:
	return _vis.is_empty() or _vis.has(c)


func is_seen_cell(c: Vector2i) -> bool:
	return _seen.is_empty() or _seen.has(c)


## Объёмная кладка: на каждой грани стены, выходящей к полу, — настоящие кирпичи (или тёсаные камни) с зазорами,
## чуть выступающие и неровные. Тёмный блок стены за ними — раствор между ними.
func _build_bricks(blocks: Array, rock: Dictionary, rng: RandomNumberGenerator, brick: bool, rcols: Array) -> void:
	var brick_h := 0.16 if brick else 0.29
	var len_base := 0.32 if brick else 0.46
	var depth := 0.07 if brick else 0.1
	var xforms: Array = []
	var colors: Array = []
	var tint := Color(1.12, 0.92, 0.82) if brick else Color(1.0, 1.0, 1.0)
	for c in blocks:
		for d in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
			if not _floor(rock, c + d):
				continue
			var normal := Vector3(d.x, 0, d.y)
			var along := Vector3(absf(d.y), 0, absf(d.x))
			var face := Vector3(cx(c.x), 0, cz(c.y)) + normal * (TILE * 0.5)
			# кладка начинается от пола перед стеной (на границе рядов — его высота там) и доходит до верха стены
			var base := row_h(float(c.y) + (1.0 if d.y > 0 else (0.0 if d.y < 0 else 0.5)))
			var rows := int(floor((floor_h(c) + WALL_H - base) / brick_h))
			for r in rows:
				var y := FLOOR_Y - 0.02 + base + (r + 0.5) * brick_h
				var t := -TILE * 0.5 + (len_base * 0.5 if r % 2 == 1 else 0.0) - len_base * rng.randf_range(0.0, 0.4)
				while t < TILE * 0.5:
					var l := len_base * rng.randf_range(0.8, 1.15)
					var a0 := maxf(t, -TILE * 0.5)
					var a1 := minf(t + l, TILE * 0.5)
					if a1 - a0 > 0.06:
						var mid := (a0 + a1) * 0.5
						var size := Vector3(a1 - a0 - 0.018, brick_h - 0.02, depth)
						var basis := Basis(along, normal.cross(along) if false else Vector3.UP, normal)
						basis = Basis(along * size.x, Vector3.UP * size.y, normal * size.z)
						# кирпич выступает из раствора всего на 1–2 см: в полутьме верхние грани не сливаются в полосы
						var pos := face + along * mid + Vector3(0, y, 0) + normal * (size.z * 0.5 - depth + rng.randf_range(0.008, 0.02))
						xforms.append(Transform3D(basis.rotated(Vector3.UP, 0.0), pos))
						var col: Color = (rcols[0] as Color).lerp(rcols[1], rng.randf()) * rng.randf_range(0.8, 1.25)
						col = Color(col.r * tint.r, col.g * tint.g, col.b * tint.b) * (1.35 if not brick else 1.15)
						col.a = 1.0
						colors.append(col)
					t += l
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = BoxMesh.new()
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, colors[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = BRICK_SHADER
	mat.shader = sh
	mat.set_shader_parameter("tex", _stone_texture())
	_slope_params(mat)
	mi.material_override = mat
	_terrain.add_child(mi)


## Параметры наклона для шейдеров стен и кирпичей (та же формула, что row_h).
func _slope_params(m: ShaderMaterial) -> void:
	m.set_shader_parameter("rise", float(_biome.get("rise", 0.0)))
	m.set_shader_parameter("flat_rows", float(_biome.get("flat_rows", 0)))
	m.set_shader_parameter("rows", float(h))
	m.set_shader_parameter("z_top", to_global(Vector3(0, 0, cz(0) - TILE * 0.5)).z)
	m.set_shader_parameter("tile_z", TILE)


const BRICK_SHADER := """
shader_type spatial;
render_mode world_vertex_coords;
uniform sampler2D tex : filter_linear_mipmap, repeat_enable;
uniform float rise = 0.0;
uniform float flat_rows = 0.0;
uniform float rows = 1.0;
uniform float z_top = 0.0;
uniform float tile_z = 0.86;
float rowh(float wz) {
	float yf = (wz - z_top) / tile_z;
	float t = clamp((rows - yf) / max(1.0, rows - flat_rows), 0.0, 1.0);
	float k = t * 3.0;
	float st = floor(k);
	return rise * (min(st, 3.0) + (st < 3.0 ? smoothstep(0.62, 1.0, k - st) : 0.0)) / 3.0;
}
varying vec3 wpos;
varying vec3 tint;
void vertex() {
	VERTEX.y += rowh(VERTEX.z) - rowh(MODEL_MATRIX[3].z);
	wpos = VERTEX;
	tint = COLOR.rgb;
}
void fragment() {
	float n = texture(tex, wpos.xy * 2.2).r * 0.5 + texture(tex, wpos.zy * 2.2).r * 0.5;
	ALBEDO = tint * mix(0.8, 1.15, n);
	ROUGHNESS = 0.9;
}
"""


## Фигурки, которые стены не должны закрывать (ученик и видимые существа): стена между ними и камерой
## становится решётчато-прозрачной. points — мировые позиции ног.
func set_cutouts(points: PackedVector3Array) -> void:
	if _wall_mat == null:
		return
	var arr := PackedVector4Array()
	for i in mini(points.size(), MAX_CUTS):
		var p := points[i]
		arr.append(Vector4(p.x, p.y, p.z, 1.0))
	while arr.size() < MAX_CUTS:
		arr.append(Vector4(0, -100, 0, 0))
	_wall_mat.set_shader_parameter("cuts", arr)


const WALL_SHADER := """
shader_type spatial;
render_mode cull_back, world_vertex_coords, fog_disabled;
uniform float rise = 0.0;
uniform float flat_rows = 0.0;
uniform float rows = 1.0;
uniform float z_top = 0.0;
uniform float tile_z = 0.86;
float rowh(float wz) {
	float yf = (wz - z_top) / tile_z;
	float t = clamp((rows - yf) / max(1.0, rows - flat_rows), 0.0, 1.0);
	float k = t * 3.0;
	float st = floor(k);
	return rise * (min(st, 3.0) + (st < 3.0 ? smoothstep(0.62, 1.0, k - st) : 0.0)) / 3.0;
}

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float brick = 0.0;
uniform float tile = 0.86;
uniform vec4 cuts[24];
varying vec3 wpos;
varying vec3 wnorm;
varying vec3 tint;
varying vec2 center;
varying flat float mask;
varying flat float diag;
void vertex() {
	// на пандусе стена наклоняется вместе с полом: высота вершины — по её строке, а не по центру клетки
	VERTEX.y += rowh(VERTEX.z) - rowh(MODEL_MATRIX[3].z);
	wpos = VERTEX;
	wnorm = normalize(NORMAL);
	center = MODEL_MATRIX[3].xz;
	tint = COLOR.rgb;
	mask = floor(INSTANCE_CUSTOM.r * 15.0 + 0.5);
	diag = floor(INSTANCE_CUSTOM.g * 15.0 + 0.5);
}
// маска округляется здесь: интерполяция даёт 7.9999 вместо 8 — и на краях вылезали ложные кромки (полосы на тёмном верху)
bool bit(float m, float b) { return mod(floor(floor(m + 0.5) / b + 0.01), 2.0) > 0.5; }
void fragment() {
	vec3 bw = abs(wnorm);
	bw /= (bw.x + bw.y + bw.z);
	float n = texture(tex, wpos.zy * 0.9).r * bw.x + texture(tex, wpos.xz * 0.9).r * bw.y + texture(tex, wpos.xy * 0.9).r * bw.z;
	vec3 col = tint * mix(0.78, 1.18, n) * (brick > 0.5 ? 1.0 : 1.35);
	if (wnorm.y > 0.9) {
		// верх: узкая кромка кладки там, где к стене выходит пол; середина массива — тьма (стена тонкая)
		vec2 lp = (wpos.xz - center) / tile + 0.5;
		float rim = 0.16;
		bool edge = (bit(mask, 1.0) && lp.y < rim) || (bit(mask, 2.0) && lp.y > 1.0 - rim)
			|| (bit(mask, 4.0) && lp.x < rim) || (bit(mask, 8.0) && lp.x > 1.0 - rim)
			|| (bit(diag, 1.0) && lp.x < rim && lp.y < rim) || (bit(diag, 2.0) && lp.x > 1.0 - rim && lp.y < rim)
			|| (bit(diag, 4.0) && lp.x < rim && lp.y > 1.0 - rim) || (bit(diag, 8.0) && lp.x > 1.0 - rim && lp.y > 1.0 - rim);
		col = edge ? col * 0.62 : vec3(0.0);
	} else {
		col *= 0.32;   // раствор за объёмными кирпичами
	}
	ALBEDO = col;
	ROUGHNESS = 0.92;
	if (wnorm.y > 0.9 && col.r == 0.0) {
		SPECULAR = 0.0;   // чернота без бликов
		ROUGHNESS = 1.0;
	}
}
"""


const FLOOR_SHADER := """
shader_type spatial;
uniform vec3 col_a : source_color;
uniform vec3 col_b : source_color;
uniform int style = 0;
uniform sampler2D tex : filter_linear_mipmap, repeat_enable;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}
// ячейки Вороного: x — до ближайшего центра, y — до шва, z — номер ячейки
vec3 voronoi(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	float id = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = hash2(i + g);
			float d = length(g + o - f);
			if (d < d1) { d2 = d1; d1 = d; id = dot(i + g, vec2(7.0, 113.0)); }
			else if (d < d2) { d2 = d; }
		}
	}
	return vec3(d1, d2 - d1, fract(sin(id) * 91.7));
}
void fragment() {
	vec2 p = wpos.xz;
	float n = texture(tex, p * 0.35).r;
	vec3 col = mix(col_a, col_b, n);
	float rough = 0.9;
	if (style == 0 || style == 2 || style == 4) {
		// плиты (крупные), булыжник (мелкий), мрамор (крупный, гладкий)
		float sc = style == 2 ? 2.6 : 1.15;
		vec3 v = voronoi(p * sc);
		float seam = 1.0 - smoothstep(0.015, 0.05, v.y);
		col = mix(col_a, col_b, v.z) * mix(0.82, 1.12, n);
		if (style == 2) { col *= 0.9 + 0.2 * (1.0 - v.x); }
		col = mix(col, col * 0.55, seam);
		rough = style == 4 ? 0.35 : 0.88;
	} else if (style == 1) {
		// доски вдоль x: ширина 0.22, стыки в разнобой, волокна
		float row = floor(p.y / 0.22);
		float off = fract(sin(row * 17.3) * 43.1) * 3.0;
		float len = 1.4 + fract(sin(row * 7.7) * 13.3);
		float seam = step(fract(p.y / 0.22), 0.06) + step(fract((p.x + off) / len), 0.015);
		float grain = texture(tex, vec2(p.x * 0.15, p.y * 2.5)).r;
		col = mix(col_a, col_b, fract(sin(row * 3.1 + floor((p.x + off) / len)) * 51.3)) * mix(0.8, 1.15, grain);
		col = mix(col, col * 0.3, clamp(seam, 0.0, 1.0));
		rough = 0.8;
	} else {
		// утоптанная земля с камешками
		vec3 v = voronoi(p * 4.0);
		col = mix(col_a, col_b, texture(tex, p * 0.8).r) * (0.85 + 0.3 * n);
		col = mix(col, col_b * 1.3, (1.0 - smoothstep(0.08, 0.16, v.x)) * step(0.7, v.z));
	}
	ALBEDO = col;
	ROUGHNESS = rough;
}
"""


const FOG_SHADER := """
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D seen_tex : filter_linear;
uniform sampler2D vis_tex : filter_linear;
uniform vec3 center = vec3(0.0);
uniform float radius = 6.0;
uniform float soft = 1.0;
uniform vec4 rect = vec4(0.0, 0.0, 1.0, 1.0);
void fragment() {
	float depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	view.xyz /= view.w;
	// точку чуть ближе к камере: грань стены лежит ровно на границе клеток, иначе пиксели прыгают между ними (полосы)
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz * 0.993, 1.0)).xyz;
	vec2 uv = (world.xz - rect.xy) / rect.zw;
	bool outside = uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0;
	uv = clamp(uv, vec2(0.0), vec2(1.0));
	float seen = outside ? 0.0 : texture(seen_tex, uv).r;
	float vis = outside ? 0.0 : texture(vis_tex, uv).r;
	// круг обзора ещё и мягко гасит дальний край, линия взгляда — стены
	float f = max(1.0 - vis, smoothstep(radius - soft, radius + soft, length(world.xz - center.xz)));
	vec3 c = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	float g = dot(c, vec3(0.299, 0.587, 0.114));
	// где был — приглушённо, где не был — тускло, но формы различимы; за краем карты — чернота
	// туман игры здесь выключен (fog_disabled, иначе за картой бурая дымка) — свою лёгкую дымку внутри карты добавляем сами
	vec3 haze = vec3(0.014, 0.01, 0.008) * smoothstep(0.0, 0.03, g);   // на чёрный верх стен дымку не кладём
	vec3 grey = mix(mix(c, vec3(g), 0.75) * 0.33 + haze, mix(c, vec3(g), 0.5) * 0.62 + haze, seen);
	if (outside) { grey = vec3(0.0); }
	ALBEDO = mix(c, grey, f);
	ALPHA = 1.0;
}
"""


## Подсветка клеток, куда ученик дойдёт в этом ходу.
func show_reachable(cells: Array) -> void:
	if not _seen.is_empty():
		cells = cells.filter(func(c): return _seen.has(c))   # в непроглядную тьму подсветка не выдаёт карту
	while _reach.size() < cells.size():
		var dc := _floor_decal(_puff_texture(), Color(0.6, 0.85, 1.0, 0.12), TILE * 0.95)   # куда шагнуть — мягкое пятно на полу
		add_child(dc)
		_reach.append(dc)
	for i in _reach.size():
		var node: Decal = _reach[i]
		if i < cells.size():
			node.visible = true
			node.position = cell_pos(cells[i]) + Vector3(0, 0.12, 0)
		else:
			node.visible = false


## Наклейка на пол: проецируется вниз и ложится на склон и ступени (выделение, «куда шагнуть»).
func _floor_decal(tex: Texture2D, col: Color, size: float) -> Decal:
	var d := Decal.new()
	d.size = Vector3(size, 0.6, size)
	d.texture_albedo = tex
	d.modulate = col
	d.albedo_mix = 1.0
	d.emission_energy = 0.0
	d.cull_mask = 1
	return d


var _sq_tex: Texture2D = null


## Квадрат с мягкой рамкой — выделение клетки.
func _square_texture() -> Texture2D:
	if _sq_tex != null:
		return _sq_tex
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var e := minf(minf(x, n - 1 - x), minf(y, n - 1 - y)) / float(n)
			var a := 0.35 + 0.65 * (1.0 - smoothstep(0.0, 0.1, e))
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_sq_tex = ImageTexture.create_from_image(img)
	return _sq_tex


## Клетка под точкой стола (в координатах поля) или RulesUtil.INVALID.
func cell_at(local: Vector3) -> Vector2i:
	var x := floori(local.x / TILE + w / 2.0)
	var y := floori(local.z / TILE + h / 2.0)
	if x < 0 or y < 0 or x >= w or y >= h:
		return RulesUtil.INVALID
	return Vector2i(x, y)


func set_hover(c: Vector2i) -> void:
	if _grid_mat != null:
		_grid_mat.set_shader_parameter("hover", Vector2(c) if c != RulesUtil.INVALID else Vector2(-100, -100))
	if c == RulesUtil.INVALID:
		_hover.visible = false
		return
	_hover.visible = true
	_hover.position = cell_pos(c) + Vector3(0, 0.12, 0)


func _label(text: String, pos: Vector3) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 64
	l.pixel_size = 0.004
	l.modulate = Color(0.93, 0.85, 0.66, 0.35)
	l.outline_size = 8
	l.outline_modulate = Color(0, 0, 0, 0.5)
	l.no_depth_test = true
	l.render_priority = 3
	l.rotation_degrees = Vector3(-90, 0, 0)
	l.position = pos
	add_child(l)
	_labels.append(l)


func cx(x: int) -> float:
	return (x - (w - 1) / 2.0) * TILE


func cz(y: int) -> float:
	return (y - (h - 1) / 2.0) * TILE


## Точка на верхней грани тайла (локально).
## Уступы: каменные плиты на ступень выше пола; на них стоят фигурки, поверхности и подсветка.
func _build_ledges() -> void:
	return   # прежние уступы на ступень заменены террасами (row_h)
	if _heights.is_empty():
		return
	var cols := _cols("floor", ["#5a4a3a", "#6a5844"])
	var m := StandardMaterial3D.new()
	m.albedo_color = (cols[0] as Color).darkened(0.05)
	m.albedo_texture = _stone_texture()
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(1.6, 1.6, 1.6)
	m.roughness = 0.9
	for c in _heights.keys():
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(TILE * 1.0, STEP + 0.02, TILE * 1.0)
		b.mesh = bm
		b.material_override = m
		b.position = Vector3(cx(c.x), FLOOR_Y + STEP / 2.0 - 0.01, cz(c.y))
		add_child(b)
		# ступенька к соседнему полу: невысокий клин-полоска, чтобы видно было, что сюда можно подняться
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if not _heights.has(c + d):
				var st := MeshInstance3D.new()
				var sm := BoxMesh.new()
				sm.size = Vector3(TILE * (0.6 if d.x == 0 else 0.16), STEP * 0.5, TILE * (0.6 if d.y == 0 else 0.16))
				st.mesh = sm
				st.material_override = m
				st.position = Vector3(cx(c.x), FLOOR_Y + STEP * 0.25, cz(c.y)) + Vector3(d.x, 0, d.y) * TILE * 0.56
				add_child(st)


## Проход в следующую комнату у края карты: каменная арка в скале; закрыт — решётка, открыт — тёплый свет из глубины.
func set_exit(c: Vector2i, open: bool) -> void:
	if _exit_node != null and is_instance_valid(_exit_node):
		_exit_node.queue_free()
		_exit_node = null
	if c.x < 0 or c.y < 0 or c.x >= w or c.y >= h:
		return
	var n := Node3D.new()
	add_child(n)
	_exit_node = n
	n.set_meta("cell", c)
	# арка — на дальней от поля стороне клетки (там скала кольца), смотрит на поле
	var out := Vector3(0, 0, -1)
	if c.y == h - 1:
		out = Vector3(0, 0, 1)
	elif c.x == 0:
		out = Vector3(-1, 0, 0)
	elif c.x == w - 1:
		out = Vector3(1, 0, 0)
	var base := cell_pos(c) + out * TILE * 0.5
	n.position = base
	n.basis = Basis.looking_at(-out, Vector3.UP)
	var stone := _m(Color(0.42, 0.38, 0.33), 0.85)
	stone.albedo_texture = _stone_texture()
	stone.uv1_triplanar = true
	for sx in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		post.mesh = _box(0.16, 1.5, 0.22)
		post.material_override = stone
		post.position = Vector3(sx * TILE * 0.5, 0.75, 0)
		n.add_child(post)
	var lintel := MeshInstance3D.new()
	lintel.mesh = _box(TILE * 1.25, 0.2, 0.26)
	lintel.material_override = stone
	lintel.position = Vector3(0, 1.55, 0)
	n.add_child(lintel)
	# тьма прохода
	var hole := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(TILE * 0.86, 1.45)
	hole.mesh = qm
	var hm := StandardMaterial3D.new()
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.albedo_color = Color(0.01, 0.01, 0.015)
	hole.material_override = hm
	hole.position = Vector3(0, 0.73, 0.12)
	hole.rotation.y = PI
	n.add_child(hole)
	_door(n, str(_biome.get("door", "iron")), open)


var _entrance_node: Node3D = null


## Дверь, через которую ученик вошёл (капитан 23.11: «нет двери, откуда пришли»): в стене у края карты, ближайшей
## к месту старта. Закрыта, без замка — только вид.
func set_entrance(start: Vector2i, exit_cell: Vector2i) -> void:
	if _entrance_node != null and is_instance_valid(_entrance_node):
		_entrance_node.queue_free()
		_entrance_node = null
	if start.x < 0 or start.y < 0 or start.x >= w or start.y >= h:
		return
	var best := RulesUtil.INVALID
	var best_floor := RulesUtil.INVALID
	var bd := 1.0e9
	for c in _wall_h.keys():
		if c.x < 0 or c.y < 0 or c.x >= w or c.y >= h:
			continue
		if not (c.x == 0 or c.y == 0 or c.x == w - 1 or c.y == h - 1):
			continue
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var f: Vector2i = c + d
			if f.x < 0 or f.y < 0 or f.x >= w or f.y >= h or _wall_h.has(f) or f == exit_cell:
				continue
			# дверь — на стене поперёк края, смотрит в поле (не вдоль края карты)
			if (c.x == 0 or c.x == w - 1) and d.x == 0 and not (c.y == 0 or c.y == h - 1):
				continue
			if (c.y == 0 or c.y == h - 1) and d.y == 0 and not (c.x == 0 or c.x == w - 1):
				continue
			var dd := Vector2(f - start).length() + (50.0 if RulesUtil.dist(f, exit_cell) <= 2 else 0.0)
			if dd < bd:
				bd = dd
				best = c
				best_floor = f
	if best == RulesUtil.INVALID:
		return
	var out := Vector3(best.x - best_floor.x, 0, best.y - best_floor.y)
	var n := Node3D.new()
	add_child(n)
	_entrance_node = n
	n.position = cell_pos(best_floor) + out * (TILE * 0.5 - 0.17)   # створка (z = +0.1 узла) — перед стеной, а не в ней
	n.basis = Basis.looking_at(-out, Vector3.UP)
	var stone := _m(Color(0.42, 0.38, 0.33), 0.85)
	stone.albedo_texture = _stone_texture()
	stone.uv1_triplanar = true
	for sx in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		post.mesh = _box(0.16, 1.5, 0.22)
		post.material_override = stone
		post.position = Vector3(sx * TILE * 0.5, 0.75, 0)
		n.add_child(post)
	var lintel := MeshInstance3D.new()
	lintel.mesh = _box(TILE * 1.25, 0.2, 0.26)
	lintel.material_override = stone
	lintel.position = Vector3(0, 1.55, 0)
	n.add_child(lintel)
	_door(n, str(_biome.get("door", "iron")), false, false)


## Дверь в проходе: железная, деревянная, каменная или рунная плита — по уровню. Заперта — замок на двери;
## ключ найден — створка распахнута, из прохода тёплый свет.
func _door(n: Node3D, style: String, open: bool, lock: bool = true) -> void:
	var wdt := TILE * 0.86
	var hgt := 1.42
	var hinge := Node3D.new()
	hinge.position = Vector3(-wdt * 0.5, 0, 0.1)
	n.add_child(hinge)
	var leaf := Node3D.new()
	leaf.position = Vector3(wdt * 0.5, 0, 0)
	hinge.add_child(leaf)
	var iron := _m(Color(0.12, 0.12, 0.13), 0.35)
	iron.metallic = 0.85
	match style:
		"wood":
			var wood := _m(Color(0.33, 0.2, 0.11), 0.85)
			wood.albedo_texture = _stone_texture()
			for i in 5:
				var plank := MeshInstance3D.new()
				plank.mesh = _box(wdt / 5.0 - 0.012, hgt, 0.06)
				var pm := wood.duplicate() as StandardMaterial3D
				pm.albedo_color = wood.albedo_color * randf_range(0.85, 1.1)
				plank.material_override = pm
				plank.position = Vector3(-wdt * 0.5 + (i + 0.5) * wdt / 5.0, hgt * 0.5, 0)
				leaf.add_child(plank)
			for yy in [0.3, 1.1]:
				var band := MeshInstance3D.new()
				band.mesh = _box(wdt, 0.07, 0.075)
				band.material_override = iron
				band.position = Vector3(0, yy, 0)
				leaf.add_child(band)
		"stone":
			var st := _m(Color(0.4, 0.39, 0.37), 0.95)
			st.albedo_texture = _stone_texture()
			st.uv1_triplanar = true
			var slab := MeshInstance3D.new()
			slab.mesh = _box(wdt, hgt, 0.12)
			slab.material_override = st
			slab.position = Vector3(0, hgt * 0.5, 0)
			leaf.add_child(slab)
			var frame := _m(Color(0.3, 0.29, 0.27), 0.95)
			for yy in [0.12, hgt - 0.12]:
				var rim := MeshInstance3D.new()
				rim.mesh = _box(wdt * 0.9, 0.05, 0.14)
				rim.material_override = frame
				rim.position = Vector3(0, yy, 0)
				leaf.add_child(rim)
		"rune":
			var dark := _m(Color(0.08, 0.06, 0.1), 0.6)
			var slab2 := MeshInstance3D.new()
			slab2.mesh = _box(wdt, hgt, 0.1)
			slab2.material_override = dark
			slab2.position = Vector3(0, hgt * 0.5, 0)
			leaf.add_child(slab2)
			var rc := Color(str(_biome.get("torch", "#c080ff")))
			var ring := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 0.17
			tm.outer_radius = 0.2
			ring.mesh = tm
			ring.material_override = _m(rc, 0.2, 3.0)
			ring.rotation.x = PI / 2.0
			ring.position = Vector3(0, hgt * 0.55, 0.06)
			leaf.add_child(ring)
			var glow := OmniLight3D.new()
			glow.light_color = rc
			glow.light_energy = 0.8 if not open else 0.2
			glow.omni_range = 1.6
			glow.position = Vector3(0, hgt * 0.55, 0.35)
			leaf.add_child(glow)
		_:
			var plate := MeshInstance3D.new()
			plate.mesh = _box(wdt, hgt, 0.07)
			plate.material_override = iron
			plate.position = Vector3(0, hgt * 0.5, 0)
			leaf.add_child(plate)
			for ry in 4:
				for rx in 3:
					var rivet := MeshInstance3D.new()
					rivet.mesh = _ball(0.018)
					rivet.material_override = iron
					rivet.position = Vector3((rx - 1) * wdt * 0.32, 0.2 + ry * 0.33, 0.045)
					leaf.add_child(rivet)
	# ручка-кольцо
	var handle := MeshInstance3D.new()
	var hm2 := TorusMesh.new()
	hm2.inner_radius = 0.035
	hm2.outer_radius = 0.05
	handle.mesh = hm2
	handle.material_override = iron
	handle.rotation.x = PI / 2.0
	handle.position = Vector3(wdt * 0.3, hgt * 0.48, 0.07)
	leaf.add_child(handle)
	if open:
		hinge.rotation.y = deg_to_rad(-105.0)   # створка распахнута внутрь прохода
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.75, 0.45)
		light.light_energy = 2.4
		light.omni_range = 3.5
		light.position = Vector3(0, 0.8, -0.3)
		n.add_child(light)
	elif lock:
		# висячий замок: заперто, нужен ключ
		var gold := _m(Color(0.85, 0.65, 0.22), 0.3)
		gold.metallic = 0.9
		var body := MeshInstance3D.new()
		body.mesh = _box(0.11, 0.1, 0.05)
		body.material_override = gold
		body.position = Vector3(wdt * 0.3, hgt * 0.4, 0.1)
		leaf.add_child(body)
		var shackle := MeshInstance3D.new()
		var sm := TorusMesh.new()
		sm.inner_radius = 0.03
		sm.outer_radius = 0.042
		shackle.mesh = sm
		shackle.material_override = gold
		shackle.rotation.x = PI / 2.0
		shackle.position = Vector3(wdt * 0.3, hgt * 0.4 + 0.07, 0.1)
		leaf.add_child(shackle)


## Перепады высот (только вид, правила плоские): подход к залу идёт тремя террасами с пандусами, зал ровный.
## rise — на сколько зал выше (или ниже, если < 0) входа; flat_rows — строки зала сверху карты.
func row_h(yf: float) -> float:
	var rise := float(_biome.get("rise", 0.0))
	if rise == 0.0:
		return 0.0
	var flat := float(_biome.get("flat_rows", 0))
	var t := clampf((float(h) - yf) / maxf(1.0, float(h) - flat), 0.0, 1.0)
	var k := t * 3.0
	var step := floorf(k)
	return rise * (minf(step, 3.0) + (smoothstep(0.62, 1.0, k - step) if step < 3.0 else 0.0)) / 3.0


func floor_h(c: Vector2i) -> float:
	return row_h(float(c.y) + 0.5)


## Высота пола под точкой стола (по её z).
func floor_h_at(local: Vector3) -> float:
	return row_h(local.z / TILE + h / 2.0)


func cell_pos(c: Vector2i) -> Vector3:
	return Vector3(cx(c.x), FLOOR_Y + floor_h(c), cz(c.y))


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
	if type == "bog":
		# трясина: тёмная, маслянисто блестящая болотная жижа с зеленцой
		mat.albedo_color = Color(0.25, 0.28, 0.1, 0.96)
		mat.clearcoat_enabled = true
		mat.clearcoat = 1.0
		mat.clearcoat_roughness = 0.08
		mat.normal_enabled = true
		mat.normal_texture = _bog_ripples()
		mat.normal_scale = 0.6
		mat.detail_enabled = true
		mat.detail_albedo = _bog_ripples_albedo()
		mat.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	if type == "vines":
		mat.albedo_color = Color(0.12, 0.3, 0.1, 0.7)
	if type == "slime":
		# чёрная блестящая лужа слизи
		mat.albedo_color = Color(0.015, 0.008, 0.025, 0.93)
		mat.metallic = 0.35
		mat.clearcoat_enabled = true
		mat.clearcoat = 1.0
		mat.clearcoat_roughness = 0.04
	mat.roughness = 0.04 if type == "slime" else (0.08 if type in ["water", "ice", "oil", "mud", "bog"] else 0.8)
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
		# лужа с мягкими краями и чуть больше клетки: соседние пятна сливаются, сетка не проступает
		var plane := PlaneMesh.new()
		plane.size = Vector2(TILE * 1.18, TILE * 1.18) * (1.32 if type == "bog" else 1.0)   # трясина — сплошным болотом, без швов
		node.mesh = plane
		node.position = cell_pos(c) + Vector3(0, 0.006 + randf() * 0.002, 0)
		node.rotation.y = randf_range(-0.2, 0.2)
		mat.albedo_texture = _soft_square()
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
	elif type == "bog":
		node.add_child(_bog_bubbles())
		var reed := StandardMaterial3D.new()
		reed.albedo_color = Color(0.3, 0.32, 0.14)
		reed.roughness = 0.9
		for i in randi_range(0, 2):
			var cm := CylinderMesh.new()
			cm.top_radius = 0.004
			cm.bottom_radius = 0.012
			cm.height = 0.18 + randf() * 0.16
			cm.radial_segments = 5
			var stalk := MeshInstance3D.new()
			stalk.mesh = cm
			stalk.material_override = reed
			stalk.position = Vector3(randf_range(-0.32, 0.32), cm.height * 0.45, randf_range(-0.32, 0.32))
			stalk.rotation = Vector3(randf_range(-0.25, 0.25), 0, randf_range(-0.25, 0.25))
			node.add_child(stalk)
	elif type == "lava":
		var lp := _flames()
		lp.amount = 5
		lp.scale_amount_max = 0.5
		node.add_child(lp)
	node.scale = Vector3(0.2, 1, 0.2)
	add_child(node)
	create_tween().tween_property(node, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_surface_nodes[c] = node


var _bog_n: NoiseTexture2D
var _bog_a: NoiseTexture2D


## Рябь болотной жижи: шум как карта нормалей (блики ломаются) и как пятна тины.
func _bog_ripples() -> NoiseTexture2D:
	if _bog_n == null:
		var fn := FastNoiseLite.new()
		fn.frequency = 0.03
		fn.fractal_octaves = 3
		_bog_n = NoiseTexture2D.new()
		_bog_n.noise = fn
		_bog_n.width = 128
		_bog_n.height = 128
		_bog_n.seamless = true
		_bog_n.as_normal_map = true
		_bog_n.bump_strength = 6.0
	return _bog_n


func _bog_ripples_albedo() -> NoiseTexture2D:
	if _bog_a == null:
		var fn := FastNoiseLite.new()
		fn.frequency = 0.02
		fn.fractal_octaves = 4
		var g := Gradient.new()
		g.set_color(0, Color(0.55, 0.5, 0.3))
		g.add_point(0.5, Color(0.9, 0.95, 0.6))
		g.set_color(g.get_point_count() - 1, Color(1.3, 1.5, 0.8))
		_bog_a = NoiseTexture2D.new()
		_bog_a.noise = fn
		_bog_a.color_ramp = g
		_bog_a.width = 128
		_bog_a.height = 128
		_bog_a.seamless = true
	return _bog_a


## Пузыри трясины: медленно вспухают на поверхности и лопаются.
func _bog_bubbles() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 3
	p.lifetime = 1.8
	p.randomness = 0.8
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(TILE * 0.42, 0.0, TILE * 0.42)
	p.direction = Vector3.UP
	p.spread = 0.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 0.0
	p.initial_velocity_max = 0.02
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.1))
	curve.add_point(Vector2(0.85, 1.0))
	curve.add_point(Vector2(0.9, 0.0))
	curve.add_point(Vector2(1, 0.0))
	p.scale_amount_curve = curve
	var sm := SphereMesh.new()
	sm.radius = 0.035
	sm.height = 0.035
	sm.radial_segments = 8
	sm.rings = 4
	sm.is_hemisphere = true
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.2, 0.19, 0.09)
	bm.roughness = 0.05
	bm.metallic_specular = 1.0
	sm.material = bm
	p.mesh = sm
	p.position.y = 0.005
	return p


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
var _soft: GradientTexture2D


## Квадрат с мягкими краями — маска для луж, огня, лавы, слизи.
func _soft_square() -> GradientTexture2D:
	if _soft == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.add_point(0.55, Color(1, 1, 1, 0.95))
		g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0.0))
		_soft = GradientTexture2D.new()
		_soft.gradient = g
		_soft.fill = GradientTexture2D.FILL_SQUARE
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
		_soft.width = 64
		_soft.height = 64
	return _soft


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
	if _grid_mat != null and absf(_grid_all - _grid_all_target) > 0.005:
		_grid_all = lerpf(_grid_all, _grid_all_target, minf(1.0, delta * 6.0))
		_grid_mat.set_shader_parameter("all_strength", _grid_all)
		for l in _labels:
			(l as Label3D).modulate.a = 0.35 + 0.5 * _grid_all
	for c in _surface_nodes.keys():
		var n: MeshInstance3D = _surface_nodes[c]
		if n.get_meta("type") == "fog" or n.get_meta("type") == "poison":
			for i in n.get_child_count():
				(n.get_child(i) as Node3D).rotation.y += delta * (0.15 + i * 0.07)
		elif n.get_meta("type") == "fire" or n.get_meta("type") == "lava":
			var m: StandardMaterial3D = n.material_override
			m.emission_energy_multiplier = 1.8 + 0.8 * sin(_time * 9.0 + c.x * 1.7 + c.y * 2.3)

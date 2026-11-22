class_name TableView
extends Node3D
## Игровой стол при свечах: камера-миниатюра (tilt-shift), свет, поле, фишки, кубик.
## Сцена не меняет состояние игры — только проигрывает события правил.

signal event_shown(ev: Dictionary)
signal event_started(ev: Dictionary)   # перед анимацией события (для «чёрного ящика» Trace)
## Вызывается и дожидается перед каждым событием (катсцена выхода босса). Пусто — не зовётся.
var before_event: Callable
## Существо сказало слово: окно говорящего решает, показывать ли портрет (speaker — def_id, kind — вид реплики).
signal line_said(speaker: String, text: String, kind: String)

var board_view: BoardView
var dice_view: DiceView
var minis := {}  # id -> MiniView
var camera: Camera3D
var _key: SpotLight3D
var _candles: Array = []  # [OmniLight3D, base_energy, phase]
var _eyes: Array = []
## Ширма Мастера и его глаза: стоят за дальней стеной пещеры.
var _screen_root := Node3D.new()
var _time := 0.0
var _float_root := Node3D.new()
var _env: Environment
var _candle_k := 1.0
var _candle_k_target := 1.0
var _blood_root := Node3D.new()
var _blood_items: Array = []
var _blood_tex: GradientTexture2D


func build(board: BoardState, theme: Dictionary = {}) -> void:
	_environment()
	_camera()
	_lights()   # пылинок над картой нет: в темноте они выглядели как звёзды (капитан 23.11)
	# стола со свечами больше нет: поле — пещера (BoardView), свет дают факелы на её стенах
	add_child(_screen_root)
	_master_screen()
	_screen_root.visible = false   # ширма Мастера над уровнем не видна: её «глаза» светились точками в темноте
	board_view = BoardView.new()
	add_child(board_view)
	board_view.build(board, theme)
	dice_view = DiceView.new()
	dice_view.position = Vector3(-5.35, 0, 2.2)
	add_child(dice_view)
	add_child(_float_root)
	add_child(_blood_root)
	rebuild_minis(board)


## Новая комната: поле нужного размера, фишки, камера и освещение под тему комнаты.
func set_board(board: BoardState, theme: Dictionary = {}) -> void:
	if board_view == null:
		build(board, theme)
	elif board_view.floor_sig != BoardView.signature(board, theme):
		board_view.rebuild(board, theme)
	rebuild_minis(board)
	board_view.set_terrain(board.high_walls(), board.low_walls())
	# мерцают факелы на стенах этой пещеры
	_candles = board_view.torches.duplicate()
	# ширма Мастера — за дальней стеной пещеры
	_screen_root.position = Vector3(0, 0, -(board.height * BoardView.TILE / 2.0 + 2.6) + 4.75)
	frame_camera(board.width, board.height)
	_board_w = board.width
	_board_h = board.height
	follow = true
	_zoom_target = 1.0
	_zoom = 1.0
	set_selection([])
	follow_cell(board.player().cell, board, true)
	apply_theme(theme)


## Камера: следует за учеником (follow), двигается стрелками и средней кнопкой, приближается колесом.
var _cam_base_pos := Vector3.ZERO
var _cam_base_look := Vector3.ZERO
var _cam_off := Vector3.ZERO
var _cam_target := Vector3.ZERO
var _zoom := 1.0
var _zoom_target := 1.0
var _board_w := 9
var _board_h := 7
## Следить за учеником: выключается, когда игрок сам двигает камеру; Пробел/Home включает снова.
var follow := true
const ZOOM_MIN := 0.5
const ZOOM_MAX := 1.0   # дальше не отдалить: не видно, что за картой
const PAN_SPEED := 7.0


## Камера смещается к ученику, но не выходит за края карты. Если слежение выключено — стоит на месте.
func follow_cell(c: Vector2i, board: BoardState, instant: bool = false) -> void:
	if not follow and not instant:
		return
	var p := board_view.cell_pos(c)
	var half_x := board.width * BoardView.TILE / 2.0
	var half_z := board.height * BoardView.TILE / 2.0
	var lim_x := maxf(0.0, half_x - 4.9)
	var lim_z := maxf(0.0, half_z - 3.3)
	_cam_target = Vector3(clampf(p.x, -lim_x, lim_x), 0.0, clampf(p.z, -lim_z, lim_z))
	if instant:
		_cam_off = _cam_target
		_apply_camera_offset()


## Поворот камеры вокруг точки взгляда: сама встаёт за спину ученика по направлению шага (плавно),
## правая кнопка мыши (зажать и вести) поворачивает вручную до следующего шага.
var _yaw := 0.0
var _yaw_target := 0.0


func rotate_by(rad: float) -> void:
	_yaw = wrapf(_yaw + rad, -PI, PI)
	_yaw_target = _yaw
	if camera != null:
		_apply_camera_offset()


## Ученик шагнул на d (клетки): камера плавно разворачивается ему за спину.
func face_camera_along(d: Vector2i) -> void:
	if d == Vector2i.ZERO or not follow:
		return
	_yaw_target = atan2(-float(d.x), -float(d.y))


## Камера плавно разворачивается так, чтобы ученик смотрел «от нас» на точку p (враг, место телепорта).
func face_camera_to(from: Vector3, p: Vector3) -> void:
	var v := p - from
	v.y = 0.0
	if v.length() < 0.05 or not follow:
		return
	_yaw_target = atan2(-v.x, -v.z)


## Ученик закончил перемещение: если видит врага — камера за спину ученика лицом к ближайшему видимому врагу,
## иначе — по направлению шага (для телепорта — от старта к месту прибытия). Поворот и перелёт камеры — одновременно.
func _camera_after_move(board: BoardState, m: MiniView, from_cell: Vector2i, to_cell: Vector2i) -> void:
	var pl := board.player()
	if pl == null:
		return
	var best: EntityState = null
	var bd := 1 << 30
	for e in board.active_enemies():
		if not board.seen_by_player(e):
			continue
		var dd := RulesUtil.dist(pl.cell, e.cell)
		if dd < bd:
			bd = dd
			best = e
	if first_person:
		return   # от первого лица взгляд — только свой
	if best != null:
		face_camera_to(pos(pl.cell), pos(best.cell))
		m.face(pos(best.cell))
	elif from_cell != to_cell:
		face_camera_to(pos(from_cell), pos(to_cell))


# ---------------------------------------------------------------- вид от первого лица (F3)
## Камера в голове ученика: WASD/стрелки — шаг на клетку относительно взгляда, правая кнопка — оглядеться,
## Q/E — поворот на 45°. Выбор кликом работает как сверху (по полу и по фигуркам).
var first_person := false
var _fp_yaw := 0.0
var _fp_yaw_target := 0.0
var _fp_pitch := -0.12
var _top_fov := 35.6


func set_first_person(on: bool) -> void:
	if camera == null or on == first_person:
		return
	first_person = on
	var attr := camera.attributes as CameraAttributesPractical
	if attr != null:
		attr.dof_blur_far_enabled = not on   # от первого лица без размытия: всё в фокусе
		attr.dof_blur_near_enabled = not on
	# фигурка ученика — на своём слое 2, камера от первого лица его не рисует: анимации попаданий включают
	# видимость фигурки на кадр, и раньше она мелькала перед глазами
	camera.cull_mask = (0xFFFFF & ~2) if on else 0xFFFFF
	if _player_mini != null and is_instance_valid(_player_mini):
		_set_layers(_player_mini, 2 if on else 1)
	if on:
		_top_fov = camera.fov
		camera.fov = 72.0
		camera.near = 0.04
		_fp_yaw = _yaw
		_fp_yaw_target = _yaw
		_fp_pitch = -0.12
	else:
		camera.fov = _top_fov
		camera.near = 0.05
		if _player_mini != null and is_instance_valid(_player_mini):
			_player_mini.visible = true
		_apply_camera_offset()


func _set_layers(n: Node, layer: int) -> void:
	if n is VisualInstance3D:
		(n as VisualInstance3D).layers = layer
	for ch in n.get_children():
		_set_layers(ch, layer)


func fp_look(rel: Vector2) -> void:
	_fp_yaw_target -= rel.x * 0.005
	_fp_yaw = _fp_yaw_target
	_fp_pitch = clampf(_fp_pitch - rel.y * 0.004, -1.2, 0.9)


func fp_turn(rad: float) -> void:
	_fp_yaw_target += rad


## Шаг относительно взгляда: fw — вперёд(+)/назад(−), rt — вправо(+)/влево(−). Ответ — смещение клетки (8 направлений).
func fp_step(fw: int, rt: int) -> Vector2i:
	var y := _fp_yaw_target
	var forward := Vector2(-sin(y), -cos(y))
	var right := Vector2(cos(y), -sin(y))
	var v := forward * fw + right * rt
	if v.length() < 0.01:
		return Vector2i.ZERO
	var a := snappedf(atan2(v.y, v.x), PI / 4.0)
	return Vector2i(roundi(cos(a)), roundi(sin(a)))


func _fp_update(delta: float) -> void:
	if _player_mini == null or not is_instance_valid(_player_mini):
		return
	_set_layers(_player_mini, 2)   # новые части (статусы, эффекты на фигурке) — тоже на скрытый слой
	_fp_yaw = lerp_angle(_fp_yaw, _fp_yaw_target, minf(1.0, delta * 10.0))
	camera.position = _player_mini.global_position + Vector3(0, _player_mini.top * 0.82, 0)
	camera.rotation = Vector3(_fp_pitch, _fp_yaw, 0)


func _apply_camera_offset() -> void:
	if first_person:
		return   # от первого лица камеру ставит _fp_update
	var look := _cam_base_look + _cam_off
	if board_view != null:
		look.y += board_view.floor_h_at(board_view.to_local(look))   # пол на террасах: смотрим на его высоту
	camera.position = look + (_cam_base_pos - _cam_base_look).rotated(Vector3.UP, _yaw) * _zoom
	camera.look_at(look, Vector3.UP)
	if _key != null:
		# лампа Мастера светит туда, куда смотрит камера: длинные уровни не тонут в темноте вдали от центра
		_key.position = look + Vector3(0.5, 8.0 * maxf(1.0, _zoom), 0.3)
		_key.look_at(look, Vector3.FORWARD)
	if dice_view != null:
		# кубик держится в левом углу кадра при любом приближении
		dice_view.position = look + Vector3(-5.35, 0, 1.0).rotated(Vector3.UP, _yaw) * _zoom
		dice_view.scale = Vector3.ONE * _zoom
	var attr := camera.attributes as CameraAttributesPractical
	if attr != null:
		attr.dof_blur_far_distance = 19.0 * _zoom
		attr.dof_blur_near_distance = 11.6 * _zoom
		attr.dof_blur_far_transition = 4.0 * _zoom
		attr.dof_blur_near_transition = 2.5 * _zoom


## Плавно навести камеру на клетку (катсцены): без слежения за учеником.
func glide_to_cell(c: Vector2i, board: BoardState) -> void:
	follow = false
	var p := board_view.cell_pos(c)
	_cam_target = _clamp_pan(Vector3(p.x, 0.0, p.z))


## Сдвиг камеры игроком (стрелки): dir — направление на экране, x вправо, y вниз. Выключает слежение.
func pan(dir: Vector2, delta: float) -> void:
	if dir == Vector2.ZERO or camera == null:
		return
	follow = false
	var step := dir.normalized() * PAN_SPEED * delta * _zoom
	_cam_target = _clamp_pan(_cam_target + Vector3(step.x, 0, step.y).rotated(Vector3.UP, _yaw))
	_cam_off = _cam_target
	_apply_camera_offset()


## Сдвиг мышью (средняя кнопка): пиксели → метры стола.
func pan_pixels(rel: Vector2) -> void:
	if camera == null:
		return
	follow = false
	var k := 0.012 * _zoom
	_cam_target = _clamp_pan(_cam_target + Vector3(-rel.x * k, 0, -rel.y * k * 1.3).rotated(Vector3.UP, _yaw))
	_cam_off = _cam_target
	_apply_camera_offset()


## Колесо мыши: steps > 0 — приблизить, < 0 — отдалить.
func zoom_by(steps: float) -> void:
	_zoom_target = clampf(_zoom_target * pow(0.88, steps), ZOOM_MIN, ZOOM_MAX)


## Вернуть камеру к ученику и снова следить за ним.
func recenter(c: Vector2i, board: BoardState) -> void:
	follow = true
	follow_cell(c, board)


func _clamp_pan(v: Vector3) -> Vector3:
	var lx := _board_w * BoardView.TILE / 2.0 + 1.0
	var lz := _board_h * BoardView.TILE / 2.0 + 1.0
	return Vector3(clampf(v.x, -lx, lx), 0.0, clampf(v.z, -lz, lz))


# ---------------------------------------------------------------- выбор цели кликом

var _sel_rings: Array = []


## Кольца-маркеры на выбранных клетках: первая — золотая (цель или источник), вторая — фиолетовая.
func set_selection(cells: Array) -> void:
	if board_view != null:
		board_view.set_grid_all(not cells.is_empty())
	while _sel_rings.size() < 2:
		var mi := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = BoardView.TILE * 0.36
		tm.outer_radius = BoardView.TILE * 0.47
		tm.rings = 32
		tm.ring_segments = 8
		mi.mesh = tm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.0, 0.8, 0.3) if _sel_rings.is_empty() else Color(0.75, 0.5, 1.0)
		m.no_depth_test = true
		m.render_priority = 6
		mi.material_override = m
		mi.scale = Vector3(1, 0.25, 1)
		mi.visible = false
		add_child(mi)
		_sel_rings.append(mi)
	for i in _sel_rings.size():
		var r: MeshInstance3D = _sel_rings[i]
		r.visible = i < cells.size() and board_view != null
		if r.visible:
			r.position = board_view.cell_pos(cells[i]) + Vector3(0, BoardView.TILE_H + 0.03, 0)


func show_reachable(cells: Array) -> void:
	if board_view != null:
		board_view.show_reachable(cells)


func frame_camera(w: int, h: int) -> void:
	# большая карта не уменьшается до точки: камера держит обзор 11×8 и едет за учеником
	var s := maxf(1.0, maxf((mini(w, 11) * BoardView.TILE + 0.5) / 8.24, (mini(h, 8) * BoardView.TILE + 0.5) / 6.52))
	camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(35.6) / 2.0) * s))


## Тема комнаты: цвет и густота воздуха, свет, яркость свечей. Чем глубже, тем темнее.
func apply_theme(t: Dictionary) -> void:
	if _env == null:
		return
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_env, "ambient_light_color", Color(str(t.get("ambient", "#735c4d"))), 0.9)
	tw.tween_property(_env, "ambient_light_energy", float(t.get("ambient_energy", 0.35)), 0.9)
	tw.tween_property(_env, "volumetric_fog_albedo", Color(str(t.get("fog_color", "#e6bf99"))), 0.9)
	tw.tween_property(_env, "volumetric_fog_density", float(t.get("fog_density", 0.012)), 0.9)
	_env.background_color = Color(0, 0, 0)   # за картой всегда чернота
	tw.tween_property(_env, "tonemap_exposure", float(t.get("exposure", 1.1)), 0.9)
	_candle_k_target = float(t.get("candles", 1.0))


func rebuild_minis(board: BoardState) -> void:
	for m in minis.values():
		m.queue_free()
	minis.clear()
	clear_blood()
	for e in board.entities.values():
		if e.is_terrain():
			continue  # стены карты и кладку рисует BoardView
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
			if e.alerted:  # не заметивший ученика смотрит, куда смотрел
				m.face(board_view.cell_pos(pl.cell), instant)
		elif e.kind == "player" or e.kind == "ally":
			var near := board.nearest_enemy_to(e.cell)
			if near != null:
				m.face(board_view.cell_pos(near.cell), instant)


func pos(c: Vector2i) -> Vector3:
	return board_view.cell_pos(c)


# ---------------------------------------------------------------- построение

func _environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	_env = env
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)   # за картой — чернота, без «движка» вокруг
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.44, 0.42)
	env.ambient_light_energy = 1.0   # игра смотрится издалека: пол и фигурки должны читаться и на тёмных этажах
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.25
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 1.6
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
	Prefs.changed.connect(_apply_prefs)
	_apply_prefs.call_deferred()


## Настройки изображения: качество (тени, затенение, дымка, свечение), яркость, контраст, насыщенность.
func _apply_prefs() -> void:
	if _env == null:
		return
	var q := str(Prefs.get_value("quality"))
	_env.ssao_enabled = q != "low"
	_env.volumetric_fog_enabled = q == "high"
	_env.glow_enabled = q != "low"
	_env.tonemap_exposure = 1.25 * float(Prefs.get_value("brightness"))
	_env.adjustment_contrast = 1.06 * float(Prefs.get_value("contrast"))
	_env.adjustment_saturation = 1.12 * float(Prefs.get_value("saturation"))
	if _key != null:
		_key.shadow_enabled = q != "low"
	if board_view != null:
		for t in board_view.torches:
			if is_instance_valid(t[0]):
				(t[0] as OmniLight3D).shadow_enabled = q == "high" and (t[0] as OmniLight3D).shadow_enabled


func _camera() -> void:
	camera = Camera3D.new()
	camera.fov = 35.6
	camera.position = Vector3(0, 10.9, 11.3)
	add_child(camera)
	camera.look_at(Vector3(0, 0, 1.2), Vector3.UP)
	_cam_base_pos = camera.position
	_cam_base_look = Vector3(0, 0, 1.2)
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
	moon.light_energy = 0.45
	moon.rotation_degrees = Vector3(-55, -30, 0)
	moon.shadow_enabled = true
	moon.shadow_bias = 0.08
	moon.shadow_normal_bias = 2.5   # без «ряби» теней на мелких кирпичах
	add_child(moon)
	var key := SpotLight3D.new()
	_key = key
	key.light_color = Color(1.0, 0.82, 0.6)
	key.light_energy = 2.6
	key.spot_range = 20.0
	key.spot_angle = 50.0
	key.spot_attenuation = 0.6
	key.shadow_enabled = true
	key.shadow_bias = 0.08
	key.shadow_normal_bias = 2.5
	key.position = Vector3(0.5, 8.0, 1.5)
	add_child(key)
	key.look_at(Vector3(0, 0, 0), Vector3.FORWARD)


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
		_screen_root.add_child(panel)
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
		_screen_root.add_child(eye)
		_eyes.append(eye)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.85, 0.4)
	glow.light_energy = 0.6
	glow.omni_range = 2.5
	glow.position = Vector3(0, 1.3, -4.8)
	_screen_root.add_child(glow)


## Стены не закрывают фигурки: ученик и все видимые существа — «окна» в стенах перед ними.
func _update_cutouts() -> void:
	var pts := PackedVector3Array()
	if _player_mini != null and is_instance_valid(_player_mini):
		pts.append(_player_mini.global_position)
	for m in minis.values():
		if pts.size() >= BoardView.MAX_CUTS:
			break
		if is_instance_valid(m) and m.visible and m != _player_mini and m.kind != "prop":
			pts.append(m.global_position)
	board_view.set_cutouts(pts)


## Враги, которые ещё не заметили ученика, время от времени оглядываются — каждый по своему настроению.
var _idle_t := 0.0


func _idle_looks(delta: float) -> void:
	_idle_t -= delta
	if _idle_t > 0.0 or _snd_board == null:
		return
	_idle_t = randf_range(0.6, 1.4)
	var cand: Array = []
	for id in minis.keys():
		var m: MiniView = minis[id]
		var e := _snd_board.get_entity(str(id))
		if is_instance_valid(m) and m.visible and e != null and e.kind == "enemy" and e.is_active() and not e.alerted:
			cand.append(m)
	if not cand.is_empty() and randf() < 0.7:
		(cand[randi() % cand.size()] as MiniView).look_around()


func _process(delta: float) -> void:
	_idle_looks(delta)
	# круг обзора тумана плывёт вместе с фигуркой ученика
	if fog_on and _player_mini != null and is_instance_valid(_player_mini):
		board_view.set_fog_center(_player_mini.global_position)
	_time += delta
	if _storm_node != null and is_instance_valid(_storm_node):
		_storm_node.rotation.y += delta * 0.18
	if not _links.is_empty():
		_update_links()
	if first_person and camera != null:
		_fp_update(delta)
	elif camera != null and absf(wrapf(_yaw_target - _yaw, -PI, PI)) > 0.002:
		_yaw = lerp_angle(_yaw, _yaw_target, minf(1.0, delta * 2.2))
		_apply_camera_offset()
	if camera != null and not first_person and (_cam_off.distance_to(_cam_target) > 0.002 or absf(_zoom - _zoom_target) > 0.001):
		_cam_off = _cam_off.lerp(_cam_target, minf(1.0, delta * 3.0))
		_zoom = lerpf(_zoom, _zoom_target, minf(1.0, delta * 9.0))
		_apply_camera_offset()
	for i in _sel_rings.size():
		var r: MeshInstance3D = _sel_rings[i]
		if r.visible:
			var k := 1.0 + 0.07 * sin(_time * 5.0 + i)
			r.scale = Vector3(k, 0.25, k)
	_candle_k = lerpf(_candle_k, _candle_k_target, minf(1.0, delta * 2.0))
	for c in _candles:
		var l: OmniLight3D = c[0]
		var ph: float = c[2]
		var f := 0.82 + 0.1 * sin(_time * 7.3 + ph) + 0.08 * sin(_time * 17.1 + ph * 2.0)
		l.light_energy = float(c[1]) * f * _candle_k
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
	sync_links(board)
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
		m.position.y -= _bog_depth(m, e, board)
		m.update_from(e)
	update_fog(board)


## Тьма: пересчитать, что видит ученик, спрятать фигурки за пределами взгляда (свои — всегда видны).
func update_fog(board: BoardState) -> void:
	var pl := board.player()
	if pl == null or not fog_on:
		return
	board_view.set_fog(board.visible_cells(pl.cell), pl.cell)
	board_view.set_fog_radius(board.sight_radius())
	_player_mini = minis.get(pl.id)
	for id in minis.keys():
		var e := board.get_entity(id)
		var m: MiniView = minis[id]
		if e == null or not e.is_active() or e.kind in ["player", "ally"]:
			continue
		# предметы видны под серой пеленой там, где ученик уже был (в непроглядной тьме — нет), враги — только в поле зрения
		m.visible = board_view.is_visible_cell(e.cell) or (e.kind == "prop" and board_view.is_seen_cell(e.cell))


var fog_on := true
var _player_mini: MiniView = null


## Увязший в трясине стоит по колено в болоте: насколько опустить фигурку.
func _bog_depth(m: MiniView, e: EntityState, board: BoardState) -> float:
	if m.kind == "prop" or not e.has_status("rooted") or board.surface_at(e.cell) != "bog":
		return 0.0
	return minf(0.3, m.top * 0.26)


## Плавно засосать фигурку в трясину (или вытащить, когда отпустило).
func _bog_sink(m: MiniView, e: EntityState, board: BoardState) -> void:
	var y := board_view.cell_pos(e.cell).y - _bog_depth(m, e, board)
	if absf(m.position.y - y) > 0.01:
		create_tween().tween_property(m, "position:y", y, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func show_intents(intents: Dictionary) -> void:
	for id in minis.keys():
		var m: MiniView = minis[id]
		if m.kind == "enemy":
			m.set_intent(str(intents.get(id, {}).get("text", "")))


func clear_intents() -> void:
	for m in minis.values():
		if m.kind == "enemy":
			m.set_intent("")


# ---------------------------------------------------------------- звук из точки мира

var _snd_board: BoardState
var _vis_cell := Vector2i(-99, -99)
var _vis_cache := {}


## Клетки, которые ученик видит (для приглушения звуков за стенами); пересчёт только когда он сдвинулся.
func _visible_for_sound() -> Dictionary:
	if _snd_board == null:
		return {}
	var pl := _snd_board.player()
	if pl == null or not pl.is_active():
		return {}
	if pl.cell != _vis_cell:
		_vis_cell = pl.cell
		_vis_cache = _snd_board.visible_cells(pl.cell)
	return _vis_cache


func _occluded_at(p: Vector3) -> bool:
	if board_view == null:
		return false
	return AudioRules.occluded(_visible_for_sound(), board_view.cell_at(p))


## Звук из точки мира: затухает с расстоянием, панорамируется по камере, глохнет за стеной.
## Звук попадания по стихии удара: у огня, льда, камня, молнии, воды свой; остальное — физический удар.
static func hit_sound(school: String) -> String:
	match school:
		"fire":
			return "hit_fire"
		"frost":
			return "hit_ice"
		"earth", "blast":
			return "hit_stone"   # у взрыва сам грохот звучит отдельно (событие explosion)
		"lightning":
			return "hit_lightning"
		"water":
			return "hit_water"
	return "hit_physical"


func _snd(event: String, at: Vector3, vol: float = 0.0, pitch: float = 1.0) -> void:
	Audio.play_at(event, to_global(at), vol, pitch, _occluded_at(at))


## Для шагов: поверхность клетки и «за стеной ли» (MiniView спрашивает на каждом шаге).
func _step_info(p: Vector3) -> Dictionary:
	if board_view == null or _snd_board == null:
		return {}
	var c := board_view.cell_at(p)
	return {"surface": _snd_board.surface_at(c), "occluded": AudioRules.occluded(_visible_for_sound(), c)}



## final_sync = false — часть заклинания: фигурки ещё не ставятся в конечное состояние (иначе брошенная бочка
## исчезнет до полёта, а павший — до удара).
## События, которые можно показывать одновременно, если идут подряд.
const PARALLEL := ["spawn", "status_add", "surface_add", "ward", "heal"]


func play_events(events: Array, board: BoardState, final_sync: bool = true) -> void:
	_snd_board = board
	for k in events.size():
		var ev: Dictionary = events[k]
		if before_event.is_valid():
			await before_event.call(ev)
		event_started.emit(ev)
		# подряд идущие появления (призыв нескольких, туча и помощник) — разом, не по очереди
		var nxt := str(events[k + 1].get("type", "")) if k + 1 < events.size() else ""
		if str(ev.get("type", "")) in PARALLEL and nxt in PARALLEL:
			_play(ev, board)
		else:
			await _play(ev, board)
		event_shown.emit(ev)
	if final_sync:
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
				_snd(hit_sound(school), m.position, -3.0)
				burst(m.position + Vector3(0, m.top * 0.6, 0), col.lerp(Color(1, 0.35, 0.3), 0.4), 12)
				_bleed(m, e, amt, school, bool(ev.get("gore", false)))
				if m.kind == "player":
					shake(0.1)
				if amt == 0 and int(ev.get("absorbed", 0)) > 0:
					m.block()  # щит принял весь удар
				await m.shake()
		"death", "remove":
			if m != null:
				var de := board.get_entity(m.entity_id)
				var is_death := str(ev.get("type", "")) == "death"
				# смерть — без слов: стон, хруст костей, бульк, грохот камня, рык или хлопок
				var cry := str(ev.get("cry", ""))
				if cry != "":
					_snd("cry_" + cry, m.position, 0.0, randf_range(0.94, 1.04))
					_snd("death", m.position, -9.0)
				var mat := str(ev.get("material", de.material if de != null else ""))
				if m.kind == "prop" and (is_death or bool(ev.get("break", false))) and mat != "":
					# предмет разваливается по материалу: щепки, обломки с пылью, осколки, искры
					_shatter(m, mat)
					await m.die("break")
				elif m.kind == "prop" or not is_death:
					if cry == "":
						_snd("death" if is_death else "summon_small", m.position, -4.0)
					await m.die("poof" if not is_death else "")
				else:
					var mode := death_mode(cry)
					match mode:
						"crumble":
							_shatter(m, "stone" if cry == "stone" else "bone")
						"splash":
							_death_gore(m, de, bool(ev.get("gore", false)))
						"flatten":
							_death_gore(m, de, bool(ev.get("gore", false)))
							_pool(m.position, _blood_color(de) if de != null else Color(0.6, 0.04, 0.05), 1.5 if bool(ev.get("gore", false)) else 1.1)
						_:
							burst(m.position + Vector3(0, m.top * 0.5, 0), Color(0.8, 0.8, 1.0), 30)
					await m.die(mode)
		"spawn":
			await _spawn(ev, board)
		"conjure":
			await _fx_conjure(ev)
		"hurl":
			if m != null:
				await _fx_hurl(m, ev)
		"say":
			var se := board.get_entity(str(ev.get("target", "")))
			if m != null and se != null and board.seen_by_player(se) and (Speech.can_speak(se) or str(ev.get("kind", "")) == "death"):
				_speech(m, str(ev.get("text", "")))
				line_said.emit(se.def_id, str(ev.get("text", "")), str(ev.get("kind", "")))
				if has_node("/root/Voice"):
					get_node("/root/Voice").call("say_line", se, str(ev.get("text", "")), str(ev.get("kind", "")))
				# предупреждение перед ударом и слова босса — с паузой, чтобы успеть прочитать и услышать
				match str(ev.get("kind", "")):
					"warn":
						await _wait(1.2)
					"boss", "absorb", "taunt", "fear":
						await _wait(1.6)   # реплики не налезают друг на друга
		"alert":
			# враг заметил ученика: «!» над головой, поворот к нему
			if m != null:
				m.set_intent("")
				float_text(m.position + Vector3(0, m.top + 0.35, 0), "!", Color(1.0, 0.35, 0.2), 1.1)
				Audio.play("reaction", -6.0, 1.3)
				var pl := board.player()
				if pl != null:
					m.face(board_view.cell_pos(pl.cell))
				await _wait(0.15)
		"tpose":
			if m != null:
				m.tpose()
				burst(m.position + Vector3(0, m.top * 0.6, 0), Color(0.85, 0.6, 1.0), 30)
				await _wait(0.3)
		"boss_intro":
			await _boss_intro(ev)
		"cry":
			# бессловесные: только звук (тише и чуть выше на «больно», громче на появлении); невидимые молчат
			if m != null and board.seen_by_player(board.get_entity(str(ev.get("target", "")))):
				var k := str(ev.get("kind", ""))
				_snd("cry_" + str(ev.get("cry", "groan")), m.position, -6.0 if k == "hurt" else -2.0, randf_range(1.02, 1.12) if k == "hurt" else randf_range(0.92, 1.0))
		"zone_fx":
			await _fx_zone(m, ev)
		"storm":
			await _storm_fx(ev)
		"link":
			await _link_fx(ev)
		"link_break":
			_clear_links(str(ev.get("target", "")))
			if m != null:
				burst(m.position + Vector3(0, m.top * 0.5, 0), Color(0.75, 0.4, 1.0), 50)
				Audio.play("crash")
				shake(0.12)
		"link_absorb":
			# урон уходит по невидимой связи: архиепископ невредим, а кто-то другой корчится — догадайся сам
			if m != null:
				m.block()
				await _wait(0.2)
		"hand":
			await _fx_hand(ev, board)
		"heal":
			if m != null:
				if str(ev.get("reason", "")) == "potion":
					_potion_fx(m, Color(0.35, 1.0, 0.45), true)
				float_text(m.position + Vector3(0, m.top, 0), "+%d" % int(ev["amount"]), Color(0.5, 1, 0.5))
				_snd("heal", m.position)
				await _wait(0.35)
		"ward":
			if m != null:
				float_text(m.position + Vector3(0, m.top, 0), "щит +%d" % int(ev["amount"]), Color(0.6, 0.8, 1))
				_snd("ward", m.position)
				await _wait(0.35)
		"status_add":
			if m != null:
				float_text(m.position + Vector3(0, m.top - 0.2, 0), Balance.status_name(str(ev["status"])), Color(0.75, 0.9, 1))
				_snd("status", m.position, -4.0)
				var e := board.get_entity(m.entity_id)
				if e != null:
					m.update_from(e)
					_bog_sink(m, e, board)
				await _wait(0.25)
		"status_remove":
			var e := board.get_entity(str(ev.get("target", "")))
			if m != null and e != null:
				m.update_from(e)
				_bog_sink(m, e, board)
		"move":
			if m != null:
				var pts: Array = []
				var path: Array = ev.get("path", [])
				if str(ev.get("target", "")) == board.player_id and path.size() >= 2 and str(ev.get("kind", "walk")) == "walk":
					face_camera_along(path[path.size() - 1] - path[path.size() - 2])
				for i in range(1, path.size()):
					pts.append(pos(path[i]))
				match str(ev.get("kind", "walk")):
					"push":
						# толчок: фигурка летит по дуге, кувыркается и падает на другую клетку, поднимая пыль
						_snd("push", m.position)
						var land_at: Vector3 = pts[pts.size() - 1]
						await m.fly_to(land_at, _land_fx.bind(land_at))
					"teleport":
						_snd("teleport", m.position)
						var tcol := Color(0.72, 0.55, 1.0)
						var dest: Vector3 = pts[pts.size() - 1]
						_tp_fx(m.position, tcol, false)
						await m.blink_to(dest, func(): _tp_fx(dest, tcol, true))
					"fly":
						await m.slide_path(pts, 0.4)
					"leap":
						# прыжок дугой (воздушный пинок)
						_snd("whoosh", m.position, -3.0)
						m.face(pts[pts.size() - 1])
						await _arc(m, m.position, pts[pts.size() - 1], 0.9, 0.38)
					_:
						m.step_cb = _step_info
						await m.walk_path(pts)
				if m.kind == "player":
					update_fog(board)
					if path.size() >= 2:
						_camera_after_move(board, m, path[0], path[path.size() - 1])
		"melee":
			# ученик бьёт сам: пинок ногой, кулак или посох — с выпадом к врагу
			var src: MiniView = minis.get(str(ev.get("source", "")))
			if src != null and m != null:
				var msch := str(ev.get("school", ""))
				var mcol := Color(Balance.SCHOOL_COLORS.get(msch, "#ffffff"))
				if msch != "":
					# зачарованный удар: малый круг под ногами и свечение стихии
					SpellFx.magic_circle(self, src.position, m.position, mcol, 1, 0.8)
					_snd("magic_" + msch, src.position, -4.0)
				await src.melee(m.position, str(ev.get("mode", "punch")))
				_snd("attack", src.position, -2.0, 0.9 if str(ev.get("mode", "")) == "kick" else 1.1)
				if msch != "":
					burst(m.position + Vector3(0, m.top * 0.5, 0), mcol, 30)
					_flash(m.position + Vector3(0, 0.8, 0), mcol, 5.0)
				shake(0.08 if msch == "" else 0.14)
		"order":
			# приказ: помощник откликается и поворачивается к цели
			if m != null:
				var verb: String = {"attack": "В атаку!", "guard": "Прикрываю!", "move": "Иду!"}.get(str(ev.get("mode", "")), "Есть!")
				_speech(m, verb)
				var tc := board.target_cell(str(ev.get("at", "")))
				if board.inside(tc):
					m.face(pos(tc))
				burst(m.position + Vector3(0, m.top * 0.6, 0), Color(0.6, 1.0, 0.7), 16)
				Audio.play("status", -4.0, 1.3)
				await _wait(0.5)
		"exit_open":
			table_exit_open(ev.get("cell", Vector2i(0, 0)))
			await _wait(0.4)
		"surface_add", "surface_remove":
			board_view.sync(board)
			if ev["type"] == "surface_add":
				_snd("surface_" + str(ev.get("surface", "")), pos(ev.get("cell", Vector2i(0, 0))))
			await _wait(0.06)
		"loot":
			if str(ev.get("item", "")) == "key":
				await _key_fx(pos(ev.get("cell", Vector2i(0, 0))), board)
				return
			var lc: Vector3 = pos(ev.get("cell", Vector2i(0, 0))) + Vector3(0, 0.6, 0)
			var it: Dictionary = Content.items.get(str(ev.get("item", "")), {})
			var lcol := Color(str(it.get("color", "#ffd27a")))
			burst(lc, lcol, 18)
			float_text(lc + Vector3(0, 0.8, 0), str(it.get("name", "Находка")) + " — в сумку", lcol, 1.6)
			Audio.play("ui_quill", -6.0)
			await _wait(0.3)
		"explosion":
			var xc: Vector3 = pos(ev.get("cell", Vector2i(0, 0))) + Vector3(0, 0.45, 0)
			var xcol := Color(Balance.SCHOOL_COLORS["blast"])
			SpellFx._impact(self, xc, Vector3.UP, "explosion", xcol, Color(1.0, 0.95, 0.6), 1.0 + 0.6 * int(ev.get("radius", 1)))
			burst(xc, xcol, 40 + 12 * int(ev.get("radius", 1)))
			_flash(xc + Vector3(0, 0.6, 0), xcol, 9.0)
			_snd("explosion", xc)
			shake(0.16 + 0.04 * int(ev.get("radius", 1)))
			await _wait(0.35)
		"reaction":
			var c: Vector2i = ev.get("cell", Vector2i(3, 2))
			if ev.get("wall", false):
				_snd("hit_wall", pos(c))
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
				_snd("attack", src.position)
				await src.lunge(m.position)
		"shoot":
			var src2: MiniView = minis.get(str(ev.get("source", "")))
			if src2 != null and m != null:
				_snd("shoot", src2.position)
				await src2.aim(m.position)
				var sch := str(ev.get("school", "physical"))
				await _projectile(src2.position + Vector3(0, 0.7, 0), m.position + Vector3(0, 0.6, 0), Color(Balance.SCHOOL_COLORS.get(sch, "#e6e6cc")), sch != "physical")
		"immune":
			if m != null:
				float_text(m.position + Vector3(0, m.top, 0), "не действует: " + Balance.status_name(str(ev.get("status", ""))), Color(0.8, 0.8, 0.8))
				await _wait(0.3)
		"miss":
			if m != null:
				float_text(m.position + Vector3(0, m.top, 0), "мимо", Color(0.8, 0.8, 0.8))
				_snd("miss", m.position)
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
				if str(ev.get("reason", "")) == "potion":
					_potion_fx(pm2, Color(0.35, 0.6, 1.0), false)
				float_text(pm2.position + Vector3(0, pm2.top + 0.3, 0), "+%d маны" % int(ev.get("amount", 0)), Color(0.55, 0.7, 1.0))
				await _wait(0.2)
		"roll":
			pass


# ---------------------------------------------------------------- призыв, предметы, телекинез

func _spawn(ev: Dictionary, board: BoardState) -> void:
	var se := board.get_entity(str(ev.get("target", "")))
	if se == null or minis.has(se.id):
		return
	var nm := MiniView.new()
	add_child(nm)
	nm.setup(se)
	minis[se.id] = nm
	var tp := board_view.cell_pos(se.cell)
	nm.position = tp
	nm.visible = true
	var col := Color(se.color)
	var skind := str(ev.get("kind", "ally"))
	if skind == "wall":
		Audio.play("wall_rise")
		nm.position = tp - Vector3(0, 0.8, 0)
		create_tween().tween_property(nm, "position", tp, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		burst(tp + Vector3(0, 0.1, 0), col.lerp(Color(0.6, 0.55, 0.5), 0.5), 14)
		shake(0.04)
		await _wait(0.12)
		return
	if skind == "object":
		Audio.play("summon_small")
		nm.position = tp + Vector3(0, 2.5, 0)
		var dtw := create_tween()
		dtw.tween_property(nm, "position", tp, 0.34).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		await dtw.finished
		burst(tp + Vector3(0, 0.2, 0), col, 16)
		return
	Audio.play("summon")
	nm.scale = Vector3(0.01, 0.01, 0.01)
	var stw := create_tween()
	stw.tween_property(nm, "scale", Vector3.ONE, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	burst(tp + Vector3(0, 0.5, 0), col.lightened(0.3), 34)
	var flash := OmniLight3D.new()
	flash.light_color = col.lightened(0.3)
	flash.light_energy = 5.0
	flash.omni_range = 3.2
	flash.position = tp + Vector3(0, 0.9, 0)
	add_child(flash)
	var ftw := create_tween()
	ftw.tween_property(flash, "light_energy", 0.0, 0.7)
	ftw.tween_callback(flash.queue_free)
	float_text(tp + Vector3(0, nm.top + 0.35, 0), se.name, Color(0.6, 1.0, 0.7), 1.5)
	await stw.finished
	var foe := board.nearest_enemy_to(se.cell)
	if foe != null:
		nm.face(board_view.cell_pos(foe.cell), true)


## Дуга полёта: t от 0 до 1, по пути подъём на высоту h.
func _arc(node: Node3D, a: Vector3, b: Vector3, h: float, dur: float, spin: float = 0.0) -> void:
	var tw := create_tween()
	tw.tween_method(_arc_step.bind(node, a, b, h, spin), 0.0, 1.0, dur)
	await tw.finished


func _arc_step(t: float, node: Node3D, a: Vector3, b: Vector3, h: float, spin: float) -> void:
	if not is_instance_valid(node):
		return
	node.position = a.lerp(b, t) + Vector3(0, sin(t * PI) * h, 0)
	if spin != 0.0:
		node.rotation.x += spin * 0.016
		node.rotation.z += spin * 0.011


## Предметы из воздуха: возникают над ладонью ученика, зависают, летят в цель.
func _fx_conjure(ev: Dictionary) -> void:
	var col := Color(Balance.SCHOOL_COLORS.get(str(ev.get("school", "force")), "#ffffff"))
	var from := pos(ev.get("from", Vector2i(0, 0)))
	var to := pos(ev.get("cell", Vector2i(0, 0)))
	var n := int(ev.get("count", 1))
	var objs: Array = []
	Audio.play("conjure")
	for i in n:
		var holder := Node3D.new()
		var icon := str(ev.get("icon", ""))
		if icon == "":
			icon = str(Balance.SHAPE_ICONS.get(str(ev.get("shape", "box")), "📦"))
		var glow := Sprite3D.new()
		glow.texture = board_view._puff_texture()
		glow.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		glow.shaded = false
		glow.pixel_size = 0.011
		glow.modulate = Color(col.r, col.g, col.b, 0.55)
		glow.position = Vector3(0, 0, -0.02)
		holder.add_child(glow)
		var pic := Label3D.new()
		pic.text = icon
		pic.font_size = 220
		pic.pixel_size = 0.0042
		pic.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		pic.shaded = false
		pic.no_depth_test = true
		holder.add_child(pic)
		var trail := CPUParticles3D.new()
		trail.amount = 16
		trail.lifetime = 0.45
		trail.local_coords = false
		trail.direction = Vector3.UP
		trail.spread = 180.0
		trail.gravity = Vector3.ZERO
		trail.initial_velocity_min = 0.2
		trail.initial_velocity_max = 0.6
		var tsm := SphereMesh.new()
		tsm.radius = 0.03
		tsm.height = 0.06
		var tmat := StandardMaterial3D.new()
		tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tmat.albedo_color = col.lightened(0.3)
		tsm.material = tmat
		trail.mesh = tsm
		holder.add_child(trail)
		var lbl := Label3D.new()
		lbl.text = str(ev.get("name", ""))
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.font_size = 26
		lbl.pixel_size = 0.005
		lbl.outline_size = 12
		lbl.modulate = Color(1.0, 0.95, 0.8)
		lbl.position = Vector3(0, -0.45, 0)
		holder.add_child(lbl)
		var side := (float(i) - (n - 1) / 2.0) * 0.75
		holder.position = from + Vector3(side, 1.5, 0.2)
		holder.scale = Vector3(0.01, 0.01, 0.01)
		add_child(holder)
		objs.append(holder)
		create_tween().tween_property(holder, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		burst(holder.position, col.lightened(0.4), 12)
	await _wait(0.5)
	Audio.play("whoosh")
	var last: Node3D = null
	for i in objs.size():
		var h: Node3D = objs[i]
		var spread := Vector3(randf_range(-0.25, 0.25), 0.15, randf_range(-0.25, 0.25))
		if i > 0:
			await _wait(0.12)
		_arc(h, h.position, to + spread + Vector3(0, 0.3, 0), 1.1, 0.42, 0.0)
		last = h
	await _wait(0.45)
	Audio.play("crash")
	for h2 in objs:
		burst(h2.position + Vector3(0, 0.2, 0), col, 26)
		h2.queue_free()
	shake(0.1)
	_flash(to + Vector3(0, 0.8, 0), col, 5.0)


## Телекинез: предмет поднимается в сиянии, зависает и бьёт по цели.
func _fx_hurl(m: MiniView, ev: Dictionary) -> void:
	var a := pos(ev.get("from", Vector2i(0, 0)))
	var b := pos(ev.get("to", Vector2i(0, 0)))
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.75, 0.55, 1.0)
	glow.light_energy = 2.5
	glow.omni_range = 2.4
	glow.position = Vector3(0, 0.6, 0)
	m.add_child(glow)
	Audio.play("levitate")
	var up := create_tween()
	up.tween_property(m, "position", a + Vector3(0, 1.3, 0), 0.45).set_trans(Tween.TRANS_SINE)
	await up.finished
	await _wait(0.12)
	Audio.play("whoosh")
	await _arc(m, m.position, b + Vector3(0, 0.25, 0), 0.5, 0.34, 9.0)
	glow.queue_free()
	Audio.play("crash")
	shake(0.18)
	burst(b + Vector3(0, 0.3, 0), Color(0.7, 0.62, 0.52), 34)
	_flash(b + Vector3(0, 0.8, 0), Color(1.0, 0.8, 0.5), 4.0)


## Тучи и тотемы: молния или шарик стихии бьёт цель.
func _fx_zone(m: MiniView, ev: Dictionary) -> void:
	var school := str(ev.get("school", "force"))
	var col := Color(Balance.SCHOOL_COLORS.get(school, "#ffffff"))
	var to := pos(ev.get("at", Vector2i(0, 0))) + Vector3(0, 0.4, 0)
	var from := to + Vector3(0, 2.4, 0)
	if m != null:
		from = m.position + Vector3(0, m.top * 0.7, 0)
	elif _storm_node != null and is_instance_valid(_storm_node):
		from = _storm_node.position + Vector3(0, -0.4, 0)
		var cl: OmniLight3D = _storm_node.get_meta("light")
		cl.light_energy = 9.0
		create_tween().tween_property(cl, "light_energy", 0.7, 0.5)
	Audio.play("magic_" + school)
	if school == "lightning":
		var pts: Array = [from]
		for i in 3:
			var t := float(i + 1) / 4.0
			pts.append(from.lerp(to, t) + Vector3(randf_range(-0.25, 0.25), 0, randf_range(-0.25, 0.25)))
		pts.append(to)
		for i in range(pts.size() - 1):
			var seg := MeshInstance3D.new()
			var bm := BoxMesh.new()
			var d: Vector3 = pts[i + 1] - pts[i]
			bm.size = Vector3(0.06, 0.06, d.length())
			seg.mesh = bm
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = Color(1.0, 1.0, 0.8)
			mat.emission_enabled = true
			mat.emission = col
			mat.emission_energy_multiplier = 6.0
			seg.material_override = mat
			seg.transform = Transform3D(Basis.looking_at(d.normalized(), Vector3.UP), (pts[i] + pts[i + 1]) / 2.0)
			add_child(seg)
			var ft := create_tween()
			ft.tween_property(mat, "albedo_color:a", 0.0, 0.3).from(1.0)
			ft.tween_callback(seg.queue_free)
		await _wait(0.12)
	else:
		await _drop_orb(from, to, col)
	burst(to, col, 24)
	_flash(to + Vector3(0, 0.6, 0), col, 5.0)
	shake(0.06)


func _drop_orb(from: Vector3, to: Vector3, col: Color) -> void:
	var orb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.1
	sm.height = 0.2
	orb.mesh = sm
	var om := StandardMaterial3D.new()
	om.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	om.albedo_color = col
	om.emission_enabled = true
	om.emission = col
	om.emission_energy_multiplier = 5.0
	orb.material_override = om
	orb.position = from
	add_child(orb)
	var tw := create_tween()
	tw.tween_property(orb, "position", to, 0.28).set_ease(Tween.EASE_IN)
	await tw.finished
	orb.queue_free()


func _flash(at: Vector3, col: Color, energy: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = 3.4
	l.position = at
	add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "light_energy", 0.0, 0.5)
	tw.tween_callback(l.queue_free)


## Двойник колдует вместе с учеником: поза колдовства, малый круг, выстрел из его рук.
func echo_bolt(caster_id: String, at: Vector3, school: String, vis: Dictionary = {}) -> void:
	var m: MiniView = minis.get(caster_id)
	if m == null or not m.visible:
		return
	m.cast(at)
	var col := Color(str(vis["color"])) if vis.has("color") else Color(Balance.SCHOOL_COLORS.get(school, "#ffffff"))
	SpellFx.magic_circle(self, m.position, at, col, 2, 0.9)
	await _wait(0.2)
	await bolt(caster_id, at, school, vis)


## Комната зачищена: решётка прохода поднимается, проход светится.
func table_exit_open(c: Vector2i) -> void:
	board_view.set_exit(c, true)
	Audio.play("crash", -8.0, 0.6)
	_flash(pos(c) + Vector3(0, 1.0, 0), Color(1.0, 0.85, 0.5), 5.0)


## Реплика фишки по id (ученик называет заклинание).
func say_line(id: String, text: String) -> void:
	var m: MiniView = minis.get(id)
	if m != null:
		_speech(m, text)


## Реплика над фишкой: пузырёк, который держится пару секунд.
func _speech(m: MiniView, text: String) -> void:
	if text == "":
		return
	var l := Label3D.new()
	l.text = "«%s»" % text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.render_priority = 12
	l.font_size = 34
	l.pixel_size = 0.0055
	l.outline_size = 16
	l.outline_modulate = Color(0.05, 0.03, 0.02, 0.95)
	l.modulate = Color(1.0, 0.96, 0.82)
	l.width = 380.0
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.position = m.position + Vector3(0, m.top + 0.75, 0)
	_float_root.add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", l.position.y + 0.25, 2.6)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.6).set_delay(2.0)
	tw.tween_callback(l.queue_free)


# ---------------------------------------------------------------- туча, предметы-картинки, телепорт

var _storm_node: Node3D = null


## Туча над врагом: плывёт сверху, бьёт молнией (или поливает, или сыплет градом) и рассеивается.
func _storm_fx(ev: Dictionary) -> void:
	var cell: Vector2i = ev.get("cell", Vector2i(0, 0))
	var school := str(ev.get("school", "lightning"))
	if str(ev.get("phase", "")) == "arrive":
		if _storm_node != null and is_instance_valid(_storm_node):
			_storm_node.queue_free()
		var node := _make_storm_cloud(school)
		var base := pos(cell) + Vector3(0, 2.15, 0)
		node.position = base + Vector3(-2.2, 0.9, 0)
		node.scale = Vector3(0.05, 0.05, 0.05)
		add_child(node)
		_storm_node = node
		Audio.play("magic_wind", -2.0)
		var tw := create_tween().set_parallel(true)
		tw.tween_property(node, "position", base, 0.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(node, "scale", Vector3.ONE, 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		await tw.finished
		await _wait(0.25)
	elif _storm_node != null and is_instance_valid(_storm_node):
		var node2 := _storm_node
		_storm_node = null
		var tw2 := create_tween().set_parallel(true)
		tw2.tween_property(node2, "scale", Vector3(0.05, 0.05, 0.05), 0.7)
		tw2.tween_property(node2, "position:y", node2.position.y + 1.2, 0.7)
		await tw2.finished
		node2.queue_free()


## Красивая туча: десятки мягких круглых клубов, тёмное брюхо и светлая макушка, под ней дождь, град или пепел.
var _cloud_tex: GradientTexture2D


## Клуб кучевого облака: почти круглый, с мягким краем (в отличие от размытого пятна тумана).
func _cloud_texture() -> GradientTexture2D:
	if _cloud_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1.0))
		g.set_color(1, Color(1, 1, 1, 0.0))
		g.add_point(0.6, Color(1, 1, 1, 0.92))
		_cloud_tex = GradientTexture2D.new()
		_cloud_tex.gradient = g
		_cloud_tex.fill = GradientTexture2D.FILL_RADIAL
		_cloud_tex.fill_from = Vector2(0.5, 0.5)
		_cloud_tex.fill_to = Vector2(1.0, 0.5)
		_cloud_tex.width = 128
		_cloud_tex.height = 128
	return _cloud_tex


func _make_storm_cloud(school: String) -> Node3D:
	var root := Node3D.new()
	var tints := {"lightning": Color(0.55, 0.58, 0.74), "water": Color(0.5, 0.62, 0.8), "frost": Color(0.82, 0.92, 1.0),
		"fire": Color(0.55, 0.34, 0.3), "shadow": Color(0.35, 0.3, 0.45), "nature": Color(0.5, 0.7, 0.5)}
	var tint: Color = tints.get(school, Color(0.62, 0.64, 0.74))
	var tex := _cloud_texture()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 38:
		var sp := Sprite3D.new()
		sp.texture = tex
		sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sp.shaded = false
		sp.pixel_size = rng.randf_range(0.006, 0.011)
		var a := rng.randf() * TAU
		var r := rng.randf() * 0.62
		var hh := rng.randf()
		sp.position = Vector3(cos(a) * r, hh * 0.38, sin(a) * r * 0.7)
		var shade := lerpf(0.3, 0.85, hh)
		sp.modulate = Color(minf(1.0, tint.r * shade), minf(1.0, tint.g * shade), minf(1.0, tint.b * shade), rng.randf_range(0.45, 0.7))
		root.add_child(sp)
	var col := Color(Balance.SCHOOL_COLORS.get(school, "#ffffff"))
	var light := OmniLight3D.new()
	light.light_color = col.lightened(0.3)
	light.light_energy = 0.45
	light.omni_range = 3.0
	light.position = Vector3(0, -0.2, 0)
	root.add_child(light)
	root.set_meta("light", light)
	var drops := CPUParticles3D.new()
	drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	drops.emission_box_extents = Vector3(0.8, 0.05, 0.6)
	drops.direction = Vector3(0, -1, 0)
	drops.spread = 5.0
	drops.position = Vector3(0, -0.1, 0)
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	match school:
		"frost":
			drops.amount = 40
			drops.lifetime = 0.9
			drops.gravity = Vector3(0, -3, 0)
			drops.initial_velocity_min = 2.0
			drops.initial_velocity_max = 3.0
			var hs := SphereMesh.new()
			hs.radius = 0.035
			hs.height = 0.07
			hs.material = dm
			dm.albedo_color = Color(0.9, 0.97, 1.0)
			drops.mesh = hs
		"fire":
			drops.amount = 30
			drops.lifetime = 0.9
			drops.gravity = Vector3(0, -2, 0)
			drops.initial_velocity_min = 1.0
			drops.initial_velocity_max = 2.0
			var es := SphereMesh.new()
			es.radius = 0.03
			es.height = 0.06
			es.material = dm
			dm.albedo_color = Color(1.0, 0.6, 0.2)
			dm.emission_enabled = true
			dm.emission = Color(1.0, 0.45, 0.1)
			drops.mesh = es
		_:
			drops.amount = 70 if school == "water" else 26
			drops.lifetime = 0.55
			drops.gravity = Vector3(0, -9, 0)
			drops.initial_velocity_min = 5.0
			drops.initial_velocity_max = 6.5
			var bm := BoxMesh.new()
			bm.size = Vector3(0.012, 0.22, 0.012)
			bm.material = dm
			dm.albedo_color = Color(0.75, 0.85, 1.0, 0.8)
			dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			drops.mesh = bm
	drops.local_coords = false
	drops.emitting = true
	root.add_child(drops)
	return root


## Вспышка кольца на столе: колонна света и расходящийся круг. arriving=false — схлопывается.
func _tp_fx(at: Vector3, col: Color, arriving: bool) -> void:
	burst(at + Vector3(0, 0.6, 0), col.lightened(0.3), 44)
	_flash(at + Vector3(0, 1.0, 0), col, 6.0)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.26
	tm.outer_radius = 0.32
	ring.mesh = tm
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.albedo_color = Color(col.r, col.g, col.b, 0.9)
	ring.material_override = rm
	ring.position = at + Vector3(0, 0.1, 0)
	add_child(ring)
	var s0 := 0.3 if arriving else 2.4
	var s1 := 2.4 if arriving else 0.2
	ring.scale = Vector3(s0, 1, s0)
	var rt := create_tween().set_parallel(true)
	rt.tween_property(ring, "scale", Vector3(s1, 1, s1), 0.5)
	rt.tween_property(rm, "albedo_color:a", 0.0, 0.5).set_delay(0.15)
	rt.chain().tween_callback(ring.queue_free)
	var pillar := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.28
	cm.bottom_radius = 0.28
	cm.height = 2.6
	pillar.mesh = cm
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.albedo_color = Color(col.r, col.g, col.b, 0.45)
	pillar.material_override = pm
	pillar.position = at + Vector3(0, 1.3, 0)
	add_child(pillar)
	var pt := create_tween().set_parallel(true)
	pt.tween_property(pillar, "scale", Vector3(0.1, 1.0, 0.1), 0.5)
	pt.tween_property(pm, "albedo_color:a", 0.0, 0.5)
	pt.chain().tween_callback(pillar.queue_free)


# ---------------------------------------------------------------- умения боссов

var _links := {}  # id босса -> {id цели -> MeshInstance3D луч}


func _make_beam() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.75, 0.4, 1.0, 0.8)
	mat.emission_enabled = true
	mat.emission = Color(0.7, 0.35, 1.0)
	mat.emission_energy_multiplier = 3.0
	mat.no_depth_test = true  # луч виден сквозь фигурки и стены, на любом приближении
	mat.render_priority = 5
	mi.material_override = mat
	mi.visible = false   # связь душ скрыта: игрок догадывается сам (капитан: лучи выглядят плохо и выдают тайну)
	add_child(mi)
	return mi


## Связь: фиолетовые лучи от босса к тем, кто принимает его урон.
func _link_fx(ev: Dictionary) -> void:
	var boss := str(ev.get("source", ""))
	_clear_links(boss)
	var beams := {}
	for t in ev.get("targets", []):
		beams[str(t)] = _make_beam()
	_links[boss] = beams
	# связь невидима: ни лучей, ни надписи — только тихий звук молитвы
	Audio.play("levitate", -10.0)
	await _wait(0.1)


## Лучи связи по состоянию правил: пока связь жива, лучи есть всегда (и после перезагрузки комнаты).
func sync_links(board: BoardState) -> void:
	var alive := {}
	for e in board.entities.values():
		if e.is_active() and not e.link_ids.is_empty():
			alive[e.id] = true
			var beams: Dictionary = _links.get(e.id, {})
			for t in e.link_ids:
				var o := board.get_entity(str(t))
				if o != null and o.is_active() and not beams.has(str(t)):
					beams[str(t)] = _make_beam()
			for t in beams.keys():
				var o2 := board.get_entity(str(t))
				if o2 == null or not o2.is_active() or not e.link_ids.has(t):
					if is_instance_valid(beams[t]):
						beams[t].queue_free()
					beams.erase(t)
			_links[e.id] = beams
	for b in _links.keys():
		if not alive.has(b):
			_clear_links(b)


## Выход босса: тряска, вспышка, имя крупно, тяжёлый звук.
func _boss_intro(ev: Dictionary) -> void:
	var c: Vector2i = ev.get("cell", Vector2i.ZERO)
	var p := pos(c)
	Audio.play("legend")
	Audio.play("crash", -4.0, 0.7)
	Audio.music("boss")  # своя тема босса
	shake(0.25)
	_flash(p + Vector3(0, 1.2, 0), Color(0.8, 0.5, 1.0), 9.0)
	burst(p + Vector3(0, 0.6, 0), Color(0.75, 0.45, 1.0), 80)
	float_text(p + Vector3(0, 2.2, 0), str(ev.get("name", "Босс")), Color(1.0, 0.75, 0.4), 2.4)
	if follow:
		_cam_target = _clamp_pan(Vector3(p.x, 0, p.z))  # камера смотрит на выход босса
	await _wait(0.9)


func _clear_links(boss: String) -> void:
	if _links.has(boss):
		for b in (_links[boss] as Dictionary).values():
			if is_instance_valid(b):
				b.queue_free()
		_links.erase(boss)


## Ключ выпал: золотой ключ поднимается над павшим, светится и крутится, потом летит к ученику.
func _key_fx(at: Vector3, board: BoardState) -> void:
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.95, 0.72, 0.25)
	gold.metallic = 0.9
	gold.roughness = 0.25
	gold.emission_enabled = true
	gold.emission = Color(1.0, 0.7, 0.2)
	gold.emission_energy_multiplier = 1.6
	var key := Node3D.new()
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.06
	tm.outer_radius = 0.1
	ring.mesh = tm
	ring.rotation.x = PI / 2.0
	ring.position = Vector3(-0.17, 0, 0)
	ring.material_override = gold
	key.add_child(ring)
	var shaft := MeshInstance3D.new()
	var sb := BoxMesh.new()
	sb.size = Vector3(0.3, 0.035, 0.035)
	shaft.mesh = sb
	shaft.position = Vector3(0.06, 0, 0)
	shaft.material_override = gold
	key.add_child(shaft)
	for i in 2:
		var tooth := MeshInstance3D.new()
		var tb := BoxMesh.new()
		tb.size = Vector3(0.035, 0.08, 0.035)
		tooth.mesh = tb
		tooth.position = Vector3(0.14 + i * 0.06, -0.05, 0)
		tooth.material_override = gold
		key.add_child(tooth)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.75, 0.3)
	light.light_energy = 2.5
	light.omni_range = 2.5
	key.add_child(light)
	key.position = at + Vector3(0, 0.4, 0)
	add_child(key)
	burst(at + Vector3(0, 0.5, 0), Color(1.0, 0.8, 0.35), 40)
	float_text(at + Vector3(0, 1.8, 0), "Ключ!", Color(1.0, 0.82, 0.35), 2.2)
	Audio.play("legend", -6.0)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(key, "position", at + Vector3(0, 1.3, 0), 0.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(key, "rotation:y", TAU * 1.5, 1.4)
	await tw.finished
	await _wait(0.3)
	var pl := minis.get(board.player_id) as MiniView
	if pl != null:
		var fly := create_tween()
		fly.tween_property(key, "position", pl.position + Vector3(0, pl.top * 0.7, 0), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		await fly.finished
		burst(pl.position + Vector3(0, pl.top * 0.7, 0), Color(1.0, 0.8, 0.35), 20)
	Audio.play("ui_quill", -4.0)
	key.queue_free()


## Выпил зелье: лечение — зелёный свет, искры и плюсы поднимаются вверх; мана — синее сияние закручивается вокруг.
func _potion_fx(m: MiniView, col: Color, heal: bool) -> void:
	var at := m.position
	var light := OmniLight3D.new()
	light.light_color = col
	light.light_energy = 3.0
	light.omni_range = 2.2
	light.position = at + Vector3(0, 0.8, 0)
	add_child(light)
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 46
	p.lifetime = 1.4
	p.explosiveness = 0.15
	p.position = at + Vector3(0, 0.15, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 0.42
	p.emission_ring_inner_radius = 0.3
	p.emission_ring_height = 0.05
	p.direction = Vector3.UP
	p.spread = 8.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 0.7
	p.initial_velocity_max = 1.3
	if not heal:
		p.tangential_accel_min = 2.5   # мана закручивается вокруг
		p.tangential_accel_max = 3.5
	var sm := SphereMesh.new()
	sm.radius = 0.035
	sm.height = 0.07
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 3.0
	sm.material = mat
	p.mesh = sm
	add_child(p)
	p.emitting = true
	if heal:
		for i in 4:
			float_text(at + Vector3(randf_range(-0.35, 0.35), m.top * 0.5 + i * 0.15, randf_range(-0.2, 0.2)), "+", col, 1.0)
	Audio.play("heal" if heal else "ward", -2.0)
	var tw := create_tween()
	tw.tween_property(light, "light_energy", 0.0, 1.4)
	tw.tween_callback(light.queue_free)
	get_tree().create_timer(2.0).timeout.connect(p.queue_free)


## Связь душ не рисуем совсем (капитан 22.11 и 23.11: розовой линии быть не должно) — лучи всегда скрыты.
func _update_links() -> void:
	for boss in _links.keys():
		for beam in (_links[boss] as Dictionary).values():
			if is_instance_valid(beam):
				beam.visible = false


## Невидимая рука: синяя полупрозрачная ладонь опускается на цель и смахивает её.
func _fx_hand(ev: Dictionary, board: BoardState) -> void:
	var tm: MiniView = minis.get(str(ev.get("target", "")))
	var sm: MiniView = minis.get(str(ev.get("source", "")))
	if tm == null:
		return
	var col := Color(0.35, 0.65, 1.0)
	var hand := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(col.r, col.g, col.b, 0.62)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.0
	var palm := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.55, 0.12, 0.6)
	palm.mesh = pm
	palm.material_override = mat
	hand.add_child(palm)
	for i in 4:
		var fi := MeshInstance3D.new()
		var cm := CapsuleMesh.new()
		cm.radius = 0.055
		cm.height = 0.5 - abs(i - 1.5) * 0.05
		fi.mesh = cm
		fi.material_override = mat
		fi.rotation = Vector3(PI / 2.0, 0, 0)
		fi.position = Vector3(-0.2 + i * 0.134, 0, 0.5)
		hand.add_child(fi)
	var th := MeshInstance3D.new()
	var tcm := CapsuleMesh.new()
	tcm.radius = 0.06
	tcm.height = 0.38
	th.mesh = tcm
	th.material_override = mat
	th.rotation = Vector3(PI / 2.0, 0, -0.9)
	th.position = Vector3(0.36, 0, 0.18)
	hand.add_child(th)
	var tpos := tm.position
	hand.position = tpos + Vector3(0, 2.6, 0)
	hand.scale = Vector3.ONE * 1.5
	if sm != null:
		var dirv := tpos - sm.position
		hand.rotation.y = atan2(dirv.x, dirv.z)
	add_child(hand)
	Audio.play("levitate")
	float_text(tpos + Vector3(0, tm.top + 0.5, 0), "Невидимая рука", Color(0.55, 0.78, 1.0), 1.4)
	var down := create_tween()
	down.tween_property(hand, "position", tpos + Vector3(0, 0.55, 0), 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	await down.finished
	Audio.play("crash")
	shake(0.16)
	burst(tpos + Vector3(0, 0.6, 0), col, 36)
	_flash(tpos + Vector3(0, 1.0, 0), col, 5.0)
	var sweep := create_tween().set_parallel(true)
	var away := (tpos - sm.position).normalized() * 1.4 if sm != null else Vector3(1, 0, 0)
	sweep.tween_property(hand, "position", hand.position + away, 0.3)
	sweep.tween_property(mat, "albedo_color:a", 0.0, 0.35).set_delay(0.1)
	sweep.chain().tween_callback(hand.queue_free)
	await _wait(0.25)


# ---------------------------------------------------------------- кровь

func _blood_texture() -> GradientTexture2D:
	if _blood_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1.0))
		g.set_color(1, Color(1, 1, 1, 0.0))
		g.add_point(0.55, Color(1, 1, 1, 0.9))
		_blood_tex = GradientTexture2D.new()
		_blood_tex.gradient = g
		_blood_tex.fill = GradientTexture2D.FILL_RADIAL
		_blood_tex.fill_from = Vector2(0.5, 0.5)
		_blood_tex.fill_to = Vector2(1.0, 0.5)
		_blood_tex.width = 96
		_blood_tex.height = 96
	return _blood_tex


func clear_blood() -> void:
	for n in _blood_items:
		if is_instance_valid(n):
			n.queue_free()
	_blood_items.clear()


func _bleeds(e: EntityState) -> bool:
	return e != null and e.kind != "prop" and not (e.model in ["wisp", "cloud", "totem", "echo"])


## Цвет «крови»: у людей красный, у костяков костяная пыль, у кляксы чернила, у голема каменная крошка.
func _blood_color(e: EntityState) -> Color:
	match e.model:
		"blot":
			return Color(0.12, 0.07, 0.24)
		"skeleton":
			return Color(0.88, 0.85, 0.76)
		"golem":
			return Color(0.55, 0.55, 0.6)
		"dragon":
			return Color(0.45, 0.08, 0.04)
	return Color(0.62, 0.04, 0.05)


## Кровь — наклейки: ложатся на пол (и на склон), брызги — на ближнюю стену, если она рядом.
func _splat(at: Vector3, col: Color, size: float) -> void:
	while _blood_items.size() > 90:
		var old = _blood_items.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	var floor_y := BoardView.TILE_H + 0.04 + board_view.floor_h_at(board_view.to_local(at))
	var d := Decal.new()
	var sz := size * randf_range(1.8, 2.5)
	d.size = Vector3(sz, 0.6, sz)
	# красная кровь — настоящая текстура брызг (CC0, art/fx/blood_*.png); зелёная, чернильная и пр. — рисованная, в цвет
	var red := col.r > col.g * 1.5 and col.r > col.b * 1.5
	d.texture_albedo = _blood_splat(randi() % 4) if red else _splatter_texture(randi() % 4)
	d.modulate = Color(1.05, 1.0, 1.0, 0.95) if red else Color(col.r * 0.5, col.g * 0.42, col.b * 0.42, 0.92)
	d.albedo_mix = 1.0
	d.position = Vector3(at.x, floor_y + 0.1, at.z)
	d.rotation.y = randf() * TAU
	d.scale = Vector3(0.2, 1, 0.2)
	_blood_root.add_child(d)
	_blood_items.append(d)
	create_tween().tween_property(d, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# брызги на стену рядом
	if _snd_board != null and size >= 0.3:
		var c := board_view.cell_at(board_view.to_local(at))
		for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var wc: Vector2i = c + dv
			var t: EntityState = _snd_board.terrain.get(wc)
			if t == null or randf() > 0.85:
				continue
			var normal := Vector3(dv.x, 0, dv.y)
			var face := board_view.cell_pos(c) + normal * (BoardView.TILE * 0.5)
			var wd := Decal.new()
			var ws := size * randf_range(1.4, 2.0)
			wd.size = Vector3(ws, 0.6, ws)
			wd.texture_albedo = _blood_splat(randi() % 4) if red else _splatter_texture(randi() % 4)
			wd.modulate = d.modulate
			wd.albedo_mix = 1.0
			# наклейка смотрит в стену: её ось −Y — к стене
			wd.basis = Basis(normal.cross(Vector3.UP).normalized(), -normal, Vector3.UP).orthonormalized()
			wd.position = face - normal * 0.2 + Vector3(randf_range(-0.2, 0.2) * absf(normal.z), randf_range(0.25, 0.75), randf_range(-0.2, 0.2) * absf(normal.x))
			_blood_root.add_child(wd)
			_blood_items.append(wd)
			break


## Пятна из CC0-текстуры «Blood Splatter» (ExileGL), нарезка — tools/make_blood.gd.
func _blood_splat(k: int) -> Texture2D:
	var t: Texture2D = load("res://art/fx/blood_%d.png" % k)
	return t if t != null else _splatter_texture(k)


var _splatters: Array = []


## Брызги крови, нарисованные кодом: неровное пятно, подтёки-лучи, капли вокруг, к краю темнее. 4 варианта.
func _splatter_texture(k: int) -> Texture2D:
	if _splatters.size() > k:
		return _splatters[k]
	var n := 192
	var rng := RandomNumberGenerator.new()
	rng.seed = 777 + k * 31
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := Vector2(n / 2.0, n / 2.0)
	var harm: Array = []
	for i in 6:
		harm.append([rng.randf_range(0.04, 0.16), rng.randi_range(2, 9), rng.randf() * TAU])
	var drops: Array = []
	for i in rng.randi_range(10, 22):
		var ang := rng.randf() * TAU
		var dist := rng.randf_range(0.42, 0.95) * n * 0.5
		drops.append([c + Vector2(cos(ang), sin(ang)) * dist, rng.randf_range(1.5, 6.0)])
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5, y + 0.5)
			var v := p - c
			var ang := atan2(v.y, v.x)
			var rr := 0.3
			for hm in harm:
				rr += float(hm[0]) * sin(float(hm[1]) * ang + float(hm[2]))
			var r := v.length() / (n * 0.5)
			var a := 0.0
			var shade := 1.0
			if r < rr:
				a = 1.0
				shade = lerpf(0.75, 1.05, clampf(1.0 - r / rr, 0.0, 1.0))   # к краю темнее (засохшее)
			for dr in drops:
				if p.distance_to(dr[0]) < float(dr[1]):
					a = 1.0
					shade = 0.85
			if a > 0.0:
				img.set_pixel(x, y, Color(shade, shade, shade, a))
	var tex := ImageTexture.create_from_image(img)
	_splatters.append(tex)
	return tex


func _blood_burst(at: Vector3, col: Color, amount: int, big: bool) -> void:
	var bp := CPUParticles3D.new()
	bp.one_shot = true
	bp.amount = amount
	bp.lifetime = 0.75
	bp.explosiveness = 1.0
	bp.direction = Vector3.UP
	bp.spread = 160.0
	bp.gravity = Vector3(0, -10.0, 0)
	bp.initial_velocity_min = 1.4
	bp.initial_velocity_max = 4.6 if big else 3.2
	bp.scale_amount_min = 0.5
	bp.scale_amount_max = 1.6 if big else 1.1
	var sm := SphereMesh.new()
	sm.radius = 0.04
	sm.height = 0.08
	sm.radial_segments = 6
	sm.rings = 3
	var mm := StandardMaterial3D.new()
	mm.albedo_color = col
	mm.roughness = 0.2
	sm.material = mm
	bp.mesh = sm
	bp.position = at
	add_child(bp)
	bp.emitting = true
	get_tree().create_timer(1.4).timeout.connect(bp.queue_free)


func _bleed(m: MiniView, e: EntityState, amt: int, school: String, gore: bool) -> void:
	if not _bleeds(e) or amt <= 0 or school in ["burn_tick", "poison_tick"]:
		return
	var col := _blood_color(e)
	var chest := m.position + Vector3(0, m.top * 0.55, 0)
	_blood_burst(chest, col, 10 + amt * 5, false)
	if amt >= 2 or gore:
		_splat(m.position + Vector3(randf_range(-0.25, 0.25), 0, randf_range(-0.25, 0.25)), col, 0.3 + 0.07 * mini(amt, 7))
	if gore:
		_gore(m, e, col, 1.0)


## Брызги и ошмётки: тяжёлый удар размазывает цель по столу.
func _gore(m: MiniView, e: EntityState, col: Color, scale_: float) -> void:
	var chest := m.position + Vector3(0, m.top * 0.5, 0)
	_blood_burst(chest, col, 46, true)
	Audio.play("splat")
	shake(0.14)
	for i in 4:
		_splat(m.position + Vector3(randf_range(-0.5, 0.5), 0, randf_range(-0.5, 0.5)), col, 0.5 * scale_ + randf() * 0.35)
	for i in 6:
		var chunk := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var cs := randf_range(0.05, 0.11)
		bm.size = Vector3(cs, cs, cs)
		chunk.mesh = bm
		var cmat := StandardMaterial3D.new()
		cmat.albedo_color = col.darkened(0.1)
		cmat.roughness = 0.3
		chunk.material_override = cmat
		chunk.position = chest
		add_child(chunk)
		var land := Vector3(m.position.x + randf_range(-0.9, 0.9), BoardView.TILE_H + 0.08 + board_view.floor_h_at(m.position), m.position.z + randf_range(-0.9, 0.9))
		_arc(chunk, chest, land, 0.9, randf_range(0.35, 0.55), 22.0)
		get_tree().create_timer(0.6).timeout.connect(func():
			_splat(Vector3(land.x, 0, land.z), col, 0.22)
			chunk.queue_free())
	float_text(chest + Vector3(0, 0.6, 0), "Хрясь!", Color(0.95, 0.15, 0.12), 1.2)


## Как умирает существо — по его невербальному звуку: кости и камень рассыпаются, слизь растекается,
## духи и тучи развеиваются, остальные расплющиваются с кровью.
static func death_mode(cry: String) -> String:
	match cry:
		"bones", "stone":
			return "crumble"
		"slime":
			return "splash"
		"poof":
			return "poof"
	return "flatten"


## Лужа крови, которая растекается после смерти.
func _pool(at: Vector3, col: Color, size: float) -> void:
	_splat(at, col, size * 0.45)
	if _blood_items.is_empty():
		return
	var pool: Node3D = _blood_items.back()
	if not is_instance_valid(pool):
		return
	var tw := create_tween()
	tw.tween_interval(0.2)
	tw.tween_property(pool, "scale", Vector3(size * 1.6, 1, size * 1.6), 1.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## Приземление после толчка: пыль и глухой удар.
func _land_fx(at: Vector3) -> void:
	burst(at + Vector3(0, 0.12, 0), Color(0.62, 0.55, 0.45), 18)
	Audio.play("land", -3.0, randf_range(0.9, 1.1))
	shake(0.05)


## Разлёт предмета или тела на куски. Материал задаёт форму, цвет, количество и звук:
## wood — щепки и доски, stone — обломки и пыль, metal — болты и обручи, glass / ice — осколки, plant — ветки,
## magic — искры, bone — кости.
const SHATTER := {
	"wood": {"n": 12, "size": Vector3(0.03, 0.03, 0.22), "col": Color(0.45, 0.29, 0.14), "sound": "break_wood", "dust": Color(0.5, 0.4, 0.3)},
	"stone": {"n": 10, "size": Vector3(0.11, 0.09, 0.1), "col": Color(0.46, 0.45, 0.44), "sound": "break_stone", "dust": Color(0.6, 0.58, 0.55)},
	"metal": {"n": 7, "size": Vector3(0.05, 0.05, 0.12), "col": Color(0.3, 0.3, 0.32), "sound": "break_metal", "dust": Color(1.0, 0.75, 0.4)},
	"glass": {"n": 16, "size": Vector3(0.09, 0.01, 0.07), "col": Color(0.75, 0.9, 1.0, 0.7), "sound": "break_glass", "dust": Color(0.85, 0.95, 1.0)},
	"ice": {"n": 16, "size": Vector3(0.1, 0.02, 0.08), "col": Color(0.7, 0.9, 1.0, 0.75), "sound": "break_glass", "dust": Color(0.85, 0.95, 1.0)},
	"plant": {"n": 10, "size": Vector3(0.02, 0.02, 0.2), "col": Color(0.2, 0.42, 0.14), "sound": "break_wood", "dust": Color(0.35, 0.5, 0.25)},
	"magic": {"n": 6, "size": Vector3(0.06, 0.06, 0.06), "col": Color(0.85, 0.7, 1.0), "sound": "summon_small", "dust": Color(0.85, 0.7, 1.0)},
	"bone": {"n": 11, "size": Vector3(0.03, 0.03, 0.16), "col": Color(0.88, 0.85, 0.76), "sound": "", "dust": Color(0.8, 0.78, 0.7)},
}


func _shatter(m: MiniView, material: String) -> void:
	var spec: Dictionary = SHATTER.get(material, SHATTER["wood"])
	var center := m.position + Vector3(0, m.top * 0.45, 0)
	if str(spec["sound"]) != "":
		Audio.play(str(spec["sound"]), 0.0, randf_range(0.92, 1.06))
	burst(center, spec["dust"], 34 if material == "stone" else 20)
	if material == "stone":
		shake(0.08)
	var mat := StandardMaterial3D.new()
	var col: Color = spec["col"]
	mat.albedo_color = col
	mat.roughness = 0.12 if material in ["glass", "ice", "metal"] else 0.85
	mat.metallic = 0.7 if material == "metal" else 0.0
	if col.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.emission_enabled = true
		mat.emission = Color(col.r, col.g, col.b) * 0.4
	if material == "magic":
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var base: Vector3 = spec["size"]
	for i in int(spec["n"]):
		var piece := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = base * randf_range(0.6, 1.4)
		piece.mesh = bm
		piece.material_override = mat
		piece.position = center
		piece.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		add_child(piece)
		var ang := randf() * TAU
		var r := randf_range(0.25, 0.95)
		var land := Vector3(m.position.x + cos(ang) * r, BoardView.TILE_H + bm.size.y * 0.5 + 0.01 + board_view.floor_h_at(m.position), m.position.z + sin(ang) * r)
		_arc(piece, center, land, randf_range(0.35, 0.8), randf_range(0.35, 0.6), randf_range(10.0, 26.0))
		# куски лежат на столе, потом тают
		var fade := piece.create_tween()
		fade.tween_interval(4.0 + randf() * 1.5)
		fade.tween_property(piece, "scale", Vector3(0.01, 0.01, 0.01), 0.6)
		fade.tween_callback(piece.queue_free)


func _death_gore(m: MiniView, e: EntityState, gore: bool) -> void:
	if not _bleeds(e):
		return
	var col := _blood_color(e)
	if gore:
		_gore(m, e, col, 1.3)
	else:
		_blood_burst(m.position + Vector3(0, m.top * 0.4, 0), col, 30, true)
		_splat(m.position, col, 0.85)
		_splat(m.position + Vector3(randf_range(-0.4, 0.4), 0, randf_range(-0.4, 0.4)), col, 0.5)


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


func _projectile(from: Vector3, to: Vector3, col: Color = Color(0.9, 0.9, 0.8), magic: bool = false) -> void:
	if not magic:
		await _arrow(from, to)
		return
	var p := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.13 if magic else 0.06
	sm.height = sm.radius * 2.0
	p.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	if magic:
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 4.0
		var gl := OmniLight3D.new()
		gl.light_color = col
		gl.light_energy = 2.0
		gl.omni_range = 2.2
		p.add_child(gl)
	p.material_override = mat
	p.position = from
	add_child(p)
	var tw := create_tween()
	tw.tween_property(p, "position", to, 0.3)
	await tw.finished
	if magic:
		burst(to, col, 20)
	p.queue_free()


## Обычный выстрел — стрела: древко, наконечник, оперение; летит остриём вперёд с лёгкой дугой и втыкается.
func _arrow(from: Vector3, to: Vector3) -> void:
	var a := Node3D.new()
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.45, 0.32, 0.18)
	wood.roughness = 0.8
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.55, 0.56, 0.6)
	iron.metallic = 0.8
	iron.roughness = 0.35
	var feather := StandardMaterial3D.new()
	feather.albedo_color = Color(0.85, 0.82, 0.75)
	feather.cull_mode = BaseMaterial3D.CULL_DISABLED
	var shaft := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.008
	cm.bottom_radius = 0.008
	cm.height = 0.5
	cm.radial_segments = 6
	shaft.mesh = cm
	shaft.material_override = wood
	shaft.rotation.x = PI / 2.0   # вдоль −Z (вперёд для look_at)
	a.add_child(shaft)
	var head := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.0
	hm.bottom_radius = 0.022
	hm.height = 0.07
	hm.radial_segments = 6
	head.mesh = hm
	head.material_override = iron
	head.rotation.x = -PI / 2.0
	head.position = Vector3(0, 0, -0.28)
	a.add_child(head)
	for k in 3:
		var f := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.03, 0.09)
		f.mesh = qm
		f.material_override = feather
		f.rotation = Vector3(PI / 2.0, 0, k * TAU / 3.0)
		f.position = Vector3(0, 0, 0.22)
		a.add_child(f)
	add_child(a)
	a.position = from
	var dist := from.distance_to(to)
	var lift := minf(0.6, dist * 0.08)
	var t := 0.0
	var dur := clampf(dist * 0.05, 0.18, 0.4)
	var prev := from
	while t < dur:
		await get_tree().process_frame
		t += get_process_delta_time()
		var k := clampf(t / dur, 0.0, 1.0)
		var p := from.lerp(to, k) + Vector3(0, sin(k * PI) * lift, 0)
		if p.distance_to(prev) > 0.001:
			a.look_at_from_position(p, p + (p - prev), Vector3.UP)
		prev = p
	get_tree().create_timer(0.6).timeout.connect(a.queue_free)   # торчит в цели и исчезает


## Заклинание в сцене: фигурка плетёт, сгусток стихии летит к цели, вспышка и искры.
## Один выстрел стихии от колдуна в точку (без новой позы колдовства): снаряд, вспышка, искры.
## path — траектория (Balance.PATHS): сверху падает с потолка, из-под земли бьёт снизу, навесом и в обход — через точку.
func bolt(caster_id: String, at: Vector3, school: String, vis: Dictionary = {}, path: String = "direct") -> void:
	var col := Color(Balance.SCHOOL_COLORS.get(school, "#ffffff"))
	var caster: MiniView = minis.get(caster_id)
	var from := at + Vector3(0, 2.2, 0)
	if caster != null and caster.visible:
		caster.face(at)
		from = caster.position + Vector3(0, caster.top * 0.9, 0)
	Audio.play("magic_" + school, -3.0)
	var target := at + Vector3(0, 0.45, 0)
	match path:
		"above":
			from = at + Vector3(randf_range(-0.6, 0.6), 6.5, randf_range(-0.6, 0.6))
		"below":
			from = at + Vector3(0, -0.9, 0)
			burst(at + Vector3(0, 0.1, 0), Color("#6a5a48"), 18)   # земля трескается
		"arc", "around":
			var mid := from.lerp(target, 0.5)
			if path == "arc":
				mid += Vector3(0, 2.6 + from.distance_to(target) * 0.15, 0)
			else:
				var side := (target - from).cross(Vector3.UP).normalized()
				mid += side * maxf(1.6, from.distance_to(target) * 0.35) + Vector3(0, 0.4, 0)
			await SpellFx.missile(self, from, mid, school, col, vis)
			from = mid
	if from.distance_to(target) > 0.6:
		await SpellFx.missile(self, from, target, school, col, vis)
	if not vis.has("shape"):
		burst(target, col, 26)
		_flash(at + Vector3(0, 1.0, 0), col, 5.0)
	shake(0.06)


func cast_fx(caster_id: String, at: Vector3, school: String, orb_on: bool = true, might: int = 2, tint: String = "") -> void:
	var col := Color(Balance.SCHOOL_COLORS.get(school, "#ffffff"))
	if tint != "":
		col = Color(tint)   # цвет, который придумал ИИ (или игрок словами), — и у магического круга
	var caster: MiniView = minis.get(caster_id)
	var from := at + Vector3(0, 2.2, 0)
	if caster != null and caster.visible:
		caster.cast(at)
		from = caster.position + Vector3(0, caster.top * 0.9, 0)
		# магический круг: под ногами и перед колдуном, цвет стихии, колец — по силе
		SpellFx.magic_circle(self, caster.position, at, col, might, 1.1 + 0.15 * might)
		await _wait(0.24)
	Audio.play("magic_" + school)
	if not orb_on:
		# перенос, призыв, стена, предмет из воздуха: у них своя картинка, шарик не нужен
		burst(from, col, 14)
		return
	var target := at + Vector3(0, 0.45, 0)
	if from.distance_to(target) > 0.6:
		await SpellFx.missile(self, from, target, school, col)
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
	if first_person:
		# от первого лица сначала фигурки: курсор на теле — его клетка (иначе луч уходит в пол за ним)
		var best := RulesUtil.INVALID
		var bd := 1.0e9
		for id in minis.keys():
			var mv: MiniView = minis[id]
			if not is_instance_valid(mv) or not mv.visible or mv == _player_mini:
				continue
			var cpos := mv.global_position + Vector3(0, mv.top * 0.5, 0)
			if camera.is_position_behind(cpos):
				continue
			var sp := camera.unproject_position(cpos)
			var dcam := camera.global_position.distance_to(cpos)
			var rad := clampf(260.0 / maxf(0.5, dcam), 25.0, 220.0)
			if sp.distance_to(mouse) < rad and dcam < bd:
				bd = dcam
				best = board_view.cell_at(board_view.to_local(mv.global_position))
		if best != RulesUtil.INVALID:
			return best
	var from := camera.project_ray_origin(mouse)
	var dir := camera.project_ray_normal(mouse)
	if absf(dir.y) < 0.001:
		return RulesUtil.INVALID
	var t := (BoardView.TILE_H + 0.04 - from.y) / dir.y
	if t <= 0.0:
		return RulesUtil.INVALID
	# пол на террасах: уточняем точку по высоте пола под ней (два шага хватает)
	for _i in 2:
		var hy := board_view.floor_h_at(board_view.to_local(from + dir * t))
		t = (BoardView.TILE_H + 0.04 + hy - from.y) / dir.y
	return board_view.cell_at(board_view.to_local(from + dir * t))

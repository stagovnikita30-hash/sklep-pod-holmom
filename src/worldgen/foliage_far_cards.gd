class_name FoliageFarCards
extends Node3D
## Дальние пятна травы (FOLIAGE_AND_AMBIENCE.md §2, приём 7): кольцо карточек по 2 треугольника от mid_dist до far_dist
## вокруг героя — там, где ближняя трава уже ушла в землю. Только на лугах и у воды (где высокая трава), цвет — по полю
## травы. Пересобирается в потоке, когда герой отошёл на far_rebuild м; главный поток лишь кладёт готовый буфер.
## Числа — data/foliage.tres, группа «Дальние пятна».

var system: FoliageSystem
var count := 0
var _mmi: MultiMeshInstance3D
var _mat: ShaderMaterial
var _center := Vector3.INF
var _task := -1
var _result: PackedFloat32Array
var _result_n := 0
var _mutex := Mutex.new()
var _ready_buf := false


func setup(sys: FoliageSystem) -> FoliageFarCards:
	name = "ДальниеПятна"
	system = sys
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://art/shaders/foliage_far_card.gdshader")
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = card_mesh()
	_mmi = MultiMeshInstance3D.new()
	_mmi.name = "Карточки"
	_mmi.multimesh = mm
	_mmi.material_override = _mat
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mmi.extra_cull_margin = 4.0
	add_child(_mmi)
	sys.settings.changed.connect(func() -> void: _center = Vector3.INF)    # правка в инспекторе — пересобрать
	return self


## Карточка: прямоугольник 1 × 1 м, низ на y = 0, UV.y = 1 внизу.
static func card_mesh() -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), Vector3(0.5, 1, 0), Vector3(-0.5, 1, 0)])
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.custom_aabb = AABB(Vector3(-2.5, -0.5, -2.5), Vector3(5, 3, 5))
	return m


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _process(_dt: float) -> void:
	if system == null or not is_instance_valid(system):
		return
	var s := system.settings
	visible = s.far_cards and system.enabled
	if not visible:
		return
	_apply_uniforms(s)
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	if _ready_buf:
		_mutex.lock()
		var buf := _result
		var n := _result_n
		_ready_buf = false
		_mutex.unlock()
		var mm := _mmi.multimesh
		mm.instance_count = n
		if n > 0:
			mm.buffer = buf
		count = n
	var t := system.target
	if t == null or not is_instance_valid(t) or _task >= 0:
		return
	var p := t.global_position
	if _center == Vector3.INF or Vector2(p.x - _center.x, p.z - _center.z).length() > s.far_rebuild:
		_center = p
		var f := system.field
		var c := Vector2(p.x, p.z)
		_task = WorkerThreadPool.add_task(func() -> void: _build(f, s, c), false, "far grass cards")


func _apply_uniforms(s: FoliageSettings) -> void:
	_mat.set_shader_parameter("fade_in_start", s.mid_dist - s.fade_band)
	_mat.set_shader_parameter("fade_in_end", s.mid_dist)
	_mat.set_shader_parameter("fade_out_start", s.far_dist - s.fade_band * 2.0)
	_mat.set_shader_parameter("fade_out_end", s.far_dist)
	_mat.set_shader_parameter("color_root", s.color_root)
	_mat.set_shader_parameter("color_tip", s.color_tip)
	for m in system.all_materials():               # ветер — тот же, что у ближней травы
		var sm := m as ShaderMaterial
		for k in ["wind_dir", "wind_strength", "wind_speed", "gust_strength", "gust_scale", "gust_speed", "gust_noise"]:
			_mat.set_shader_parameter(k, sm.get_shader_parameter(k))
		break


## Раскладка в потоке: решётка far_step м в кольце [mid_dist − fade_band, far_dist] вокруг c; карточка там, где поле
## даёт высокую траву (tall ≥ far_min_tall), с вероятностью по густоте. Буфер MultiMesh: 12 (xform) + 4 (цвет) +
## 4 (custom: высота, ширина, зерно 0..1, сухость).
func _build(f: FoliageField, s: FoliageSettings, c: Vector2) -> void:
	var r0 := maxf(0.0, s.mid_dist - s.fade_band)
	var r1 := s.far_dist
	var st := s.far_step
	var buf := PackedFloat32Array()
	var n := 0
	var x := floorf((c.x - r1) / st) * st
	while x <= c.x + r1:
		var z := floorf((c.y - r1) / st) * st
		while z <= c.y + r1:
			var h := _hash2(x, z)
			var px := x + (h - 0.5) * st * 0.8
			var pz := z + (_hash2(z, x) - 0.5) * st * 0.8
			var d := Vector2(px, pz).distance_to(c)
			z += st
			if d < r0 or d > r1:
				continue
			var si := f.site(px, pz)
			if not bool(si.get("ok", false)):
				continue
			var tall := float(si.get("tall", 0.0))
			if tall < s.far_min_tall or _hash2(px * 1.7, pz * 0.3) > float(si.get("dens", 0.0)) * (0.5 + tall):
				continue
			var hgt := s.max_height * float(si.get("h_mul", 1.0)) * lerpf(0.55, 1.0, tall) * lerpf(0.85, 1.15, h)
			var wid := s.far_card_width * lerpf(0.75, 1.25, _hash2(pz, px * 3.0))
			var dry := float(si.get("dry", 0.0)) * s.dry_amount
			var tint := Color(1, 1, 1).lerp(Color(1.25, 1.05, 0.55), dry).lerp(Color(0.85, 1.05, 0.9), float(si.get("shore", 0.0)) * 0.5)
			# базис единичный (только сдвиг): размер — в custom (высота, ширина, зерно, сухость), шейдер сам ставит карточку
			buf.append_array([1.0, 0.0, 0.0, px, 0.0, 1.0, 0.0, float(si["y"]) - 0.05, 0.0, 0.0, 1.0, pz,
				tint.r, tint.g, tint.b, 1.0, hgt, wid, h, dry])
			n += 1
		x += st
	_mutex.lock()
	_result = buf
	_result_n = n
	_ready_buf = true
	_mutex.unlock()


static func _hash2(x: float, z: float) -> float:
	var v := sin(x * 12.9898 + z * 78.233) * 43758.5453
	return v - floorf(v)

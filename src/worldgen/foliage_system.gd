class_name FoliageSystem
extends Node3D
## Растительность верхнего мира (FOLIAGE_AND_AMBIENCE.md): трава кусками вокруг героя, ветер, приминание.
##
## Стриминг: куски chunk×chunk м строятся в фоновых потоках (WorkerThreadPool) — FoliageField.scatter_chunk
## отдаёт готовый буфер MultiMesh; в главном потоке только выдача, не дольше build_budget_ms за кадр.
## Порядок — от ближних к дальним; позади (дальше mid_dist + кусок) куски выбрасываются.
## Детализация: ближняя зона (до near_dist) — полные пучки; средняя (до mid_dist) — упрощённые пучки и доля mid_keep
## от числа (visible_instance_count); пучки уходят в землю плавно в шейдере; дальше — только окрашенная земля.
## Слои куска: grass, tall, reed, flower, fern — по MultiMeshInstance3D на слой, без теней, общий материал на слой.
##
## Ветер и приминание — общие для травы, кустов и деревьев: материалы получают одни и те же числа из settings.
## Толкатели: герой (по состоянию: шаг, бег, рывок, приземление), лошадь (по шагу; на галопе — широкая полоса) и любые
## узлы FoliagePusher (группа foliage_pushers).
##
## Настройки — FoliageSettings (data/foliage.tres): ветер, цвета и приминание применяются сразу, густота/высота/маски —
## пересборкой через полсекунды после правки (в «Удалённом» дереве: узел «Растительность» → settings).

signal pusher_event(kind: String, pos: Vector3, strength: float)

const MAX_JOBS := 8

@export var settings: FoliageSettings:
	set(v):
		if settings != null and settings.changed.is_connected(_on_settings_changed):
			settings.changed.disconnect(_on_settings_changed)
		settings = v
		if settings != null:
			settings.changed.connect(_on_settings_changed)
		_dirty_mats = true
## Выключить траву целиком (сравнение кадров «с травой / без»).
@export var enabled := true:
	set(v):
		enabled = v
		visible = v

var field: FoliageField
var gen: WorldGen
var data: Dictionary = {}
var target: Node3D
var horse: Node3D
var trample: FoliageTrample
var tree_material: ShaderMaterial
var bush_material: ShaderMaterial
var stats := {"chunks": 0, "instances": 0, "jobs": 0, "build_ms": 0.0, "built": 0, "apply_ms": 0.0}
var _mats := {}
var _meshes := {}
var _chunks := {}               # Vector2i → {node, mmi: {слой: MultiMeshInstance3D}, res, lod}
var _jobs := {}                 # Vector2i → {task, job}
var _ready: Array = []
var _order: Array = []          # ключи вокруг текущего куска по удалённости
var _order_center := Vector2i(1 << 30, 0)
var _gust_tex: NoiseTexture2D
var _dirty_mats := true
var _layout_sig := ""
var _rebuild_at := -1.0
var _lod_from := Vector3.INF
var _hero_floor := true
var _hero_vy := 0.0
var _air_min_vy := 0.0            # самая быстрая скорость падения за полёт (кадр приземления её уже обнулил)
var _horse_puff_t := 0.0
var _cleared: Array = []          # [Vector2, r] — круги clear_area(): переживают пересборку поля


## field — поле растительности мира; gen и data нужны для пересборки поля при правке масок в инспекторе.
func setup(f: FoliageField, s: FoliageSettings, g: WorldGen = null, d: Dictionary = {}) -> FoliageSystem:
	name = "Растительность"
	field = f
	gen = g
	data = d
	settings = s
	_layout_sig = _signature()
	trample = FoliageTrample.new().setup(s)
	_gust_tex = _make_gust_noise()
	for ln in FoliageField.LAYERS:
		var spr := FoliageMeshes.sprite_path(ln) if s.sprites else ""
		if spr != "":
			# спрайт капитана: пучок-карточки с его текстурой (FOLIAGE_AND_AMBIENCE.md §17)
			var tex := load(spr) as Texture2D
			var asp := float(tex.get_width()) / maxf(1.0, float(tex.get_height()))
			var wm := float(s.sprite_width.get(ln, 1.0))
			_meshes[ln] = [FoliageMeshes.card_clump(ln, 0, asp, wm), FoliageMeshes.card_clump(ln, 1, asp, wm)]
			_mats[ln] = _card_material(ln, tex)
		else:
			_meshes[ln] = [FoliageMeshes.clump(ln, 0), FoliageMeshes.clump(ln, 1)]
			_mats[ln] = _grass_material(ln)
	tree_material = _tree_material(false)
	bush_material = _tree_material(true)
	_apply_materials()
	return self


func _exit_tree() -> void:
	_wait_jobs()


# ---------------------------------------------------------------- материалы

func _grass_material(ln: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://art/shaders/foliage_grass.gdshader")
	match ln:
		"reed":
			m.set_shader_parameter("stiffness", 1.7)
			m.set_shader_parameter("head_color", Color(0.30, 0.19, 0.10))
		"fern":
			m.set_shader_parameter("stiffness", 1.35)
		"flower":
			m.set_shader_parameter("petal_mode", 1.0)
			m.set_shader_parameter("stiffness", 1.15)
		"tall":
			m.set_shader_parameter("stiffness", 0.85)
	return m


## Материал пучка-карточек: шейдер foliage_card (вершины как у травинок), текстура — спрайт капитана.
func _card_material(ln: String, tex: Texture2D) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://art/shaders/foliage_card.gdshader")
	m.set_shader_parameter("sprite_tex", tex)
	m.set_shader_parameter("alpha_cut", settings.sprite_alpha_cut)
	match ln:
		"reed":
			m.set_shader_parameter("stiffness", 1.7)
		"fern":
			m.set_shader_parameter("stiffness", 1.35)
		"flower":
			m.set_shader_parameter("stiffness", 1.15)
			m.set_shader_parameter("tint_amount", 0.1)
			m.set_shader_parameter("pale_dim", 1.0)       # лепестки — своего цвета
		"tall":
			m.set_shader_parameter("stiffness", 0.85)
	return m


func _tree_material(bush: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://art/shaders/foliage_tree.gdshader")
	m.set_shader_parameter("is_bush", 1.0 if bush else 0.0)
	m.set_shader_parameter("sway_height", 1.6 if bush else 9.0)
	return m


func all_materials() -> Array:
	var out: Array = _mats.values()
	out.append(tree_material)
	out.append(bush_material)
	return out


func _apply_materials() -> void:
	var s := settings
	var wd := s.wind_dir.normalized() if s.wind_dir.length() > 0.01 else Vector2(1, 0)
	for m: ShaderMaterial in all_materials():
		m.set_shader_parameter("wind_dir", wd)
		m.set_shader_parameter("wind_strength", s.wind_strength)
		m.set_shader_parameter("wind_speed", s.wind_speed)
		m.set_shader_parameter("gust_strength", s.gust_strength)
		m.set_shader_parameter("gust_scale", s.gust_scale)
		m.set_shader_parameter("gust_speed", s.gust_speed)
		m.set_shader_parameter("flutter", s.flutter)
		m.set_shader_parameter("gust_noise", _gust_tex)
		m.set_shader_parameter("trample_map", trample.tex)
		m.set_shader_parameter("trample_on", 1.0 if s.trample_enabled else 0.0)
		m.set_shader_parameter("trample_cell", trample.cell)
		m.set_shader_parameter("trample_px", float(trample.px))
		m.set_shader_parameter("trample_recover", s.recover_sec)
		m.set_shader_parameter("trample_wrap", FoliageTrample.WRAP)
		m.set_shader_parameter("trample_reach", minf(s.trample_map_m * 0.45, s.mid_dist))
	for ln in _mats:
		var m: ShaderMaterial = _mats[ln]
		m.set_shader_parameter("color_root", s.color_root)
		var base := s.color_base
		var tip := s.color_tip
		if ln == "reed":
			base = s.color_base.lerp(Color(0.30, 0.42, 0.18), 0.5)
			tip = s.color_tip.lerp(Color(0.62, 0.70, 0.36), 0.5)
		elif ln == "fern":
			base = s.color_base.darkened(0.12)
			tip = s.color_tip_lush.darkened(0.08)
		m.set_shader_parameter("color_base", base)
		m.set_shader_parameter("color_tip", tip)
		m.set_shader_parameter("color_tip_dry", s.color_tip_dry)
		m.set_shader_parameter("color_tip_lush", s.color_tip_lush)
		m.set_shader_parameter("palette_mix", s.sprite_palette)
		m.set_shader_parameter("translucency", s.translucency)
		m.set_shader_parameter("translucency_tint", s.translucency_tint)
		m.set_shader_parameter("max_bend", deg_to_rad(s.max_bend_deg))
		m.set_shader_parameter("near_dist", s.near_dist)
		m.set_shader_parameter("mid_dist", s.mid_dist)
		m.set_shader_parameter("fade_band", s.fade_band)
		m.set_shader_parameter("mid_keep", s.mid_keep)
		m.set_shader_parameter("cam_fade_near", s.cam_fade_near)
		m.set_shader_parameter("cam_fade_far", s.cam_fade_far)
	for m: ShaderMaterial in [tree_material, bush_material]:
		m.set_shader_parameter("tree_wind", s.tree_wind)
		m.set_shader_parameter("tree_hue_var", s.tree_hue_var)
		m.set_shader_parameter("crown_occlusion", s.crown_occlusion)
	_dirty_mats = false


func _make_gust_noise() -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.seed = (field.seed_value if field != null else 1) + 709
	n.frequency = 0.022
	n.fractal_octaves = 3
	var tx := NoiseTexture2D.new()
	tx.width = 256
	tx.height = 256
	tx.seamless = true
	tx.noise = n
	tx.generate_mipmaps = true
	return tx


# ---------------------------------------------------------------- правка настроек на ходу

func _signature() -> String:
	var s := settings
	return str([s.density, s.meadow_per_m2, s.tall_per_m2, s.reed_per_m2, s.flower_per_m2, s.fern_per_m2, s.base_height,
		s.max_height, s.reed_height, s.height_jitter, s.clump_freq, s.clump_contrast, s.meadow_freq, s.meadow_cover,
		s.shore_band, s.settle_mow, s.dry_freq, s.dry_amount, s.road_pad, s.road_short, s.house_pad, s.door_apron,
		s.bridge_pad, s.cave_r, s.cave_apron, s.landmark_pad, s.edge_taper, s.max_slope, s.chunk, s.mid_keep,
		s.color_root, s.color_base, s.color_tip_dry, s.ground_tint, s.trample_map_m, s.trample_map_px])


func _on_settings_changed() -> void:
	_dirty_mats = true
	var sig := _signature()
	if sig != _layout_sig:
		_layout_sig = sig
		_rebuild_at = Time.get_ticks_msec() / 1000.0 + 0.5


## Пересобрать траву целиком (после правки густоты, высоты, масок; F8 в испытательной сцене).
func rebuild() -> void:
	_wait_jobs()
	if gen != null:
		field = FoliageField.build(gen, data, settings)
		for cl in _cleared:
			field.clear_area(cl[0], float(cl[1]))
	if trample.px != settings.trample_map_px or absf(trample.cell * trample.px - settings.trample_map_m) > 0.01:
		trample = FoliageTrample.new().setup(settings)
	for k in _chunks.keys():
		(_chunks[k]["node"] as Node).queue_free()
	_chunks.clear()
	_ready.clear()
	_order_center = Vector2i(1 << 30, 0)
	_dirty_mats = true


## Очистить круг от травы на ходу (открылся вход в пещеру, поставили лагерь…). Круг переживает пересборку (F8, инспектор).
func clear_area(c: Vector3, r: float) -> void:
	_wait_jobs()
	_ready.clear()                    # готовые, но не положенные куски могли быть собраны до очистки
	_cleared.append([Vector2(c.x, c.z), r])
	field.clear_area(Vector2(c.x, c.z), r)
	var ch := settings.chunk
	for k in _chunks.keys():
		var kk: Vector2i = k
		var rect := Rect2(kk.x * ch, kk.y * ch, ch, ch).grow(r + settings.edge_taper)
		if rect.has_point(Vector2(c.x, c.z)):
			(_chunks[kk]["node"] as Node).queue_free()
			_chunks.erase(kk)
	_order_center = Vector2i(1 << 30, 0)


# ---------------------------------------------------------------- кадр

func _process(dt: float) -> void:
	if settings == null or field == null:
		return
	if _rebuild_at > 0.0 and Time.get_ticks_msec() / 1000.0 >= _rebuild_at:
		_rebuild_at = -1.0
		rebuild()
	if _dirty_mats:
		_apply_materials()
	_pushers(dt)
	trample.update(dt)
	var center := target.global_position if target != null and is_instance_valid(target) else Vector3.ZERO
	var tc := Vector2(center.x, center.z)
	for m: ShaderMaterial in all_materials():
		m.set_shader_parameter("trample_now", trample.wrapped_now())
		m.set_shader_parameter("trample_center", tc)
	if not enabled or target == null:
		return
	_stream(center)


func _stream(p: Vector3) -> void:
	var ch := settings.chunk
	var ck := Vector2i(int(floor(p.x / ch)), int(floor(p.z / ch)))
	var reach_m := settings.mid_dist + ch * 0.75
	if ck != _order_center:
		_order_center = ck
		_order.clear()
		var rk := int(ceil(reach_m / ch)) + 1
		for dz in range(-rk, rk + 1):
			for dx in range(-rk, rk + 1):
				_order.append(ck + Vector2i(dx, dz))
		_order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return (a - ck).length_squared() < (b - ck).length_squared())
	# готовые задания → в очередь выдачи
	for k in _jobs.keys():
		var jb: Dictionary = _jobs[k]
		if WorkerThreadPool.is_task_completed(int(jb["task"])):
			WorkerThreadPool.wait_for_task_completion(int(jb["task"]))
			var job: _Job = jb["job"]
			_jobs.erase(k)
			stats["build_ms"] = lerpf(float(stats["build_ms"]), job.ms, 0.2)
			_ready.append(job.result)
	# новые задания, ближние первыми
	for k: Vector2i in _order:
		if _jobs.size() >= MAX_JOBS:
			break
		if _chunks.has(k) or _jobs.has(k) or _rect_dist(k, p) > reach_m:
			continue
		if _queued(k):
			continue
		var job := _Job.new()
		job.field = field
		job.key = k
		job.chunk = ch
		if settings.threads:
			_jobs[k] = {"task": WorkerThreadPool.add_task(job.run, false, "трава"), "job": job}
		else:
			job.run()
			_ready.append(job.result)
			break
	# выдача в пределах бюджета
	var t0 := Time.get_ticks_usec()
	var budget := settings.build_budget_ms * 1000.0
	while not _ready.is_empty() and Time.get_ticks_usec() - t0 < budget:
		var res: Dictionary = _ready.pop_front()
		var key: Vector2i = res["key"]
		if _chunks.has(key) or _rect_dist(key, p) > reach_m + ch:
			continue
		_chunks[key] = _apply_chunk(res, p)
		stats["built"] = int(stats["built"]) + 1
	stats["apply_ms"] = (Time.get_ticks_usec() - t0) / 1000.0
	# дальность: детализация кусков, выброс дальних
	if _lod_from.distance_to(p) > 2.0 or not _ready.is_empty():
		_lod_from = p
		var inst := 0
		for k in _chunks.keys():
			var kk: Vector2i = k
			var d := _rect_dist(kk, p)
			var c: Dictionary = _chunks[kk]
			if d > reach_m + ch:
				(c["node"] as Node).queue_free()
				_chunks.erase(kk)
				continue
			inst += _set_lod(c, 0 if d < settings.near_dist else 1)
		stats["instances"] = inst
	stats["chunks"] = _chunks.size()
	stats["jobs"] = _jobs.size()


func _queued(k: Vector2i) -> bool:
	for r in _ready:
		if (r as Dictionary)["key"] == k:
			return true
	return false


## Расстояние по земле от точки до прямоугольника куска.
func _rect_dist(k: Vector2i, p: Vector3) -> float:
	var ch := settings.chunk
	var dx := maxf(maxf(k.x * ch - p.x, p.x - (k.x + 1) * ch), 0.0)
	var dz := maxf(maxf(k.y * ch - p.z, p.z - (k.y + 1) * ch), 0.0)
	return Vector2(dx, dz).length()


func _apply_chunk(res: Dictionary, _p: Vector3) -> Dictionary:
	var node := Node3D.new()
	var key: Vector2i = res["key"]
	node.name = "Кусок_%d_%d" % [key.x, key.y]
	node.position = res["center"]
	var ch := settings.chunk
	var mmis := {}
	var layers: Dictionary = res["layers"]
	for ln in layers:
		var L: Dictionary = layers[ln]
		if int(L["count"]) == 0:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = _meshes[ln][0]
		mm.instance_count = int(L["count"])
		mm.buffer = L["buf"]
		var ymin := float(L["ymin"])
		var ymax := float(L["ymax"])
		mm.custom_aabb = AABB(Vector3(-ch * 0.5 - 1.6, ymin - 0.6, -ch * 0.5 - 1.6), Vector3(ch + 3.2, ymax - ymin + 2.2, ch + 3.2))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = ln
		mmi.multimesh = mm
		mmi.material_override = _mats[ln]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		node.add_child(mmi)
		mmis[ln] = mmi
	add_child(node)
	return {"node": node, "mmi": mmis, "res": res, "lod": -1}


## Ближняя (0) или средняя (1) детализация куска. Возвращает число показанных пучков.
func _set_lod(c: Dictionary, lod: int) -> int:
	var shown := 0
	var layers: Dictionary = (c["res"] as Dictionary)["layers"]
	for ln in (c["mmi"] as Dictionary):
		var mmi: MultiMeshInstance3D = c["mmi"][ln]
		var L: Dictionary = layers[ln]
		if int(c["lod"]) != lod:
			mmi.multimesh.mesh = _meshes[ln][lod]
			mmi.multimesh.visible_instance_count = -1 if lod == 0 else int(L["keep"])
		shown += int(L["count"]) if lod == 0 else int(L["keep"])
	c["lod"] = lod
	return shown


func _wait_jobs() -> void:
	for k in _jobs.keys():
		WorkerThreadPool.wait_for_task_completion(int(_jobs[k]["task"]))
	_jobs.clear()


# ---------------------------------------------------------------- толкатели

func _pushers(dt: float) -> void:
	if settings == null or not settings.trample_enabled or field == null:
		return
	var s := settings
	var t := field.t
	if target != null and is_instance_valid(target) and target is Player:
		var pl: Player = target
		var pos := pl.global_position
		var hv := Vector2(pl.velocity.x, pl.velocity.z)
		var on_floor := pl.is_on_floor()
		var h := pos.y - t.height(pos.x, pos.z)
		var st: String = Player.STATE_NAMES.get(pl.state, "move")
		var push := FoliageRules.hero_push(st, hv.length(), s)
		push["s"] = float(push["s"]) * FoliageRules.height_fade(h, s.pusher_max_height)
		trample.stamp(pos, push, hv)
		if not on_floor:
			_air_min_vy = minf(_air_min_vy, pl.velocity.y)
		if on_floor and not _hero_floor and st != "ride":
			var lp := FoliageRules.landing_push(-minf(_air_min_vy, _hero_vy), s)
			if float(lp["s"]) > 0.0:
				trample.stamp(pos, lp, Vector2.ZERO, true)
				pusher_event.emit("land", pos, float(lp["s"]))
		if on_floor:
			_air_min_vy = 0.0
		_hero_floor = on_floor
		_hero_vy = pl.velocity.y
		if st == "dash" and hv.length() > 4.0:
			pusher_event.emit("dash", pos, 1.0)
	if horse != null and is_instance_valid(horse) and horse is Horse:
		var hr: Horse = horse
		var fwd := Vector3(-sin(hr.facing), 0, -cos(hr.facing))
		var hp := hr.global_position
		var h := hp.y - t.height(hp.x, hp.z)
		var push := FoliageRules.horse_push(int(hr.gait), s)
		push["s"] = float(push["s"]) * FoliageRules.height_fade(h, s.pusher_max_height + 0.6)
		var mv := Vector2(fwd.x, fwd.z) * hr.speed
		trample.stamp(hp + fwd * 0.75, push, mv)
		trample.stamp(hp - fwd * 0.75, push, mv)
		if int(hr.gait) == 3:
			_horse_puff_t -= dt
			if _horse_puff_t <= 0.0:
				_horse_puff_t = 0.22
				pusher_event.emit("gallop", hp, 1.0)
	for n in get_tree().get_nodes_in_group("foliage_pushers"):
		var fp := n as FoliagePusher
		if fp == null or not fp.is_visible_in_tree():
			continue
		var p := fp.global_position
		if fp.last != Vector3.INF and dt > 0.0:
			var dv := p - fp.last
			fp.move = Vector2(dv.x, dv.z) / dt
			fp.speed = fp.move.length()
		fp.last = p
		var h := p.y - t.height(p.x, p.z)
		var push := FoliageRules.generic_push(fp.radius, fp.strength, 3.0 if fp.always else fp.speed)
		push["s"] = float(push["s"]) * FoliageRules.height_fade(h, s.pusher_max_height)
		trample.stamp(p, push, fp.move)


## Ветер-пресеты для испытательной сцены (F7): штиль, ветер, буря.
func cycle_wind() -> String:
	var presets := [[0.12, 0.25, "штиль"], [0.5, 0.75, "ветер"], [1.15, 1.2, "буря"]]
	var cur := 0
	for i in presets.size():
		if absf(settings.wind_strength - float(presets[i][0])) < 0.05:
			cur = i
	var nx: Array = presets[(cur + 1) % presets.size()]
	settings.wind_strength = float(nx[0])
	settings.gust_strength = float(nx[1])
	return str(nx[2])


## Для сценариев и панели: сколько травы, есть ли примятие под героем, какая трава вокруг.
func debug_state() -> Dictionary:
	var out := {"fol_chunks": int(stats["chunks"]), "fol_instances": int(stats["instances"]), "fol_jobs": int(stats["jobs"]),
		"fol_enabled": enabled}
	if target != null and is_instance_valid(target):
		var p := target.global_position
		out["fol_trample"] = snappedf(trample.strength_at(p.x, p.z), 0.01)
		var st := field.site(p.x, p.z)
		out["fol_tall"] = snappedf(float(st.get("tall", 0.0)), 0.01)
		out["fol_ok"] = bool(st.get("ok", false))
		out["fol_near_count"] = _count_near(p, 3.0)
	return out


## Пучков в круге r вокруг точки (по готовым кускам).
func _count_near(p: Vector3, r: float) -> int:
	var n := 0
	for k in _chunks:
		var c: Dictionary = _chunks[k]
		if _rect_dist(k, p) > r:
			continue
		var res: Dictionary = c["res"]
		var center: Vector3 = res["center"]
		for ln in (res["layers"] as Dictionary):
			var L: Dictionary = res["layers"][ln]
			var buf: PackedFloat32Array = L["buf"]
			for i in int(L["count"]):
				var o := i * FoliageField.STRIDE
				if Vector2(buf[o + 3] + center.x - p.x, buf[o + 11] + center.z - p.z).length() <= r:
					n += 1
	return n


class _Job:
	extends RefCounted
	var field: FoliageField
	var key: Vector2i
	var chunk := 20.0
	var result: Dictionary
	var ms := 0.0

	func run() -> void:
		var t0 := Time.get_ticks_usec()
		result = field.scatter_chunk(key, chunk)
		ms = (Time.get_ticks_usec() - t0) / 1000.0

class_name CaveLook
extends RefCounted
## Материалы и картинка подземелий (DUNGEONS_AND_PUZZLES.md §3.3–3.4): свой процедурный камень (art/shaders/cave_rock),
## шумовые карты для него (FastNoiseLite → бесшовная картинка, без чужих текстур), окружение пещеры: холодное
## сине-серое заполнение (тени глубокие, но не чёрные), туман глубины, объёмный туман — если позволяет качество
## (RenderRules), тёплые источники с мерцанием дают ореолы в тумане. Числа — data/dungeon.json → look.

const SHADER := "res://art/shaders/cave_rock.gdshader"

static var _cells: ImageTexture
static var _fbm: ImageTexture
static var _rock: ShaderMaterial
static var _mason: ShaderMaterial


static func _textures() -> void:
	if _cells != null:
		return
	var n := FastNoiseLite.new()
	n.seed = 3
	n.noise_type = FastNoiseLite.TYPE_CELLULAR
	n.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
	n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	n.frequency = 0.02
	var img := n.get_seamless_image(256, 256, false, false, 0.1, true)
	img.generate_mipmaps()
	_cells = ImageTexture.create_from_image(img)
	var f := FastNoiseLite.new()
	f.seed = 9
	f.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	f.fractal_type = FastNoiseLite.FRACTAL_FBM
	f.fractal_octaves = 5
	f.frequency = 0.012
	var img2 := f.get_seamless_image(256, 256, false, false, 0.1, true)
	img2.generate_mipmaps()
	_fbm = ImageTexture.create_from_image(img2)


## Фото-камень CC0 (art/shaders/cave_pbr.gdshader): look.pbr — {a, b, floor — id текстур Poly Haven; size_*, tint_*, …
## — параметры шейдера}. Нет записи или нет хотя бы одного файла — null (вызывающий берёт процедурный камень).
const PH := "res://assets/polyhaven/"
const PBR_SHADER := "res://art/shaders/cave_pbr.gdshader"
static var _pbr_cache := {}


static func tex_path(id: String, map: String) -> String:
	return "%s%s/%s_%s_1k.jpg" % [PH, id, id, map]


static func pbr_ready(ids: Array) -> bool:
	for id in ids:
		if str(id) == "":
			continue
		for m in ["diff", "nor_gl", "arm"]:
			if not ResourceLoader.exists(tex_path(str(id), m)):
				return false
	return true


## quality — уровень графики ("" — из настроек): на low фото-камня нет, уровень берёт процедурный (он легче).
static func pbr(cfg: Dictionary, quality: String = "") -> ShaderMaterial:
	if cfg.is_empty():
		return null
	var q := quality if quality != "" else str(Prefs.get_value("quality"))
	if not bool(RenderRules.flags(q).get("photo_stone", true)):
		return null
	var key := JSON.stringify(cfg)
	if _pbr_cache.has(key):
		return _pbr_cache[key]
	var a := str(cfg.get("a", ""))
	var b := str(cfg.get("b", ""))
	var f := str(cfg.get("floor", ""))
	if a == "" or not pbr_ready([a, b, f]):
		_pbr_cache[key] = null
		return null
	_textures()
	var m := ShaderMaterial.new()
	m.shader = load(PBR_SHADER)
	m.set_shader_parameter("tex_fbm", _fbm)
	m.set_shader_parameter("alb_a", load(tex_path(a, "diff")))
	m.set_shader_parameter("nrm_a", load(tex_path(a, "nor_gl")))
	m.set_shader_parameter("arm_a", load(tex_path(a, "arm")))
	m.set_shader_parameter("alb_b", load(tex_path(b if b != "" else a, "diff")))
	if b == "":
		m.set_shader_parameter("mix_b", 0.0)
	var fl := f if f != "" else a
	m.set_shader_parameter("alb_f", load(tex_path(fl, "diff")))
	m.set_shader_parameter("nrm_f", load(tex_path(fl, "nor_gl")))
	m.set_shader_parameter("arm_f", load(tex_path(fl, "arm")))
	if f == "":
		m.set_shader_parameter("use_floor", bool(cfg.get("use_floor", false)))
	for k in cfg.keys():
		if k in ["a", "b", "floor", "_comment"]:
			continue
		var v = cfg[k]
		m.set_shader_parameter(k, Color(str(v)) if v is String else v)
	_pbr_cache[key] = m
	return m


## Мокрые пятна под капелью на материале камня (до 12): точки пола и радиус.
static func set_drips(mat: Material, pts: Array, r: float) -> void:
	var sm := mat as ShaderMaterial
	if sm == null or sm.shader == null or sm.shader.resource_path != PBR_SHADER:
		return
	var arr := PackedVector4Array()
	for p in pts:
		if arr.size() >= 12:
			break
		var v: Vector3 = p
		arr.append(Vector4(v.x, v.y, v.z, r))
	while arr.size() < 12:
		arr.append(Vector4.ZERO)
	sm.set_shader_parameter("drips", arr)
	sm.set_shader_parameter("drip_count", mini(pts.size(), 12))


static func rock(look: Dictionary = {}) -> ShaderMaterial:
	_look = look
	var pm := pbr(look.get("pbr", {}))
	if pm != null:
		return pm
	if _rock == null:
		_textures()
		_rock = ShaderMaterial.new()
		_rock.shader = load(SHADER)
		_rock.set_shader_parameter("tex_cells", _cells)
		_rock.set_shader_parameter("tex_fbm", _fbm)
		for k in look.get("rock", {}).keys():
			var v = look["rock"][k]
			_rock.set_shader_parameter(k, Color(str(v)) if v is String else v)
	return _rock


static var _look: Dictionary = {}


static func masonry() -> ShaderMaterial:
	var pm := pbr(_look.get("pbr_mason", {}))
	if pm != null:
		return pm
	if _mason == null:
		_textures()
		_mason = ShaderMaterial.new()
		_mason.shader = load(SHADER)
		_mason.set_shader_parameter("tex_cells", _cells)
		_mason.set_shader_parameter("tex_fbm", _fbm)
		_mason.set_shader_parameter("masonry", true)
		_mason.set_shader_parameter("scale", 0.6)
		_mason.set_shader_parameter("bump", 0.18)
	return _mason


## Узел с сеткой из набора камня (тот же камень, что у скалы).
static func mason_instance(kit: MeshKit, name_: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name_
	mi.mesh = kit.commit()
	mi.material_override = masonry()
	return mi


## Окружение пещеры: фон и заполнение — глубокий синий, туман глубины, объёмный туман с тёплым откликом.
static func environment(look: Dictionary) -> Environment:
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(str(look.get("background", "#05070c")))
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(str(look.get("ambient", "#2a3450")))
	e.ambient_light_energy = float(look.get("ambient_energy", 0.55))
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = float(look.get("exposure", 1.15))
	e.glow_enabled = true
	e.glow_intensity = float(look.get("glow", 0.75))
	e.glow_bloom = float(look.get("bloom", 0.06))
	e.glow_hdr_threshold = 1.1
	e.fog_enabled = true
	e.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	e.fog_light_color = Color(str(look.get("fog_color", "#141a28")))
	e.fog_density = float(look.get("fog_density", 0.028))
	e.fog_sky_affect = 0.0
	e.volumetric_fog_density = float(look.get("vfog_density", 0.018))
	e.volumetric_fog_albedo = Color(str(look.get("vfog_albedo", "#8c96aa")))
	e.volumetric_fog_emission = Color(str(look.get("vfog_emission", "#05070c")))
	e.volumetric_fog_anisotropy = 0.45
	e.volumetric_fog_length = float(look.get("vfog_length", 48.0))
	e.volumetric_fog_ambient_inject = 0.25
	e.adjustment_enabled = true
	return e

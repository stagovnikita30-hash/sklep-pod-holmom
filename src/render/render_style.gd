class_name RenderStyle
extends RefCounted
## Шейдерный слой (SHADERS_AND_POLISH.md, GAME_BIBLE.md §9): одна точка, которая ставит вид места на окружение и солнце
## уровня — тональная компрессия ACES с точкой белого, свечение (Screen, порог), цветокоррекция кривыми по каналам
## (1D-таблица), тени солнца (мягкость, полутень, каскады, смещения против полос), дымка и объёмный туман, отражения
## экрана. Числа — data/render.json (base + places), что включено — RenderRules.flags(качество). Вызывает
## Level.apply_prefs при постройке уровня и при каждом изменении настроек; глобальное (фильтр теней, атласы, сетка
## тумана, качество SSAO и SSR, вода) — apply_quality.

const TONEMAPS := {"aces": Environment.TONE_MAPPER_ACES, "agx": Environment.TONE_MAPPER_AGX,
	"filmic": Environment.TONE_MAPPER_FILMIC, "linear": Environment.TONE_MAPPER_LINEAR}

static var _data: Dictionary = {}
static var _luts: Dictionary = {}          # JSON вида grade → ImageTexture (одинаковые кривые — одна таблица)
static var _quality_applied := ""


static func data() -> Dictionary:
	if _data.is_empty():
		_data = Content.load_json(RenderRules.DATA)
	return _data


## Глобальные настройки отрисовки по качеству; повторный вызов с тем же качеством ничего не делает.
static func apply_quality(quality: String, vp: Viewport) -> void:
	var qn := RenderRules.quality_numbers(quality, data())
	if vp != null and vp.positional_shadow_atlas_size != int(qn.get("pos_shadow", 4096)):
		vp.positional_shadow_atlas_size = int(qn.get("pos_shadow", 4096))
	if quality == _quality_applied:
		return
	_quality_applied = quality
	var f := RenderRules.flags(quality)
	RenderingServer.directional_soft_shadow_filter_set_quality(int(qn.get("shadow_filter", 2)) as RenderingServer.ShadowQuality)
	RenderingServer.positional_soft_shadow_filter_set_quality(int(qn.get("pos_shadow_filter", 2)) as RenderingServer.ShadowQuality)
	RenderingServer.directional_shadow_atlas_set_size(int(qn.get("dir_shadow", 4096)), true)
	var vf: Array = qn.get("vfog", [64, 64])
	RenderingServer.environment_set_volumetric_fog_volume_size(int(vf[0]), int(vf[1]))
	RenderingServer.environment_set_ssao_quality(int(qn.get("ssao", 2)) as RenderingServer.EnvironmentSSAOQuality, true, 0.5, 2, 50.0, 300.0)
	RenderingServer.environment_set_ssr_roughness_quality(int(qn.get("ssr_rough", 1)) as RenderingServer.EnvironmentSSRRoughnessQuality)
	RenderingServer.environment_glow_set_use_bicubic_upscale(bool(qn.get("glow_bicubic", false)))
	WaterLook.set_quality(float(qn.get("water", 1.0)) if bool(f["water_fx"]) else 0.0)


## Вид места на окружение и солнце; возвращает вид (Level.look: его берут SkyCycle, вода, огни).
## static_sun — солнце уровня стоит (не SkyCycle): тогда угол, сила и цвет солнца — из вида.
static func apply(env: Environment, sun: DirectionalLight3D, place: String, quality: String, static_sun: bool, prefs: Dictionary) -> Dictionary:
	var lk := RenderRules.look(place, data())
	var f := RenderRules.flags(quality)
	var qn := RenderRules.quality_numbers(quality, data())
	_tonemap(env, lk)
	_glow(env, lk, bool(f["glow"]))
	_grade(env, lk, prefs)
	_fog(env, lk)
	_ssr(env, lk, bool(f["ssr"]))
	if sun != null:
		_sun(sun, lk, f, qn, static_sun)
	return lk


static func _tonemap(env: Environment, lk: Dictionary) -> void:
	env.tonemap_mode = int(TONEMAPS.get(str(lk.get("tonemap", "aces")), Environment.TONE_MAPPER_ACES)) as Environment.ToneMapper
	env.tonemap_white = float(lk.get("white", 6.0))
	if not env.has_meta("base_exposure"):
		env.set_meta("base_exposure", env.tonemap_exposure)        # выдержка уровня; SkyCycle ставит свою каждый кадр
	env.tonemap_exposure = float(env.get_meta("base_exposure")) * float(lk.get("exposure_k", 1.0))


static func _glow(env: Environment, lk: Dictionary, on: bool) -> void:
	var g: Dictionary = lk.get("glow", {})
	env.glow_enabled = on
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_intensity = float(g.get("intensity", 0.55))
	env.glow_strength = float(g.get("strength", 1.0))
	env.glow_bloom = float(g.get("bloom", 0.0))
	env.glow_hdr_threshold = float(g.get("threshold", 1.0))
	env.glow_hdr_scale = float(g.get("scale", 1.6))
	env.glow_hdr_luminance_cap = float(g.get("cap", 8.0))
	env.glow_mix = float(g.get("mix", 0.05))
	env.glow_normalized = false
	var lv: Array = g.get("levels", [])
	for i in mini(lv.size(), 7):
		env.set("glow_levels/%d" % (i + 1), float(lv[i]))


## Цветокоррекция: кривые по каналам (1D-таблица) и множители места поверх ползунков игрока.
static func _grade(env: Environment, lk: Dictionary, prefs: Dictionary) -> void:
	var gr: Dictionary = lk.get("grade", {})
	env.adjustment_enabled = true
	env.adjustment_brightness = float(prefs.get("brightness", 1.0)) * float(gr.get("brightness", 1.0))
	env.adjustment_contrast = float(prefs.get("contrast", 1.0)) * float(gr.get("contrast", 1.0))
	env.adjustment_saturation = float(prefs.get("saturation", 1.0)) * float(gr.get("saturation", 1.0))
	env.adjustment_color_correction = lut(gr)


## 1D-таблица цветокоррекции 256×1 (каждый канал — своя кривая RenderRules.grade_channel). Пустые кривые — null.
static func lut(gr: Dictionary) -> Texture2D:
	var key := JSON.stringify([gr.get("lift"), gr.get("gamma"), gr.get("gain"), gr.get("s_curve")])
	if _luts.has(key):
		return _luts[key]
	var identity := true
	for i in 3:
		if absf(RenderRules.grade_channel(0.5, i, gr) - 0.5) > 0.001 or absf(RenderRules.grade_channel(0.0, i, gr)) > 0.001:
			identity = false
	var tex: ImageTexture = null
	if not identity:
		var img := Image.create(256, 1, false, Image.FORMAT_RGB8)
		for x in 256:
			var t := x / 255.0
			img.set_pixel(x, 0, Color(RenderRules.grade_channel(t, 0, gr), RenderRules.grade_channel(t, 1, gr), RenderRules.grade_channel(t, 2, gr)))
		tex = ImageTexture.create_from_image(img)
	_luts[key] = tex
	return tex


## Дымка и объёмный туман: только то, что место задаёт явно (fog, vfog), остальное — как поставил уровень.
static func _fog(env: Environment, lk: Dictionary) -> void:
	env.volumetric_fog_sky_affect = float(lk.get("vfog_sky_affect", 0.0))
	var fg: Dictionary = lk.get("fog", {})
	if str(fg.get("mode", "")) == "depth":
		# «зажатая» дымка (приём Mini Ninjas): растёт от начала до конца, но не выше доли max — дальние горы видны всегда
		var dp: Array = fg.get("depth", [40.0, 2400.0, 0.8, 1.4])
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_depth_begin = float(dp[0])
		env.fog_depth_end = float(dp[1])
		env.fog_density = float(dp[2])
		env.fog_depth_curve = float(dp[3])
	if fg.has("color"):
		env.fog_light_color = Color(str(fg["color"]))
	if fg.has("sun_scatter"):
		env.fog_sun_scatter = float(fg["sun_scatter"])
	if fg.has("sky_affect"):
		env.fog_sky_affect = float(fg["sky_affect"])
	var vf: Dictionary = lk.get("vfog", {})
	if vf.has("density"):
		env.volumetric_fog_density = float(vf["density"])
	if vf.has("albedo"):
		env.volumetric_fog_albedo = Color(str(vf["albedo"]))
	if vf.has("anisotropy"):
		env.volumetric_fog_anisotropy = float(vf["anisotropy"])
	if vf.has("length"):
		env.volumetric_fog_length = float(vf["length"])
	if vf.has("ambient_inject"):
		env.volumetric_fog_ambient_inject = float(vf["ambient_inject"])


static func _ssr(env: Environment, lk: Dictionary, on: bool) -> void:
	var s: Dictionary = lk.get("ssr", {})
	env.ssr_enabled = on
	env.ssr_max_steps = int(s.get("steps", 48))
	env.ssr_fade_in = float(s.get("fade_in", 0.15))
	env.ssr_fade_out = float(s.get("fade_out", 2.0))
	env.ssr_depth_tolerance = float(s.get("depth_tolerance", 0.4))


## Тени солнца: мягкость, полутень («Шейдерпак»), каскады и смещения против полос на склонах; у стоящего солнца —
## ещё угол, сила и цвет.
static func _sun(sun: DirectionalLight3D, lk: Dictionary, f: Dictionary, qn: Dictionary, static_sun: bool) -> void:
	var s: Dictionary = lk.get("sun", {})
	sun.shadow_blur = float(s.get("blur", 1.2))
	sun.light_angular_distance = float(s.get("angular", 0.6)) if bool(f["soft_shadows"]) else 0.0
	sun.shadow_bias = float(s.get("bias", 0.03))
	sun.shadow_normal_bias = float(s.get("normal_bias", 1.2))
	sun.directional_shadow_max_distance = float(s.get("max_distance", 100.0)) * float(qn.get("sun_far_k", 1.0))
	var sp: Array = s.get("splits", [0.06, 0.18, 0.42])
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_split_1 = float(sp[0])
	sun.directional_shadow_split_2 = float(sp[1])
	sun.directional_shadow_split_3 = float(sp[2])
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_fade_start = float(s.get("fade_start", 0.82))
	sun.directional_shadow_pancake_size = float(s.get("pancake", 20.0))
	if s.has("fog_energy"):
		sun.light_volumetric_fog_energy = float(s["fog_energy"])
	if not static_sun:
		return
	if s.has("pitch"):
		sun.rotation_degrees = Vector3(float(s["pitch"]), float(s.get("yaw", sun.rotation_degrees.y)), 0.0)
	if s.has("energy"):
		sun.light_energy = float(s["energy"])
	if s.has("color"):
		sun.light_color = Color(str(s["color"]))

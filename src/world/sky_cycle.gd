class_name SkyCycle
extends Node
## День и ночь, погода (отзыв 27.11 ночью). Часы — Game.clock (час суток), Game.day; погода — расписание по дням
## (утро, день, ночь: ясно, облачно, ветер, дождь, гроза), между ними — плавный переход за игровой час.
## Ставит: небо (art/shaders/sky.gdshader), солнце и луну, свет неба, дымку, фонари в городе, дождь вокруг камеры,
## ветер для травы и деревьев, мокрую землю, молнии с громом, шум дождя и ветра.
## В сценариях и у ботов (Game.dev_run) — всегда полдень и ясно, если сценарий не задал время и погоду сам.

const KINDS := {
	"clear": {"cover": 0.4, "dark": 0.0, "rain": 0.0, "wind": 0.7, "fog": 1.0, "light": 1.0},
	"cloudy": {"cover": 0.68, "dark": 0.25, "rain": 0.0, "wind": 1.0, "fog": 1.35, "light": 0.72},
	"windy": {"cover": 0.45, "dark": 0.08, "rain": 0.0, "wind": 2.6, "fog": 1.15, "light": 0.92},
	"rain": {"cover": 0.88, "dark": 0.55, "rain": 0.55, "wind": 1.4, "fog": 2.1, "light": 0.5},
	"storm": {"cover": 0.97, "dark": 0.88, "rain": 1.0, "wind": 2.8, "fog": 2.8, "light": 0.32, "lightning": 1.0},
}
const NAMES := {"clear": "Ясно", "cloudy": "Облачно", "windy": "Ветрено", "rain": "Дождь", "storm": "Гроза"}
const PERIODS := [5.0, 12.0, 19.0]          # утро, день, ночь — у каждого своя погода

var world: Level
var env: Environment
var sun: DirectionalLight3D
var sky_mat: ShaderMaterial
var grass_mat: ShaderMaterial
var ground_mat: ShaderMaterial
var tree_mats: Array = []
var water_mat: ShaderMaterial
var lamps: Array = []              # [OmniLight3D, StandardMaterial3D (огонёк)]
var base := {}                     # дневные значения из data/world.json → sky
var w := {}                        # погода сейчас (смесь)
var wet := 0.0
var _rain: GPUParticles3D
var _rain_snd: AudioStreamPlayer
var _wind_snd: AudioStreamPlayer
var _flash := 0.0
var _next_bolt := 6.0
var _thunder_in := -1.0
var _cloud_t := 0.0


func setup(lvl: Level, e: Environment, s: DirectionalLight3D, cfg: Dictionary) -> SkyCycle:
	world = lvl
	env = e
	sun = s
	base = cfg
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://art/shaders/sky.gdshader")
	sky_mat.set_shader_parameter("cloud_noise", _noise(0.006, 5, 1))
	sky_mat.set_shader_parameter("cloud_detail", _noise(0.02, 4, 2))
	env.sky.sky_material = sky_mat
	env.sky.process_mode = Sky.PROCESS_MODE_REALTIME
	env.sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.sky_rotation = Vector3.ZERO
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_build_rain()
	_rain_snd = _loop_player("res://audio/sfx/amb_rain.wav")
	_wind_snd = _loop_player("res://audio/sfx/amb_wind.wav")
	update(0.0)
	return self


static func _noise(freq: float, octaves: int, seed_: int) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.seed = seed_
	n.frequency = freq
	n.fractal_octaves = octaves
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.noise = n
	t.generate_mipmaps = true
	return t


func _loop_player(path: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = "Ambience"
	p.volume_db = -80.0
	var st := load(path) as AudioStreamWAV if ResourceLoader.exists(path) else null
	if st != null:
		st = st.duplicate() as AudioStreamWAV
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		st.loop_begin = 0
		st.loop_end = st.data.size() / 2
		p.stream = st
	add_child(p)
	if st != null:
		p.play()
	return p


## Погода на этот день и время суток (одна и та же при каждом запуске для того же дня).
static func weather_at(day: int, hour: float) -> String:
	var period := 2
	var d := day
	if hour >= PERIODS[0] and hour < PERIODS[1]:
		period = 0
	elif hour >= PERIODS[1] and hour < PERIODS[2]:
		period = 1
	elif hour < PERIODS[0]:
		d -= 1                                      # ночь после полуночи — та же, что вечером
	if d <= 1 and period < 2:
		return "clear"                              # первый день — ясно: мир сначала надо увидеть
	var r := fposmod(sin(float(d * 3 + period) * 12.9898) * 43758.5453, 1.0)
	if r < 0.48:
		return "clear"
	if r < 0.66:
		return "cloudy"
	if r < 0.76:
		return "windy"
	if r < 0.91:
		return "rain"
	return "storm"


## Погода сейчас с переходом от прежней за час после начала периода.
static func blend_now(day: int, hour: float) -> Dictionary:
	var cur := weather_at(day, hour)
	var start := hour
	for ph in PERIODS:
		if hour >= ph:
			start = ph
	if hour < PERIODS[0]:
		start = PERIODS[2] - 24.0
	var k := clampf(hour - start, 0.0, 1.0)
	var pd := day
	var ph := start - 0.5
	if ph < 0.0:
		ph += 24.0
		pd -= 1
	var prev := weather_at(pd, ph)
	var a: Dictionary = KINDS[prev]
	var b: Dictionary = KINDS[cur]
	var out := {"name": cur}
	for key in b:
		out[key] = lerpf(float(a.get(key, 0.0)), float(b[key]), k)
	return out


func _process(dt: float) -> void:
	update(dt)


func update(dt: float) -> void:
	var hour := Game.clock
	w = KINDS[Game.weather_force] if Game.weather_force != "" else blend_now(Game.day, hour)
	_cloud_t += dt * (0.6 + float(w["wind"]) * 0.5)
	# солнце: восход в 6, закат в 20, через юг; ночью светит луна (с другой стороны неба)
	# шейдерный слой: солнце не выше look.sun_peak градусов — длинные тени и глубина (data/render.json → places.village)
	var lk: Dictionary = world.look
	var to_sun := RenderRules.flatten_sun(RenderRules.sun_arc(hour), float(lk.get("sun_peak", 0.0)))
	var elev := to_sun.y
	var day_k := smoothstep(-0.08, 0.18, elev)
	var sunset_k := clampf(1.0 - absf(elev - 0.05) / 0.22, 0.0, 1.0) * smoothstep(-0.2, 0.0, elev)
	var to_moon := Vector3(-to_sun.x, absf(to_sun.y) * 0.8 + 0.25, -to_sun.z * 0.6).normalized()
	var light_k := float(w["light"])
	var storm_flash := _lightning(dt, float(w.get("lightning", 0.0)))
	# свет: днём солнце, ночью луна; на заре тёплый
	var sun_c := Color(1.0, 0.93, 0.82).lerp(Color(1.0, 0.55, 0.3), sunset_k)
	var moon_on := elev < 0.04
	var to_light := to_moon if moon_on else to_sun
	if to_light.y < 0.06:
		to_light.y = 0.06
		to_light = to_light.normalized()
	sun.global_transform.basis = Basis.looking_at(-to_light, Vector3.UP if absf(to_light.y) < 0.99 else Vector3.FORWARD)
	if moon_on:
		sun.light_color = Color(0.6, 0.7, 1.0)
		sun.light_energy = 0.28 * smoothstep(0.04, -0.1, elev) * (0.5 + 0.5 * light_k) + storm_flash * 2.5
	else:
		sun.light_color = sun_c
		sun.light_energy = float(base.get("sun_energy", 2.3)) * light_k * smoothstep(-0.02, 0.12, elev) + storm_flash * 2.5
	sun.shadow_opacity = lerpf(1.0, 0.35, float(w["dark"]))        # в пасмурно и в дождь тени мягкие
	# небо
	sky_mat.set_shader_parameter("day_k", day_k)
	sky_mat.set_shader_parameter("sunset_k", sunset_k)
	sky_mat.set_shader_parameter("sun_dir", to_sun)
	sky_mat.set_shader_parameter("moon_dir", to_moon)
	sky_mat.set_shader_parameter("sun_color", sun_c)
	sky_mat.set_shader_parameter("cloud_cover", float(w["cover"]))
	sky_mat.set_shader_parameter("cloud_dark", float(w["dark"]))
	sky_mat.set_shader_parameter("flash", storm_flash)
	sky_mat.set_shader_parameter("cloud_time", _cloud_t)
	sky_mat.set_shader_parameter("stars", 1.0 - smoothstep(-0.12, 0.05, elev))
	sky_mat.set_shader_parameter("wind", Vector2(0.006, 0.003) * (0.6 + float(w["wind"]) * 0.6))
	# свет неба, дымка, выдержка
	env.ambient_light_energy = lerpf(0.9, float(base.get("ambient", 0.32)), day_k) * lerpf(1.0, 1.4, float(w["dark"]) * day_k)
	var fg: Dictionary = base.get("fog", {})
	var fog_day := Color(str(fg.get("color", "#aec2d8")))
	var fog_c := Color(0.07, 0.09, 0.15).lerp(fog_day, day_k).lerp(Color(0.95, 0.62, 0.45), sunset_k * 0.6)
	fog_c = fog_c.lerp(Color(0.48, 0.52, 0.58) * (0.3 + 0.7 * day_k), float(w["dark"]) * 0.7)
	env.fog_light_color = fog_c
	env.fog_density = float(fg.get("density", 0.0022)) * float(w["fog"]) * lerpf(1.6, 1.0, day_k)
	env.fog_sun_scatter = float(fg.get("sun_scatter", 0.18)) * day_k * light_k
	env.volumetric_fog_density = float(fg.get("volumetric", 0.0018)) * float(w["fog"]) * float(lk.get("vfog_k", 1.0))
	# объёмный туман: днём почти белый, на заре и на закате — тёплый (свет солнца в нём — лучи между домами и деревьями)
	if lk.has("vfog_albedo"):
		env.volumetric_fog_albedo = Color(str(lk["vfog_albedo"])).lerp(Color(str(lk.get("vfog_warm", lk["vfog_albedo"]))), sunset_k)
	if lk.has("anisotropy"):
		env.volumetric_fog_anisotropy = float(lk["anisotropy"])
	env.tonemap_exposure = float(base.get("exposure", 0.7)) * lerpf(1.35, 1.0, day_k) * float(lk.get("exposure_k", 1.0))
	# дождь, мокрая земля, ветер
	var rain := float(w["rain"])
	wet = move_toward(wet, 1.0 if rain > 0.2 else 0.0, dt / (40.0 if rain > 0.2 else 120.0))
	_rain.amount_ratio = rain
	_rain.emitting = rain > 0.02
	var cam := world.get_viewport().get_camera_3d()
	if cam != null:
		_rain.global_position = cam.global_position + Vector3(0.0, 11.0, 0.0) - cam.global_basis.z * 8.0
	_rain_snd.volume_db = linear_to_db(maxf(0.0001, rain * 0.9))
	_wind_snd.volume_db = linear_to_db(maxf(0.0001, clampf((float(w["wind"]) - 0.6) * 0.35, 0.0, 0.75)))
	var wind := float(w["wind"])
	if grass_mat != null:
		grass_mat.set_shader_parameter("wind_strength", 0.13 * (0.6 + wind * 0.55))
		grass_mat.set_shader_parameter("wind_speed", 1.1 + wind * 0.35)
	for m in tree_mats:
		(m as ShaderMaterial).set_shader_parameter("wind", wind)
		(m as ShaderMaterial).set_shader_parameter("wetness", wet)
	if ground_mat != null:
		ground_mat.set_shader_parameter("wetness", wet)
	if water_mat != null:
		water_mat.set_shader_parameter("wind", wind)
		water_mat.set_shader_parameter("sun_k", day_k * light_k)       # каустика на дне — только днём
	# фонари: зажигаются в сумерках
	var lamp_k := 1.0 - smoothstep(0.02, 0.2, elev)
	for l in lamps:
		(l[0] as OmniLight3D).light_energy = 2.2 * lamp_k
		(l[0] as OmniLight3D).visible = lamp_k > 0.01
		(l[1] as StandardMaterial3D).emission_energy_multiplier = 0.2 + 3.0 * lamp_k


## Молнии в грозу: вспышка неба и света, гром через 0,5–2,5 с.
func _lightning(dt: float, on: float) -> float:
	_flash = maxf(0.0, _flash - dt * 4.0)
	if _thunder_in >= 0.0:
		_thunder_in -= dt
		if _thunder_in < 0.0:
			Audio.play("thunder_%d" % (1 + randi() % 3), -2.0, randf_range(0.85, 1.1))
	if on < 0.5:
		return 0.0
	_next_bolt -= dt
	if _next_bolt <= 0.0:
		_next_bolt = randf_range(6.0, 16.0)
		_flash = 1.0
		_thunder_in = randf_range(0.5, 2.5)
		world.get_tree().create_timer(0.12, false).timeout.connect(func() -> void: _flash = maxf(_flash, 0.75))
	return _flash


func _build_rain() -> void:
	_rain = GPUParticles3D.new()
	_rain.name = "Дождь"
	_rain.amount = 6000
	_rain.lifetime = 1.0
	_rain.emitting = false
	_rain.visibility_aabb = AABB(Vector3(-40, -30, -40), Vector3(80, 50, 80))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(26.0, 1.0, 26.0)
	pm.direction = Vector3(0.08, -1.0, 0.04)
	pm.spread = 2.0
	pm.initial_velocity_min = 20.0
	pm.initial_velocity_max = 26.0
	pm.gravity = Vector3(0.0, -9.8, 0.0)
	_rain.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.022, 0.75)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.78, 0.84, 0.95, 0.32)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.billboard_keep_scale = true
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA     # у самой камеры капли тают — не бьют в глаза
	m.distance_fade_min_distance = 1.0
	m.distance_fade_max_distance = 6.0
	q.material = m
	_rain.draw_pass_1 = q
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rain)


## Что сейчас за окном — для подсказки и проверки.
func state() -> Dictionary:
	return {"hour": snappedf(Game.clock, 0.01), "day": Game.day, "weather": str(w.get("name", Game.weather_force)), "wet": snappedf(wet, 0.01)}

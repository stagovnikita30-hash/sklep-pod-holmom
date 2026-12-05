class_name WaterLook
extends RefCounted
## Материал воды (art/shaders/water.gdshader) по пресету из data/render.json → water: river (река деревни), lake (озёра
## и реки Дальних земель), pond (пруд тренировки), cave (подземные лужи «Инкубатора»). Рябь — две общие шумовые
## нормали (свои, процедурные). Качество (простая или полная вода) меняет RenderStyle.apply_quality → set_quality
## у всех живых материалов сразу.

const SHADER := "res://art/shaders/water.gdshader"

static var _ripple_a: NoiseTexture2D
static var _ripple_b: NoiseTexture2D
static var _mats: Array = []          # WeakRef → ShaderMaterial (уровни сменяются, материалы уходят сами)
static var _quality := 1.0


## Новый материал воды по пресету (неизвестный — как river).
static func material(preset: String) -> ShaderMaterial:
	var all: Dictionary = RenderStyle.data().get("water", {})
	var p: Dictionary = all.get(preset, all.get("river", {}))
	var m := ShaderMaterial.new()
	m.shader = load(SHADER)
	_make_ripples()
	m.set_shader_parameter("ripple_a", _ripple_a)
	m.set_shader_parameter("ripple_b", _ripple_b)
	apply_preset(m, p)
	m.set_shader_parameter("quality", _quality)
	m.set_meta("water_preset", preset)
	_mats.append(weakref(m))
	return m


## Числа пресета → параметры шейдера (имена — как в шейдере).
static func apply_preset(m: ShaderMaterial, p: Dictionary) -> void:
	for k in ["shallow", "deep"]:
		if p.has(k):
			m.set_shader_parameter(k, Color(str(p[k])))
	for k in ["depth_fade", "clarity", "rough", "wave", "wave_len", "ripple", "ripple_scale", "refract", "caustics", "edge"]:
		if p.has(k):
			m.set_shader_parameter(k, float(p[k]))
	if p.has("absorb"):
		var a: Array = p["absorb"]
		m.set_shader_parameter("absorb", Vector3(float(a[0]), float(a[1]), float(a[2])))
	if p.has("flow"):
		var f: Array = p["flow"]
		m.set_shader_parameter("flow", Vector2(float(f[0]), float(f[1])))
	var fo: Dictionary = p.get("foam", {})
	if fo.has("width"):
		m.set_shader_parameter("foam_width", float(fo["width"]))
	if fo.has("amount"):
		m.set_shader_parameter("foam_amount", float(fo["amount"]))
	if fo.has("color"):
		m.set_shader_parameter("foam_color", Color(str(fo["color"])))
	var gl: Dictionary = p.get("glint", {})
	if gl.has("amount"):
		m.set_shader_parameter("glint", float(gl["amount"]))
	if gl.has("sharp"):
		m.set_shader_parameter("glint_sharp", float(gl["sharp"]))
	if gl.has("max"):
		m.set_shader_parameter("glint_max", float(gl["max"]))
	if p.has("fresnel"):
		var fr: Array = p["fresnel"]
		m.set_shader_parameter("fresnel", Vector3(float(fr[0]), float(fr[1]), float(fr[2])))


## Простая (0) или полная (1) вода у всех живых материалов.
static func set_quality(q: float) -> void:
	_quality = q
	var alive: Array = []
	for w in _mats:
		var m := (w as WeakRef).get_ref() as ShaderMaterial
		if m != null:
			m.set_shader_parameter("quality", q)
			alive.append(w)
	_mats = alive


static func _make_ripples() -> void:
	if _ripple_a != null:
		return
	_ripple_a = _noise(0.05, 256, 11)
	_ripple_b = _noise(0.09, 256, 23)


static func _noise(freq: float, size: int, seed_: int) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.seed = seed_
	n.frequency = freq
	n.fractal_octaves = 3
	var t := NoiseTexture2D.new()
	t.width = size
	t.height = size
	t.seamless = true
	t.noise = n
	t.as_normal_map = true
	t.bump_strength = 6.0
	t.generate_mipmaps = true
	return t

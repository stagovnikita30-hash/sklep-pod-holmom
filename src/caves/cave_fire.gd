class_name CaveFire
extends Interactable
## Живой огонь подземелья (DUNGEONS_AND_PUZZLES.md §4.1): настенный факел (sconce), жаровня на треноге (brazier),
## свечи на выступе (candles). Как у держателей огня Mini Ninjas — тройка «пламя + свет + свой звук» в одном месте:
## частицы пламени и редкие искры, тёплый свет с мерцанием (шум, а не случайные скачки; лёгкое дрожание точки света —
## тени «дышат»), свой AudioStreamPlayer3D с потрескиванием по кругу. Зажечь: E (у героя огниво), заклинание огня
## (группа flammable). Погасить: E, порыв ветра (windable). Сигнал lit_changed — для головоломок.
## Числа — data/dungeon.json → fire; своя модель: art/custom/cave_<kind>.glb (свет и пламя останутся наши).

signal lit_changed(lit: bool)

var kind := "sconce"
var lit := false
var shadow := false          ## этот огонь даёт тени (2–4 на зал, решает уровень)
var glyph := ""              ## знак на подставке (головоломка порядка огней)
var toggle_by_hand := true   ## E зажигает и гасит; false — только смотреть
var cfg: Dictionary = {}
var energy := 2.2
var flicker := 0.18
var _light: OmniLight3D
var _flame: CPUParticles3D
var _sparks: CPUParticles3D
var _crackle: AudioStreamPlayer3D
var _fx: AudioStreamPlayer3D
var _noise := FastNoiseLite.new()
var _t := 0.0
var _base_pos := Vector3.ZERO
var _flame_y := 1.0
var _pending := -1
var _lean := Vector3.ZERO    ## сквозняк клонит пламя (головоломка «пустой стены»)
var fixed := false           ## настенный факел склепа: не гаснет от ветра, E не трогает (ставить до setup)
var _smoke: CPUParticles3D


func setup(kind_: String, cfg_: Dictionary, start_lit: bool, title: String = "") -> CaveFire:
	kind = kind_
	cfg = cfg_
	name = title if title != "" else "Огонь_" + kind
	var k: Dictionary = cfg.get(kind, {})
	energy = float(k.get("energy", 2.2))
	flicker = float(k.get("flicker", 0.18))
	reach = float(k.get("reach", 2.0))
	use_time = 0.35
	_noise.seed = randi()
	_noise.frequency = float(k.get("flicker_freq", 2.6))
	_build_model(k)
	_light = OmniLight3D.new()
	_light.name = "Свет"
	_light.light_bake_mode = Light3D.BAKE_DISABLED
	_light.light_color = Color(str(k.get("color", "#ffb060")))
	_light.omni_range = float(k.get("range", 8.0))
	_light.omni_attenuation = float(k.get("attenuation", 1.1))
	_light.light_volumetric_fog_energy = float(k.get("fog_energy", 1.6))
	_light.light_specular = 0.6
	_base_pos = Vector3(0, _flame_y + 0.15, 0)
	_light.position = _base_pos
	add_child(_light)
	_flame = Fx.fire_trail()
	_flame.name = "Пламя"
	_flame.amount = int(k.get("flame_amount", 22))
	_flame.lifetime = float(k.get("flame_life", 0.45))
	_flame.emission_sphere_radius = float(k.get("flame_r", 0.14))
	_flame.scale_amount_min = float(k.get("flame_scale", 0.3)) * 0.55
	_flame.scale_amount_max = float(k.get("flame_scale", 0.3))
	_flame.position = Vector3(0, _flame_y, 0)
	add_child(_flame)
	_sparks = CPUParticles3D.new()
	_sparks.name = "Искры"
	_sparks.amount = 10
	_sparks.lifetime = 1.1
	_sparks.one_shot = false
	_sparks.explosiveness = 0.0
	_sparks.direction = Vector3.UP
	_sparks.spread = 25.0
	_sparks.initial_velocity_min = 0.6
	_sparks.initial_velocity_max = 1.6
	_sparks.gravity = Vector3(0, 0.4, 0)
	_sparks.scale_amount_min = 0.025
	_sparks.scale_amount_max = 0.05
	_sparks.color_ramp = Fx._ramp(Color(1.0, 0.85, 0.4, 1.0), Color(1.0, 0.3, 0.05, 0.0))
	_sparks.mesh = Fx._quad(Color(1.0, 0.6, 0.2))
	_sparks.position = Vector3(0, _flame_y + 0.1, 0)
	_sparks.emitting = false
	add_child(_sparks)
	_smoke = _make_smoke(k.get("smoke", cfg.get("smoke", {})))
	var sc: Dictionary = cfg.get("sound", {})
	_crackle = SfxBank.player3d(self, sc, "Треск")
	_crackle.position = Vector3(0, _flame_y, 0)
	_fx = SfxBank.player3d(self, sc, "Огниво")
	_fx.position = Vector3(0, _flame_y, 0)
	if fixed:
		toggle_by_hand = false
	else:
		add_to_group("flammable")
		add_to_group("windable")
	add_to_group("cave_fires")
	if is_inside_tree():
		_show(start_lit, false)
	else:
		_pending = 1 if start_lit else 0      # частицы включаются уже в дереве (им нужен мировой transform)
		lit = start_lit
	return self


func _ready() -> void:
	if _pending >= 0:
		lit = false
		_show(_pending == 1, false)
		_pending = -1
	_crackle.finished.connect(func() -> void:
		if lit and is_inside_tree():
			SfxBank.play(_crackle, str(cfg.get("sound", {}).get("crackle", "fire_crackle")), 1.0, 0.0, _crackle_db()))


func _crackle_db() -> float:
	return float(cfg.get(kind, {}).get("crackle_db", -10.0))


# ---------------------------------------------------------------- вид

func _build_model(k: Dictionary) -> void:
	var custom := ModelOverrides.instance("cave_" + kind)
	var kit := MeshKit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(name))
	var iron := Color(0.16, 0.15, 0.15)
	match kind:
		"brazier":
			# чаша на треноге: три ноги, кольцо, чаша-конус, угли
			for i in 3:
				var a := TAU * i / 3.0
				var foot := Vector3(cos(a) * 0.42, 0.0, sin(a) * 0.42)
				var top := Vector3(cos(a) * 0.24, 0.82, sin(a) * 0.24)
				var dir := top - foot
				var bas := Basis.looking_at(dir.normalized(), Vector3.FORWARD if absf(dir.normalized().y) > 0.99 else Vector3.UP)
				kit.cylinder(Transform3D(bas * Basis(Vector3(1, 0, 0), -PI * 0.5), foot), 0.035, 0.03, dir.length(), 6, iron)
			kit.cylinder(Transform3D(Basis.IDENTITY, Vector3(0, 0.78, 0)), 0.26, 0.48, 0.3, 14, iron.lightened(0.05))
			kit.cylinder(Transform3D(Basis.IDENTITY, Vector3(0, 1.06, 0)), 0.49, 0.5, 0.05, 14, iron.lightened(0.12))
			for i in 7:
				kit.blob(Vector3(rng.randf_range(-0.22, 0.22), 1.05, rng.randf_range(-0.22, 0.22)), Vector3(0.09, 0.05, 0.08),
					Color(0.35, 0.12, 0.05).lerp(Color(0.12, 0.1, 0.1), rng.randf()), rng, 2, 5)
			_flame_y = 1.12
			add_child(Prop.box_shape(Vector3(0.8, 1.1, 0.8)))
			(get_child(get_child_count() - 1) as Node3D).position.y = 0.55
		"candles":
			# свечи разной высоты на плоском камне, потёки воска
			StoneKit.block(kit, Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 0)), Vector3(0.5, 0.1, 0.34), StoneKit.DARK, rng)
			for i in 4:
				var p := Vector3(rng.randf_range(-0.17, 0.17), 0.1, rng.randf_range(-0.1, 0.1))
				var hh := rng.randf_range(0.1, 0.26)
				kit.cylinder(Transform3D(Basis.IDENTITY, p), 0.03, 0.028, hh, 8, Color(0.86, 0.8, 0.64))
				kit.blob(p + Vector3(0, 0.02, 0), Vector3(0.05, 0.03, 0.05), Color(0.84, 0.78, 0.62), rng, 2, 6)
			_flame_y = 0.34
		_:
			# настенный факел: кованая скоба из стены, чашка, обмотанная рукоять
			kit.box(Transform3D(Basis.IDENTITY, Vector3(0, 0.0, 0.06)), Vector3(0.12, 0.3, 0.04), iron)
			kit.box(Transform3D(Basis(Vector3(1, 0, 0), -0.6), Vector3(0, 0.02, -0.12)), Vector3(0.035, 0.035, 0.3), iron)
			kit.cylinder(Transform3D(Basis(Vector3(1, 0, 0), -0.32), Vector3(0, -0.05, -0.26)), 0.03, 0.04, 0.5, 7, Color(0.32, 0.22, 0.13))
			kit.cylinder(Transform3D(Basis(Vector3(1, 0, 0), -0.32), Vector3(0, 0.33, -0.39)), 0.07, 0.06, 0.16, 8, Color(0.24, 0.17, 0.11))
			kit.cylinder(Transform3D(Basis.IDENTITY, Vector3(0, 0.18, -0.3)), 0.1, 0.12, 0.07, 10, iron.lightened(0.08))
			_flame_y = 0.5
	if custom != null:
		add_child(custom)
	else:
		var mi := kit.instance("Вид")
		add_child(mi)


## Знак на подставке (жаровни головоломки): светящаяся пластина с начертанием GlyphArt.
func add_glyph(g: String) -> void:
	glyph = g
	var plate := GlyphArt.plate(g, 0.34, Color(0.8, 0.62, 0.36), 0.0)
	plate.name = "Знак"
	plate.position = Vector3(0, 0.55, 0.47)
	add_child(plate)


# ---------------------------------------------------------------- огонь

func _show(v: bool, sound: bool = true) -> void:
	var was := lit
	lit = v
	_light.visible = v
	_flame.emitting = v
	_sparks.emitting = v
	if _smoke != null:
		_smoke.emitting = v
	_apply_shadow()
	prompt = "Погасить" if v else "Зажечь"
	if v:
		if _crackle.is_inside_tree():
			SfxBank.play(_crackle, str(cfg.get("sound", {}).get("crackle", "fire_crackle")), 1.0, 0.0, _crackle_db())
		elif not is_inside_tree():
			call_deferred("_start_crackle")
	else:
		_crackle.stop()
	if sound and was != v:
		SfxBank.play(_fx, "fire_ignite" if v else "fire_out", 1.0, 0.0, -4.0)
		if v:
			Fx.fire_burst(get_parent(), global_position + Vector3.UP * _flame_y, 0.25)


## Тень этого огня (решает бюджет теней уровня — LightBudget: 2–4 ближайших к камере).
func set_shadow(on: bool) -> void:
	shadow = on
	if _light != null:
		_apply_shadow()


func light() -> OmniLight3D:
	return _light


func _apply_shadow() -> void:
	_light.shadow_enabled = lit and shadow and bool(RenderRules.flags(str(Prefs.get_value("quality"))).get("lamp_shadow", false))
	if _light.shadow_enabled:
		_light.shadow_bias = 0.05
		_light.shadow_normal_bias = 1.4
		_light.shadow_blur = 1.6


## Дым над пламенем: тёмные мягкие клубы поднимаются, расплываются и тают у свода. cfg — fire.<вид>.smoke / fire.smoke.
func _make_smoke(c: Dictionary) -> CPUParticles3D:
	var p := smoke_node(c)
	if p == null:
		return null
	p.position = Vector3(0, _flame_y + 0.25, 0)
	p.emitting = false
	add_child(p)
	return p


## Дым как отдельный узел (факелы склепа и пещер берут его же). Не в дереве, emitting = true.
static func smoke_node(c: Dictionary) -> CPUParticles3D:
	if c.is_empty() or int(c.get("amount", 0)) <= 0:
		return null
	var p := CPUParticles3D.new()
	p.name = "Дым"
	p.amount = int(c.get("amount", 8))
	p.lifetime = float(c.get("life", 3.2))
	p.preprocess = p.lifetime
	p.direction = Vector3.UP
	p.spread = 12.0
	p.initial_velocity_min = float(c.get("rise", 0.45)) * 0.7
	p.initial_velocity_max = float(c.get("rise", 0.45))
	p.gravity = Vector3(0, 0.05, 0)
	p.damping_min = 0.15
	p.damping_max = 0.3
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.06
	p.scale_amount_min = float(c.get("size", 0.5)) * 0.6
	p.scale_amount_max = float(c.get("size", 0.5))
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.35))
	grow.add_point(Vector2(1.0, 1.6))
	p.scale_amount_curve = grow
	var col := Color(str(c.get("color", "#1c1a18")))
	p.color_ramp = Fx._ramp(Color(col, float(c.get("alpha", 0.35))), Color(col, 0.0))
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = Fx._dot_texture()
	m.disable_receive_shadows = true
	q.material = m
	p.mesh = q
	p.local_coords = false
	return p


func _start_crackle() -> void:
	if lit and is_inside_tree():
		SfxBank.play(_crackle, str(cfg.get("sound", {}).get("crackle", "fire_crackle")), 1.0, 0.0, _crackle_db())


func set_lit(v: bool, by: String = "") -> void:
	if v == lit:
		return
	_show(v)
	lit_changed.emit(v)
	Trace.line("fire %s %s %s" % [name, "lit" if v else "out", by])


func can_interact(_p: Player) -> bool:
	return toggle_by_hand


func interact(_p: Player) -> void:
	set_lit(not lit, "hand")


func ignite() -> void:
	set_lit(true, "spell")


func extinguish() -> void:
	set_lit(false, "wind")


func on_wind(_dir: Vector3, _force: float) -> void:
	extinguish()


## Сквозняк: пламя клонится в сторону dir (в осях мира), сила 0..1.
func set_draft(dir: Vector3, k: float) -> void:
	_lean = dir.normalized() * clampf(k, 0.0, 1.0)


func _process(dt: float) -> void:
	if not lit:
		return
	_t += dt
	var n1 := _noise.get_noise_1d(_t * 10.0)
	var n2 := _noise.get_noise_1d(_t * 31.0 + 50.0)
	_light.light_energy = energy * (1.0 + n1 * flicker + n2 * flicker * 0.35)
	_light.position = _base_pos + Vector3(n2 * 0.04, n1 * 0.03, _noise.get_noise_1d(_t * 13.0 + 9.0) * 0.04)
	var lean_l := global_basis.inverse() * _lean if _lean != Vector3.ZERO else Vector3.ZERO
	_flame.gravity = Vector3(lean_l.x * 2.6, 1.0, lean_l.z * 2.6)


func debug_state() -> Dictionary:
	return {"name": str(name), "lit": lit, "kind": kind, "glyph": glyph, "energy": _light.light_energy if _light else 0.0}

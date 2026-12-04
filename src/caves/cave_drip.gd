class_name CaveDrip
extends Node3D
## Капель (DUNGEONS_AND_PUZZLES.md §4.3): с потёка на своде срывается капля, летит по ускорению свободного падения,
## на полу — лужица с бликом, всплеск брызг, расходящееся кольцо и свой звук «кап» (AudioStreamPlayer3D, вариант
## не повторяется подряд). Ритм — случайный в пределах gap, у каждой капели свой. Узел стоит в точке пола; drop_h —
## высота свода над ней. Числа — data/dungeon.json → drip.

var drop_h := 5.0
var cfg: Dictionary = {}
var drops := 0                 ## сколько капель упало (проверки)
var _wait := 1.0
var _fall := -1.0
var _drop: MeshInstance3D
var _ring: MeshInstance3D
var _ring_t := -1.0
var _snd: AudioStreamPlayer3D
var _rng := RandomNumberGenerator.new()


func setup(h: float, cfg_: Dictionary) -> CaveDrip:
	drop_h = h
	cfg = cfg_
	return self


func _ready() -> void:
	_rng.seed = hash(str(get_path()))
	_wait = _rng.randf_range(0.2, float(cfg.get("gap_max", 4.0)))
	var puddle := MeshInstance3D.new()
	puddle.name = "Лужа"
	var cm := CylinderMesh.new()
	cm.top_radius = float(cfg.get("puddle_r", 0.55))
	cm.bottom_radius = cm.top_radius
	cm.height = 0.012
	cm.radial_segments = 20
	puddle.mesh = cm
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(0.05, 0.06, 0.07, 0.8)
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.roughness = 0.04
	pm.metallic_specular = 0.9
	puddle.material_override = pm
	puddle.position.y = 0.02
	puddle.scale = Vector3(1.0, 1.0, _rng.randf_range(0.6, 1.0))
	puddle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(puddle)
	_drop = MeshInstance3D.new()
	_drop.name = "Капля"
	var sm := SphereMesh.new()
	sm.radius = 0.025
	sm.height = 0.07
	sm.radial_segments = 6
	sm.rings = 3
	_drop.mesh = sm
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.7, 0.8, 0.9, 0.7)
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.roughness = 0.05
	dm.emission_enabled = true
	dm.emission = Color(0.35, 0.4, 0.5)
	dm.emission_energy_multiplier = 0.4
	_drop.material_override = dm
	_drop.visible = false
	_drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_drop)
	_ring = MeshInstance3D.new()
	_ring.name = "Круг"
	var tm := TorusMesh.new()
	tm.inner_radius = 0.9
	tm.outer_radius = 1.0
	tm.rings = 18
	tm.ring_segments = 3
	_ring.mesh = tm
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Color(0.75, 0.82, 0.9, 0.0)
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring.material_override = rm
	_ring.position.y = 0.03
	_ring.visible = false
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	# потёк на своде: светлое пятнышко-сосулька
	var kit := MeshKit.new()
	kit.cone(Transform3D(Basis(Vector3(1, 0, 0), PI), Vector3(0, drop_h, 0)), 0.05, 0.18, 6, Color(0.5, 0.52, 0.5))
	add_child(kit.instance("Потёк"))
	_snd = SfxBank.player3d(self, cfg, "Кап")


func _process(dt: float) -> void:
	if _fall >= 0.0:
		_fall += dt
		var y := drop_h - 0.5 * 9.8 * _fall * _fall
		if y <= 0.03:
			_fall = -1.0
			_drop.visible = false
			_splash()
		else:
			_drop.position = Vector3(0, y, 0)
	else:
		_wait -= dt
		if _wait <= 0.0:
			_wait = _rng.randf_range(float(cfg.get("gap_min", 1.2)), float(cfg.get("gap_max", 4.0)))
			_fall = 0.0
			_drop.visible = true
			_drop.position = Vector3(0, drop_h, 0)
	if _ring_t >= 0.0:
		_ring_t += dt
		var k := _ring_t / 0.9
		var s := lerpf(0.05, 0.45, k)
		_ring.scale = Vector3(s, 0.02, s)
		(_ring.material_override as StandardMaterial3D).albedo_color.a = 0.5 * (1.0 - k)
		if k >= 1.0:
			_ring_t = -1.0
			_ring.visible = false


func _splash() -> void:
	drops += 1
	_ring_t = 0.0
	_ring.visible = true
	SfxBank.play(_snd, str(cfg.get("sound", "water_drip")), _rng.randf_range(0.9, 1.15), 0.0, float(cfg.get("volume_db", -6.0)))
	var p := Fx._burst(self, global_position + Vector3.UP * 0.05, 6, 0.35, 1.2, 0.05, Color(0.7, 0.8, 0.9, 0.8), Color(0.6, 0.7, 0.8, 0.0), 0.05, false)
	p.gravity = Vector3(0, -9.8, 0)
	p.spread = 35.0

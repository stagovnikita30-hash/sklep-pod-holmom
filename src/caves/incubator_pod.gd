class_name IncubatorPod
extends Node3D
## Кокон Инкубатора (DUNGEONS_AND_PUZZLES.md §6.1): полупрозрачное яйцо из сросшихся оболочек у стены, внутри —
## тлеющий свет, бьётся «пульс» (чаще и ярче по мере наполнения fill 0..1 — кровь пленника течёт к нему струйкой
## частиц). burst() — кокон лопается (выводок), wither() — тускнеет и съёживается (пленник свободен, кормить нечем).

var fill := 0.0
var feeding := false
var state := "alive"          ## alive | burst | withered
var _shell: MeshInstance3D
var _mat: StandardMaterial3D
var _light: OmniLight3D
var _stream: CPUParticles3D
var _t := 0.0
var _src := Vector3.ZERO
var _rng := RandomNumberGenerator.new()


func setup(src: Vector3) -> IncubatorPod:
	_src = src
	return self


func _ready() -> void:
	_rng.seed = hash(str(name))
	_t = _rng.randf() * 3.0
	var kit := MeshKit.new()
	# корни-тяжи к полу и стене
	for i in 5:
		var a := TAU * i / 5.0 + _rng.randf() * 0.4
		kit.cylinder(Transform3D(Basis(Vector3(cos(a), 0, sin(a)).cross(Vector3.UP).normalized(), 0.9), Vector3(cos(a) * 0.3, 0.1, sin(a) * 0.3)),
			0.07, 0.03, 0.9, 6, Color(0.28, 0.18, 0.16))
	add_child(kit.instance("Тяжи"))
	_shell = MeshInstance3D.new()
	_shell.name = "Оболочка"
	var sm := SphereMesh.new()
	sm.radius = 0.7
	sm.height = 1.9
	sm.radial_segments = 18
	sm.rings = 10
	_shell.mesh = sm
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.55, 0.42, 0.3, 0.72)
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.roughness = 0.25
	_mat.rim_enabled = true
	_mat.rim = 0.6
	_mat.emission_enabled = true
	_mat.emission = Color(0.85, 0.5, 0.18)
	_mat.emission_energy_multiplier = 0.4
	_shell.material_override = _mat
	_shell.position = Vector3(0, 1.0, 0)
	_shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shell)
	_light = OmniLight3D.new()
	_light.light_bake_mode = Light3D.BAKE_DISABLED
	_light.light_color = Color(1.0, 0.55, 0.2)
	_light.light_energy = 0.4
	_light.omni_range = 3.5
	_light.position = Vector3(0, 1.0, 0)
	add_child(_light)
	# струйка крови от пленника
	_stream = CPUParticles3D.new()
	_stream.name = "Струйка"
	_stream.amount = 26
	_stream.local_coords = false
	var to := global_position + Vector3.UP * 1.0 - (_src)
	var dist := to.length()
	_stream.lifetime = clampf(dist / 4.0, 0.8, 4.0)
	_stream.direction = to.normalized()
	_stream.spread = 2.0
	_stream.initial_velocity_min = dist / _stream.lifetime
	_stream.initial_velocity_max = dist / _stream.lifetime
	_stream.gravity = Vector3.ZERO
	_stream.scale_amount_min = 0.05
	_stream.scale_amount_max = 0.09
	_stream.color_ramp = Fx._ramp(Color(0.8, 0.05, 0.08, 0.9), Color(0.6, 0.05, 0.05, 0.2))
	_stream.mesh = Fx._quad(Color(0.9, 0.1, 0.1))
	_stream.emitting = false
	add_child(_stream)
	_stream.global_position = _src


func _process(dt: float) -> void:
	_t += dt
	if state != "alive":
		return
	var rate := lerpf(0.6, 2.2, fill)
	var beat := pow(maxf(0.0, sin(_t * TAU * rate)), 6.0)
	var s := 1.0 + beat * lerpf(0.02, 0.07, fill) + fill * 0.15
	_shell.scale = Vector3(s, s * (1.0 + beat * 0.02), s)
	_mat.emission_energy_multiplier = lerpf(0.3, 2.4, fill) * (0.6 + beat)
	_light.light_energy = lerpf(0.3, 1.8, fill) * (0.7 + beat * 0.6)
	_stream.emitting = feeding


func burst() -> void:
	if state != "alive":
		return
	state = "burst"
	_stream.emitting = false
	_shell.visible = false
	_light.light_energy = 0.0
	var p := Fx._burst(get_parent(), global_position + Vector3.UP, 30, 1.0, 3.0, 0.8, Color(0.7, 0.4, 0.2, 0.9), Color(0.3, 0.1, 0.05, 0.0), 0.5, false)
	p.gravity = Vector3(0, -6, 0)
	Audio.play_at("pod_burst", global_position, 0.0, randf_range(0.9, 1.1))


## Сразу в итоговом виде, без звука и вспышки (повторный вход после выбора): "burst" — пустая оболочка, "withered" — увядший.
func settle(st: String) -> void:
	state = st
	feeding = false
	fill = 0.0
	_stream.emitting = false
	_light.light_energy = 0.0
	_mat.emission_energy_multiplier = 0.0
	if st == "burst":
		_shell.visible = false
	else:
		_shell.scale = Vector3(0.75, 0.6, 0.75)
		_mat.albedo_color = Color(0.25, 0.22, 0.2, 0.9)


func wither() -> void:
	if state != "alive":
		return
	state = "withered"
	_stream.emitting = false
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_shell, "scale", Vector3(0.75, 0.6, 0.75), 3.0)
	tw.tween_property(_mat, "emission_energy_multiplier", 0.0, 3.0)
	tw.tween_property(_mat, "albedo_color", Color(0.25, 0.22, 0.2, 0.9), 3.0)
	tw.tween_property(_light, "light_energy", 0.0, 2.5)

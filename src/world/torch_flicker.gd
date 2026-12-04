class_name TorchFlicker
extends Node
## Мерцание настенных факелов склепа и пещер (числа Ghost of a Tale — DUNGEONS_AND_PUZZLES.md §3.5, §11): яркость
## гуляет по плавному шуму (не случайные скачки), точка света чуть дрожит — тени «дышат». Один узел на все огни уровня;
## дальше far м от камеры не считается. Числа — data/<уровень>.json → look.flicker.

var amp := 0.14
var jitter := 0.07
var freq := 2.6
var far := 30.0
var _l: Array = []           # {light, e, p, k}
var _noise := FastNoiseLite.new()
var _t := 0.0


func setup(cfg: Dictionary) -> TorchFlicker:
	name = "Мерцание"
	amp = float(cfg.get("flicker", amp))
	jitter = float(cfg.get("jitter", jitter))
	freq = float(cfg.get("flicker_freq", freq))
	far = float(cfg.get("far", far))
	_noise.seed = 17
	_noise.frequency = 1.0
	return self


func add(l: OmniLight3D) -> void:
	if l != null:
		_l.append({"light": l, "e": l.light_energy, "p": l.position, "k": float(_l.size()) * 13.7})


func count() -> int:
	return _l.size()


func _process(dt: float) -> void:
	_t += dt * freq
	var cam := get_viewport().get_camera_3d()
	var far2 := far * far
	for e in _l:
		var l := e["light"] as OmniLight3D
		if not is_instance_valid(l) or not l.visible:
			continue
		if cam != null and l.global_position.distance_squared_to(cam.global_position) > far2:
			continue
		var k: float = e["k"]
		l.light_energy = float(e["e"]) * (1.0 + _noise.get_noise_2d(_t, k) * amp * 1.6)
		l.position = (e["p"] as Vector3) + Vector3(_noise.get_noise_2d(_t * 1.7, k + 3.1),
			_noise.get_noise_2d(_t * 1.3, k + 5.7) * 0.5, _noise.get_noise_2d(_t * 1.9, k + 7.3)) * jitter

class_name SfxBank
extends RefCounted
## Звуки для своих AudioStreamPlayer3D (двери, цепи): событие → случайный вариант audio/sfx/<имя>.wav, <имя>_v2…_v9,
## не повторяя подряд один и тот же. Общий пул 3D-звуков Audio здесь не подходит: у двери и цепи свой источник,
## который двигается вместе с ними и не вытесняется чужими звуками.

const DIR := "res://audio/sfx/"

static var _cache: Dictionary = {}     # событие → Array[AudioStream]
static var _last: Dictionary = {}


static func variants(event: String) -> Array:
	if _cache.has(event):
		return _cache[event]
	var out: Array = []
	for i in range(1, 10):
		var p := DIR + event + (".wav" if i == 1 else "_v%d.wav" % i)
		if ResourceLoader.exists(p):
			out.append(load(p))
		elif i > 1:
			break
	_cache[event] = out
	return out


static func pick(event: String) -> AudioStream:
	var vs := variants(event)
	if vs.is_empty():
		return null
	var i := randi() % vs.size()
	if vs.size() > 1 and i == int(_last.get(event, -1)):
		i = (i + 1) % vs.size()
	_last[event] = i
	return vs[i]


## Источник 3D-звука с затуханием из конфига ({unit_size, max_distance, volume_db}).
static func player3d(parent: Node3D, cfg: Dictionary, name_: String = "Звук") -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = name_
	p.unit_size = float(cfg.get("unit_size", 5.0))
	p.max_distance = float(cfg.get("max_distance", 30.0))
	p.volume_db = float(cfg.get("volume_db", 0.0))
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	parent.add_child(p)
	return p


## Проиграть событие на источнике (вариант, лёгкий разброс высоты). false — звука нет (файл не создан).
static func play(p: AudioStreamPlayer3D, event: String, pitch: float = 1.0, vol_add: float = 0.0, base_vol: float = 0.0) -> bool:
	if p == null or not p.is_inside_tree():
		return false
	var s := pick(event)
	if s == null:
		return false
	p.stream = s
	p.pitch_scale = pitch * randf_range(0.96, 1.04)
	p.volume_db = base_vol + vol_add
	p.play()
	return true

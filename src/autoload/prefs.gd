extends Node
## Настройки игрока: изображение (экран, качество, яркость, контраст, насыщенность) и звук по каналам
## (общая громкость, музыка, звуки пещеры, эффекты, голоса, пещерное эхо). Хранятся в user://prefs.cfg.
## Шины звука: Music, Ambience, SFX (в неё идёт шина эха Cave), Dialogue (в неё — шины голосов; ключ настроек vol_voices), Creatures (крики существ).

signal changed

const PATH := "user://prefs.cfg"
const DEFAULTS := {
	"camera_follow": true, "fullscreen": false, "vsync": true, "quality": "high", "render_scale": 1.0, "max_fps": 0,
	"brightness": 1.0, "contrast": 1.0, "saturation": 1.0,
	"vol_master": 0.9, "vol_music": 0.7, "vol_ambience": 0.8, "vol_sfx": 0.9, "vol_voices": 1.0, "vol_creatures": 0.9, "cave_echo": true, "duck": true,
	"portraits": true, "portrait_size": 1.0, "text_speed": 1.0, "shake": 1.0,
	"trials": {}, "trial_nightmare": false,
}
const QUALITIES := ["low", "medium", "high"]
const BUSES := {"vol_music": "Music", "vol_ambience": "Ambience", "vol_sfx": "SFX", "vol_voices": "Dialogue", "vol_creatures": "Creatures"}
var v := DEFAULTS.duplicate()


func _ready() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) == OK:
		for k in DEFAULTS.keys():
			v[k] = cf.get_value("prefs", k, DEFAULTS[k])
	apply()


func get_value(k: String):
	return v.get(k, DEFAULTS.get(k))


func set_value(k: String, val) -> void:
	v[k] = val
	apply()
	save()


func save() -> void:
	var cf := ConfigFile.new()
	for k in v.keys():
		cf.set_value("prefs", k, v[k])
	cf.save(PATH)


func reset() -> void:
	v = DEFAULTS.duplicate()
	apply()
	save()


func apply() -> void:
	var dev := DisplayServer.get_name() == "headless"
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with("--shot"):
			dev = true
	if not dev:
		var fs := bool(v["fullscreen"])
		var mode := DisplayServer.window_get_mode()
		if fs and mode != DisplayServer.WINDOW_MODE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		elif not fs and mode == DisplayServer.WINDOW_MODE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if bool(v["vsync"]) else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = int(v["max_fps"])
	if get_viewport() != null:
		get_viewport().scaling_3d_scale = clampf(float(v["render_scale"]), 0.5, 1.0)
	# громкость по каналам
	_bus_volume("Master", float(v["vol_master"]))
	for k in BUSES.keys():
		_bus_volume(str(BUSES[k]), float(v[k]))
	for cave_bus in ["Cave", "CaveCreatures"]:
		var cave := AudioServer.get_bus_index(cave_bus)
		if cave >= 0 and AudioServer.get_bus_effect_count(cave) > 0:
			AudioServer.set_bus_effect_enabled(cave, 0, bool(v["cave_echo"]))
	changed.emit()


func _bus_volume(bus: String, lin: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i < 0:
		return
	AudioServer.set_bus_mute(i, lin <= 0.001)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(lin, 0.001)))

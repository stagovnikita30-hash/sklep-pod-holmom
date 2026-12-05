extends Node
## Звуковой менеджер: ищет файл по имени события в audio/sfx и audio/music.
## Нет файла — игра просто молчит. Пример: Audio.play("dice_roll"), Audio.music("battle").

const SFX_DIR := "res://audio/sfx/"
const MUSIC_DIR := "res://audio/music/"
const EXTS := ["ogg", "wav", "mp3"]
const POOL := 16   # запасное число каналов; настоящее — pool в data/audio.json
const MAX_VARIANTS := 9

var _players: Array = []
## Что сейчас играет в каждом канале: {busy, event, priority, start} — для лимитов и вытеснения (AudioRules).
var _slots: Array = []
var _variants_cache := {}   # событие → [AudioStream] (основной файл и <имя>_v2…_v9)
var _last_variant := {}     # событие → номер последнего сыгранного варианта
var _rng := RandomNumberGenerator.new()
## Счётчики для проверки: сколько сыграно, сколько отброшено лимитом, сколько вытеснено.
var stats := {"played": 0, "dropped": 0, "stolen": 0, "culled": 0}
var _music: AudioStreamPlayer
## Второй проигрыватель музыки: темы сменяются плавно, одна затухает, другая нарастает.
var _music_old: AudioStreamPlayer
const MUSIC_DB := -13.0
## Боевая музыка в каждой драке — выключена (синтезированные темы «резали уши», капитан 27.11).
const COMBAT_MUSIC := false
const FADE_SEC := 1.8
var _ambient: AudioStreamPlayer
var _cache := {}
var _next := 0


## Пещерное эхо: отдельная шина с реверберацией — шаги, удары, магия и разрушения звучат как под сводами.
const CAVE_BUS := "Cave"


## Каналы громкости (Prefs): Music, Ambience, SFX, Voices — все идут в Master; эхо Cave — в SFX.
func _make_bus(bus_name: String, send: String) -> int:
	var i := AudioServer.get_bus_index(bus_name)
	if i >= 0:
		return i
	i = AudioServer.bus_count
	AudioServer.add_bus(i)
	AudioServer.set_bus_name(i, bus_name)
	AudioServer.set_bus_send(i, send)
	return i


## Иерархия: Master (компрессор + лимитер) → Music, Ambience, SFX (→ Cave, эхо), Dialogue (голоса, колдун, окно говорящего),
## Creatures (крики существ; → CaveCreatures, эхо). На Music, SFX, Ambience, Creatures висит «ducking» — усилитель,
## который на время реплики приглушает эти шины (Dialogue он не трогает).
const CAVE_CREATURES_BUS := "CaveCreatures"
const DUCK_BUSES := ["Music", "SFX", "Ambience", "Creatures"]
var _duck_fx := {}          # шина → AudioEffectAmplify
var _duck_players: Array = []
var _duck_on := false
var _duck_idle := 0.0
var _duck_tw: Tween


func _make_reverb_bus(bus_name: String, send: String) -> void:
	if AudioServer.get_bus_index(bus_name) >= 0:
		return
	var idx := _make_bus(bus_name, send)
	var rv := AudioEffectReverb.new()
	rv.room_size = 0.78
	rv.damping = 0.55
	rv.spread = 0.85
	rv.predelay_msec = 55.0
	rv.predelay_feedback = 0.25
	rv.hipass = 0.1
	rv.dry = 0.85
	rv.wet = 0.3
	AudioServer.add_bus_effect(idx, rv)


func _make_master_chain() -> void:
	# лёгкий компрессор, чтобы взрывы не перекрывали тихое, и лимитер, чтобы сумма не клиппила
	if AudioServer.get_bus_effect_count(0) > 0:
		return
	var comp := AudioEffectCompressor.new()
	comp.threshold = -16.0
	comp.ratio = 2.5
	comp.attack_us = 15000.0
	comp.release_ms = 300.0
	AudioServer.add_bus_effect(0, comp)
	var lim: AudioEffect = ClassDB.instantiate("AudioEffectHardLimiter") if ClassDB.class_exists("AudioEffectHardLimiter") else AudioEffectLimiter.new()
	AudioServer.add_bus_effect(0, lim)


func _make_cave_bus() -> void:
	for b in ["Music", "Ambience", "SFX", "Dialogue", "Creatures"]:
		_make_bus(b, "Master")
	_make_master_chain()
	_make_reverb_bus(CAVE_BUS, "SFX")
	_make_reverb_bus(CAVE_CREATURES_BUS, "Creatures")
	for b in DUCK_BUSES:
		if _duck_fx.has(b):
			continue
		var amp := AudioEffectAmplify.new()
		amp.volume_db = 0.0
		AudioServer.add_bus_effect(AudioServer.get_bus_index(b), amp)
		_duck_fx[b] = amp


## Реверберация по зоне: комната → её биом (data/audio.json → reverb). Нет биома — стандартная пещера.
func set_zone(biome: String) -> void:
	_zone_biome = biome
	outdoor = biome == "outdoor"
	_floor = AudioRules.floor_of(Content.audio_cfg, biome)
	if _depth >= 0.0:
		_apply_ambience()
	var cfg: Dictionary = Content.audio_cfg.get("reverb", {})
	var preset: Dictionary = cfg.get(biome, cfg.get("default", {}))
	for bus in [CAVE_BUS, CAVE_CREATURES_BUS]:
		var i := AudioServer.get_bus_index(bus)
		if i < 0 or AudioServer.get_bus_effect_count(i) == 0:
			continue
		var rv := AudioServer.get_bus_effect(i, 0) as AudioEffectReverb
		if rv == null:
			continue
		rv.room_size = float(preset.get("room", rv.room_size))
		rv.damping = float(preset.get("damping", rv.damping))
		rv.wet = float(preset.get("wet", rv.wet))
		rv.predelay_msec = float(preset.get("predelay", rv.predelay_msec))


## Приглушить музыку и эффекты, пока играет этот проигрыватель (реплика). Снимается само, когда он замолчал.
func duck_for(player: AudioStreamPlayer) -> void:
	if not RulesUtil.to_bool(Prefs.get_value("duck"), true) or player == null:
		return
	if not _duck_players.has(player):
		_duck_players.append(player)
	_duck_idle = 0.0
	_set_duck(true)


func _duck_tick(delta: float) -> void:
	if _duck_players.is_empty() and not _duck_on:
		return
	_duck_players = _duck_players.filter(func(p): return is_instance_valid(p) and (p as AudioStreamPlayer).playing)
	if _duck_players.is_empty():
		_duck_idle += delta
		if _duck_idle >= float(Content.audio_cfg.get("duck", {}).get("hold", 0.4)):
			_set_duck(false)
	else:
		_duck_idle = 0.0


func _set_duck(on: bool) -> void:
	if on == _duck_on:
		return
	_duck_on = on
	var cfg: Dictionary = Content.audio_cfg.get("duck", {})
	if _duck_tw != null and _duck_tw.is_valid():
		_duck_tw.kill()
	_duck_tw = create_tween().set_parallel(true)
	var t := float(cfg.get("attack", 0.2)) if on else float(cfg.get("release", 0.7))
	for bus in _duck_fx.keys():
		var target := float(cfg.get(bus, -6.0)) if on else 0.0
		_duck_tw.tween_property(_duck_fx[bus], "volume_db", target, t)


func _ready() -> void:
	_make_cave_bus()
	_rng.randomize()
	for i in int(Content.audio_cfg.get("pool", POOL)):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
		_slots.append({"busy": false, "event": "", "priority": 0, "start": 0.0})
	for i in int(Content.audio_cfg.get("pool3d", 12)):
		var p3 := AudioStreamPlayer3D.new()
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p3)
		_players3d.append(p3)
		_slots3d.append({"busy": false, "event": "", "priority": 0, "start": 0.0})
	_music = AudioStreamPlayer.new()
	_music.volume_db = MUSIC_DB
	_music.bus = "Music"
	add_child(_music)
	_music_old = AudioStreamPlayer.new()
	_music_old.volume_db = -60.0
	_music_old.bus = "Music"
	add_child(_music_old)
	# тихий фон подвала поверх музыки
	_ambient = AudioStreamPlayer.new()
	_ambient.volume_db = -16.0
	_ambient.bus = "Ambience"
	add_child(_ambient)
	_amb_layer = AudioStreamPlayer.new()   # второй слой фона биома (data/audio.json → ambience)
	_amb_layer.volume_db = -60.0
	_amb_layer.bus = "Ambience"
	add_child(_amb_layer)
	var amb := _find(MUSIC_DIR, "ambient")
	if amb != null:
		var wav := amb as AudioStreamWAV
		if wav != null:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = int(wav.get_length() * wav.mix_rate)
		_ambient.stream = amb
		_ambient.play()


func _find(dir: String, name: String) -> AudioStream:
	var key := dir + name
	if _cache.has(key):
		return _cache[key]
	var s: AudioStream = null
	for ext in EXTS:
		var p := "%s%s.%s" % [dir, name, ext]
		if ResourceLoader.exists(p):
			s = load(p)
			break
	_cache[key] = s
	return s


## Все варианты события: основной файл <имя>.wav и <имя>_v2…_v9. Звуки без вариантов работают как раньше.
func _variants(event: String) -> Array:
	if _variants_cache.has(event):
		return _variants_cache[event]
	var list: Array = []
	var base := _find(SFX_DIR, event)
	if base != null:
		list.append(base)
	for i in range(2, MAX_VARIANTS + 1):
		var v := _find(SFX_DIR, "%s_v%d" % [event, i])
		if v != null:
			list.append(v)
	_variants_cache[event] = list
	return list


## Сыграть звук. volume_db и pitch — как просит вызывающий; сверху добавляется случайный разброс из data/audio.json.
## Частые звуки берут случайный вариант (не повторяя прошлый), на каждое проигрывание — чуть другая высота и громкость.
## Лимиты: не больше max копий события сразу, пауза gap между запусками; важные звуки (priority 2) вытесняют мелочь.
## Выгрузить из памяти темы, которые сейчас не нужны (остаётся текущая, calm, ambient и фоны пещеры amb_*).
## Играющие потоки держат свои ссылки и не обрываются; при возвращении тема загрузится снова.
func _unload_music_except(keep: Array) -> void:
	for key in _cache.keys():
		var k := str(key)
		if not k.begins_with(MUSIC_DIR):
			continue
		var n := k.trim_prefix(MUSIC_DIR)
		if keep.has(n) or n.begins_with("amb_"):
			continue
		_cache.erase(key)


func play(event: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var vs := _variants(event)
	if vs.is_empty():
		return
	var prof := AudioRules.profile(Content.audio_cfg, event)
	var now := Time.get_ticks_msec() * 0.001
	for i in _slots.size():
		_slots[i]["busy"] = (_players[i] as AudioStreamPlayer).playing
	var idx := AudioRules.choose_voice(_slots, now, event, prof)
	if idx < 0:
		stats["dropped"] += 1
		return
	if _slots[idx]["busy"]:
		stats["stolen"] += 1
	var vi := AudioRules.pick_variant(vs.size(), int(_last_variant.get(event, -1)), _rng.randf())
	_last_variant[event] = vi
	var j := AudioRules.jitter(prof, _rng.randf(), _rng.randf())
	var p: AudioStreamPlayer = _players[idx]
	# щелчки интерфейса и кубик — сухо; всё, что звучит в пещере, — с эхом
	p.bus = _bus_for(event)
	p.stream = vs[vi]
	p.volume_db = volume_db + float(j["vol"])
	p.pitch_scale = pitch * float(j["pitch"])
	p.play()
	_slots[idx] = {"busy": true, "event": event, "priority": int(prof["priority"]), "start": now}
	stats["played"] += 1


# ---------------------------------------------------------------- пространство: 3D-звуки

var _players3d: Array = []
var _slots3d: Array = []
var _floor := "stone"        # пол комнаты (шаги), из data/audio.json → floors
var outdoor := false         # открытое место: почти без эха, боевая тема без «глубины» пещеры


func _bus_for(event: String) -> String:
	if event.begins_with("cry_"):
		return CAVE_CREATURES_BUS   # крики существ — на своей шине «Существа»
	if event.begins_with("amb_") or event.begins_with("idle_"):
		return "Ambience"
	if event.begins_with("ui_") or event.begins_with("dice") or event in ["card", "win", "lose", "legend", "refusal"]:
		return "SFX"
	return CAVE_BUS


## Звук из точки мира: слышно по расстоянию (пресеты close/mid/far в data/audio.json), панорама по камере,
## за пределами слышимости не проигрывается вовсе (экономия). occluded — источник за стеной: глуше и тише.
func play_at(event: String, pos: Vector3, volume_db: float = 0.0, pitch: float = 1.0, occluded: bool = false) -> void:
	var vs := _variants(event)
	if vs.is_empty():
		return
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	if cam == null:
		play(event, volume_db, pitch)   # нет камеры (меню) — обычный звук
		return
	var prof := AudioRules.profile(Content.audio_cfg, event)
	var dist: Dictionary = Content.audio_cfg.get("distance", {}).get(str(prof.get("dist", "mid")), {"unit": 8.0, "max": 50.0})
	if cam.global_position.distance_to(pos) > float(dist["max"]):
		stats["culled"] += 1
		return
	var now := Time.get_ticks_msec() * 0.001
	for i in _slots3d.size():
		_slots3d[i]["busy"] = (_players3d[i] as AudioStreamPlayer3D).playing
	var idx := AudioRules.choose_voice(_slots3d, now, event, prof)
	if idx < 0:
		stats["dropped"] += 1
		return
	if _slots3d[idx]["busy"]:
		stats["stolen"] += 1
	var vi := AudioRules.pick_variant(vs.size(), int(_last_variant.get(event, -1)), _rng.randf())
	_last_variant[event] = vi
	var j := AudioRules.jitter(prof, _rng.randf(), _rng.randf())
	var occ: Dictionary = Content.audio_cfg.get("occlusion", {})
	var p: AudioStreamPlayer3D = _players3d[idx]
	p.bus = _bus_for(event)
	p.stream = vs[vi]
	p.global_position = pos
	p.unit_size = float(dist["unit"])
	p.max_distance = float(dist["max"])
	p.attenuation_filter_cutoff_hz = float(occ.get("cutoff_hz", 1100)) if occluded else 20500.0
	p.volume_db = volume_db + float(j["vol"]) + (float(occ.get("vol", -4.0)) if occluded else 0.0)
	p.pitch_scale = pitch * float(j["pitch"])
	p.play()
	_slots3d[idx] = {"busy": true, "event": event, "priority": int(prof["priority"]), "start": now}
	stats["played"] += 1


## Шаг по поверхности: вода, лёд, грязь… из клетки, иначе пол комнаты. Нет файла step_<тип> — общий step, но с другой высотой и громкостью.
func step(pos: Vector3, cell_surface: String = "", occluded: bool = false) -> void:
	var key := AudioRules.step_surface(Content.audio_cfg, cell_surface, _floor)
	var tw := AudioRules.step_tweak(Content.audio_cfg, key)
	var ev := "step_" + key
	if _variants(ev).is_empty():
		ev = "step"
	play_at(ev, pos, -6.0 + float(tw["vol"]), float(tw["pitch"]), occluded)


# ---------------------------------------------------------------- эмбиент по зонам

## Страшные звуки пещеры: редкие, тихие, со случайной высотой и стороной. depth 0..1 — глубина этажа: глубже чаще и страшнее.
## Слои и разовые звуки берутся из data/audio.json → ambience по биому комнаты. depth < 0 — выключено (меню, галерея).
const DREAD_MILD := ["amb_draught", "amb_rumble", "amb_stone"]   # только низкие звуки — без писка
const DREAD_DEEP := ["amb_rocks"]   # глубже — ещё и глухая осыпь где-то в темноте
var _zone_biome := ""
var _depth := -1.0
var _dread_t := 0.0
var _amb_layer: AudioStreamPlayer
var _loop_tw := {}


func _zone_amb() -> Dictionary:
	var cfg: Dictionary = Content.audio_cfg.get("ambience", {})
	return cfg.get(_zone_biome, cfg.get("default", {}))


## Плавно перейти на новую петлю в этом проигрывателе (имя "" — плавно выключить).
func _crossfade_loop(player: AudioStreamPlayer, name: String, db: float, pitch: float) -> void:
	if _loop_tw.has(player) and (_loop_tw[player] as Tween).is_valid():
		(_loop_tw[player] as Tween).kill()
	var s: AudioStream = _find(MUSIC_DIR, name) if name != "" else null
	if s == null:
		if player.playing:
			var out := create_tween()
			_loop_tw[player] = out
			out.tween_property(player, "volume_db", -60.0, 1.2)
			out.tween_callback(player.stop)
		return
	var tw := create_tween()
	_loop_tw[player] = tw
	var ogg := s as AudioStreamOggVorbis
	if ogg != null:
		ogg.loop = true
	var mp3 := s as AudioStreamMP3
	if mp3 != null:
		mp3.loop = true
	var wav := s as AudioStreamWAV
	if wav != null:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * wav.mix_rate)
	if player.stream == s and player.playing:
		tw.set_parallel(true)
		tw.tween_property(player, "volume_db", db, 1.5)
		tw.tween_property(player, "pitch_scale", pitch, 1.5)
		return
	if player.playing:
		tw.tween_property(player, "volume_db", -60.0, 0.8)
	tw.tween_callback(func():
		player.stream = s
		player.pitch_scale = pitch
		player.volume_db = -60.0
		player.play())
	tw.tween_property(player, "volume_db", db, 1.5)


func _apply_ambience() -> void:
	if _amb_layer == null:
		return
	if _depth < 0.0:
		_crossfade_loop(_ambient, "ambient", -16.0, 1.0)
		_crossfade_loop(_amb_layer, "", -60.0, 1.0)
		return
	var z := _zone_amb()
	_crossfade_loop(_ambient, str(z.get("bed", "amb_cave_wind")), float(z.get("bed_db", -14.0)), float(z.get("bed_pitch", 1.0)))
	_crossfade_loop(_amb_layer, str(z.get("layer", "")), float(z.get("layer_db", -26.0)), 1.0)


func set_depth(k: float) -> void:
	_depth = k
	_dread_t = randf_range(6.0, 12.0)
	_idle_t = 0.0
	if _idle_player == null:
		_idle_player = AudioStreamPlayer.new()
		_idle_player.bus = "Ambience"
		add_child(_idle_player)
	_apply_ambience()


## Ученик что-то сделал (ход, шаг, заклинание): тишина «бездействия» начинается заново.
func poke() -> void:
	_idle_t = 0.0


## Долгая тишина пугает: если ученик бездействует, изредка из темноты доносится протяжный звук пещеры.
const IDLE_AFTER := 14.0
const IDLE_SOUNDS := ["idle_cavern", "idle_dungeon"]
var _idle_t := 0.0
var _idle_cd := 0.0
var _idle_player: AudioStreamPlayer


func _idle_tick(delta: float) -> void:
	if _idle_player == null:
		return
	_idle_t += delta
	_idle_cd -= delta
	if _idle_t < IDLE_AFTER or _idle_cd > 0.0 or _idle_player.playing:
		return
	_idle_cd = randf_range(35.0, 60.0)
	var s := _find(SFX_DIR, str(IDLE_SOUNDS[randi() % IDLE_SOUNDS.size()]))
	if s == null:
		return
	_idle_player.stream = s
	_idle_player.volume_db = -40.0
	_idle_player.play(randf_range(0.0, maxf(0.0, s.get_length() - 25.0)))
	var tw := create_tween()
	tw.tween_property(_idle_player, "volume_db", -13.0 + 3.0 * maxf(_depth, 0.0), 4.0)
	tw.tween_interval(14.0)
	tw.tween_property(_idle_player, "volume_db", -45.0, 5.0)
	tw.tween_callback(_idle_player.stop)


## Разовый звук зоны из случайной точки вокруг камеры (слева, справа, вдали).
func _one_shot_tick(delta: float) -> void:
	_dread_t -= delta
	if _dread_t > 0.0:
		return
	var z := _zone_amb()
	_dread_t = randf_range(9.0, 18.0) / ((1.0 + 0.6 * _depth) * maxf(0.2, float(z.get("rate", 1.0))))
	var pool: Array = z.get("one_shots", DREAD_MILD).duplicate()
	if _depth >= 0.35 and not z.has("one_shots"):
		pool.append_array(DREAD_DEEP)
	if pool.is_empty():
		return
	var name := str(pool[randi() % pool.size()])
	var db := -22.0 + 3.0 * _depth + randf_range(-3.0, 1.0)
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	if cam == null:
		play(name, db, randf_range(0.8, 1.1))
		return
	var a := randf() * TAU
	var spot := cam.global_position + cam.global_transform.basis * Vector3(cos(a), 0.0, sin(a)) * randf_range(6.0, 16.0)
	play_at(name, spot, db, randf_range(0.8, 1.1))


func _process(delta: float) -> void:
	_duck_tick(delta)
	if _combat and not AudioRules.combat_active(_last_combat, Time.get_ticks_msec() * 0.001, float(Content.audio_cfg.get("combat", {}).get("hold", 14.0))):
		combat_end()
	if _depth >= 0.0:
		_idle_tick(delta)
		_one_shot_tick(delta)


# ---------------------------------------------------------------- музыка: тема комнаты и бой

var _base_theme := "calm"
var _combat := false
var _boss := false
var _last_combat := 0.0


## Тема комнаты (audio/music/<имя>.ogg) или босса: сбрасывает боевое состояние.
func music(name: String) -> void:
	_combat = false
	_boss = (name == "boss")
	if not _boss:
		_base_theme = name
	_play_theme(name)


## Что-то боевое произошло (враг заметил, удар, заклинание по врагу): включить боевую тему.
## Боевая тема — battle_<тема комнаты>, если файл есть, иначе общая battle. Через hold секунд без боя — плавный возврат.
func combat_ping() -> void:
	if not COMBAT_MUSIC or _boss or (_depth < 0.0 and not outdoor):
		return
	_last_combat = Time.get_ticks_msec() * 0.001
	if _combat:
		return
	_combat = true
	_play_theme(AudioRules.battle_theme(_base_theme, func(n: String) -> bool: return _find(MUSIC_DIR, n) != null))


## Бой закончен (победа, поражение, враги разбежались): вернуть тему комнаты.
func combat_end() -> void:
	if not _combat:
		return
	_combat = false
	_play_theme(_base_theme)


func _play_theme(name: String) -> void:
	var s := _find(MUSIC_DIR, name)
	if s == null or _music.stream == s:
		return
	var wav := s as AudioStreamWAV
	if wav != null:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * wav.mix_rate)
	var ogg := s as AudioStreamOggVorbis
	if ogg != null:
		ogg.loop = true
	var mp3 := s as AudioStreamMP3
	if mp3 != null:
		mp3.loop = true          # готовые треки (поля, босс) — тоже по кругу
	_unload_music_except([name, _base_theme, "calm", "ambient"])
	# перекрёстное затухание: старая тема уходит, новая нарастает
	var fade := float(Content.audio_cfg.get("combat", {}).get("fade", FADE_SEC)) if _combat else FADE_SEC
	var old := _music
	_music = _music_old
	_music_old = old
	_music.stream = s
	_music.volume_db = -40.0
	_music.play()
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_music, "volume_db", MUSIC_DB, fade)
	if old.playing:
		tw.tween_property(old, "volume_db", -60.0, fade)
		tw.chain().tween_callback(old.stop)

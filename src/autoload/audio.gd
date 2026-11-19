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
var stats := {"played": 0, "dropped": 0, "stolen": 0}
var _music: AudioStreamPlayer
## Второй проигрыватель музыки: темы сменяются плавно, одна затухает, другая нарастает.
var _music_old: AudioStreamPlayer
const MUSIC_DB := -13.0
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


func _make_cave_bus() -> void:
	for b in ["Music", "Ambience", "SFX", "Voices"]:
		_make_bus(b, "Master")
	if AudioServer.get_bus_index(CAVE_BUS) >= 0:
		return
	var idx := _make_bus(CAVE_BUS, "SFX")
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


func _ready() -> void:
	_make_cave_bus()
	_rng.randomize()
	for i in int(Content.audio_cfg.get("pool", POOL)):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
		_slots.append({"busy": false, "event": "", "priority": 0, "start": 0.0})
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
	p.bus = "SFX" if event.begins_with("ui_") or event.begins_with("dice") or event in ["card", "win", "lose", "legend", "refusal"] else CAVE_BUS
	p.stream = vs[vi]
	p.volume_db = volume_db + float(j["vol"])
	p.pitch_scale = pitch * float(j["pitch"])
	p.play()
	_slots[idx] = {"busy": true, "event": event, "priority": int(prof["priority"]), "start": now}
	stats["played"] += 1


## Тема уровня (audio/music/<имя>.wav): у каждого биома своя, у босса своя. Нет файла — остаётся «calm».
## Страшные звуки пещеры: редкие, тихие, со случайной высотой. depth 0..1 — глубина этажа: глубже чаще и страшнее
## (стон, шёпот, рык — только ниже середины). depth < 0 — выключено (меню, галерея).
const DREAD_MILD := ["amb_draught", "amb_rumble", "amb_stone"]   # только низкие звуки — без писка
const DREAD_DEEP := ["amb_rocks"]   # глубже — ещё и глухая осыпь где-то в темноте
var _depth := -1.0
var _dread_t := 0.0
var _dread_player: AudioStreamPlayer


func set_depth(k: float) -> void:
	_depth = k
	_dread_t = randf_range(6.0, 12.0)
	_idle_t = 0.0
	if _dread_player == null:
		_dread_player = AudioStreamPlayer.new()
		_dread_player.bus = "Ambience"
		add_child(_dread_player)
		_idle_player = AudioStreamPlayer.new()
		_idle_player.bus = "Ambience"
		add_child(_idle_player)
	# фон пещеры: записанные звуки (CC0, OpenGameArt): выше — низкий ветер и капли, глубже — тёмная пещера
	var bed := "" if k < 0.0 else ("amb_cave_dark" if k >= 0.5 else "amb_cave_wind")
	var s: AudioStream = _find(MUSIC_DIR, bed) if bed != "" else _find(MUSIC_DIR, "ambient")
	if s != null and _ambient.stream != s:
		var ogg := s as AudioStreamOggVorbis
		if ogg != null:
			ogg.loop = true
		_ambient.stream = s
		_ambient.volume_db = -14.0 if bed != "" else -16.0
		_ambient.play()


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


func _process(delta: float) -> void:
	if _depth >= 0.0:
		_idle_tick(delta)
	if _depth < 0.0 or _dread_player == null:
		return
	_dread_t -= delta
	if _dread_t > 0.0:
		return
	_dread_t = randf_range(9.0, 18.0) / (1.0 + 0.6 * _depth)
	var pool: Array = DREAD_MILD.duplicate()
	if _depth >= 0.35:
		pool.append_array(DREAD_DEEP)
	var s := _find(SFX_DIR, str(pool[randi() % pool.size()]))
	if s == null:
		return
	_dread_player.stream = s
	_dread_player.volume_db = -22.0 + 3.0 * _depth + randf_range(-3.0, 1.0)
	_dread_player.pitch_scale = randf_range(0.8, 1.1)
	_dread_player.play()


func music(name: String) -> void:
	var s := _find(MUSIC_DIR, name)
	if s == null:
		s = _find(MUSIC_DIR, "calm")
	if s == null or _music.stream == s:
		return
	var wav := s as AudioStreamWAV
	if wav != null:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * wav.mix_rate)
	# перекрёстное затухание: старая тема уходит, новая нарастает
	var old := _music
	_music = _music_old
	_music_old = old
	_music.stream = s
	_music.volume_db = -40.0
	_music.play()
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_music, "volume_db", MUSIC_DB, FADE_SEC)
	if old.playing:
		tw.tween_property(old, "volume_db", -60.0, FADE_SEC)
		tw.chain().tween_callback(old.stop)

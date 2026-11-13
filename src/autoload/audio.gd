extends Node
## Звуковой менеджер: ищет файл по имени события в audio/sfx и audio/music.
## Нет файла — игра просто молчит. Пример: Audio.play("dice_roll"), Audio.music("battle").

const SFX_DIR := "res://audio/sfx/"
const MUSIC_DIR := "res://audio/music/"
const EXTS := ["ogg", "wav", "mp3"]
const POOL := 8

var _players: Array = []
var _music: AudioStreamPlayer
## Второй проигрыватель музыки: темы сменяются плавно, одна затухает, другая нарастает.
var _music_old: AudioStreamPlayer
const MUSIC_DB := -13.0
const FADE_SEC := 1.8
var _ambient: AudioStreamPlayer
var _cache := {}
var _next := 0


func _ready() -> void:
	for i in POOL:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	_music.volume_db = MUSIC_DB
	add_child(_music)
	_music_old = AudioStreamPlayer.new()
	_music_old.volume_db = -60.0
	add_child(_music_old)
	# тихий фон подвала поверх музыки
	_ambient = AudioStreamPlayer.new()
	_ambient.volume_db = -16.0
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


func play(event: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var s := _find(SFX_DIR, event)
	if s == null:
		return
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % POOL
	p.stream = s
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()


## Тема уровня (audio/music/<имя>.wav): у каждого биома своя, у босса своя. Нет файла — остаётся «calm».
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

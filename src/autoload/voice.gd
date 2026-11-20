extends Node
## Озвучка. Во время игры голос НЕ синтезируется в облаке — лимит Gemini не тратится. Источники, по порядку:
##  1) записанные реплики (audio/voice/*.wav, их заранее делает tools/gen_voices.py) — играют мгновенно;
##  2) кэш user://tts/ — фраза, которую уже озвучивали раньше;
##  3) голос Windows (OneCore/SAPI) — только если включено в config/ai_config.cfg: [voice] windows_fallback=true
##     (по умолчанию выключено: на чужом ПК русских голосов может не быть, а Павел звучит не как герои);
##  4) иначе реплика остаётся текстом.
## Голос существа задаётся полем voice в data/enemies.json и data/summons.json:
##   {"engine": "gemini", "gemini": "Fenrir", "tag": "…", "gemini_model": "…", "record": ["alert_0", …],
##    "cries": {"alert": "laugh", "hurt": "squeal", "death": "squeal"}, "mute": true, "cry": "bones"}
## Записывает tools/gen_voices.py (только Gemini, заранее). Реплика без записи — текст облачком и неречевой звук
## по виду реплики (cries); голос Windows — только если включён в настройках.
## Мёртвые и бессловесные (mute) не говорят никогда — это проверяет Speech.can_speak.
## Заклинание выкрикивает сам Ученик (data/narration.json → student). Нет сети или Gemini молчит — звучит
## Формула заклинания (её текст новый каждый раз) не синтезируется: звучит записанный выкрик Ученика («Давай!»),
## а название остаётся текстом. Ни сети, ни зависаний.

const CACHE_DIR := "user://tts/"
## Голос Ученика по умолчанию (если в данных нет): тот же, что в narration.json.
const STUDENT_DEFAULT := {"speaker": "pavel", "pitch": 0, "rate": 6, "gemini": "Puck", "tag": "young guy about 19, lively, a bit cocky, casual"}

var _line: AudioStreamPlayer
var _wizard: AudioStreamPlayer
var _cache := {}       # ключ -> AudioStream
var _pending := {}     # ключ -> true, пока идёт запрос
var _sapi_keys := {}   # ключи, озвученные запасным женским голосом SAPI
var _sapi_state := -1  # -1 не проверяли, 0 недоступен, 1 работает
var _winrt_missing := {}  # голос -> true, если его нет в системе
var no_disk_cache := false  # служебно: стресс-тесты не засоряют кэш игрока


func _ready() -> void:
	_add_bus("Voice", [_reverb(0.35, 0.12)])
	var low := AudioEffectPitchShift.new()
	low.pitch_scale = 0.8
	_add_bus("VoiceLow", [low, _reverb(0.35, 0.12)])
	_line = AudioStreamPlayer.new()
	_line.bus = "Voice"
	_line.volume_db = -1.0
	add_child(_line)
	_wizard = AudioStreamPlayer.new()
	_wizard.bus = "Voice"   # выкрик Ученика — обычным голосом, без «волшебного» эха
	_wizard.volume_db = 1.0
	add_child(_wizard)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CACHE_DIR))


func _reverb(room: float, wet: float) -> AudioEffectReverb:
	var r := AudioEffectReverb.new()
	r.room_size = room
	r.damping = 0.5
	r.wet = wet
	r.dry = 0.9
	return r


## Выход из игры (не падение): «чёрный ящик» ставит отметку нормального выхода.
func _exit_tree() -> void:
	Trace.close()


func _add_bus(bus_name: String, effects: Array) -> void:
	if AudioServer.get_bus_index(bus_name) >= 0:
		return   # шина уже есть (повторный запуск менеджера)
	AudioServer.add_bus()
	var idx := AudioServer.bus_count - 1
	AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, "Dialogue" if AudioServer.get_bus_index("Dialogue") >= 0 else "Master")   # громкость голосов — в настройках
	for fx in effects:
		AudioServer.add_bus_effect(idx, fx)


## Голос Windows для фраз без записи (по умолчанию выключен).
func windows_fallback() -> bool:
	return RulesUtil.to_bool(Config.value("voice", "windows_fallback", false), false)


func is_on() -> bool:
	return RulesUtil.to_bool(Config.value("voice", "enabled", true), true)


# ---------------------------------------------------------------- реплики героев

## Записанный файл для реплики, если он есть: audio/voice/<id>_<вид>_<номер>.wav (реакции — <id>_react_<номер>).
static func baked_path(e: EntityState, text: String, kind: String, reactions: Dictionary = {}) -> String:
	var list: Array = reactions.get(e.def_id, []) if kind == "reaction" else e.lines.get(kind, [])
	var idx := list.find(text)
	if idx < 0:
		return ""
	return "res://audio/voice/%s_%s_%d.wav" % [e.def_id, "react" if kind == "reaction" else kind, idx]


## Реплика фишки (из события say). Есть запись — играет она; иначе голос «на лету» в профиле существа.
func say_line(e: EntityState, text: String, kind: String) -> void:
	if not is_on() or text == "" or e == null:
		return
	if kind != "death" and not Speech.can_speak(e):
		return
	var path := baked_path(e, text, kind, Content.narration.get("reactions", {}))
	if path != "" and ResourceLoader.exists(path):
		_play_line(load(path), "Voice", kind == "reaction" or kind == "death")
		return
	if kind == "death" or not windows_fallback():
		_nonverbal(e, kind)   # записи нет — смех, визг, рык или крик (текст уже в облачке)
		return
	var prof := profile(e)
	var key := _key(Speech.spoken(text), prof)
	var st: AudioStream = await get_audio(Speech.spoken(text), prof)
	if st != null:
		var male := str(prof.get("speaker", "pavel")) != "irina"
		_play_line(st, "VoiceLow" if male and _sapi_keys.has(key) else "Voice", kind == "reaction")


## Неречевой звук вместо реплики без записи: audio/sfx/cry_<тип>.wav; нет файла — базовый звук существа.
func _nonverbal(e: EntityState, kind: String) -> void:
	var c := Speech.cry_for(e, kind)
	if c == "":
		return
	if not ResourceLoader.exists("res://audio/sfx/cry_%s.wav" % c) and not ResourceLoader.exists("res://audio/sfx/cry_%s.ogg" % c):
		c = Speech.cry(e)   # своих звуков ещё нет — пока общий стон
	Audio.play("cry_" + c)


## Подготовить озвучку реплики заранее (пока крутится кубик).
func prefetch_line(e: EntityState, text: String, kind: String) -> void:
	if not is_on() or text == "" or not Speech.can_speak(e):
		return
	var path := baked_path(e, text, kind, Content.narration.get("reactions", {}))
	if path != "" and ResourceLoader.exists(path):
		return
	get_audio(Speech.spoken(text), profile(e))


func _play_line(st: AudioStream, bus: String, force: bool) -> void:
	if _line.playing and not force:
		return
	_line.bus = bus
	_line.pitch_scale = 1.0  # скорость не трогаем никогда
	_line.stream = st
	_line.play()
	Audio.duck_for(_line)   # музыка и эффекты тише на время реплики


## Профиль голоса существа из данных; по умолчанию — мужской голос без изменений.
static func profile(e: EntityState) -> Dictionary:
	var p: Dictionary = e.voice.duplicate()
	if not p.has("speaker"):
		p["speaker"] = "pavel"
	return p


# ---------------------------------------------------------------- заклинание голосом Ученика

## Профиль голоса Ученика из данных.
static func student_profile() -> Dictionary:
	var p: Dictionary = Dictionary(Content.narration.get("student", {}).get("voice", STUDENT_DEFAULT)).duplicate()
	if not p.has("speaker"):
		p["speaker"] = "pavel"
	return p


## Раньше здесь заранее заказывался голос формулы в облаке; теперь синтеза во время игры нет — ничего не делает.
func prefetch_spell(_text: String) -> void:
	pass


## Записанный короткий выкрик Ученика (запасной вариант без сети) или null.
func baked_shout() -> AudioStream:
	var list: Array = Content.narration.get("student", {}).get("lines", {}).get("shout", [])
	var have: Array = []
	for i in list.size():
		var p := "res://audio/voice/player_shout_%d.wav" % i
		if ResourceLoader.exists(p):
			have.append(p)
	return load(have[randi() % have.size()]) if not have.is_empty() else null


## Произнести формулу (вызывается только при успехе или крите). Не ждёт дольше wait_sec.
func speak_spell(text: String, wait_sec: float = 3.0) -> void:
	if not is_on() or text.strip_edges() == "":
		return
	var key := _key(text, student_profile())
	var t0 := Time.get_ticks_msec()
	while not _cache.has(key) and _pending.has(key) and Time.get_ticks_msec() - t0 < wait_sec * 1000.0:
		await get_tree().process_frame
	var st: AudioStream = _cache.get(key)
	if st == null:
		st = baked_shout()
	if st != null:
		_wizard.pitch_scale = 1.0
		_wizard.stream = st
		_wizard.play()
		Audio.duck_for(_wizard)


## Сказать формулу и дождаться конца (не дольше max_sec): магия летит после слов.
func speak_spell_wait(text: String, max_sec: float = 3.5) -> void:
	if not is_on() or text.strip_edges() == "":
		return
	await speak_spell(text)
	var t0 := Time.get_ticks_msec()
	while _wizard.playing and Time.get_ticks_msec() - t0 < max_sec * 1000.0:
		await get_tree().process_frame


# ---------------------------------------------------------------- получение звука

static func _key(text: String, prof: Dictionary) -> String:
	return ("%s|%s|%d|%d|%s|%s|%s" % [text, prof.get("speaker", ""), int(prof.get("pitch", 0)), int(prof.get("rate", 0)),
		str(prof.get("mad", false)), prof.get("gemini", ""), prof.get("tag", "")]).md5_text()


## Звук фразы: кэш в памяти и на диске; голос Windows — только если он включён в настройках и windows_ok.
## Облачного синтеза во время игры нет.
func get_audio(text: String, prof: Dictionary = STUDENT_DEFAULT, windows_ok: bool = true) -> AudioStream:
	text = RulesUtil.clip(text.replace("\n", " "), 200)
	var key := _key(text, prof)
	if _cache.has(key):
		return _cache[key]
	var path := ProjectSettings.globalize_path(CACHE_DIR) + key + ".wav"
	if FileAccess.file_exists(path):
		var st := wav_from_bytes(FileAccess.get_file_as_bytes(path))
		if st != null:
			_cache[key] = st
			return st
	if _pending.has(key):
		while _pending.has(key):
			await get_tree().process_frame
		return _cache.get(key)
	if not (windows_ok and windows_fallback()):
		return null   # нет записи и кэша — реплика остаётся текстом
	_pending[key] = true
	Trace.line("tts start %s «%s»" % [str(prof.get("speaker", "")), RulesUtil.clip(text, 40)])
	var out: AudioStream = null
	if windows_ok and windows_fallback():
		out = await _winrt_tts(text, prof)
		if out == null:
			out = await _sapi_tts(text)
		if out != null:
			_sapi_keys[key] = true
	if out != null:
		_cache[key] = out
		if not _sapi_keys.has(key) and not no_disk_cache:
			(out as AudioStreamWAV).save_to_wav(path)
	_pending.erase(key)
	Trace.line("tts done %s" % ("ok" if out != null else "пусто"))
	return out


## SSML для голосов Windows: тон и темп без ускорения; у безумных — перепады шёпот ↔ крик по фразам.
static func ssml(text: String, prof: Dictionary) -> String:
	var t := text.replace("&", " и ").replace("<", " ").replace(">", " ")
	var pitch := int(prof.get("pitch", 0))
	var rate := int(prof.get("rate", 0))
	var body := ""
	if RulesUtil.to_bool(prof.get("mad", false), false):
		var parts := PackedStringArray()
		var cur := ""
		for ch in t:
			cur += ch
			if ch in [",", ".", "!", "?", "…", "—"]:
				parts.append(cur)
				cur = ""
		if cur.strip_edges() != "":
			parts.append(cur)
		for i in parts.size():
			if i % 2 == 0:
				body += '<prosody pitch="%d%%" rate="%d%%" volume="x-soft">%s</prosody><break time="120ms"/>' % [pitch - 6, rate + 22, parts[i]]
			else:
				body += '<prosody pitch="%d%%" rate="%d%%" volume="x-loud">%s</prosody><break time="80ms"/>' % [pitch + 10, rate - 8, parts[i]]
	else:
		body = '<prosody pitch="%d%%" rate="%d%%">%s</prosody>' % [pitch, rate, t]
	return '<speak version="1.0" xmlns="http://www.w3.org/2001/10/synthesis" xml:lang="ru-RU">%s</speak>' % body


## Голоса Windows OneCore (Pavel, Irina) через WinRT — с SSML-разметкой тона.
func _winrt_tts(text: String, prof: Dictionary) -> AudioStream:
	var who := "Irina" if str(prof.get("speaker", "pavel")) == "irina" else "Pavel"
	if OS.get_name() != "Windows" or _winrt_missing.has(who):
		return null
	var dir := ProjectSettings.globalize_path(CACHE_DIR)
	var script := dir + "winrt_say.ps1"
	if not FileAccess.file_exists(script):
		var f := FileAccess.open(script, FileAccess.WRITE)
		f.store_string("﻿" + WINRT_SCRIPT)
		f.close()
	var stamp := "%d_%d" % [Time.get_ticks_msec(), randi() % 100000]
	var jobs := dir + "jobs_%s.json" % stamp
	var out_path := dir + "w_%s.wav" % stamp
	var fj := FileAccess.open(jobs, FileAccess.WRITE)
	fj.store_string(JSON.stringify([{"out": out_path, "voice": who, "ssml": ssml(text, prof)}]))
	fj.close()
	var res := {"code": -1}
	var th := Thread.new()
	th.start(func():
		var o: Array = []
		res["code"] = OS.execute("powershell", ["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", script, jobs], o, true))
	while th.is_alive():
		await get_tree().process_frame
	th.wait_to_finish()
	DirAccess.remove_absolute(jobs)
	if int(res["code"]) == 3:
		_winrt_missing[who] = true
		return null
	if not FileAccess.file_exists(out_path):
		return null
	var st := wav_from_bytes(FileAccess.get_file_as_bytes(out_path))
	DirAccess.remove_absolute(out_path)
	return st


## Старый голос Windows (SAPI, обычно только женская Irina): текст — через файл, не через командную строку.
func _sapi_tts(text: String) -> AudioStream:
	if OS.get_name() != "Windows" or _sapi_state == 0:
		return null
	var dir := ProjectSettings.globalize_path(CACHE_DIR)
	var script := dir + "say.ps1"
	if not FileAccess.file_exists(script):
		var f := FileAccess.open(script, FileAccess.WRITE)
		f.store_string("﻿" + SAPI_SCRIPT)
		f.close()
	var in_path := dir + "in_%d.txt" % Time.get_ticks_msec()
	var out_path := dir + "out_%d.wav" % Time.get_ticks_msec()
	var fi := FileAccess.open(in_path, FileAccess.WRITE)
	fi.store_string(text)
	fi.close()
	var res := {"code": -1}
	var th := Thread.new()
	th.start(func():
		var o: Array = []
		res["code"] = OS.execute("powershell", ["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", script, in_path, out_path], o, true))
	while th.is_alive():
		await get_tree().process_frame
	th.wait_to_finish()
	DirAccess.remove_absolute(in_path)
	if int(res["code"]) == 3:
		_sapi_state = 0
		return null
	if not FileAccess.file_exists(out_path):
		return null
	var st := wav_from_bytes(FileAccess.get_file_as_bytes(out_path))
	DirAccess.remove_absolute(out_path)
	if st != null:
		_sapi_state = 1
	return st


const SAPI_SCRIPT := """param([string]$In, [string]$Out)
Add-Type -AssemblyName System.Speech
$s = New-Object System.Speech.Synthesis.SpeechSynthesizer
$v = $s.GetInstalledVoices() | Where-Object { $_.VoiceInfo.Culture.Name -like 'ru*' } | Select-Object -First 1
if ($v -eq $null) { exit 3 }
$s.SelectVoice($v.VoiceInfo.Name)
$s.Rate = -2
$s.SetOutputToWaveFile($Out)
$s.Speak((Get-Content -Raw -Encoding UTF8 $In))
$s.Dispose()
"""

## Тот же сценарий, что tools/winrt_say.ps1 (его использует tools/gen_voices.py).
const WINRT_SCRIPT := """param([string]$Jobs)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$null = [Windows.Media.SpeechSynthesis.SpeechSynthesizer, Windows.Media.SpeechSynthesis, ContentType = WindowsRuntime]
$null = [Windows.Storage.Streams.DataReader, Windows.Storage.Streams, ContentType = WindowsRuntime]
$asTaskGeneric = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
function Await($op, [Type]$t) {
    $task = $asTaskGeneric.MakeGenericMethod($t).Invoke($null, @($op))
    $task.Wait(-1) | Out-Null
    $task.Result
}
$all = [Windows.Media.SpeechSynthesis.SpeechSynthesizer]::AllVoices
$synth = New-Object Windows.Media.SpeechSynthesis.SpeechSynthesizer
$list = Get-Content -Raw -Encoding UTF8 $Jobs | ConvertFrom-Json
foreach ($j in $list) {
    $v = $all | Where-Object { $_.DisplayName -like ('*' + $j.voice + '*') -and $_.Language -like 'ru*' } | Select-Object -First 1
    if ($v -eq $null) { exit 3 }
    $synth.Voice = $v
    $st = Await ($synth.SynthesizeSsmlToStreamAsync([string]$j.ssml)) ([Windows.Media.SpeechSynthesis.SpeechSynthesisStream])
    $size = [uint32]$st.Size
    $rd = New-Object Windows.Storage.Streams.DataReader($st.GetInputStreamAt(0))
    $null = Await ($rd.LoadAsync($size)) ([UInt32])
    $bytes = New-Object byte[] $size
    $rd.ReadBytes($bytes)
    [IO.File]::WriteAllBytes([string]$j.out, $bytes)
    $rd.Dispose()
    $st.Dispose()
}
$synth.Dispose()
"""


## Разбор простого WAV (PCM 16 бит, моно или стерео) в AudioStreamWAV.
static func wav_from_bytes(b: PackedByteArray) -> AudioStreamWAV:
	if b.size() < 44 or b.slice(0, 4).get_string_from_ascii() != "RIFF":
		return null
	var pos := 12
	var channels := 1
	var rate := 22050
	var bits := 16
	var data := PackedByteArray()
	while pos + 8 <= b.size():
		var id := b.slice(pos, pos + 4).get_string_from_ascii()
		var sz := int(b.decode_u32(pos + 4))
		if id == "fmt ":
			channels = b.decode_u16(pos + 10)
			rate = int(b.decode_u32(pos + 12))
			bits = b.decode_u16(pos + 22)
		elif id == "data":
			data = b.slice(pos + 8, mini(b.size(), pos + 8 + sz))
			break
		pos += 8 + sz + (sz & 1)
	if data.is_empty() or bits != 16:
		return null
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = rate
	st.stereo = channels == 2
	st.data = data
	return st

extends Node
## Озвучка. Три источника голоса:
##  1) записанные реплики героев (audio/voice/*.wav, их делает tools/gen_voices.py) — играют мгновенно;
##  2) «на лету»: Gemini TTS (если есть ключ и квота), иначе голос Windows через PowerShell (если стоит русский);
##  3) нет ни того ни другого — игра молчит, реплика остаётся текстом.
## Заклинание ученика произносит «мудрый колдун»: тот же голос, пропущенный через шину с понижением тона и эхом.

const CACHE_DIR := "user://tts/"
const GEMINI_TTS_MODEL := "gemini-2.5-flash-preview-tts"
const WIZARD_VOICE := "Charon"
const WIZARD_STYLE := "Произнеси это как древний мудрый волшебник: низким, неторопливым, глубоким голосом, торжественно, по-русски: "

var _line: AudioStreamPlayer
var _wizard: AudioStreamPlayer
var _cache := {}     # ключ -> AudioStream
var _pending := {}   # ключ -> true, пока идёт запрос
var _sapi_state := -1  # -1 не проверяли, 0 недоступен, 1 работает
var _gem_off_until := 0


func _ready() -> void:
	_add_bus("Voice", [_reverb(0.35, 0.12)])
	var pitch := AudioEffectPitchShift.new()
	pitch.pitch_scale = 0.84
	_add_bus("Wizard", [pitch, _reverb(0.75, 0.3)])
	_line = AudioStreamPlayer.new()
	_line.bus = "Voice"
	_line.volume_db = -1.0
	add_child(_line)
	_wizard = AudioStreamPlayer.new()
	_wizard.bus = "Wizard"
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


func _add_bus(bus_name: String, effects: Array) -> void:
	AudioServer.add_bus()
	var idx := AudioServer.bus_count - 1
	AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, "Master")
	for fx in effects:
		AudioServer.add_bus_effect(idx, fx)


func is_on() -> bool:
	return RulesUtil.to_bool(Config.value("voice", "enabled", true), true)


# ---------------------------------------------------------------- реплики героев

## Реплика фишки (из события say). Есть запись — играет она; иначе голос «на лету».
func say_line(e: EntityState, text: String, kind: String) -> void:
	if not is_on() or text == "":
		return
	var list: Array = e.lines.get(kind, [])
	var idx := list.find(text)
	if idx >= 0:
		var path := "res://audio/voice/%s_%s_%d.wav" % [e.def_id, kind, idx]
		if ResourceLoader.exists(path):
			_play(_line, load(path), kind == "death")
			return
	var st: AudioStream = await get_audio(text)
	if st != null:
		_line.pitch_scale = clampf(float(e.voice.get("pitch", 1.0)), 0.6, 1.8)
		_play(_line, st, kind == "death")


func _play(p: AudioStreamPlayer, st: AudioStream, force: bool) -> void:
	if p.playing and not force:
		return
	p.stream = st
	p.play()


# ---------------------------------------------------------------- заклинание голосом колдуна

## Запросить озвучку заранее (когда игрок нажал Enter), чтобы к броску она была готова.
func prefetch_spell(text: String) -> void:
	if is_on() and text.strip_edges() != "":
		get_audio(_wizard_text(text))


## Произнести заклинание. Не ждёт дольше wait_sec: если запись не успела — молчит.
func speak_spell(text: String, wait_sec: float = 3.0) -> void:
	if not is_on() or text.strip_edges() == "":
		return
	var key := _wizard_text(text)
	var t0 := Time.get_ticks_msec()
	while not _cache.has(key.md5_text()) and _pending.has(key.md5_text()) and Time.get_ticks_msec() - t0 < wait_sec * 1000.0:
		await get_tree().process_frame
	var st: AudioStream = _cache.get(key.md5_text())
	if st != null:
		_wizard.pitch_scale = 1.0
		_wizard.stream = st
		_wizard.play()


func _wizard_text(text: String) -> String:
	return RulesUtil.clip(text.replace("\n", " "), 200)


# ---------------------------------------------------------------- получение звука

func get_audio(text: String) -> AudioStream:
	var key := text.md5_text()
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
	_pending[key] = true
	var out: AudioStream = await _gemini_tts(text)
	if out == null:
		out = await _sapi_tts(text)
	if out != null:
		_cache[key] = out
		(out as AudioStreamWAV).save_to_wav(path)
	_pending.erase(key)
	return out


## Gemini TTS: PCM 24 кГц, голос Charon, «как мудрый колдун».
func _gemini_tts(text: String) -> AudioStream:
	if not Config.cloud_enabled() or AiService.force_offline or Time.get_ticks_msec() < _gem_off_until:
		return null
	var url := "https://generativelanguage.googleapis.com/v1beta/models/%s:generateContent" % GEMINI_TTS_MODEL
	var body := {
		"contents": [{"parts": [{"text": WIZARD_STYLE + text}]}],
		"generationConfig": {
			"responseModalities": ["AUDIO"],
			"speechConfig": {"voiceConfig": {"prebuiltVoiceConfig": {"voiceName": WIZARD_VOICE}}},
		},
	}
	var r: Dictionary = await AiProvider.post_json(self, url, PackedStringArray(["x-goog-api-key: " + Config.gemini_key()]), body, 14.0)
	if not r.get("ok", false):
		_gem_off_until = Time.get_ticks_msec() + 60000
		return null
	var data = AiProvider.parse_json(str(r.get("body", "")))
	if typeof(data) != TYPE_DICTIONARY:
		return null
	var parts: Array = []
	var cands: Array = data.get("candidates", [])
	if not cands.is_empty():
		parts = Dictionary(cands[0].get("content", {})).get("parts", [])
	for p in parts:
		var inline: Dictionary = Dictionary(p).get("inlineData", {})
		if inline.has("data"):
			var pcm := Marshalls.base64_to_raw(str(inline["data"]))
			var st := AudioStreamWAV.new()
			st.format = AudioStreamWAV.FORMAT_16_BITS
			st.mix_rate = 24000
			st.stereo = false
			st.data = pcm
			return st
	return null


## Голос Windows (Microsoft Irina и т. п.): текст — через файл, не через командную строку.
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

extends Node
## Голосовой ввод: запись с микрофона → распознавание речи → текст заклинания.
## Распознают те же облака, что толкуют заклинания: Groq Whisper, Cloudflare Whisper, Gemini (по очереди).
## Без сети и без микрофона кнопка просто сообщает, что распознать нечем: заклинание можно набрать руками.

const GROQ_MODEL := "whisper-large-v3-turbo"
const CF_MODEL := "@cf/openai/whisper-large-v3-turbo"
const PROMPT := "Заклинание на русском: огонь, лёд, молния, ветер, земля, вода, свет, тьма, яд, взрыв, каменная пуля, огненный шар, сосулька, навесом, с потолка, из-под земли, насквозь, крестом, серия ударов, грозовая туча, призови голема, левитация, телепорт, исцели меня, божественная защита, выпей зелье лечения, зелье маны, гоблин, огр, ведьма, чародейка, клякса, скелет, культист, архиепископ."
## Частые ошибки распознавания: начало слова → как правильно («ревитация» вместо «левитация»).
const FIXES := {"ревитац": "левитац", "ревитир": "левитир"}


## Исправить частые ошибки распознавания речи в услышанной фразе.
static func fix_words(text: String) -> String:
	var out := text
	for k in FIXES.keys():
		out = out.replacen(k, FIXES[k])
	return out

var recording := false
var last_error := ""
var _rec: AudioEffectRecord
var _player: AudioStreamPlayer


func _ready() -> void:
	AudioServer.add_bus()
	var idx := AudioServer.bus_count - 1
	AudioServer.set_bus_name(idx, "MicRec")
	_rec = AudioEffectRecord.new()
	_rec.format = AudioStreamWAV.FORMAT_16_BITS
	AudioServer.add_bus_effect(idx, _rec)
	# запись идёт в немую шину: микрофон не звучит в колонках
	AudioServer.add_bus()
	var sink := AudioServer.bus_count - 1
	AudioServer.set_bus_name(sink, "MicSink")
	AudioServer.set_bus_volume_db(sink, -80.0)
	AudioServer.set_bus_send(sink, "Master")
	AudioServer.set_bus_send(idx, "MicSink")
	_player = AudioStreamPlayer.new()
	_player.stream = AudioStreamMicrophone.new()
	_player.bus = "MicRec"
	add_child(_player)


func input_enabled() -> bool:
	return bool(ProjectSettings.get_setting("audio/driver/enable_input", false))


func start() -> bool:
	if recording:
		return false
	last_error = ""
	if not input_enabled():
		last_error = "ввод звука выключен в настройках проекта"
		return false
	_player.play()
	_rec.set_recording_active(true)
	recording = true
	return true


## Останавливает запись и возвращает WAV (моно, 16 кГц) или пустой массив, если записано слишком мало.
func stop() -> PackedByteArray:
	if not recording:
		return PackedByteArray()
	_rec.set_recording_active(false)
	_player.stop()
	recording = false
	var st := _rec.get_recording()
	if st == null or st.data.size() < 6000:
		last_error = "ничего не записалось — проверь микрофон"
		return PackedByteArray()
	return to_wav16k(st)


## Нормализует запись: моно, 16 кГц, 16 бит — этого хватает Whisper и мало весит.
static func to_wav16k(st: AudioStreamWAV) -> PackedByteArray:
	var src := st.data
	var ch := 2 if st.stereo else 1
	var step := float(st.mix_rate) / 16000.0
	var frames := src.size() / (2 * ch)
	var out_n := int(frames / step)
	var pcm := PackedByteArray()
	pcm.resize(out_n * 2)
	var peak := 1
	var samples := PackedInt32Array()
	samples.resize(out_n)
	for i in out_n:
		var f := int(i * step)
		var v := src.decode_s16(f * 2 * ch)
		if ch == 2:
			v = (v + src.decode_s16(f * 4 + 2)) / 2
		samples[i] = v
		peak = maxi(peak, absi(v))
	var gain := minf(8.0, 24000.0 / float(peak))  # тихий микрофон подтягиваем
	for i in out_n:
		pcm.encode_s16(i * 2, clampi(int(samples[i] * gain), -32767, 32767))
	var wav := PackedByteArray()
	wav.append_array("RIFF".to_ascii_buffer())
	wav.resize(44)
	wav.encode_u32(4, 36 + pcm.size())
	wav.encode_u32(16, 16)
	wav.encode_u16(20, 1)
	wav.encode_u16(22, 1)
	wav.encode_u32(24, 16000)
	wav.encode_u32(28, 32000)
	wav.encode_u16(32, 2)
	wav.encode_u16(34, 16)
	for i in 4:
		wav[8 + i] = "WAVE".to_ascii_buffer()[i]
		wav[12 + i] = "fmt ".to_ascii_buffer()[i]
		wav[36 + i] = "data".to_ascii_buffer()[i]
	wav.encode_u32(40, pcm.size())
	wav.append_array(pcm)
	return wav


## Распознать речь: {"ok", "text", "error", "via"}. Пробует Groq, Cloudflare, затем Gemini.
func transcribe(wav: PackedByteArray) -> Dictionary:
	if wav.is_empty():
		return {"ok": false, "text": "", "error": last_error if last_error != "" else "пустая запись", "via": ""}
	var errors := PackedStringArray()
	for sec in ["server", "server2", "server3"]:
		if not Config.server_enabled(sec):
			continue
		var base := str(Config.value(sec, "base_url", ""))
		var keys := str(Config.value(sec, "api_key", "")).split(",", false)
		var r := {}
		if base.contains("groq.com") or base.contains("/groq/"):
			r = await _groq(base, keys, wav)
		elif base.contains("/accounts/"):
			r = await _cloudflare(base, keys, wav)
		else:
			continue
		if r.get("ok", false):
			return r
		errors.append("%s: %s" % [sec, str(r.get("error", "?"))])
	if Config.cloud_enabled() and not AiService.force_offline:
		var g := await _gemini(wav)
		if g.get("ok", false):
			return g
		errors.append("gemini: " + str(g.get("error", "?")))
	return {"ok": false, "text": "", "error": "распознать не удалось (" + "; ".join(errors) + ")" if not errors.is_empty() else "нет ни одного облака с распознаванием", "via": ""}


func _field(body: PackedByteArray, boundary: String, name: String, value: String) -> void:
	body.append_array(("--%s\r\nContent-Disposition: form-data; name=\"%s\"\r\n\r\n%s\r\n" % [boundary, name, value]).to_utf8_buffer())


func _groq(base: String, keys: PackedStringArray, wav: PackedByteArray) -> Dictionary:
	var last := {"ok": false, "error": "нет ключа"}
	for key in keys:
		var boundary := "----slovoplet%d" % Time.get_ticks_usec()
		var body := PackedByteArray()
		_field(body, boundary, "model", GROQ_MODEL)
		_field(body, boundary, "language", "ru")
		_field(body, boundary, "response_format", "json")
		_field(body, boundary, "temperature", "0")
		_field(body, boundary, "prompt", PROMPT)
		body.append_array(("--%s\r\nContent-Disposition: form-data; name=\"file\"; filename=\"speech.wav\"\r\nContent-Type: audio/wav\r\n\r\n" % boundary).to_utf8_buffer())
		body.append_array(wav)
		body.append_array(("\r\n--%s--\r\n" % boundary).to_utf8_buffer())
		var headers := PackedStringArray(["Authorization: Bearer " + key.strip_edges(), "Content-Type: multipart/form-data; boundary=" + boundary])
		var r: Dictionary = await AiProvider.post_raw(self, base.rstrip("/") + "/audio/transcriptions", headers, body, 20.0)
		if r.get("ok", false):
			var d = AiProvider.parse_json(str(r.get("body", "")))
			if typeof(d) == TYPE_DICTIONARY and str(d.get("text", "")).strip_edges() != "":
				return {"ok": true, "text": str(d["text"]).strip_edges(), "error": "", "via": "Groq Whisper"}
			last = {"ok": false, "error": "пустой ответ"}
		else:
			last = {"ok": false, "error": str(r.get("error", "?"))}
			if int(r.get("code", 0)) not in [401, 429]:
				break
	return last


func _cloudflare(base: String, keys: PackedStringArray, wav: PackedByteArray) -> Dictionary:
	if not base.contains("/accounts/") or keys.is_empty():
		return {"ok": false, "error": "нет Account ID"}
	var acct := base.split("/accounts/")[1].split("/")[0]
	var url := "%s/accounts/%s/ai/run/%s" % [base.split("/accounts/")[0], acct, CF_MODEL]
	var body := {"audio": Marshalls.raw_to_base64(wav), "language": "ru"}
	var r: Dictionary = await AiProvider.post_json(self, url, PackedStringArray(["Authorization: Bearer " + keys[0].strip_edges()]), body, 25.0)
	if not r.get("ok", false):
		return {"ok": false, "error": str(r.get("error", "?"))}
	var d = AiProvider.parse_json(str(r.get("body", "")))
	if typeof(d) == TYPE_DICTIONARY:
		var text := str(Dictionary(d.get("result", {})).get("text", "")).strip_edges()
		if text != "":
			return {"ok": true, "text": text, "error": "", "via": "Cloudflare Whisper"}
	return {"ok": false, "error": "пустой ответ"}


func _gemini(wav: PackedByteArray) -> Dictionary:
	var model := str(Config.gemini_models()[0])
	var url := "%s/models/%s:generateContent" % [Config.gemini_endpoint(), model]
	var body := {"contents": [{"parts": [
		{"text": "Дословно запиши речь на русском. Верни только сам текст, без пояснений и кавычек."},
		{"inline_data": {"mime_type": "audio/wav", "data": Marshalls.raw_to_base64(wav)}},
	]}]}
	var r: Dictionary = await AiProvider.post_json(self, url, PackedStringArray(["x-goog-api-key: " + Config.gemini_key()]), body, 20.0)
	if not r.get("ok", false):
		return {"ok": false, "error": str(r.get("error", "?"))}
	var d = AiProvider.parse_json(str(r.get("body", "")))
	if typeof(d) == TYPE_DICTIONARY:
		var cands: Array = d.get("candidates", [])
		if not cands.is_empty():
			for p in Dictionary(cands[0].get("content", {})).get("parts", []):
				var t := str(Dictionary(p).get("text", "")).strip_edges()
				if t != "":
					return {"ok": true, "text": t, "error": "", "via": "Gemini"}
	return {"ok": false, "error": "пустой ответ"}

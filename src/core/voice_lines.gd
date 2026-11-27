class_name VoiceLines
extends RefCounted
## Записанные голоса (tools/gen_voices_adv.py → audio/voice/):
##   реплика «Имя: текст» — v_<md5(имя|текст), 12 знаков>.wav (разговоры, сценки и крики боссов);
##   выкрик врага — <тип>_<вид>.wav (alert, hurt, react, death).
## Нет файла — только текст (и прежний неречевой звук у врагов).


static func line_path(speaker: String, text: String) -> String:
	return "res://audio/voice/v_%s.wav" % (speaker + "|" + text).md5_text().substr(0, 12)


static func bark_path(kind: String, what: String) -> String:
	return "res://audio/voice/%s_%s.wav" % [kind, what]


static func stream(path: String) -> AudioStream:
	return load(path) as AudioStream if ResourceLoader.exists(path) else null


## Проиграть реплику на шине голосов (музыка приглушается); вернуть длину в секундах, 0 — записи нет.
static func say(owner: Node, speaker: String, text: String, player: AudioStreamPlayer = null) -> float:
	var s := stream(line_path(speaker, text))
	if s == null or owner == null or not owner.is_inside_tree():
		return 0.0
	var p := player
	if p == null:
		p = AudioStreamPlayer.new()
		p.bus = "Dialogue" if AudioServer.get_bus_index("Dialogue") >= 0 else "Master"
		owner.add_child(p)
		p.finished.connect(p.queue_free)
	p.stop()
	p.stream = s
	p.play()
	Audio.duck_for(p)
	return s.get_length()

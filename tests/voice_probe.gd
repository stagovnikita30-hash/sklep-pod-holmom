extends Node
## Проверка озвучки и распознавания без микрофона: колдун произносит фразу (Gemini TTS или голос Windows),
## запись прогоняется через распознавание речи, результат сравнивается. Запуск: Godot --headless res://tests/voice_probe.tscn


func _ready() -> void:
	var phrase := "Призови каменного голема и воздвигни стену"
	var t0 := Time.get_ticks_msec()
	var st: AudioStream = await Voice.get_audio(phrase)
	print("[голос] получено: %s за %d мс" % [("%.1f с" % st.get_length()) if st != null else "ничего", Time.get_ticks_msec() - t0])
	if st != null:
		var wav := Stt.to_wav16k(st as AudioStreamWAV)
		print("[запись] %d байт (моно 16 кГц)" % wav.size())
		var t1 := Time.get_ticks_msec()
		var r: Dictionary = await Stt.transcribe(wav)
		print("[распознавание] %s · %d мс · %s «%s» %s" % [str(r.get("ok")), Time.get_ticks_msec() - t1, str(r.get("via", "")), str(r.get("text", "")), str(r.get("error", ""))])
	get_tree().quit()

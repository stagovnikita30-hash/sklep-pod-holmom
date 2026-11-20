extends Node
## Стресс голосового ввода: много циклов «запись с микрофона → стоп» (как F4), пока звучат реплики босса.
## Нужен настоящий звук (не --headless). Запуск: Godot_console --path . res://tests/mic_stress.tscn -- [--cycles=N] [--hold=0.8]


func _ready() -> void:
	var cycles := 30
	var hold := 0.8
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cycles="):
			cycles = a.trim_prefix("--cycles=").to_int()
		elif a.begins_with("--hold="):
			hold = a.trim_prefix("--hold=").to_float()
	print("[стресс микрофона] драйвер: %s, вход: %s" % [AudioServer.get_driver_name() if AudioServer.has_method("get_driver_name") else "?", str(Stt.input_enabled())])
	var lines: Array = []
	for k in ["warn", "taunt", "hurt", "boss"]:
		for i in 4:
			var p := "res://audio/voice/archbishop_hand_%s_%d.wav" % [k, i]
			if ResourceLoader.exists(p):
				lines.append(load(p))
	var t0 := Time.get_ticks_msec()
	for c in cycles:
		if not lines.is_empty():
			Voice._play_line(lines[c % lines.size()], "Voice", true)
		Audio.play("levitate")
		if not Stt.start():
			print("  запись не началась: ", Stt.last_error)
		await get_tree().create_timer(hold * (0.5 + randf())).timeout
		Audio.play("crash")
		var wav := Stt.stop()
		print("[стресс микрофона] цикл %d: %d байт" % [c + 1, wav.size()])
	print("[стресс микрофона] без падения за %d мс" % (Time.get_ticks_msec() - t0))
	get_tree().quit()

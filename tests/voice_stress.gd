extends Node
## Стресс озвучки: много одновременных запросов голоса «на лету» (как в момент захвата рукой,
## когда сразу говорят босс, ученик и колдун). Ищет падение движка.
## Запуск: Godot_console --path . res://tests/voice_stress.tscn -- [--rounds=N] [--burst=N] [--cloud]

var _done := 0


func _ready() -> void:
	var rounds := 4
	var burst := 6
	var cloud := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rounds="):
			rounds = a.trim_prefix("--rounds=").to_int()
		elif a.begins_with("--burst="):
			burst = a.trim_prefix("--burst=").to_int()
		elif a == "--cloud":
			cloud = true
	AiService.force_offline = not cloud
	Voice.no_disk_cache = true
	var prof: Dictionary = Content.enemies.get("archbishop_hand", {}).get("voice", {})
	var t0 := Time.get_ticks_msec()
	for r in rounds:
		_done = 0
		for i in burst:
			# уникальный текст — мимо кэша, каждый запрос идёт в синтез
			var text := "Рука, хватай его! Ха-ха! %d %d %d" % [r, i, randi() % 100000]
			_one(text, prof if i % 2 == 0 else Voice.student_profile())
		while _done < burst:
			await get_tree().process_frame
		print("[стресс голоса] раунд %d из %d: %d запросов готово" % [r + 1, rounds, burst])
	print("[стресс голоса] без падения за %d мс" % (Time.get_ticks_msec() - t0))
	get_tree().quit()


func _one(text: String, prof: Dictionary) -> void:
	var st: AudioStream = await Voice.get_audio(text, prof)
	if st == null:
		print("  пусто: ", text)
	_done += 1

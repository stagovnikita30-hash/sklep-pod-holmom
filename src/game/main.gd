extends Node
## Цикл хода: ввод → ИИ (одним запросом) → карточка → бросок d20 → эффекты → ход врагов.
## Связывает слои: правила считают, ИИ толкует, сцена и интерфейс только показывают.

var table: TableView
var hud: Hud
var enc := Encounter.new()
var room_id := "sandbox"
var busy := false
## Служебно: подменённый бросок d20 (0 — честный кубик). Для скриншотов и видео.
var forced_roll := 0


func _ready() -> void:
	for e in Content.errors:
		push_error(e)
	if not Content.room_order.is_empty():
		room_id = str(Content.room_order[0])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--room="):
			room_id = a.trim_prefix("--room=")
		elif a == "--offline":
			AiService.force_offline = true
		elif a.begins_with("--roll="):
			forced_roll = clampi(a.trim_prefix("--roll=").to_int(), 0, 20)
	table = TableView.new()
	add_child(table)
	hud = Hud.new()
	add_child(hud)
	hud.cast_requested.connect(_on_cast)
	table.event_shown.connect(func(ev: Dictionary): hud.add_log(Hud.event_text(ev, enc.board)))
	start_room()
	Audio.music("calm")
	_dev_script()


## Служебный запуск для проверки и скриншотов:
## godot --path . -- --spell="поджечь гоблина" --spell="урони люстру" --shot=C:/tmp/s.png --shot-at=6
## Заклинания плетутся по очереди, скриншот снимается через shot-at секунд после последнего хода, затем выход.
func _dev_script() -> void:
	var spells: Array = []
	var shot := ""
	var shot_at := 1.0
	var restart := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--spell="):
			spells.append(a.trim_prefix("--spell="))
		elif a.begins_with("--shot="):
			shot = a.trim_prefix("--shot=")
		elif a.begins_with("--shot-at="):
			shot_at = a.trim_prefix("--shot-at=").to_float()
		elif a == "--restart":
			restart = true
		elif a == "--fps":
			_fps_log()
		elif a.begins_with("--shots="):
			await _shots(a.trim_prefix("--shots="))
			get_tree().quit()
			return
	if spells.is_empty() and shot == "":
		return
	await get_tree().create_timer(1.5).timeout
	for s in spells:
		while busy:
			await get_tree().process_frame
		if enc.result != "":
			break
		hud.input.text = s
		hud._on_text_changed(s)
		_on_cast(s)
		await get_tree().process_frame
		if spells.size() > 1 or shot == "":
			while busy:
				await get_tree().process_frame
	if restart:
		while busy:
			await get_tree().process_frame
		start_room()
	await get_tree().create_timer(shot_at).timeout
	if shot != "":
		var img := get_viewport().get_texture().get_image()
		img.save_png(shot)
		print("shot: ", shot)
	get_tree().quit()


## Серия скриншотов из файла сцен (tools/screenshots.txt). Строка:
##   имя | когда | комната бросок | заклинание; заклинание
## «когда»: число — секунд после начала последнего заклинания; «end+N» — через N секунд после конца хода.
func _shots(path: String) -> void:
	var out_dir := "res://build/screenshots/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	for raw in Content.read_text(path).split("
"):
		var line := raw.strip_edges()
		if line == "" or line.begins_with("#"):
			continue
		var parts := line.split("|")
		if parts.size() < 2:
			continue
		var name := parts[0].strip_edges()
		var when := parts[1].strip_edges()
		var room := "sandbox"
		forced_roll = 0
		if parts.size() > 2:
			for opt in parts[2].strip_edges().split(" ", false):
				if opt.begins_with("room="):
					room = opt.trim_prefix("room=")
				elif opt.begins_with("roll="):
					forced_roll = clampi(opt.trim_prefix("roll=").to_int(), 0, 20)
		var spells: Array = []
		if parts.size() > 3:
			for sp in parts[3].split(";", false):
				if sp.strip_edges() != "":
					spells.append(sp.strip_edges())
		room_id = room
		start_room()
		await get_tree().create_timer(1.5).timeout
		for i in spells.size():
			while busy:
				await get_tree().process_frame
			if enc.result != "":
				break
			hud.input.text = spells[i]
			hud._on_text_changed(spells[i])
			_on_cast(spells[i])
			await get_tree().process_frame
		if when.begins_with("end+"):
			while busy:
				await get_tree().process_frame
			await get_tree().create_timer(when.trim_prefix("end+").to_float()).timeout
		else:
			await get_tree().create_timer(when.to_float()).timeout
		var file := out_dir + name + ".png"
		get_viewport().get_texture().get_image().save_png(file)
		print("кадр: ", ProjectSettings.globalize_path(file))
		while busy:
			await get_tree().process_frame


## Каждую секунду пишет FPS; в конце — минимум и среднее (приёмка M2: 60 кадров в 1080p).
func _fps_log() -> void:
	var samples: Array = []
	await get_tree().create_timer(2.0).timeout
	while true:
		await get_tree().create_timer(1.0).timeout
		samples.append(Engine.get_frames_per_second())
		var sum := 0.0
		for v in samples:
			sum += v
		print("fps %d  (мин %d, сред %.1f, окно %s)" % [int(samples[-1]), int(samples.min()), sum / samples.size(), str(get_viewport().get_visible_rect().size)])


func start_room() -> void:
	var room := Content.room(room_id)
	if room.is_empty():
		push_error("Комната не найдена: " + room_id)
	enc = Encounter.new()
	enc.setup(room, Content.enemies, Content.props)
	if table.board_view == null:
		table.build(enc.board)
	else:
		table.rebuild_minis(enc.board)
	table.dice_view.idle()
	hud.set_burn_ref(enc.burn)
	hud.hide_end()
	hud.log_text.clear()
	hud.add_log("[color=#ffd27a]— %s —[/color]" % UiKit.esc(str(room.get("name", room_id))))
	hud.master_say(str(room.get("intro", "Мастер расставляет фишки.")))
	hud.set_ai_idle()
	_refresh()
	busy = false
	hud.set_input_enabled(true)


func _refresh() -> void:
	hud.update_player(enc.board)
	hud.update_burn(enc.burn)
	table.show_intents(enc.intents())


func _on_cast(text: String) -> void:
	if busy or enc.result != "":
		return
	busy = true
	hud.set_input_enabled(false)
	hud.add_log("[color=#d8ccb4]» %s[/color]" % UiKit.esc(text))
	table.master_glow(true)
	hud.start_weaving()
	var res: Dictionary = await AiService.interpret(text, enc.board, enc.burn)
	hud.stop_weaving()
	table.master_glow(false)
	hud.set_ai_indicator(str(res["source"]), str(res["detail"]), int(res["ms"]), str(res.get("error", "")))
	var intent: Dictionary = res["intent"]
	if not intent.get("understood", false):
		hud.master_say(str(intent.get("refusal", SpellSchema.DEFAULT_REFUSAL)))
		Audio.play("refusal")
		busy = false
		hud.set_input_enabled(true)
		return

	hud.input.text = ""
	hud.echo.text = ""
	var card := enc.prepare(intent)
	hud.card.show_card(card, enc.board)
	await get_tree().create_timer(1.2).timeout

	# Слово не воробей: после броска отменить нельзя.
	var result := enc.cast(intent, card, forced_roll)
	var events: Array = result["events"]
	var roll_ev: Dictionary = events[0]
	var outcome := str(result["outcome"])
	await table.dice_view.roll(roll_ev["rolls"], int(roll_ev["natural"]), outcome)
	hud.card.show_outcome(outcome, int(roll_ev["natural"]), int(roll_ev["dc"]))
	hud.add_log(Hud.event_text(roll_ev, enc.board))
	await get_tree().create_timer(0.5).timeout

	if outcome == "crit" or outcome == "success" or outcome == "fumble":
		var effects: Array = card.get("effects", [])
		var at := enc.board.player().cell
		if outcome != "fumble" and not effects.is_empty():
			var c := enc.board.target_cell(str(effects[0].get("target", "")))
			if enc.board.inside(c):
				at = c
		table.spell_flash(table.pos(at), str(card.get("school", "force")))
	table.clear_intents()
	hud.master_say(_narration(result, intent, outcome), _reaction_line(intent, outcome))
	await table.play_events(events.slice(1), enc.board)
	hud.card.hide_card()
	_refresh()
	if await _check_end():
		return

	await get_tree().create_timer(0.3).timeout
	await table.play_events(enc.enemy_phase(), enc.board)
	_refresh()
	if await _check_end():
		return
	await table.play_events(enc.next_turn(), enc.board)
	_refresh()
	if await _check_end():
		return
	hud.add_log("[color=#777]— ход %d —[/color]" % enc.board.turn)
	busy = false
	hud.set_input_enabled(true)


func _narration(result: Dictionary, intent: Dictionary, outcome: String) -> String:
	var t := str(result.get("narration", ""))
	if t != "":
		return t
	var list: Array = Content.narration.get(outcome, ["…"])
	return str(RulesUtil.pick(list, str(intent.get("title", "")))) \
		.replace("{title}", str(intent.get("title", ""))) \
		.replace("{target}", "цель") \
		.replace("{school}", Balance.school_name(str(intent.get("school", ""))))


func _reaction_line(intent: Dictionary, outcome: String) -> String:
	var r: Dictionary = intent.get("reaction", {})
	var line := str(r.get("line", ""))
	if line == "" or outcome == "fail":
		return ""
	var e := enc.board.get_entity(str(r.get("speaker", "")))
	return "%s: «%s»" % [e.name if e != null else "Голос", line]


func _check_end() -> bool:
	if enc.result == "":
		return false
	var win := enc.result == "win"
	var lines: Array = Content.narration.get("room_win" if win else "room_lose", [])
	var t := str(RulesUtil.pick(lines, str(enc.board.turn)))
	hud.master_say(t)
	Audio.play("win" if win else "lose")
	await get_tree().create_timer(0.9).timeout
	hud.show_end(win, t)
	busy = false
	return true


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_F1:
			if hud.settings.visible:
				hud.settings.close_panel()
			else:
				hud.settings.open_panel()
			get_viewport().set_input_as_handled()
		KEY_F11:
			var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
			get_viewport().set_input_as_handled()
		KEY_ESCAPE:
			if hud.settings.visible:
				hud.settings.close_panel()
				get_viewport().set_input_as_handled()
		KEY_R:
			if enc.result != "" and not busy and not hud.settings.visible:
				start_room()
				get_viewport().set_input_as_handled()

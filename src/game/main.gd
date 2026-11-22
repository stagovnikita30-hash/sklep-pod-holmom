extends Node
## Игра целиком: меню → забег из комнат → финал. Цикл хода:
## ввод → ИИ (одним запросом) → карточка → бросок d20 → эффекты → ход врагов.
## Связывает слои: правила считают, ИИ толкует, сцена и интерфейс только показывают.

enum State { MENU, PLAY, PAUSED, BETWEEN, ENDING }

var table: TableView
var hud: Hud
var screens: Screens
var enc := Encounter.new()
var room_id := "sandbox"
var busy := false
var state := State.MENU
## Служебно: подменённый бросок d20 (0 — честный кубик). Для скриншотов и видео.
var forced_roll := 0

# --- забег
var in_run := false
var cutscene: Cutscene
var _cuts_seen := {}   # катсцены, уже показанные в этом забеге (не повторяются после поражения)
var run_index := 0
var run_hp := Balance.PLAYER_HP
var run_burn := WordBurn.new()
## Забег: пройденные комнаты (мана +5 за каждую), улучшения из сундуков, предметы.
var run_state := RunState.new()
## Три улучшения на выбор в сундуке после комнаты.
var _chest: Array = []
## Сумка на начало комнаты: переиграть комнату — вернуть выпитое и найденное в ней.
var _items_at_room_start := {}
## Подсказки новичку: промахи подряд и одна подсказка при выходе босса.
var hints := Hints.new()
var _boss_hint := ""
var _burn_at_room_start := WordBurn.new()
var stats := {}
var _hover := RulesUtil.INVALID
var _dev := false
var _portrait_id := ""
## Клетки, выбранные кликом до заклинания (до двух), см. Selection.
var picks: Array = []


func _ready() -> void:
	for e in Content.errors:
		push_error(e)
	# свой ИИ грузится в фоне: подпись в углу обновляется, когда он готов
	LocalAi.state_changed.connect(func(_s): if state == State.PLAY and not busy: hud.set_ai_idle())
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--room="):
			room_id = a.trim_prefix("--room=")
			_dev = true
		elif a == "--offline":
			AiService.force_offline = true
		elif a.begins_with("--portraits="):
			_dev = true
			_portrait_id = a.trim_prefix("--portraits=")
		elif a.begins_with("--roll="):
			forced_roll = clampi(a.trim_prefix("--roll=").to_int(), 0, 20)
		elif (a.begins_with("--spell=") or a.begins_with("--shot") or a == "--fps" or a == "--run") and not OS.get_cmdline_user_args().has("--menu"):
			_dev = true
	table = TableView.new()
	add_child(table)
	hud = Hud.new()
	add_child(hud)
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	screens = Screens.new()
	layer.add_child(screens)
	# окно настроек ИИ живёт поверх всего: его открывают и из меню, и из игры
	hud.root.remove_child(hud.settings)
	layer.add_child(hud.settings)
	for panel in [hud.options, hud.saves]:   # настройки и сохранения — тоже поверх меню
		hud.root.remove_child(panel)
		layer.add_child(panel)
	hud.cast_requested.connect(_on_cast)
	hud.item_requested.connect(_use_item)
	hud.mic_requested.connect(_on_mic)
	hud.pass_requested.connect(_on_pass)
	hud.selection_cleared.connect(clear_picks)
	hud.follow_toggled.connect(_on_follow_toggled)
	Prefs.changed.connect(func():
		if table != null:
			table.follow = bool(Prefs.get_value("camera_follow")))
	screens.action.connect(_on_screen_action)
	hud.saves.load_requested.connect(_load_save)
	table.line_said.connect(_on_line_said)
	table.event_started.connect(Trace.event)
	cutscene = Cutscene.new()
	add_child(cutscene)
	cutscene.frame_started.connect(_on_cut_frame)
	table.before_event = _before_event
	# боевая музыка: враг заметил, удар, заклинание по врагу; через 14 с без боя — плавный возврат к теме комнаты
	table.event_shown.connect(func(ev: Dictionary):
		if str(ev.get("type", "")) in ["alert", "attack", "shoot", "melee", "damage", "death", "hurl", "storm"]:
			Audio.combat_ping())
	table.event_shown.connect(func(ev: Dictionary): hud.add_log(Hud.event_text(ev, enc.board)))
	_reset_stats()
	if _dev:
		if OS.get_cmdline_user_args().has("--run"):
			_start_run()
		else:
			_play_room(room_id)
		_dev_script()
		if _portrait_id != "":
			_portrait_demo(_portrait_id)
	else:
		_show_menu()
		if OS.get_cmdline_user_args().has("--menu"):
			_dev_script()   # служебно: снимок главного меню (--menu --shot=...)


## Слово существа: сюжетные реплики (taunt, warn, boss, absorb) идут в круглое окно, фоновые остаются пузырём над фигуркой.
func _on_line_said(speaker: String, text: String, kind: String) -> void:
	Trace.line("say %s/%s: %s" % [speaker, kind, RulesUtil.clip(text, 60)])
	var line := Dialogue.from_say(Content.characters, speaker, text, kind)
	if str(line["priority"]) != "ambient":
		hud.portrait.say(line)


## Служебно: --portraits=<id> прогоняет все эмоции персонажа по очереди (кадр: --shot=... --shot-at=<сек>).
func _portrait_demo(id: String) -> void:
	await get_tree().create_timer(0.8).timeout
	var ch: Dictionary = Content.characters.get("characters", {}).get(id, {})
	for emo in Dialogue.emotions(Content.characters):
		# у персонажа с набором портретов — только его эмоции; иначе все по списку
		if not ch.get("portraits", {}).is_empty() and not ch["portraits"].has(emo):
			continue
		hud.portrait.say({"speaker": id, "emotion": emo, "priority": "normal", "duration": 1.6,
			"text": "Эмоция: %s. Так выглядит %s." % [emo, id]})


# ---------------------------------------------------------------- меню и забег

func _show_menu() -> void:
	state = State.MENU
	in_run = false
	busy = false
	# стол с первой комнатой — живой фон меню
	var order := Content.room_order
	room_id = str(order[0]) if not order.is_empty() else Content.sandbox_room
	_setup_encounter({})
	hud.set_game_visible(false)
	hud.hide_tip()
	table.clear_intents()
	screens.show_menu()
	table.visible = false   # за обложкой меню стол не нужен
	Audio.music("menu")
	Audio.set_zone("")
	Audio.set_depth(-1.0)
	hud.set_dread(-1.0)


func _reset_stats() -> void:
	stats = {"spells": [], "turns": 0, "crit": 0, "fumble": 0, "fail": 0, "refused": 0, "retries": 0, "schools": {}, "words": {}}


func _start_run() -> void:
	in_run = true
	run_index = 0
	_cuts_seen = {}
	run_hp = Balance.PLAYER_HP
	run_burn = WordBurn.new()
	run_state = RunState.new()
	_reset_stats()
	_play_room(str(Content.room_order[0]))


func _play_room(id: String) -> void:
	room_id = id
	_burn_at_room_start = run_burn.duplicate_state()
	run_state.items.erase("key")   # ключ — от двери прошлого уровня, здесь он не нужен
	_items_at_room_start = run_state.items.duplicate()
	start_room()


func _setup_encounter(carry: Dictionary) -> void:
	hud.portrait.clear()
	var room := Content.room(room_id)
	if room.is_empty():
		push_error("Комната не найдена: " + room_id)
	enc = Encounter.new()
	enc.setup(room, Content.enemies, Content.props, -1, carry, Content.summons, Content.narration.get("student", {}))
	table.fog_on = not bool(room.get("no_fog", false))   # галерея моделей — без тьмы
	table.set_board(enc.board, room.get("theme", {}))
	table.board_view.set_exit(enc.exit_cell, false)
	table.board_view.set_entrance(RulesUtil.str_to_cell(str(room.get("player", ""))), enc.exit_cell)
	table.dice_view.idle()


## Начать (или переиграть) текущую комнату.
func start_room() -> void:
	Trace.line("room %s" % room_id)
	hints = Hints.new()
	_boss_hint = ""
	screens.hide_all()
	table.visible = true
	state = State.PLAY
	var carry := {}
	if in_run:
		carry = {"hp": run_hp, "burn": run_burn, "mods": run_state.mods()}
	_setup_encounter(carry)
	var room := enc.room
	hud.set_game_visible(true)
	hud.set_burn_ref(enc.burn)
	hud.hide_end()
	hud.card.visible = false
	hud.log_text.clear()
	var title := str(room.get("name", room_id))
	if in_run:
		hud.set_room_title("Этаж %d из %d — %s" % [run_index + 1, Content.room_order.size(), title])
	else:
		hud.set_room_title(title)
	hud.add_log("[color=#ffd27a]— %s —[/color]" % UiKit.esc(title))
	hud.master_say(str(room.get("intro", "Мастер расставляет фишки.")))
	hud.set_hints(room.get("hints", []))
	hud.set_ai_idle()
	hud.set_follow(true)
	table.follow = bool(Prefs.get_value("camera_follow"))   # настройка «Камера следует за учеником»
	picks = []
	_update_guide()
	_refresh()
	Audio.music(str(room.get("music", "calm")))
	Audio.set_zone(str(room.get("theme", {}).get("biome", "")))   # реверберация по биому
	# жуткие звуки пещеры: чем глубже этаж, тем чаще и страшнее (в галерее — тишина)
	var depth := -1.0
	if not bool(room.get("no_fog", false)):
		var idx := Content.room_order.find(room_id) if not in_run else run_index
		depth = clampf(float(maxi(idx, 0)) / maxf(1.0, float(Content.room_order.size() - 1)), 0.0, 1.0)
	Audio.set_depth(depth)
	hud.set_dread(depth)
	# сюжетная сцена перед комнатой: вступление в начале забега, поворот перед ширмой
	var cut_id := "intro" if in_run and run_index == 0 else str(room.get("cutscene_before", ""))
	if in_run and not _loading and cut_id != "" and not _cuts_seen.has(cut_id) and Cutscene.has_scene(cut_id):
		busy = true
		hud.set_input_enabled(false)
		await _play_cut(cut_id)
		table.recenter(enc.board.player().cell, enc.board)
		hud.set_follow(true)
	# Ученик говорит в начале комнаты: в первых комнатах неуверенно, в последних — твёрже
	if not bool(room.get("no_fog", false)):
		var start_ev: Array = []
		Effects.say(enc.board.player(), "start_late" if depth >= 0.75 else "start", start_ev)
		get_tree().create_timer(2.5).timeout.connect(func():
			if state == State.PLAY and not busy and not start_ev.is_empty():
				table.play_events(start_ev, enc.board, false))
	if in_run and not _loading:
		get_tree().create_timer(1.2).timeout.connect(func():
			if state == State.PLAY and not busy:
				_save_game(true))
	busy = false
	hud.set_input_enabled(true)


func _update_guide() -> void:
	var g: Array = enc.room.get("guide", [])
	var i := enc.board.turn - 1
	hud.set_guide(str(g[i]) if i < g.size() else "")


## Конец хода без заклинания.
func _on_pass() -> void:
	Audio.poke()
	if busy or enc.result != "" or state != State.PLAY or Stt.recording:
		return
	busy = true
	hud.set_input_enabled(false)
	table.show_reachable([])
	table.clear_intents()
	hud.add_log("[color=#d8ccb4]» (ученик ждёт)[/color]")
	await _finish_turn()


## Шаг по карте правой кнопкой мыши.
func _on_move(cell: Vector2i) -> void:
	Audio.poke()
	if busy or state != State.PLAY or enc.result != "" or screens.is_open() or cell == RulesUtil.INVALID:
		return
	var ev := enc.move_player(cell)
	if ev.is_empty():
		hud.master_say("Туда не дойти: осталось шагов %d. Подсвеченные клетки — в пределах хода." % enc.board.moves_left)
		return
	busy = true
	hud.set_input_enabled(false)
	table.show_reachable([])
	await table.play_events(ev, enc.board)
	_refresh()
	if await _check_end():   # дошёл до открытого прохода — дальше
		return
	busy = false
	hud.set_input_enabled(true)


func _refresh() -> void:
	# куда шагнуть — только в бою (шагов мало); при свободной ходьбе пятна покрывали весь пол и выдавали сетку
	table.show_reachable(enc.reachable() if state == State.PLAY and enc.result == "" and not enc.exploring() else [])
	table.follow_cell(enc.board.player().cell, enc.board)
	_show_picks()
	hud.update_player(enc.board)
	hud.update_burn(enc.burn)
	if _boss_hint != "":
		_hint(_boss_hint)
		_boss_hint = ""
	_collect_loot()
	hud.set_items(run_state.items, Content.items)
	table.show_intents(enc.intents())
	table.face_all(enc.board)


## Добыча из павших врагов — в сумку забега.
func _collect_loot() -> void:
	if enc == null or enc.board.loot.is_empty():
		return
	for it in enc.board.loot:
		run_state.items[it] = int(run_state.items.get(it, 0)) + 1
		hud.add_log("[color=#ffd27a]В сумку: %s[/color]" % UiKit.esc(str(Content.items.get(it, {}).get("name", it))))
	enc.board.loot.clear()


## Выпить зелье (кнопка в сумке или «выпей зелье маны»): ход не тратит.
func _use_item(id: String) -> void:
	if busy or state != State.PLAY or enc.result != "":
		return
	if id == "?":
		hud.master_say("Мастер: «Какое зелье? Лечения или маны?»")
		return
	busy = true
	var ev := Items.use(enc.board, id, run_state.items, Content.items)
	await table.play_events(ev, enc.board)
	busy = false
	_refresh()


func _on_screen_action(id: String) -> void:
	match id:
		"start_run":
			_start_run()
		"sandbox":
			in_run = false
			_play_room(Content.sandbox_room)
		"settings":
			hud.options.open_panel()
		"ai_settings":
			hud.settings.open_panel()
		"saves":
			hud.saves.open_panel()
		"continue", "load_last":
			var last := SaveGame.latest()
			if not last.is_empty():
				_load_save(last)
		"quit":
			get_tree().quit()
		"menu":
			_show_menu()
		"resume":
			screens.hide_all()
			state = State.PLAY
			if not busy:
				hud.set_input_enabled(true)
		"retry":
			_retry()
		"next_room":
			_next_room()
		_:
			if id.begins_with("upgrade:"):
				_take_upgrade(int(id.trim_prefix("upgrade:")))


# ---------------------------------------------------------------- сохранения

var _loading := false


## Снимок состояния: забег и комната (кто пал, где ученик, здоровье, мана, открыт ли проход).
func _snapshot(auto: bool) -> Dictionary:
	var b := enc.board
	var pl := b.player()
	var dead: Array = []
	for e in b.entities.values():
		if (e.kind == "enemy" or e.kind == "prop") and not e.is_active() and not e.wall:
			dead.append(e.id)
	return {
		"version": 1, "auto": auto, "room_id": room_id, "room_name": str(enc.room.get("name", room_id)),
		"in_run": in_run, "run_index": run_index, "floor": run_index + 1, "run_hp": run_hp, "run": run_state.to_dict(),
		"burn": {"burning": run_burn.burning if in_run else enc.burn.burning, "seen": run_burn.seen if in_run else enc.burn.seen},
		"stats": stats,
		"state": {"cell": RulesUtil.cell_to_str(pl.cell), "hp": pl.hp, "mana": b.mana, "turn": b.turn, "dead": dead, "exit_open": enc.exit_open},
	}


func _save_game(auto: bool) -> void:
	var shot := get_viewport().get_texture().get_image()
	SaveGame.write(_snapshot(auto), shot)
	if not auto:
		Audio.play("ui_quill", -4.0)
		hud.add_log("[color=#9be59b]Игра сохранена (F5). F9 — загрузить.[/color]")
		hud.master_say("Мастер делает пометку на полях: «Запомню, где ты стоишь». Игра сохранена.")


func _load_save(d: Dictionary) -> void:
	_loading = true
	screens.hide_all()
	hud.saves.visible = false
	in_run = bool(d.get("in_run", false))
	run_index = int(d.get("run_index", 0))
	run_hp = int(d.get("run_hp", Balance.PLAYER_HP))
	run_state = RunState.from_dict(d.get("run", {}), run_index)
	var bd: Dictionary = d.get("burn", {})
	run_burn = WordBurn.new()
	run_burn.burning = Dictionary(bd.get("burning", {})).duplicate(true)
	run_burn.seen = Dictionary(bd.get("seen", {})).duplicate(true)
	run_burn.prune()
	_burn_at_room_start = run_burn.duplicate_state()
	var st0: Dictionary = d.get("stats", {})
	if not st0.is_empty():
		stats = st0.duplicate(true)
	room_id = str(d.get("room_id", room_id))
	start_room()
	# состояние комнаты на момент сохранения
	var st: Dictionary = d.get("state", {})
	var b := enc.board
	for id in st.get("dead", []):
		var e := b.get_entity(str(id))
		if e != null:
			e.alive = false
	var pl := b.player()
	var c := RulesUtil.str_to_cell(str(st.get("cell", "")))
	if b.inside(c) and b.is_free(c):
		pl.cell = c
	pl.hp = clampi(int(st.get("hp", pl.hp)), 1, pl.max_hp)
	b.mana = clampi(int(st.get("mana", b.mana)), 0, b.max_mana)
	b.turn = maxi(1, int(st.get("turn", 1)))
	if bool(st.get("exit_open", false)) and b.inside(enc.exit_cell):
		enc.exit_open = true
		table.board_view.set_exit(enc.exit_cell, true)
	enc.reset_moves()
	table.sync(b)
	table.recenter(pl.cell, b)
	_refresh()
	hud.add_log("[color=#9be59b]Загружено сохранение: %s[/color]" % UiKit.esc(str(d.get("date", "")).replace("T", " ")))
	_loading = false


func _retry() -> void:
	stats["retries"] = int(stats["retries"]) + 1
	if in_run:
		# Мастер жалеет ученика: после поражения здоровья не меньше 14
		run_hp = maxi(run_hp, 14)
		run_burn = _burn_at_room_start.duplicate_state()
		run_state.items = _items_at_room_start.duplicate()
	start_room()


func _next_room() -> void:
	if not in_run:
		start_room()
		return
	run_index += 1
	if run_index >= Content.room_order.size():
		_show_menu()
		return
	_play_room(str(Content.room_order[run_index]))


# ---------------------------------------------------------------- ход

func _on_cast(text: String) -> void:
	Audio.poke()
	Trace.line("cast «%s»" % RulesUtil.clip(text, 60))
	if busy or enc.result != "" or state != State.PLAY:
		return
	var potion := Items.command(text, Content.items, run_state.items)
	if potion != "":
		hud.add_log("[color=#d8ccb4]» %s[/color]" % UiKit.esc(text))
		hud.input.text = ""
		await _use_item(potion)
		return
	busy = true
	hud.set_input_enabled(false)
	hud.hide_tip()
	hud.add_log("[color=#d8ccb4]» %s[/color]" % UiKit.esc(text))
	table.master_glow(true)
	hud.start_weaving()
	var sel := Selection.context(enc.board, picks)
	var res: Dictionary = await AiService.interpret(text, enc.board, enc.burn, sel)
	hud.stop_weaving()
	table.master_glow(false)
	hud.set_ai_indicator(str(res["source"]), str(res["detail"]), int(res["ms"]), str(res.get("error", "")))
	print("[ИИ] %s · %d мс %s" % [res["source"], int(res["ms"]), str(res.get("error", ""))])
	Trace.line("ai %s %d мс" % [res["source"], int(res["ms"])])
	var intent: Dictionary = res["intent"]
	if not intent.get("understood", false):
		var refusal := str(intent.get("refusal", SpellSchema.DEFAULT_REFUSAL))
		hud.master_say(refusal)
		var hk := hints.note(Hints.miss_kind(refusal, "", {}, [], enc.board))
		if hk != "":
			_hint(hk)
		Audio.play("refusal")
		stats["refused"] = int(stats["refused"]) + 1
		busy = false
		if state == State.PLAY:
			hud.set_input_enabled(true)
		return

	hud.input.text = ""
	hud.echo.text = ""
	clear_picks()  # выбор израсходован этим заклинанием
	var card := enc.prepare(intent, hud.mana_boost)
	hud.set_boost(0)  # вложенная мана — на одно заклинание
	hud.card.show_card(card, enc.board)
	# перед магией ученик вслух называет заклинание (только название с карточки), и только если оно сработает
	var spoken := Speech.spell_name(intent, Content.narration.get("incantations", []))
	print("[колдун] «%s»" % spoken)
	Trace.line("spell «%s»" % spoken)
	Voice.prefetch_spell(spoken)
	_prefetch_reaction(intent)
	hud.show_splash(str(card.get("title", "")), str(card.get("school", "force")), int(card.get("creativity", 0)))
	await get_tree().create_timer(1.2).timeout

	# Слово не воробей: после броска отменить нельзя.
	var result := enc.cast(intent, card, forced_roll)
	var events: Array = result["events"]
	var roll_ev: Dictionary = events[0]
	var outcome := str(result["outcome"])
	_count(text, intent, outcome)
	await table.dice_view.roll(roll_ev["rolls"], int(roll_ev["natural"]), outcome)
	hud.card.show_outcome(outcome, int(roll_ev["natural"]), int(roll_ev["dc"]), SpellResolver.outcome_note(outcome, events))
	if outcome == "success" or outcome == "crit":
		table.say_line(enc.board.player_id, spoken)
		await Voice.speak_spell_wait(spoken)
	else:
		Audio.play("fizzle", -2.0)
	if bool(result.get("legend", false)):
		hud.show_splash(str(card.get("title", "")), str(card.get("school", "force")), 3, true)
		table.shake(0.2)
	hud.add_log(Hud.event_text(roll_ev, enc.board))
	await get_tree().create_timer(0.45).timeout

	table.clear_intents()
	# рассказ о результате — в журнал, окно Мастера не занимает (капитан 23.11)
	hud.add_log("[color=#bfb6a8]%s[/color]" % UiKit.esc(_narration(result, intent, outcome)))
	var rest: Array = events.slice(1)
	if outcome == "fumble":
		await table.cast_fx(enc.board.player_id, table.pos(enc.board.player().cell), str(card.get("school", "force")), true)
		await table.play_events(rest, enc.board)
	elif outcome == "fail":
		await table.play_events(rest, enc.board)
	else:
		await _play_spell(card, bool(result.get("legend", false)), rest)
	# реакция цели — только на то, что реально произошло (успех, цель жива, говорит и задета)
	var react := Speech.reaction(enc.board, intent, outcome, events, Content.narration.get("reactions", {}))
	if not react.is_empty():
		await table.play_events([{"type": "say", "target": react["speaker"], "kind": "reaction", "text": react["line"]}], enc.board)
		await get_tree().create_timer(0.8).timeout
	hud.card.hide_card()
	var hk2 := hints.note(Hints.miss_kind("", outcome, card, events, enc.board))
	if hk2 != "":
		_hint(hk2)
	_refresh()
	if await _check_end():
		return

	await _finish_turn()


## Остаток хода: помощники, враги, начало нового хода.
## Успешное заклинание по шагам: колдун плетёт, затем каждый эффект — свой выстрел (своей стихией, в свою цель)
## и сразу его события. Залп из нескольких эффектов летит по очереди, а не одним шариком в первую цель.
func _play_spell(card: Dictionary, legend: bool, rest: Array) -> void:
	var effs: Array = card.get("effects_epic", []) if legend else card.get("effects", [])
	var school := str(card.get("school", "force"))
	var first_at := enc.board.player().cell
	if not effs.is_empty():
		var c0 := enc.board.target_cell(str(effs[0].get("target", "")))
		if enc.board.inside(c0):
			first_at = c0
	var only_melee := not effs.is_empty() and effs.all(func(e): return str(e.get("type", "")) == "melee")
	if not only_melee:   # пинок и кулак — без магического круга
		await table.cast_fx(enc.board.player_id, table.pos(first_at), school, false, int(card.get("points", 1)) + int(card.get("boost", 0)), str(card.get("visual", {}).get("color", "")))
	var shown := {}
	var batch: Array = []
	for ev in rest:
		if str(ev.get("type", "")) == "clone_cast":
			# двойник повторяет заклинание: свой круг, свой выстрел из его рук
			if not batch.is_empty():
				await table.play_events(batch, enc.board, false)
				batch = []
			await table.echo_bolt(str(ev["source"]), table.pos(ev.get("cell", Vector2i.ZERO)), str(ev.get("school", school)), card.get("visual", {}))
			continue
		var i := int(ev.get("eff_i", -1))
		if i >= 0 and i < effs.size() and not shown.has(i) and _shoots(effs[i]):
			if not batch.is_empty():
				await table.play_events(batch, enc.board, false)
				batch = []
			shown[i] = true
			await _shoot_effect(effs[i], school, card.get("visual", {}), str(card.get("path", "direct")))
		batch.append(ev)
	await table.play_events(batch, enc.board)   # в конце — фигурки в конечное состояние


## Выстрел одного эффекта: снаряд стихии в цель; трясина расползается; призыв, перенос, стены и лечение — без снаряда.
## Летит ли от посоха снаряд: призыв, туча, стена, щит, лечение, телепорт — нет, они случаются разом, без очереди.
func _shoots(eff: Dictionary) -> bool:
	var t := str(eff.get("type", ""))
	if t in ["teleport", "conjure", "hurl", "summon", "wall", "heal", "ward", "use", "order", "melee"]:
		return false
	var c := enc.board.target_cell(str(eff.get("target", "")))
	return enc.board.inside(c) and c != enc.board.player().cell


func _shoot_effect(eff: Dictionary, card_school: String, vis: Dictionary = {}, path: String = "direct") -> void:
	var t := str(eff.get("type", ""))
	if t in ["teleport", "conjure", "hurl", "summon", "wall", "heal", "ward", "use", "order", "melee"]:
		return
	var c := enc.board.target_cell(str(eff.get("target", "")))
	if not enc.board.inside(c) or c == enc.board.player().cell:
		return
	var sch := str(eff.get("school", card_school))
	if t == "surface" and str(eff.get("surface", "")) == "bog":
		await SpellFx.quagmire(table, table.pos(c), int(eff.get("radius", 1)))
		return
	await table.bolt(enc.board.player_id, table.pos(c), sch, vis, path if SpellResolver.needs_line(eff) else "direct")
	var col := Color(Balance.SCHOOL_COLORS.get(sch, "#ffffff"))
	if int(eff.get("pierce", 0)) > 0:
		var cells := Effects.pierce_cells(enc.board, enc.board.player().cell, c, int(eff["pierce"]))
		if not cells.is_empty():
			await SpellFx.missile(table, table.pos(c) + Vector3(0, 0.45, 0), table.pos(cells[-1]) + Vector3(0, 0.45, 0), sch, col, vis)
	elif int(eff.get("cross", 0)) > 0:
		for cc in Effects.cross_cells(enc.board, c, int(eff["cross"])):
			if cc != c:
				table.burst(table.pos(cc) + Vector3(0, 0.3, 0), col, 14)
	elif int(eff.get("series", 0)) > 0:
		await get_tree().create_timer(0.08).timeout   # серия: короткая пауза между ударами


func _finish_turn() -> void:
	await get_tree().create_timer(0.3).timeout
	await table.play_events(enc.ally_phase(), enc.board)
	_refresh()
	if await _check_end():
		return
	await table.play_events(enc.enemy_phase(), enc.board)
	_refresh()
	if await _check_end():
		return
	await table.play_events(enc.next_turn(), enc.board)
	_refresh()
	if await _check_end():
		return
	stats["turns"] = int(stats["turns"]) + 1
	hud.add_log("[color=#777]— ход %d —[/color]" % enc.board.turn)
	_update_guide()
	busy = false
	if state == State.PLAY:
		hud.set_input_enabled(true)


## Голосовой ввод: нажал — запись, нажал ещё раз — распознавание и (если включено) сразу колдовство.
func _on_mic() -> void:
	if state != State.PLAY or (busy and not Stt.recording):
		return
	if not Stt.recording:
		Trace.line("mic start")
		if Stt.start():
			hud.set_mic_state("rec")
			hud.master_say("Слушаю. Прокричи заклинание и нажми кнопку ещё раз (или F4).")
		else:
			hud.master_say("Микрофон недоступен: " + Stt.last_error)
		return
	hud.set_mic_state("busy")
	var wav := Stt.stop()
	Trace.line("mic stop %d байт" % wav.size())
	hud.master_say("Слушающий разбирает твой крик…")
	var r: Dictionary = await Stt.transcribe(wav)
	hud.set_mic_state("idle")
	if not r.get("ok", false):
		hud.master_say("Не расслышал: " + str(r.get("error", "")))
		return
	var heard := Stt.fix_words(str(r["text"]))
	hud.input.text = heard
	hud._on_text_changed(heard)
	hud.master_say("Услышано (%s): «%s»" % [r.get("via", ""), heard])
	if RulesUtil.to_bool(Config.value("voice", "autocast", true), true) and not busy and state == State.PLAY:
		await get_tree().create_timer(0.7).timeout
		if not busy and state == State.PLAY and hud.input.text == heard:
			_on_cast(heard)


func _count(text: String, intent: Dictionary, outcome: String) -> void:
	print("[заклинание] «%s» → «%s» · выдумка %d · %s · %s" % [RulesUtil.clip(text, 50), intent.get("title", ""), int(intent.get("creativity", 0)), outcome, enc.board.player().hp])
	if OS.get_cmdline_user_args().has("--show-effects"):
		var bits := PackedStringArray()
		for e in intent.get("effects", []):
			bits.append(JSON.stringify(e))
		print("    эффекты%s: %s" % [" (ЛЕГЕНДА)" if intent.get("epic", false) else "", " | ".join(bits)])
	(stats["spells"] as Array).append({"text": text, "title": str(intent.get("title", "")), "outcome": outcome, "school": str(intent.get("school", ""))})
	if stats.has(outcome):
		stats[outcome] = int(stats[outcome]) + 1
	var school := str(intent.get("school", "force"))
	stats["schools"][school] = int(stats["schools"].get(school, 0)) + 1
	for k in intent.get("keywords", []):
		stats["words"][str(k)] = true


func _narration(result: Dictionary, intent: Dictionary, outcome: String) -> String:
	var t := str(result.get("narration", ""))
	if t != "":
		return t
	var list: Array = Content.narration.get(outcome, ["…"])
	return str(RulesUtil.pick(list, str(intent.get("title", "")))) \
		.replace("{title}", str(intent.get("title", ""))) \
		.replace("{target}", "цель") \
		.replace("{school}", Balance.school_name(str(intent.get("school", ""))))


## Озвучку реакции готовим заранее, пока крутится кубик; прозвучит она, только если заклинание сработает.
func _prefetch_reaction(intent: Dictionary) -> void:
	var r: Dictionary = intent.get("reaction", {})
	var e := enc.board.get_entity(str(r.get("speaker", "")))
	if Speech.can_speak(e) and str(r.get("line", "")) != "":
		Voice.prefetch_line(e, str(r["line"]), "reaction")


func _check_end() -> bool:
	if enc.result == "":
		return false
	var win := enc.result == "win"
	hud.set_guide("")
	hud.set_hints([])
	Audio.combat_end()
	Audio.play("win" if win else "lose")
	await get_tree().create_timer(0.9).timeout
	busy = false
	state = State.BETWEEN
	if not win:
		var lines: Array = Content.narration.get("room_lose", ["Ученик пал."])
		var t := str(RulesUtil.pick(lines, str(enc.board.turn)))
		hud.master_say("")   # фраза Мастера — только в окне поражения, без повтора внизу
		screens.show_lose(UiKit.esc(t) + "\n\n[color=#a99]Попробуй другие слова: окружение и слабости врагов бьют сильнее лобовой атаки.[/color]")
		return true
	if not in_run:
		screens.show_interlude("Комната пройдена", UiKit.esc(str(RulesUtil.pick(Content.narration.get("room_win", ["Победа."]), str(enc.board.turn)))), "Ещё раз")
		return true
	var pl := enc.board.player()
	if run_index + 1 >= Content.room_order.size():
		_show_ending()
		return true
	var healed := mini(Balance.ROOM_HEAL, pl.max_hp - pl.hp)
	run_hp = pl.hp + healed
	run_state.rooms_done = run_index + 1
	var outro := str(enc.room.get("outro", ""))
	hud.master_say(outro)
	var next_name := str(Content.room(str(Content.room_order[run_index + 1])).get("name", ""))
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_chest = RunState.offer(Content.upgrades, run_state, rng)
	var body := "%s\n\n[color=#7be07b]Передышка: +%d здоровья (теперь %d из %d).[/color]  [color=#8fb8ff]Запас маны +%d (теперь %d).[/color]\n[color=#a99]Тлеющие слова остаются с тобой.[/color]  [color=#ffd27a]Дальше: %s[/color]" % [
			UiKit.esc(outro), healed, run_hp, pl.max_hp, Balance.ROOM_MANA_BONUS, Balance.PLAYER_MANA + int(run_state.mods()["max_mana"]), UiKit.esc(next_name)]
	if _chest.is_empty():
		screens.show_interlude("Комната пройдена", body)
		return true
	body += "\n\n[font_size=26][color=#ffb85a]Сундук Ольгерда: возьми одно[/color][/font_size]"
	for c in _chest:
		body += "\n[color=#ffd27a]%s[/color] — %s" % [UiKit.esc(str(c["name"])), UiKit.esc(str(c["desc"]))]
	screens.show_chest("Комната пройдена", body, _chest)
	return true


## Выбор из сундука: улучшение в забег, затем следующая комната.
func _take_upgrade(i: int) -> void:
	if i < 0 or i >= _chest.size():
		_next_room()
		return
	var c: Dictionary = _chest[i]
	run_state.take(c)
	if str(c.get("id", "")) == "max_hp":
		run_hp += Balance.UPGRADE_HP
	hud.add_log("[color=#ffd27a]Из сундука: %s — %s[/color]" % [UiKit.esc(str(c["name"])), UiKit.esc(str(c["desc"]))])
	Audio.play("ui_quill", -4.0)
	_chest = []
	_next_room()


# ---------------------------------------------------------------- финал

func _show_ending() -> void:
	await _play_cut("ending")
	state = State.ENDING
	hud.set_game_visible(false)
	var story := "\n".join(PackedStringArray(Content.narration.get("ending", ["Конец."])))
	var fb := _offline_epilogue()
	screens.show_ending("Договор исполнен", "%s\n\n[color=#a99][i]Мастер дописывает хронику твоего забега…[/i][/color]" % UiKit.esc(story))
	var ep: Dictionary = await AiService.epilogue(_run_summary(), fb)
	if state != State.ENDING:
		return
	var by := "хронику написал ИИ-Мастер" if ep["source"] == "cloud" else "хроника из архива (без сети)"
	screens.set_body("%s\n\n[font_size=34][color=#ffb85a]«%s»[/color][/font_size]\n%s\n\n[color=#888]%s · заклинаний: %d · разных слов: %d · критов: %d · дикой магии: %d[/color]" % [
		UiKit.esc(story), UiKit.esc(str(ep["title"])), UiKit.esc(str(ep["text"])), by,
		(stats["spells"] as Array).size(), (stats["words"] as Dictionary).size(), int(stats["crit"]), int(stats["fumble"])])


func _top_school() -> String:
	var best := "force"
	var n := -1
	for s in stats["schools"].keys():
		if int(stats["schools"][s]) > n:
			n = int(stats["schools"][s])
			best = s
	return best


func _offline_epilogue() -> Dictionary:
	var school := _top_school()
	var title := str(Content.narration.get("player_titles", {}).get(school, "Словоплёт"))
	var tpl := str(RulesUtil.pick(Content.narration.get("epilogue", ["{title}."]), title))
	return {"title": title, "text": tpl.replace("{title}", title).replace("{spells}", str((stats["spells"] as Array).size())) \
		.replace("{crit}", str(stats["crit"])).replace("{fumble}", str(stats["fumble"])) \
		.replace("{words}", str((stats["words"] as Dictionary).size())).replace("{school}", Balance.school_name(school))}


## Сводка забега для ИИ: что и как колдовал ученик.
func _run_summary() -> String:
	var lines := PackedStringArray()
	lines.append("Заклинаний: %d, критических успехов: %d, дикой магии: %d, провалов: %d, поражений: %d." % [
		(stats["spells"] as Array).size(), int(stats["crit"]), int(stats["fumble"]), int(stats["fail"]), int(stats["retries"])])
	lines.append("Любимая стихия: %s." % Balance.school_name(_top_school()))
	lines.append("Заклинания (слова ученика → название → исход):")
	var spells: Array = stats["spells"]
	for i in range(maxi(0, spells.size() - 14), spells.size()):
		var s: Dictionary = spells[i]
		lines.append("- «%s» → %s → %s" % [RulesUtil.clip(str(s["text"]), 60), s["title"], Balance.OUTCOME_NAMES.get(s["outcome"], s["outcome"])])
	return "\n".join(lines)


# ---------------------------------------------------------------- мышь и клавиши

func _process(_delta: float) -> void:
	if state == State.PLAY and not screens.is_open() and not hud.settings.visible:
		_camera_keys(_delta)
	if state != State.PLAY or screens.is_open() or hud.settings.visible:
		if _hover != RulesUtil.INVALID:
			_hover = RulesUtil.INVALID
			table.board_view.set_hover(_hover)
			hud.hide_tip()
		return
	var mouse := get_viewport().get_mouse_position()
	var cell := RulesUtil.INVALID
	if get_viewport().gui_get_hovered_control() == null:
		cell = table.mouse_cell(mouse)
	_hover = cell
	table.board_view.set_hover(cell)
	if cell == RulesUtil.INVALID:
		hud.hide_tip()
		return
	var parts := PackedStringArray()
	for e in enc.board.entities_at(cell):
		var it := ""
		if e.kind == "enemy":
			it = str(EnemyAI.intent(enc.board, e).get("text", ""))
		parts.append(Hud.entity_tip(e, it, RulesUtil.dist(enc.board.player().cell, e.cell)))
	var s := enc.board.surface_at(cell)
	if s != "":
		parts.append(Hud.surface_tip(s, int(enc.board.surfaces[cell]["turns"])))
	for cp in enc.board.corpses:
		if str(cp.get("cell", "")) == RulesUtil.cell_to_str(cell):
			parts.append("[color=#9fbf8f]здесь пал %s — можно поднять: щёлкни и скажи «подними его»[/color]" % UiKit.esc(str(cp.get("name", ""))))
	var head := "[color=#888]клетка %s[/color]" % RulesUtil.cell_to_str(cell)
	hud.show_tip(head + (("\n" + "\n\n".join(parts)) if parts.size() > 0 else ""), mouse)


## Правая кнопка: короткий щелчок — шаг; зажать и вести — повернуть камеру вокруг ученика.
var _rmb_down := false
var _rmb_moved := 0.0


func _unhandled_input(event: InputEvent) -> void:
	var mm := event as InputEventMouseMotion
	if mm != null and (mm.button_mask & MOUSE_BUTTON_MASK_MIDDLE) != 0 and state == State.PLAY:
		table.pan_pixels(mm.relative)
		hud.set_follow(false)
		return
	if mm != null and _rmb_down and (mm.button_mask & MOUSE_BUTTON_MASK_RIGHT) != 0 and state == State.PLAY:
		_rmb_moved += absf(mm.relative.x) + absf(mm.relative.y)
		if _rmb_moved > 8.0:
			if table.first_person:
				table.fp_look(mm.relative)   # от первого лица — оглядеться (и вверх-вниз)
			else:
				table.rotate_by(-mm.relative.x * 0.006)
		return
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_RIGHT and not mb.pressed:
		if _rmb_down and _rmb_moved <= 8.0:
			_on_move(_hover)   # не вели — это шаг
		_rmb_down = false
		return
	if mb == null or not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		if (state == State.PLAY or state == State.MENU) and not table.first_person:
			table.zoom_by(1.0 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0)
		return
	if mb.button_index == MOUSE_BUTTON_RIGHT:
		_rmb_down = true
		_rmb_moved = 0.0
		return
	if mb.button_index == MOUSE_BUTTON_LEFT:
		if state == State.PLAY and not screens.is_open() and _hover != RulesUtil.INVALID:
			if mb.shift_pressed:
				hud.insert_cell(RulesUtil.cell_to_str(_hover))  # старое поведение: вписать имя клетки
			else:
				picks = Selection.toggle(picks, _hover)
				_show_picks()
			Audio.play("ui_click", -10.0)


## Выбор кликом: кольца на столе и плашка над строкой ввода.
func _show_picks() -> void:
	table.set_selection(picks)
	hud.set_selection_text(Selection.label(enc.board, picks))


func clear_picks() -> void:
	picks = []
	_show_picks()


func _on_follow_toggled(on: bool) -> void:
	table.follow = on
	if on:
		table.recenter(enc.board.player().cell, enc.board)


## Стрелки (и WASD, когда строка ввода не в фокусе) двигают камеру.
func _camera_keys(delta: float) -> void:
	if table.first_person:
		return   # от первого лица клавиши — шаги (_fp_keys)
	var typing := hud.input.has_focus()
	var v := Vector2.ZERO
	if Input.is_key_pressed(KEY_UP) or (not typing and Input.is_key_pressed(KEY_W)):
		v.y -= 1
	if Input.is_key_pressed(KEY_DOWN) or (not typing and Input.is_key_pressed(KEY_S)):
		v.y += 1
	var caret_free := not typing or hud.input.text == ""
	if (caret_free and Input.is_key_pressed(KEY_LEFT)) or (not typing and Input.is_key_pressed(KEY_A)):
		v.x -= 1
	if (caret_free and Input.is_key_pressed(KEY_RIGHT)) or (not typing and Input.is_key_pressed(KEY_D)):
		v.x += 1
	if v != Vector2.ZERO:
		table.pan(v, delta)
		hud.set_follow(false)


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_F3 and state == State.PLAY and not screens.is_open():
		table.set_first_person(not table.first_person)
		if table.first_person:
			hud.input.release_focus()
			hud.master_say("Вид от первого лица. WASD или стрелки — шаг, правая кнопка мыши — оглядеться, Q/E — поворот, F3 — назад. Писать заклинание — щёлкни по строке ввода.")
		get_viewport().set_input_as_handled()
		return
	if table.first_person and state == State.PLAY and not screens.is_open() and not hud.settings.visible and _fp_keys(key):
		get_viewport().set_input_as_handled()
		return
	# камера: стрелки вверх/вниз всегда её, влево/вправо — когда в строке нет текста (иначе двигают курсор)
	if state == State.PLAY and not screens.is_open() and not hud.settings.visible:
		var free := not hud.input.has_focus() or hud.input.text == ""
		if key.keycode == KEY_UP or key.keycode == KEY_DOWN or (free and (key.keycode == KEY_LEFT or key.keycode == KEY_RIGHT)):
			get_viewport().set_input_as_handled()
			return
		if key.keycode == KEY_HOME and free or key.keycode == KEY_SPACE and (not hud.input.has_focus() or hud.input.text == ""):
			table.recenter(enc.board.player().cell, enc.board)
			hud.set_follow(true)
			get_viewport().set_input_as_handled()
			return
	match key.keycode:
		KEY_F1:
			if hud.settings.visible:
				hud.settings.close_panel()
			else:
				hud.settings.open_panel()
			get_viewport().set_input_as_handled()
		KEY_F4:
			_on_mic()
			get_viewport().set_input_as_handled()
		KEY_F5:
			if state == State.PLAY and not busy and enc.result == "" and not screens.is_open():
				_save_game(false)
			get_viewport().set_input_as_handled()
		KEY_F9:
			var last := SaveGame.latest()
			if not last.is_empty() and not busy:
				_load_save(last)
			get_viewport().set_input_as_handled()
		KEY_F2:
			if state == State.PLAY and not screens.is_open():
				_pause(false)
				screens.show_howto("game")
			get_viewport().set_input_as_handled()
		KEY_F11:
			var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
			get_viewport().set_input_as_handled()
		KEY_ESCAPE:
			if hud.options.visible:
				hud.options.close_panel()
			elif hud.saves.visible:
				hud.saves.close_panel()
			elif hud.settings.visible:
				hud.settings.close_panel()
			elif screens.is_open():
				screens.back()
			elif state == State.PLAY and not picks.is_empty():
				clear_picks()  # сначала Esc снимает выбор, второй Esc — пауза
			elif state == State.PLAY:
				_pause(true)
			get_viewport().set_input_as_handled()
		KEY_R:
			if screens.current == "lose":
				_retry()
				get_viewport().set_input_as_handled()


## От первого лица: шаг на клетку относительно взгляда; WASD — когда строка ввода не в фокусе, стрелки — когда в ней пусто.
func _fp_keys(key: InputEventKey) -> bool:
	var typing := hud.input.has_focus()
	var free := not typing or hud.input.text == ""
	var fw := 0
	var rt := 0
	match key.keycode:
		KEY_W:
			fw = 1 if not typing else 0
		KEY_S:
			fw = -1 if not typing else 0
		KEY_A:
			rt = -1 if not typing else 0
		KEY_D:
			rt = 1 if not typing else 0
		KEY_UP:
			fw = 1 if free else 0
		KEY_DOWN:
			fw = -1 if free else 0
		KEY_LEFT:
			rt = -1 if free else 0
		KEY_RIGHT:
			rt = 1 if free else 0
		KEY_Q:
			if not typing:
				table.fp_turn(PI / 4.0)
				return true
		KEY_E:
			if not typing:
				table.fp_turn(-PI / 4.0)
				return true
	if fw == 0 and rt == 0:
		return false
	var d := table.fp_step(fw, rt)
	if d != Vector2i.ZERO:
		_on_move(enc.board.player().cell + d)
	return true


func _pause(show_menu: bool) -> void:
	state = State.PAUSED
	hud.set_input_enabled(false)
	hud.hide_tip()
	if show_menu:
		screens.show_pause()


# ---------------------------------------------------------------- служебный запуск

## Служебный запуск для проверки и скриншотов:
## godot --path . -- --offline --roll=17 --spell="поджечь гоблина" --shot=C:/tmp/s.png --shot-at=6
## Заклинания плетутся по очереди, скриншот снимается через shot-at секунд после последнего, затем выход.
## Ещё: --room=<id>, --run (забег без меню), --win (комната пройдена — сундук), --fps, --restart, --shots=<файл сцен>.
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
	if OS.get_cmdline_user_args().has("--local-ai"):
		# служебно: ждём, пока свой ИИ загрузит модель
		var w := 0.0
		while LocalAi.status == "запуск" and w < 200.0:
			await get_tree().create_timer(0.5).timeout
			w += 0.5
		print("[свой ИИ] статус: %s через %.0f с" % [LocalAi.status, w])
	# служебные щелчки и камера: --pick=D2,F4 (выбор целей), --zoom=-2 (шаги колеса), --pan=3,-1 (сдвиг на секунды стрелок)
	var cam_args := false
	for a in OS.get_cmdline_user_args():
		cam_args = cam_args or a.begins_with("--zoom=") or a.begins_with("--pan=")
		if a == "--boss" and not enc.boss_pending.is_empty():
			# служебно: босс комнаты выходит сразу (для кадров сцены выхода и связи)
			busy = true
			await table.play_events(enc.boss_entrance(), enc.board)
			busy = false
			_refresh()
		if a.begins_with("--at="):
			# служебно: ученик сразу на этой клетке (посмотреть дальний край карты)
			enc.board.player().cell = RulesUtil.str_to_cell(a.trim_prefix("--at="))
			table.sync(enc.board)
			_refresh()
		if a.begins_with("--hp="):
			# служебно: запас здоровья ученика (долгие прогоны боя с боссом без поражения)
			var pl := enc.board.player()
			pl.max_hp = maxi(1, a.trim_prefix("--hp=").to_int())
			pl.hp = pl.max_hp
			_refresh()
		if a == "--clear":
			# служебно: все враги пали — открывается проход
			for e in enc.board.active_enemies():
				e.alive = false
			enc.boss_pending = {}
			await table.play_events(enc._check(), enc.board)
			_refresh()
		if a == "--win":
			# служебно: комната пройдена сразу — экран между комнатами (сундук в забеге: -- --run --win)
			enc.result = "win"
			await _check_end()
		if a.begins_with("--boost="):
			hud.set_boost(a.trim_prefix("--boost=").to_int())
		if a.begins_with("--pick="):
			for c in a.trim_prefix("--pick=").split(",", false):
				picks = Selection.toggle(picks, RulesUtil.str_to_cell(c.strip_edges()))
			_show_picks()
		elif a.begins_with("--zoom="):
			table.zoom_by(a.trim_prefix("--zoom=").to_float())
		elif a.begins_with("--fp"):
			# служебно: вид от первого лица; --fp=90 — повернуть взгляд на столько градусов
			table.set_first_person(true)
			if a.begins_with("--fp="):
				table.fp_turn(deg_to_rad(a.trim_prefix("--fp=").to_float()))
		elif a.begins_with("--pan="):
			var pv := a.trim_prefix("--pan=").split(",")
			if pv.size() == 2:
				table.pan(Vector2(pv[0].to_float(), pv[1].to_float()), 1.0)
				hud.set_follow(false)
	if not picks.is_empty() or cam_args:
		await get_tree().create_timer(0.6).timeout
	for s in spells:
		while busy:
			await get_tree().process_frame
		if screens.current == "interlude" and in_run:
			_next_room()
			await get_tree().create_timer(1.0).timeout
		if enc.result != "" or state != State.PLAY:
			break
		hud.input.text = s
		hud._on_text_changed(s)
		_on_cast(s)
		await get_tree().process_frame
		# shot-at отсчитывается от начала последнего заклинания (предыдущие доигрываются целиком перед следующим)
		if shot == "":
			while busy:
				await get_tree().process_frame
	if restart:
		while busy:
			await get_tree().process_frame
		start_room()
	for a in OS.get_cmdline_user_args():
		if a == "--open=saves":
			hud.saves.open_panel()
		elif a == "--open=options":
			hud.options.open_panel()
	if OS.get_cmdline_user_args().has("--save-now"):
		_save_game(false)   # служебно: проверка сохранения
	if OS.get_cmdline_user_args().has("--load-last"):
		var last := SaveGame.latest()
		if not last.is_empty():
			_load_save(last)
	await get_tree().create_timer(shot_at).timeout
	if shot != "":
		# --burst=N: N кадров подряд через 0,06 с (_0.png, _1.png…) — посмотреть снаряд в полёте
		var burst_n := 1
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--burst="):
				burst_n = maxi(1, a.trim_prefix("--burst=").to_int())
		for k in burst_n:
			var path := shot if burst_n == 1 else shot.get_basename() + "_%d.png" % k
			get_viewport().get_texture().get_image().save_png(path)
			print("shot: ", path)
			if burst_n > 1:
				await get_tree().create_timer(0.06).timeout
	if OS.get_cmdline_user_args().has("--audio-stats"):
		print("[звук] ", Audio.stats, " бой: ", Audio._combat)   # служебно: сколько звуков сыграно, отброшено, вырезано по расстоянию
	get_tree().quit()


## Серия скриншотов из файла сцен (tools/screenshots.txt). Строка:
##   имя | когда | комната бросок | заклинание; заклинание
## «когда»: число — секунд после начала последнего заклинания; «end+N» — через N секунд после конца хода.
## Комната может быть экраном: room=@menu, @howto, @codex, @pause, @ending.
func _shots(path: String) -> void:
	var out_dir := "res://build/screenshots/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	for raw in Content.read_text(path).split("\n"):
		var line := raw.strip_edges()
		if line == "" or line.begins_with("#"):
			continue
		var parts := line.split("|")
		if parts.size() < 2:
			continue
		var shot_name := parts[0].strip_edges()
		var when := parts[1].strip_edges()
		var room := Content.sandbox_room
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
		if room.begins_with("@"):
			match room:
				"@menu":
					_show_menu()
				"@howto":
					_show_menu()
					screens.show_howto("menu")
				"@codex":
					_show_menu()
					screens.show_codex("menu")
				"@pause":
					in_run = false
					_play_room(Content.sandbox_room)
					_pause(true)
				"@ending":
					_show_ending()
		else:
			in_run = false
			_play_room(room)
		await get_tree().create_timer(1.5).timeout
		for i in spells.size():
			while busy:
				await get_tree().process_frame
			if enc.result != "" or state != State.PLAY:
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
		var file := out_dir + shot_name + ".png"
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


# ---------------------------------------------------------------- катсцены

## Показать сюжетную сцену один раз за забег. Пока идёт — ввод выключен, музыка тише.
func _play_cut(id: String) -> void:
	if _cuts_seen.has(id) or not Cutscene.has_scene(id) or OS.get_cmdline_user_args().has("--no-cuts"):
		return   # --no-cuts — служебно, без катсцен
	_cuts_seen[id] = true
	var hud_was := hud.visible
	hud.visible = false   # интерфейс не просвечивает в кадрах с уровнем
	await cutscene.play(id)
	hud.visible = hud_was


## Перед событием на столе: выход босса со своей сценой.
func _before_event(ev: Dictionary) -> void:
	if str(ev.get("type", "")) == "boss_intro":
		_boss_hint = "boss"   # подсказка Мастера — после выхода босса, когда ход закончится
	if str(ev.get("type", "")) == "boss_intro" and str(ev.get("cutscene", "")) != "":
		await _play_cut(str(ev["cutscene"]))


## Подсказка Мастера новичку (data/narration.json → hints): в окне Мастера и в журнале, без пафоса.
func _hint(kind: String) -> void:
	var lines: Array = Content.narration.get("hints", {}).get(kind, [])
	if lines.is_empty():
		return
	var t := str(lines[randi() % lines.size()])
	hud.master_say(t)
	hud.add_log("[color=#ffd27a]Мастер: %s[/color]" % UiKit.esc(t))
	Trace.line("hint %s" % kind)


## Кадр сцены «scene»: камера едет по клеткам из данных за время кадра.
func _on_cut_frame(_scene: String, _i: int, f: Dictionary) -> void:
	var cells: Array = f.get("camera", [])
	if cells.is_empty() or enc == null:
		return
	var step := maxf(1.0, float(f.get("min_sec", 4.0)) / cells.size())
	for c in cells:
		if not cutscene.playing:
			return
		table.glide_to_cell(RulesUtil.str_to_cell(str(c)), enc.board)
		await get_tree().create_timer(step).timeout


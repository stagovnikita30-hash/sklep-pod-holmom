class_name StoryDirector
extends Node
## Сюжетный режиссёр уровня: ловит события (герой вошёл в место или комнату, враг пал, этап задания, флаг,
## парирование, фаза босса, сигнал разговора) и выполняет действия триггеров из data/story/triggers.json:
## реплики с голосом и субтитрами, этапы заданий, флаги, подсказки. Правила — StoryRules / QuestRules.
## Создаётся уровнем в Level.add_player (не автозагрузка). Игру не останавливает: реплики идут поверх боя.
## Ручные точки в сцене — узлы StoryTrigger (Area3D), они зовут fire()/event().

const TRIGGERS_PATH := "res://data/story/triggers.json"
const POLL_SEC := 0.2
const ENTER_DELAY := 1.2
const GROUP := "story_director"

var level: Level
var level_id := ""
var triggers: Array = []
var lines := {}
var quests := {}
var subs: StorySubtitles
var rng := RandomNumberGenerator.new()
var log_events := false          # печатать события (отладка: --story-log)
var fired_now: Array = []        # id триггеров, сработавших на этом уровне (тест, сценарии)

var _t := 0.0
var _poll := 0.0
var _quest_snap := {}
var _flag_snap := {}
var _inside := {}               # area-триггер → герой внутри (срабатывание по входу, не каждый кадр)
var _room := ""
var _last := {}                 # id → время последнего срабатывания
var _last_line := {}            # id триггера → последняя реплика из вариантов
var _delayed: Array = []        # [{at, trig}]
var _says: Array = []           # реплики, ждущие конца разговора или сценки
var _entered := false


## Подключить режиссёра к уровню. Субтитры — в слой интерфейса уровня (над HUD).
static func attach(lv: Level) -> StoryDirector:
	var d := StoryDirector.new()
	d.name = "StoryDirector"
	d.level = lv
	d.level_id = lv.id
	lv.add_child(d)
	return d


func _ready() -> void:
	add_to_group(GROUP)
	rng.randomize()
	log_events = "--story-log" in OS.get_cmdline_user_args()
	var data := Content.load_json(TRIGGERS_PATH)
	for t in data.get("triggers", []):
		var lv := str((t as Dictionary).get("level", ""))
		if lv == "" or lv == level_id:
			triggers.append(t)
	lines = Content.dialogue_lines
	quests = Content.load_json("res://data/quests.json")
	_quest_snap = Game.quests.duplicate()
	_flag_snap = Game.flags.duplicate()
	subs = StorySubtitles.new()
	subs.name = "StorySubtitles"
	if level != null and level.hud != null and level.hud.get_parent() != null:
		level.hud.get_parent().add_child(subs)
	else:
		add_child(subs)
	Game.changed.connect(_on_game_changed)
	if level != null and level.player != null:
		level.player.combat_event.connect(func(what: String): event({"on": "combat", "what": what}))


func _exit_tree() -> void:
	if Game.changed.is_connected(_on_game_changed):
		Game.changed.disconnect(_on_game_changed)


## Событие от уровня, врага, узла StoryTrigger или разговора.
func event(ev: Dictionary) -> void:
	if level != null and level.is_queued_for_deletion():
		return                         # уровень уходит (переход): новый уровень поймает событие сам
	if log_events:
		print("story event ", ev)
	var now := _t
	for t in triggers:
		var trig: Dictionary = t
		if ev.has("_only") and str(trig.get("id", "")) != str(ev["_only"]):
			continue
		if not StoryRules.matches(trig, ev):
			continue
		if not StoryRules.can_fire(trig, level_id, now, _fired, _last, rng.randf(), DialogueVars.get_var):
			continue
		_mark(trig)
		var delay := float(trig.get("delay", 0.0))
		if delay > 0.0:
			_delayed.append({"at": now + delay, "trig": trig})
		else:
			run(trig)


## Выполнить действия триггера (без проверок) — узел StoryTrigger с собственными действиями, отладка.
func run(trig: Dictionary) -> void:
	for a in trig.get("do", []):
		var act: Dictionary = a
		var k := str(act.keys()[0]) if not act.is_empty() else ""
		var v = act.get(k)
		match k:
			"say":
				for lid in (v if v is Array else [v]):
					say_line(str(lid))
			"say_one":
				var pick := StoryRules.pick(v, str(_last_line.get(trig.get("id", ""), "")), rng.randf())
				_last_line[str(trig.get("id", ""))] = pick
				say_line(pick)
			"quest":
				var q: Array = v
				if QuestRules.can_set(Game.quest(str(q[0])), int(q[1])):
					Game.set_quest(str(q[0]), int(q[1]))
			"flag":
				if v is Array:
					Game.set_flag(str(v[0]), bool(v[1]))
				else:
					Game.set_flag(str(v))
			"tip":
				if level != null:
					level.tip(str(v))
			"notice":
				subs.notice(str(v))
			"talk":
				if level != null:
					level.talk(str(v))


## Сказать реплику из таблицы. Во время разговора или сценки — после них.
func say_line(id: String) -> void:
	var l := StoryRules.line(lines, id)
	if l.is_empty():
		push_warning("сюжет: нет реплики " + id)
		return
	if _busy():
		_says.append(l)
	else:
		subs.say(l)


func _fired(id: String) -> bool:
	return Game.has_flag("story_" + id)


func _mark(trig: Dictionary) -> void:
	var id := str(trig.get("id", ""))
	fired_now.append(id)
	_last[id] = _t
	if bool(trig.get("once", true)):
		Game.flags["story_" + id] = true      # без сигнала changed: флаг служебный, интерфейс его не показывает
	Trace.line("story " + id)


func _busy() -> bool:
	if level == null:
		return false
	if level.dialogue != null and level.dialogue.talking:
		return true
	return level.hud != null and level.hud.cinema_on()


func _on_game_changed() -> void:
	var evs := QuestRules.events(_quest_snap, Game.quests, quests)
	_quest_snap = Game.quests.duplicate()
	for e in evs:
		subs.notice(QuestRules.notice(e, quests))
		for lid in QuestRules.stage_lines(quests, str(e["quest"]), int(e["to"])):
			say_line(str(lid))
		event({"on": "quest", "quest": e["quest"], "stage": e["to"]})
	var new_flags: Array = []
	for f in Game.flags.keys():
		if bool(Game.flags[f]) and not bool(_flag_snap.get(f, false)) and not str(f).begins_with("story_") and not str(f).begins_with("tip_"):
			new_flags.append(str(f))
	_flag_snap = Game.flags.duplicate()
	for f in new_flags:
		event({"on": "flag", "flag": f})


func _process(dt: float) -> void:
	_t += dt
	if not _entered and _t >= ENTER_DELAY:
		_entered = true
		event({"on": "enter_level"})
	for i in range(_delayed.size() - 1, -1, -1):
		if _t >= float(_delayed[i]["at"]):
			var trig: Dictionary = _delayed[i]["trig"]
			_delayed.remove_at(i)
			run(trig)
	if not _says.is_empty() and not _busy():
		for l in _says:
			subs.say(l)
		_says.clear()
	_poll -= dt
	if _poll > 0.0 or level == null or level.player == null:
		return
	_poll = POLL_SEC
	var p := level.player.global_position
	if level.has_method("room_at"):
		var r := str(level.call("room_at", p))
		if r != _room:
			_room = r
			if r != "":
				event({"on": "room", "room": r})
	var pos := Vector2(p.x, p.z)
	for t in triggers:
		var trig: Dictionary = t
		if str(trig.get("on", "")) != "area":
			continue
		var id := str(trig.get("id", ""))
		var inside := StoryRules.matches(trig, {"on": "area", "pos": pos})
		if inside and not bool(_inside.get(id, false)):
			_inside[id] = true
			event({"on": "area", "pos": pos, "_only": id})
		elif not inside:
			_inside[id] = false


## Состояние для сценариев и отладки.
func debug_state() -> Dictionary:
	return {"fired": fired_now.duplicate(), "shown": subs.shown_lines.duplicate(), "text": subs.current_text(),
		"notice": subs.notice_text(), "room": _room}

class_name DialogueBox
extends Control
## Окно разговора внизу экрана: имя говорящего, текст печатается, варианты выбора.
## E или ЛКМ — дальше (во время печати — сразу весь текст); W/S и E или клавиши 1–4 — выбрать вариант.
## Нажатия — свой переход «не нажато → нажато» (как у героя): нажатие, открывшее окно, не листает его,
## а нажатие, закрывшее окно, не открывает разговор снова (герой выходит из разговора на следующем кадре).

signal closed

const CHARS_PER_SEC := 48.0

var player: Player
var talking := false
## Без печати по буквам (сценарии: каждое нажатие E — следующая реплика, без гонки со временем печати).
var instant := false
var speaker := ""
var line := ""
var options: Array = []
var choice := 0
var _run := DtlRunner.new()
var _chars := {}
var _panel: PanelContainer
var _name: Label
var _text: Label
var _opts: VBoxContainer
var _hint: Label
var _shown := 0.0
var _was := {}
var _on_signal: Callable
var _voice: AudioStreamPlayer

const _KEYS := ["interact", "attack", "move_forward", "move_back", "spell_1", "spell_2", "spell_3", "spell_4"]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chars = Content.load_json("res://data/characters.json")
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.06, 0.045, 0.04, 0.94), UiKit.ACCENT, 12))
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 1.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = -470
	_panel.offset_right = 470
	_panel.offset_top = -330
	_panel.offset_bottom = -110
	add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_panel.add_child(box)
	_name = UiKit.label("", 24, UiKit.ACCENT)
	box.add_child(_name)
	_text = UiKit.label("", 22, UiKit.INK)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(900, 60)
	box.add_child(_text)
	_opts = VBoxContainer.new()
	_opts.add_theme_constant_override("separation", 4)
	box.add_child(_opts)
	_hint = UiKit.label("", 15, UiKit.DIM)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	box.add_child(_hint)
	_panel.visible = false
	_run.get_var = DialogueVars.get_var
	_run.set_var = DialogueVars.set_var
	_run.on_signal = func(a: String) -> void:
		if _on_signal.is_valid():
			_on_signal.call(a)


## Начать разговор из файла .dtl. on_signal(arg) — что делать с [signal arg="…"].
func open(path: String, p: Player, on_signal: Callable = Callable()) -> void:
	var nodes := Dtl.load_file(path)
	if nodes.is_empty():
		return
	player = p
	_on_signal = on_signal
	talking = true
	if is_instance_valid(player):
		player.talking = true
	for k in _KEYS:
		_was[k] = Input.is_action_pressed(k)   # нажатие, открывшее окно, не считается
	_panel.visible = true
	_run.start(nodes)
	_advance()
	Trace.line("talk %s" % path)


func _advance() -> void:
	var ev := _run.next()
	options = []
	for c in _opts.get_children():
		c.queue_free()
	match str(ev["t"]):
		"say":
			speaker = str(ev["who"])
			line = str(ev["text"])
			_name.text = _display_name(speaker)
			_name.visible = speaker != ""
			_text.text = line
			if _voice == null:
				_voice = AudioStreamPlayer.new()
				_voice.bus = "Dialogue" if AudioServer.get_bus_index("Dialogue") >= 0 else "Master"
				add_child(_voice)
			_voice.stop()
			VoiceLines.say(self, speaker, line, _voice)
			_shown = 0.0
			_text.visible_characters = -1 if instant else 0
			_hint.text = "E — дальше"
		"choice":
			options = ev["options"]
			choice = 0
			_text.visible_characters = -1
			_shown = float(line.length())
			for i in options.size():
				var l := UiKit.label("", 21, UiKit.INK)
				_opts.add_child(l)
			_paint_options()
			_hint.text = "W/S и E или 1–%d — выбрать" % options.size()
		_:
			_close()


func _paint_options() -> void:
	for i in _opts.get_child_count():
		var l := _opts.get_child(i) as Label
		var on := i == choice
		l.text = ("▶ " if on else "   ") + "%d. %s" % [i + 1, str(options[i])]
		l.add_theme_color_override("font_color", UiKit.ACCENT if on else UiKit.INK)


func _close() -> void:
	if _voice != null:
		_voice.stop()
	talking = false
	_panel.visible = false
	options = []
	speaker = ""
	line = ""
	if is_instance_valid(player):
		player.set_deferred("talking", false)    # в этом кадре герой ещё «в разговоре»: E не откроет его снова
	closed.emit()


func _display_name(who: String) -> String:
	if who == "":
		return ""
	var ch := Dialogue.character(_chars, {}, who)
	if ch.has("color") and str(ch["color"]) != "":
		_name.add_theme_color_override("font_color", Color(str(ch["color"])))
	return str(ch["name"])


func _pressed(k: String) -> bool:
	var down := Input.is_action_pressed(k)
	var was: bool = _was.get(k, false)
	_was[k] = down
	return down and not was


func _physics_process(dt: float) -> void:
	var p := {}
	for k in _KEYS:
		p[k] = _pressed(k)
	if not talking:
		return
	if _text.visible_characters >= 0 and options.is_empty():
		_shown += dt * CHARS_PER_SEC
		_text.visible_characters = int(_shown)
		if _shown >= line.length():
			_text.visible_characters = -1
	var go: bool = p["interact"] or p["attack"]
	if not options.is_empty():
		for i in mini(4, options.size()):
			if p["spell_%d" % (i + 1)]:
				_pick(i)
				return
		if p["move_forward"]:
			choice = (choice - 1 + options.size()) % options.size()
			_paint_options()
		elif p["move_back"]:
			choice = (choice + 1) % options.size()
			_paint_options()
		elif go:
			_pick(choice)
		return
	if go:
		if _text.visible_characters >= 0:
			_text.visible_characters = -1              # сначала — весь текст сразу
		else:
			_advance()


func _pick(i: int) -> void:
	_run.choose(i)
	line = ""
	_advance()


func debug_state() -> Dictionary:
	return {"name": "Разговор", "open": talking, "speaker": speaker, "line": line, "options": options.size(), "choice": choice,
		"voice": _voice != null and _voice.playing}

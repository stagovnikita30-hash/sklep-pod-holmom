class_name StoragePanel
extends PanelContainer
## Сундук в доме героя: вещи по полкам (зелья, еда, кристаллы, травы) — сколько в сумке и сколько в сундуке,
## «Положить» и «Взять» по одной или всё. Пока открыт — герой стоит, мышь свободна. Esc или E — закрыть.

const GROUPS := [["Зелья", ["potion"]], ["Еда", ["bread", "pie", "fish"]], ["Кристаллы", ["crystal"]], ["Травы", ["moon_herb"]]]
const NAMES := {"potion": "Зелье лечения", "bread": "Хлеб", "pie": "Пирог", "fish": "Рыба", "crystal": "Кристалл",
	"moon_herb": "Лунная трава"}

var _list: VBoxContainer
var _player: Player


func _ready() -> void:
	add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.08, 0.055, 0.04, 0.96), UiKit.ACCENT, 10))
	set_anchors_preset(Control.PRESET_CENTER)
	custom_minimum_size = Vector2(760, 520)
	position = Vector2(-380, -260)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	add_child(v)
	var t := UiKit.label("Сундук", 36, UiKit.ACCENT)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var hint := UiKit.label("Слева — в сумке, справа — в сундуке. В сундуке вещи не пропадут, даже если падёшь в бою.", 17, UiKit.DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(hint)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	sc.add_child(_list)
	var close := Button.new()
	close.text = "Закрыть (Esc)"
	close.custom_minimum_size = Vector2(240, 48)
	close.add_theme_font_size_override("font_size", 22)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(close_panel)
	v.add_child(close)
	visible = false


func open_panel(p: Player) -> void:
	_player = p
	if p != null:
		p.talking = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh()
	visible = true
	Audio.play("ui_click", -6.0, 0.8)


func close_panel() -> void:
	if not visible:
		return
	visible = false
	if _player != null and is_instance_valid(_player):
		_player.talking = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _input(e: InputEvent) -> void:
	if visible and (e.is_action_pressed("ui_cancel") or e.is_action_pressed("interact")):
		close_panel()
		get_viewport().set_input_as_handled()


func _refresh() -> void:
	for c in _list.get_children():
		c.queue_free()
	for g in GROUPS:
		var shown := false
		for id in g[1]:
			if Game.item_count(id) + int(Game.chest.get(id, 0)) <= 0:
				continue
			if not shown:
				var h := UiKit.label(str(g[0]), 22, UiKit.ACCENT)
				_list.add_child(h)
				shown = true
			_list.add_child(_row(str(id)))
	if _list.get_child_count() == 0:
		var e := UiKit.label("Пусто: ни в сумке, ни в сундуке нечего класть. Зелья — у торговки, еда — у пекаря.", 19, UiKit.DIM)
		e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_list.add_child(e)


func _row(id: String) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var nm := UiKit.label(str(NAMES.get(id, id)), 20, UiKit.INK)
	nm.custom_minimum_size = Vector2(190, 0)
	h.add_child(nm)
	h.add_child(UiKit.label("в сумке %d" % Game.item_count(id), 18, UiKit.DIM))
	for b in [["Положить", 1], ["Всё →", 999], ["← Взять", -1], ["← Всё", -999]]:
		var btn := Button.new()
		btn.text = str(b[0])
		btn.custom_minimum_size = Vector2(96, 40)
		btn.add_theme_font_size_override("font_size", 17)
		var n: int = b[1]
		btn.pressed.connect(func() -> void:
			if n > 0:
				Game.to_chest(id, n)
			else:
				Game.from_chest(id, -n)
			Audio.play("ui_click", -8.0, 1.2)
			_refresh())
		h.add_child(btn)
	h.add_child(UiKit.label("в сундуке %d" % int(Game.chest.get(id, 0)), 18, UiKit.DIM))
	return h


func debug_state() -> Dictionary:
	return {"open": visible}

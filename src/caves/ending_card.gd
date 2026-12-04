class_name EndingCard
extends CanvasLayer
## Заставка концовки (DUNGEONS_AND_PUZZLES.md §6.4): затемнение по краям, название концовки и две строки
## (data/dungeon.json → finale.endings.<kill|spare>), держится hold с и гаснет. Игру не останавливает —
## после неё Инкубатор открыт, можно уйти наверх.

var _root: Control
var title := ""


static func show_on(parent: Node, e: Dictionary) -> EndingCard:
	var c := EndingCard.new()
	c.layer = 8
	parent.add_child(c)
	c._build(e)
	return c


func _build(e: Dictionary) -> void:
	name = "Концовка"
	title = str(e.get("title", ""))
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(str(e.get("tint", "#000000")))
	shade.color.a = 0.55
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var t := Label.new()
	t.text = title
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 46)
	t.add_theme_color_override("font_color", Color(str(e.get("color", "#f0e0c0"))))
	t.add_theme_color_override("font_outline_color", Color.BLACK)
	t.add_theme_constant_override("outline_size", 10)
	box.add_child(t)
	for line in e.get("lines", []):
		var l := Label.new()
		l.text = str(line)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(900, 0)
		l.add_theme_font_size_override("font_size", 22)
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.add_theme_constant_override("outline_size", 6)
		box.add_child(l)
	_root.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 1.0, 1.2)
	tw.tween_interval(float(e.get("hold", 6.0)))
	tw.tween_property(_root, "modulate:a", 0.0, 1.5)
	tw.tween_callback(queue_free)

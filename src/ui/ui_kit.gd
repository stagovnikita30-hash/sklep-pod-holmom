class_name UiKit
extends RefCounted
## Общий вид интерфейса: тёмный пергамент, бронзовая кромка, тёплый текст.
## Шрифт: если на джеме положить OFL-шрифт в art/fonts/main.ttf — он подхватится сам.

const INK := Color(0.94, 0.88, 0.75)
const DIM := Color(0.68, 0.62, 0.52)
const BG := Color(0.075, 0.058, 0.05, 0.88)
const EDGE := Color(0.58, 0.44, 0.22, 0.9)
const ACCENT := Color(1.0, 0.72, 0.35)
const FONT_PATH := "res://art/fonts/main.ttf"


static func make_theme() -> Theme:
	var t := Theme.new()
	if ResourceLoader.exists(FONT_PATH):
		t.default_font = load(FONT_PATH)
	t.default_font_size = 22
	t.set_color("font_color", "Label", INK)
	t.set_color("default_color", "RichTextLabel", INK)
	t.set_stylebox("panel", "PanelContainer", panel_style())
	var le := panel_style(Color(0.03, 0.025, 0.02, 0.95), EDGE, 4)
	le.content_margin_left = 14
	le.content_margin_right = 14
	t.set_stylebox("normal", "LineEdit", le)
	var le_focus := le.duplicate() as StyleBoxFlat
	le_focus.border_color = ACCENT
	t.set_stylebox("focus", "LineEdit", le_focus)
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("font_placeholder_color", "LineEdit", Color(DIM, 0.6))
	t.set_color("caret_color", "LineEdit", ACCENT)
	var bn := panel_style(Color(0.32, 0.18, 0.07, 0.95), EDGE, 4)
	bn.content_margin_left = 18
	bn.content_margin_right = 18
	var bh := bn.duplicate() as StyleBoxFlat
	bh.bg_color = Color(0.45, 0.26, 0.1, 0.98)
	var bp := bn.duplicate() as StyleBoxFlat
	bp.bg_color = Color(0.2, 0.11, 0.04, 0.98)
	var bd := bn.duplicate() as StyleBoxFlat
	bd.bg_color = Color(0.15, 0.13, 0.12, 0.9)
	t.set_stylebox("normal", "Button", bn)
	t.set_stylebox("hover", "Button", bh)
	t.set_stylebox("pressed", "Button", bp)
	t.set_stylebox("disabled", "Button", bd)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", INK)
	t.set_color("font_hover_color", "Button", Color(1, 0.95, 0.85))
	t.set_color("font_disabled_color", "Button", DIM)
	t.set_color("font_color", "CheckBox", INK)
	return t


static func panel_style(bg: Color = BG, edge: Color = EDGE, radius: int = 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(2)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 12
	s.content_margin_bottom = 12
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_size = 3   # лёгкая тень для читаемости поверх сцены, без свечения
	return s


static func label(text: String, size: int = 22, color: Color = INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func rich(size: int = 20) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("bold_font_size", size)
	r.add_theme_font_size_override("italics_font_size", size)
	return r


static func bar(color: Color, max_value: float) -> ProgressBar:
	var b := ProgressBar.new()
	b.max_value = max_value
	b.value = max_value
	b.show_percentage = false
	b.custom_minimum_size = Vector2(0, 22)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.02, 0.02, 0.02, 0.9)
	bg.set_corner_radius_all(3)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(3)
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fill)
	return b


static func hex(c: Color) -> String:
	return "#" + c.to_html(false)


static func colored(text: String, color_hex: String) -> String:
	return "[color=%s]%s[/color]" % [color_hex, text]


## Экранирует квадратные скобки, чтобы текст игрока или ИИ не ломал BBCode.
static func esc(text: String) -> String:
	return text.replace("[", "[lb]")

class_name UiKit
extends RefCounted
## Общий вид интерфейса (23.11, по просьбе капитана — без «нейродизайна»): тёмное стекло, тонкая светлая кромка,
## скруглённые углы, один акцентный цвет. Текст — современный рубленый системный шрифт (Segoe UI в Windows: в игру
## не кладётся, лицензия не нужна), заголовки — книжный Alegreya (art/fonts/main.ttf, OFL).

const INK := Color("#ECE7DF")
const DIM := Color("#8E8A84")
const BG := Color(0.055, 0.055, 0.065, 0.82)
const EDGE := Color(1, 1, 1, 0.10)
const ACCENT := Color("#F2B54A")
const DANGER := Color("#E5645B")
const MANA := Color("#6FA8FF")
const GOOD := Color("#7BD88F")
const FONT_PATH := "res://art/fonts/main.ttf"

static var _body: Font = null
static var _title: Font = null


## Шрифт текста интерфейса: системный рубленый (Segoe UI, иначе Arial/Noto Sans); нет ни одного — книжный.
static func body_font() -> Font:
	if _body == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Segoe UI", "Inter", "Noto Sans", "Arial", "Helvetica"])
		f.font_weight = 500
		f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		if ResourceLoader.exists(FONT_PATH):
			f.fallbacks = [load(FONT_PATH)]
		_body = f
	return _body


## Шрифт заголовков: книжный Alegreya.
static func title_font() -> Font:
	if _title == null:
		_title = load(FONT_PATH) if ResourceLoader.exists(FONT_PATH) else body_font()
	return _title


static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = body_font()
	t.default_font_size = 19
	t.set_color("font_color", "Label", INK)
	t.set_color("default_color", "RichTextLabel", INK)
	t.set_stylebox("panel", "PanelContainer", panel_style())
	var le := panel_style(Color(0, 0, 0, 0.45), Color(1, 1, 1, 0.14), 10)
	le.content_margin_left = 16
	le.content_margin_right = 16
	le.shadow_size = 0
	t.set_stylebox("normal", "LineEdit", le)
	var le_focus := le.duplicate() as StyleBoxFlat
	le_focus.border_color = Color(ACCENT, 0.85)
	t.set_stylebox("focus", "LineEdit", le_focus)
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("font_placeholder_color", "LineEdit", Color(DIM, 0.75))
	t.set_color("caret_color", "LineEdit", ACCENT)
	var bn := _btn_style(Color(1, 1, 1, 0.06), Color(1, 1, 1, 0.10))
	t.set_stylebox("normal", "Button", bn)
	t.set_stylebox("hover", "Button", _btn_style(Color(1, 1, 1, 0.12), Color(ACCENT, 0.55)))
	t.set_stylebox("pressed", "Button", _btn_style(Color(ACCENT, 0.18), Color(ACCENT, 0.8)))
	t.set_stylebox("disabled", "Button", _btn_style(Color(1, 1, 1, 0.03), Color(1, 1, 1, 0.05)))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", INK)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", ACCENT)
	t.set_color("font_disabled_color", "Button", Color(DIM, 0.6))
	t.set_color("font_color", "CheckBox", DIM)
	t.set_color("font_hover_color", "CheckBox", INK)
	var tip := panel_style(Color(0.04, 0.04, 0.05, 0.96), Color(1, 1, 1, 0.12), 8)
	t.set_stylebox("panel", "TooltipPanel", tip)
	t.set_color("font_color", "TooltipLabel", INK)
	return t


static func _btn_style(bg: Color, edge: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(1)
	s.set_corner_radius_all(10)
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	return s


## Главная кнопка («Колдовать»): залита акцентом, тёмный текст.
static func primary(b: Button) -> void:
	b.add_theme_stylebox_override("normal", _btn_style(ACCENT, ACCENT))
	b.add_theme_stylebox_override("hover", _btn_style(ACCENT.lightened(0.12), ACCENT.lightened(0.12)))
	b.add_theme_stylebox_override("pressed", _btn_style(ACCENT.darkened(0.15), ACCENT.darkened(0.15)))
	for k in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(k, Color("#1A1612"))


## Заголовок: книжный шрифт.
static func title(text: String, size: int = 28, color: Color = INK) -> Label:
	var l := label(text, size, color)
	l.add_theme_font_override("font", title_font())
	return l


## Маленькая подпись над блоком: заглавными, разреженно, приглушённо.
static func caption(text: String) -> Label:
	var l := label(text.to_upper(), 13, DIM)
	l.add_theme_constant_override("outline_size", 0)
	return l


static func panel_style(bg: Color = BG, edge: Color = EDGE, radius: int = 12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 12
	s.content_margin_bottom = 12
	s.shadow_color = Color(0, 0, 0, 0.35)
	s.shadow_size = 10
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
	b.custom_minimum_size = Vector2(0, 18)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(1, 1, 1, 0.07)
	bg.set_corner_radius_all(9)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(9)
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fill)
	return b


## Иконка зелья, нарисованная кодом (64×64): круглая колба с жидкостью цвета col, горлышко, пробка, блик.
static var _potions := {}


static func potion_icon(col: Color) -> Texture2D:
	var key := col.to_html()
	if _potions.has(key):
		return _potions[key]
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var cx := 32.0
	var cy := 40.0
	var r := 19.0
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5, y + 0.5)
			var d := p.distance_to(Vector2(cx, cy))
			var c := Color(0, 0, 0, 0)
			# горлышко и пробка
			if absf(p.x - cx) <= 6.0 and p.y >= 10.0 and p.y <= 24.0:
				c = Color(0.85, 0.9, 0.95, 0.35)
				if p.y <= 15.0:
					c = Color(0.55, 0.38, 0.24, 1.0)
			# колба
			if d <= r:
				c = Color(0.85, 0.9, 0.95, 0.3)
				if p.y >= cy - r * 0.35:
					var k := clampf((p.y - (cy - r)) / (2.0 * r), 0.0, 1.0)
					c = col.lightened(0.25 * (1.0 - k)).darkened(0.25 * k)
					c.a = 1.0
				if d >= r - 1.6:
					c = Color(0.92, 0.95, 1.0, 0.85)   # стекло по краю
			# блик
			if Vector2(p.x - (cx - 8.0), p.y - (cy - 7.0)).length() <= 3.2:
				c = Color(1, 1, 1, 0.85)
			img.set_pixel(x, y, c)
	var tex := ImageTexture.create_from_image(img)
	_potions[key] = tex
	return tex


## Иконка ключа, нарисованная кодом: кольцо, стержень, бородка.
static var _key_tex: Texture2D = null


static func key_icon() -> Texture2D:
	if _key_tex != null:
		return _key_tex
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var gold := Color("#E0B040")
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5, y + 0.5)
			var d := p.distance_to(Vector2(20, 22))
			var on := (d <= 13.0 and d >= 7.0) 				or (p.x >= 28 and p.x <= 54 and absf(p.y - 32.0) <= 3.5) 				or (p.x >= 44 and p.x <= 48 and p.y >= 32 and p.y <= 44) 				or (p.x >= 51 and p.x <= 55 and p.y >= 32 and p.y <= 41)
			if on:
				img.set_pixel(x, y, gold.lightened(0.25 * (1.0 - p.y / n)))
	_key_tex = ImageTexture.create_from_image(img)
	return _key_tex


static func hex(c: Color) -> String:
	return "#" + c.to_html(false)


static func colored(text: String, color_hex: String) -> String:
	return "[color=%s]%s[/color]" % [color_hex, text]


## Экранирует квадратные скобки, чтобы текст игрока или ИИ не ломал BBCode.
static func esc(text: String) -> String:
	return text.replace("[", "[lb]")

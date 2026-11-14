class_name RulesUtil
extends RefCounted
## Мелкие помощники правил: клетки, расстояния, слова.

## Столбцы поля (до 24, A–X) и наибольшее число строк (до 40): карты пещер больше экрана.
const COLS := "ABCDEFGHIJKLMNOPQRSTUVWX"
const MAX_ROWS := 40
const INVALID := Vector2i(-1, -1)

## Русские окончания для грубого выделения основы слова (длинные раньше коротких).
const ENDINGS := [
	"ться", "тись", "ами", "ями", "ого", "его", "ому", "ему", "ыми", "ими", "ешь", "ете", "ить", "ать",
	"ять", "еть", "уть", "ыть", "ой", "ый", "ий", "ая", "яя", "ое", "ее", "ые", "ие", "ом", "ем", "ам",
	"ям", "ах", "ях", "ов", "ев", "ей", "ую", "юю", "ть", "сь", "ся", "а", "я", "о", "е", "ы", "и", "у",
	"ю", "ь", "й",
]


static func cell_to_str(c: Vector2i) -> String:
	if c.x < 0 or c.x >= COLS.length() or c.y < 0:
		return "?"
	return "%s%d" % [COLS[c.x], c.y + 1]


## «C3», «c3», «С3» (кириллица) → Vector2i(2, 2). Неверная строка → INVALID.
static func str_to_cell(s: String) -> Vector2i:
	var t := s.strip_edges().to_upper()
	t = t.replace("А", "A").replace("В", "B").replace("С", "C").replace("Е", "E").replace("Д", "D").replace("Ф", "F").replace("Г", "G").replace("Н", "H").replace("И", "I").replace("К", "K").replace("Л", "L")
	if t.length() < 2 or t.length() > 3:
		return INVALID
	var col := COLS.find(t[0])
	var row_s := t.substr(1)
	if col < 0 or not row_s.is_valid_int():
		return INVALID
	var row := row_s.to_int() - 1
	if row < 0 or row >= MAX_ROWS:
		return INVALID
	return Vector2i(col, row)


## Расстояние «по королю»: диагональ стоит столько же, сколько прямая.
static func dist(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


static func cells_in_radius(center: Vector2i, radius: int, w: int, h: int) -> Array:
	var out: Array = []
	for y in range(center.y - radius, center.y + radius + 1):
		for x in range(center.x - radius, center.x + radius + 1):
			if x >= 0 and y >= 0 and x < w and y < h:
				out.append(Vector2i(x, y))
	return out


static func sign_dir(from: Vector2i, to: Vector2i) -> Vector2i:
	return Vector2i(signi(to.x - from.x), signi(to.y - from.y))


static func is_edge(c: Vector2i, w: int, h: int) -> bool:
	return c.x == 0 or c.y == 0 or c.x == w - 1 or c.y == h - 1


static func norm_word(w: String) -> String:
	return w.to_lower().replace("ё", "е").strip_edges()


## Делит текст на слова: буквы и цифры, всё прочее — разделители.
static func tokenize(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	var cur := ""
	for i in text.length():
		var ch := text[i]
		var is_letter := ch.to_lower() != ch.to_upper()
		var is_digit := ch >= "0" and ch <= "9"
		if is_letter or is_digit or ch == "-":
			cur += ch
		else:
			if cur != "":
				out.append(norm_word(cur.trim_prefix("-").trim_suffix("-")))
			cur = ""
	if cur != "":
		out.append(norm_word(cur.trim_prefix("-").trim_suffix("-")))
	var clean := PackedStringArray()
	for t in out:
		if t != "":
			clean.append(t)
	return clean


## Грубая основа слова: «заморозить» и «заморозка» дают одно и то же.
static func stem(w: String) -> String:
	var s := norm_word(w)
	for e in ENDINGS:
		if s.length() - e.length() >= 3 and s.ends_with(e):
			s = s.substr(0, s.length() - e.length())
			break
	return s.substr(0, 6)


static func to_int(v, d: int) -> int:
	match typeof(v):
		TYPE_INT:
			return v
		TYPE_FLOAT:
			return int(round(v))
		TYPE_STRING:
			if String(v).is_valid_float():
				return int(round(String(v).to_float()))
	return d


static func to_bool(v, d: bool) -> bool:
	match typeof(v):
		TYPE_BOOL:
			return v
		TYPE_INT, TYPE_FLOAT:
			return v != 0
		TYPE_STRING:
			var s := String(v).to_lower()
			if s in ["true", "yes", "1", "да"]:
				return true
			if s in ["false", "no", "0", "нет"]:
				return false
	return d


static func clip(s: String, n: int) -> String:
	s = s.strip_edges()
	return s if s.length() <= n else s.substr(0, n - 1) + "…"


## Детерминированный выбор строки из списка по тексту (офлайн-рассказ без случайности).
static func pick(list: Array, seed_text: String, salt: int = 0):
	if list.is_empty():
		return ""
	var h := absi(hash(seed_text) + salt * 7919)
	return list[h % list.size()]


## Клетки отрезка от a до b (алгоритм Брезенхэма), обе концевые включены.
static func line_cells(a: Vector2i, b: Vector2i) -> Array:
	var out: Array = []
	var x := a.x
	var y := a.y
	var dx := absi(b.x - a.x)
	var dy := absi(b.y - a.y)
	var sx := 1 if a.x < b.x else -1
	var sy := 1 if a.y < b.y else -1
	var err := dx - dy
	while true:
		out.append(Vector2i(x, y))
		if x == b.x and y == b.y:
			break
		var e2 := 2 * err
		if e2 > -dy:
			err -= dy
			x += sx
		if e2 < dx:
			err += dx
			y += sy
		if out.size() > 40:
			break
	return out

extends Node
## Конвейер стэнди: Gemini рисует фигурку на зелёном фоне → вырезаем фон → обрезаем → PNG.
## Запуск (ключ берётся из config/ai_secret.cfg или окна F1):
##   Godot..._console.exe --headless --path . res://tools/standee_gen.tscn -- --id=goblin
##   ... -- --id=goblin --prompt="свой текст"   (иначе — поле art_prompt или name врага)
##   ... -- --id=goblin --from=C:/path/picture.png  — не рисовать, а вырезать фон у готовой картинки
##       (например, нарисованной в приложении Gemini; на бесплатном ключе API картинок нет — HTTP 429)
##   ... -- --id=_test --test-figure  — пробная фигурка, нарисованная кодом (проверка конвейера без сети)
## Результат: art/standees/<id>.png (путь, который уже указан в поле art у врага).
## Картинка сгенерирована ИИ — внеси её в docs/THIRD_PARTY.md, раздел «Сгенерировано ИИ».

const MODELS := ["gemini-3.1-flash-image", "gemini-3.1-flash-image-preview", "gemini-2.5-flash-image"]
const STYLE := "Painted fantasy tabletop miniature artwork for a cardboard standee. Full body, single character, " \
	+ "front three-quarter view, standing, centered, whole figure visible with margin. Warm candle-lit painterly style, " \
	+ "bold readable silhouette, thick dark outline. Background: perfectly flat solid pure green #00FF00, " \
	+ "no floor, no shadow, no text, no frame, no border. Character: "
const OUT_HEIGHT := 512

var id := ""
var prompt := ""
var out_dir := "res://art/standees/"
var from := ""
var test_figure := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--id="):
			id = a.trim_prefix("--id=")
		elif a.begins_with("--prompt="):
			prompt = a.trim_prefix("--prompt=")
		elif a.begins_with("--out-dir="):
			out_dir = a.trim_prefix("--out-dir=")
		elif a.begins_with("--from="):
			from = a.trim_prefix("--from=")
		elif a == "--test-figure":
			test_figure = true
	if id == "":
		_fail("нужен --id=<id врага или предмета>")
		return
	if prompt == "":
		var def: Dictionary = Content.enemies.get(id, Content.props.get(id, {}))
		prompt = str(def.get("art_prompt", def.get("name", id)))
	var img: Image = null
	if test_figure:
		img = test_image()
	elif from != "":
		img = Image.load_from_file(from)
		if img == null:
			_fail("не удалось открыть " + from)
			return
	var key := Config.gemini_key()
	if img == null and key == "":
		_fail("нет ключа Gemini")
		return
	for m in ([] if img != null else MODELS):
		print("Модель %s: рисую «%s»…" % [m, prompt])
		img = await _generate(m, key)
		if img != null:
			break
	if img == null:
		_fail("ни одна модель не вернула картинку")
		return
	var raw_path := out_dir + id + "_raw.png"
	img.save_png(raw_path)
	var cut := chroma_cut(img)
	var path := out_dir + id + ".png"
	var err := cut.save_png(path)
	if err != OK:
		_fail("не удалось сохранить %s (%s)" % [path, error_string(err)])
		return
	print("Готово: %s (%d×%d), исходник: %s" % [ProjectSettings.globalize_path(path), cut.get_width(), cut.get_height(), raw_path])
	get_tree().quit(0)


func _fail(msg: String) -> void:
	printerr("Ошибка: " + msg)
	get_tree().quit(1)


func _generate(model: String, key: String) -> Image:
	for with_config in [true, false]:
		var gen := {"responseModalities": ["TEXT", "IMAGE"]}
		if with_config:
			gen["imageConfig"] = {"aspectRatio": "2:3"}
		var body := {"contents": [{"parts": [{"text": STYLE + prompt}]}], "generationConfig": gen}
		var url := "%s/models/%s:generateContent" % [str(Config.value("gemini", "endpoint", "https://generativelanguage.googleapis.com/v1beta")), model]
		var r: Dictionary = await AiProvider.post_json(self, url, PackedStringArray(["x-goog-api-key: " + key]), body, 90.0)
		if not r["ok"]:
			printerr("  %s: %s %s" % [model, r["error"], ProviderGemini._api_message(r.get("body", ""))])
			if int(r.get("code", 0)) == 400 and with_config:
				continue
			return null
		var data = AiProvider.parse_json(str(r["body"]))
		if typeof(data) != TYPE_DICTIONARY:
			return null
		for c in data.get("candidates", []):
			for p in c.get("content", {}).get("parts", []):
				var inline = p.get("inlineData", p.get("inline_data", null))
				if typeof(inline) == TYPE_DICTIONARY and inline.has("data"):
					var bytes := Marshalls.base64_to_raw(str(inline["data"]))
					var img := Image.new()
					var mime := str(inline.get("mimeType", inline.get("mime_type", "image/png")))
					var e := img.load_jpg_from_buffer(bytes) if mime.contains("jpeg") else img.load_png_from_buffer(bytes)
					if e != OK:
						e = img.load_webp_from_buffer(bytes)
					if e == OK:
						return img
				elif p.has("text"):
					print("  модель пишет: ", RulesUtil.clip(str(p["text"]), 120))
		return null
	return null


## Пробная картонная фигурка на зелёном фоне: капюшон, лицо, плащ, посох с огоньком.
static func test_image() -> Image:
	var w := 400
	var h := 600
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 1, 0))
	var ink := Color(0.12, 0.08, 0.06)
	var cloak := Color(0.45, 0.22, 0.55)
	var skin := Color(0.93, 0.78, 0.62)
	for y in h:
		for x in w:
			var fx := float(x)
			var fy := float(y)
			# плащ — трапеция
			var half := lerpf(70.0, 150.0, clampf((fy - 200.0) / 360.0, 0.0, 1.0))
			var in_cloak := fy > 200.0 and fy < 560.0 and absf(fx - 200.0) < half
			var on_cloak_edge := in_cloak and absf(fx - 200.0) > half - 7.0
			# голова и капюшон
			var dh := Vector2(fx - 200.0, fy - 160.0).length()
			var in_hood := dh < 88.0 and fy < 230.0
			var in_face := Vector2(fx - 200.0, fy - 170.0).length() < 52.0
			# посох и огонёк
			var in_staff := absf(fx - 330.0) < 8.0 and fy > 90.0 and fy < 570.0
			var dflame := Vector2(fx - 330.0, fy - 80.0).length()
			var c := Color(0, 1, 0)
			if in_cloak or in_hood:
				c = ink if (on_cloak_edge or (in_hood and dh > 80.0)) else cloak
			if in_face:
				c = ink if Vector2(fx - 200.0, fy - 170.0).length() > 47.0 else skin
				if Vector2(fx - 182.0, fy - 165.0).length() < 7.0 or Vector2(fx - 218.0, fy - 165.0).length() < 7.0:
					c = ink
			if in_staff:
				c = Color(0.4, 0.26, 0.12)
			if dflame < 26.0:
				c = Color(1.0, 0.75, 0.3) if dflame < 18.0 else Color(1.0, 0.45, 0.1)
			img.set_pixel(x, y, c)
	return img


## Вырезает зелёный фон: чем зеленее пиксель, тем прозрачнее; на краях убирает зелёный отсвет.
static func chroma_cut(src: Image) -> Image:
	var img := src.duplicate() as Image
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	for y in h:
		for x in w:
			var c := img.get_pixel(x, y)
			var other := maxf(c.r, c.b)
			var green := c.g - other
			if green > 0.28:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
			elif green > 0.08:
				var a := 1.0 - (green - 0.08) / 0.2
				img.set_pixel(x, y, Color(c.r, other, c.b, a))
			elif green > 0.0:
				img.set_pixel(x, y, Color(c.r, other, c.b, c.a))
	var used := img.get_used_rect()
	if used.size.x > 4 and used.size.y > 4:
		img = img.get_region(used.grow(4).intersection(Rect2i(0, 0, w, h)))
	if img.get_height() > OUT_HEIGHT:
		var nw := maxi(1, int(round(img.get_width() * float(OUT_HEIGHT) / img.get_height())))
		img.resize(nw, OUT_HEIGHT, Image.INTERPOLATE_LANCZOS)
	return img

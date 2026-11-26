extends SceneTree
## Сводный лист снимков: `godot --headless --script res://tools/contact_sheet.gd -- <папка> <выход.png> [фильтр] [ширина клетки]`
## Берёт все .png из папки (имя содержит фильтр), кладёт сеткой по 2 в ряд с уменьшением.


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var dir := a[0]
	var out := a[1]
	var flt := a[2] if a.size() > 2 else ""
	var w := int(a[3]) if a.size() > 3 else 800
	var square := a.size() > 4 and a[4] == "square"
	var files: Array = []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".png") and (flt == "" or f.contains(flt)):
			files.append(f)
	files.sort()
	if files.is_empty():
		print("нет снимков")
		quit(1)
		return
	var cols := 5 if square else 2
	var h := w if square else int(w * 9.0 / 16.0)
	var rows := ceili(files.size() / float(cols))
	var sheet := Image.create(w * cols, h * rows, false, Image.FORMAT_RGB8)
	for i in files.size():
		var img := Image.load_from_file(dir.path_join(files[i]))
		img.convert(Image.FORMAT_RGB8)
		img.resize(w, h, Image.INTERPOLATE_BILINEAR)
		sheet.blit_rect(img, Rect2i(0, 0, w, h), Vector2i((i % cols) * w, (i / cols) * h))
	sheet.save_png(out)
	print("лист: ", out, " — ", ", ".join(files))
	quit(0)

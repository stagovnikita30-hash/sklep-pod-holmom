extends SceneTree
## Служебно: склеить картинки в ряды по 5 (для беглого просмотра). -- <out.png> <size> <файл>...
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var sz := int(a[1])
	var n := a.size() - 2
	var cols := mini(n, 5)
	var rows := (n + cols - 1) / cols
	var out := Image.create(sz * cols, sz * rows, false, Image.FORMAT_RGBA8)
	for i in n:
		var im := Image.load_from_file(a[i + 2])
		im.convert(Image.FORMAT_RGBA8)
		im.resize(sz, sz)
		out.blit_rect(im, Rect2i(0, 0, sz, sz), Vector2i((i % cols) * sz, (i / cols) * sz))
	out.save_png(a[0])
	quit()

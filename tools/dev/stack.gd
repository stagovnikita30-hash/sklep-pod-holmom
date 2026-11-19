extends SceneTree
## Служебно: сложить широкие картинки друг под другом. -- <out.png> <файл>...
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var ims: Array = []
	var h := 0
	var w := 0
	for i in range(1, a.size()):
		var im := Image.load_from_file(a[i])
		im.convert(Image.FORMAT_RGBA8)
		ims.append(im)
		h += im.get_height()
		w = maxi(w, im.get_width())
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var y := 0
	for im in ims:
		out.blit_rect(im, Rect2i(0, 0, im.get_width(), im.get_height()), Vector2i(0, y))
		y += im.get_height()
	out.save_png(a[0])
	quit()

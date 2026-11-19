extends SceneTree
## Служебно: вырезать фигуру из сводки персонажей и увеличить вдвое. -- <сводка> <out.png> x y w h
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var im := Image.load_from_file(a[0])
	im.convert(Image.FORMAT_RGBA8)
	var r := Rect2i(int(a[2]), int(a[3]), int(a[4]), int(a[5]))
	var c := im.get_region(r)
	c.resize(r.size.x * 2, r.size.y * 2, Image.INTERPOLATE_LANCZOS)
	c.save_png(a[1])
	quit()

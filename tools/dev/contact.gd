extends SceneTree
## Служебно: общий лист портретов персонажа для проверки. -- <id> <out.png> <эмоции...>
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var out := Image.create(256 * (a.size() - 2), 256, false, Image.FORMAT_RGBA8)
	for i in range(2, a.size()):
		var im := Image.load_from_file("res://art/portraits/%s/%s.png" % [a[0], a[i]])
		im.resize(256, 256)
		out.blit_rect(im, Rect2i(0, 0, 256, 256), Vector2i((i - 2) * 256, 0))
	out.save_png(a[1])
	quit()

extends SceneTree
## Служебно: нарезка листа эмоций 3×2 на портреты 512×512 (с запасом сверху под круглую маску).
## godot --headless --path . --script res://tools/dev/slice_sheet.gd -- <лист.png> <Имя> <id> calm happy angry hurt surprised scared
## Исходники пишутся в art/portraits/_source/<id>/T_Portrait_<Имя>_<Эмоция>.png, игровые — в art/portraits/<id>/<эмоция>.png.

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var im := Image.load_from_file(a[0])
	im.convert(Image.FORMAT_RGBA8)
	var pname := a[1]
	var id := a[2]
	var cw := im.get_width() / 3
	var ch := im.get_height() / 2
	var s := mini(cw, ch)
	DirAccess.make_dir_recursive_absolute("res://art/portraits/%s" % id)
	DirAccess.make_dir_recursive_absolute("res://art/portraits/_source/%s" % id)
	for i in range(3, a.size()):
		var k := i - 3
		var cell := im.get_region(Rect2i((k % 3) * cw + (cw - s) / 2, (k / 3) * ch + (ch - s) / 2, s, s))
		var bg := cell.get_pixel(3, 3)
		var can := Image.create(512, 512, false, Image.FORMAT_RGBA8)
		can.fill(bg)
		cell.resize(448, 448, Image.INTERPOLATE_LANCZOS)
		can.blit_rect(cell, Rect2i(0, 0, 448, 448), Vector2i(32, 64))
		var emo: String = a[i]
		can.save_png("res://art/portraits/_source/%s/T_Portrait_%s_%s.png" % [id, pname, emo.capitalize()])
		can.save_png("res://art/portraits/%s/%s.png" % [id, emo])
		print("ok ", emo)
	quit()

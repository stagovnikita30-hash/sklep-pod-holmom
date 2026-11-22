## Пятна крови из CC0-текстуры «Blood Splatter» (ExileGL, opengameart.org/content/blood-splatter).
## Исходник: audio_src/cc0/opengameart_blood_exilegl/blood_0.png (1600×1200, в сборку не входит).
## Режем 4 куска 256×256 и обводим каждый неровным пятном с каплями вокруг — получаются отдельные брызги.
## Запуск: godot --headless --path . --script tools/make_blood.gd   (затем godot --headless --path . --import)
extends SceneTree


func _init() -> void:
	var src := Image.load_from_file(ProjectSettings.globalize_path("res://audio_src/cc0/opengameart_blood_exilegl/blood_0.png"))
	src.convert(Image.FORMAT_RGBA8)
	src.resize(800, 600, Image.INTERPOLATE_LANCZOS)
	var spots := [Vector2i(40, 40), Vector2i(470, 60), Vector2i(120, 330), Vector2i(500, 320)]
	var n := 256
	for k in spots.size():
		var rng := RandomNumberGenerator.new()
		rng.seed = 991 + k * 57
		var harm: Array = []
		for i in 7:
			harm.append([rng.randf_range(0.015, 0.06), rng.randi_range(2, 7), rng.randf() * TAU])
		var drops: Array = []
		for i in rng.randi_range(14, 26):
			var ang := rng.randf() * TAU
			drops.append([Vector2(n / 2.0, n / 2.0) + Vector2(cos(ang), sin(ang)) * rng.randf_range(0.45, 0.95) * n * 0.5, rng.randf_range(1.5, 6.5)])
		var out := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var p := Vector2(x + 0.5, y + 0.5)
				var v := p - Vector2(n / 2.0, n / 2.0)
				var ang := atan2(v.y, v.x)
				var rr := 0.4
				for hm in harm:
					rr += float(hm[0]) * sin(float(hm[1]) * ang + float(hm[2]))
				var r := v.length() / (n * 0.5)
				var m := 1.0 - smoothstep(rr - 0.06, rr + 0.02, r)
				for dr in drops:
					var dd := p.distance_to(dr[0])
					if dd < float(dr[1]):
						m = maxf(m, 1.0 - smoothstep(float(dr[1]) - 1.2, float(dr[1]), dd))
				var c := src.get_pixel(spots[k].x + x, spots[k].y + y)
				# в дырах исходника кровь всё равно есть, но тоньше — пятно цельное, а не решето
				var a := m * lerpf(0.8, 1.0, c.a)
				var col := Color(maxf(c.r, 0.32), c.g * 0.6, c.b * 0.6) if c.a > 0.1 else Color(0.3, 0.0, 0.0)
				out.set_pixel(x, y, Color(col.r, col.g, col.b, a))
		out.save_png(ProjectSettings.globalize_path("res://art/fx/blood_%d.png" % k))
		print("blood_%d.png" % k)
	quit()

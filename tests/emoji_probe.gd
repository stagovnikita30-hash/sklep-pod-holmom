extends Node3D
## Проверка: рисует ли Godot цветные эмодзи в Label3D (картинки предметов). Снимок: build/shots/emoji.png


func _ready() -> void:
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0, 4)
	add_child(cam)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.15, 0.12, 0.1)
	env.environment = e
	add_child(env)
	var items := ["🧁", "👞", "🍳", "🪑", "🛋️", "🧪", "⚔️", "💀", "🪨", "📖", "⭐", "🔥", "🍕", "🐔", "🎸", "☁️"]
	for i in items.size():
		var l := Label3D.new()
		l.text = items[i]
		l.font_size = 160
		l.pixel_size = 0.004
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.position = Vector3((i % 8 - 3.5) * 0.7, 0.4 - (i / 8) * 0.9, 0)
		add_child(l)
	await get_tree().create_timer(1.0).timeout
	DirAccess.make_dir_recursive_absolute("res://build/shots")
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://build/shots/emoji.png"))
	get_tree().quit()

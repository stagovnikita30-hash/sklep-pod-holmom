class_name PlayHud
extends Control
## Игровой интерфейс: здоровье героя (ряд своих ромбов-«самоцветов»), метка захваченной цели, подсказка по клавишам,
## короткая надпись при смерти. Метка цели — кольцо с четырьмя засечками, слегка «дышит».

var player: Player
var _hint: Label
var _banner: Label
var _t := 0.0
var _flash := 0.0
var _last_hp := -1


func setup(p: Player) -> void:
	player = p
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint = UiKit.label("WASD — идти · Shift — бег · Пробел — перекат · ЛКМ — меч (держать — сильный) · ПКМ — щит (вовремя — парирование, затем ЛКМ) · F — схватить / бросить · Tab — захват цели · Esc — пауза", 15, Color(UiKit.INK, 0.55))
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_left = 20
	_hint.offset_top = -34
	add_child(_hint)
	_banner = UiKit.label("", 44, Color(1.0, 0.85, 0.6))
	_banner.set_anchors_preset(Control.PRESET_CENTER)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.offset_left = -400
	_banner.offset_right = 400
	_banner.visible = false
	add_child(_banner)
	p.hp_changed.connect(_on_hp)
	p.died.connect(func(): banner("Повержен…", 2.2))


func banner(text: String, sec: float) -> void:
	_banner.text = text
	_banner.visible = true
	_banner.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(sec)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.4)
	tw.tween_callback(func(): _banner.visible = false)


func _on_hp(hp: int, _max: int) -> void:
	if _last_hp >= 0 and hp < _last_hp:
		_flash = 1.0
	_last_hp = hp


func _process(dt: float) -> void:
	_t += dt
	_flash = maxf(0.0, _flash - dt * 3.0)
	queue_redraw()


func _draw() -> void:
	if player == null:
		return
	_draw_health()
	if player.lock_target == null or player.camera_rig == null:
		return
	var cam := player.camera_rig.camera
	var p := Player.lock_point(player.lock_target)
	if cam.is_position_behind(p):
		return
	var sp := cam.unproject_position(p)
	var r := 22.0 + sin(_t * 5.0) * 2.0
	var col := Color(1.0, 0.78, 0.35, 0.95)
	draw_arc(sp, r, 0.0, TAU, 48, Color(col, 0.55), 2.0, true)
	for i in 4:
		var a := TAU * i / 4.0 + PI * 0.25
		var d := Vector2(cos(a), sin(a))
		draw_line(sp + d * (r + 3.0), sp + d * (r + 11.0), col, 3.0, true)
	draw_circle(sp, 2.5, col)


## Здоровье: ромбы слева сверху; полный — янтарный, пустой — тёмный контур; при ранении вспыхивают.
func _draw_health() -> void:
	var origin := Vector2(36, 40)
	for i in player.max_hp:
		var c := origin + Vector2(i * 30.0, 0.0)
		var pts := PackedVector2Array([c + Vector2(0, -12), c + Vector2(9, 0), c + Vector2(0, 12), c + Vector2(-9, 0)])
		if i < player.hp:
			var fill := Color(0.95, 0.62, 0.22).lerp(Color(1, 1, 1), _flash * 0.6)
			draw_colored_polygon(pts, fill)
			draw_line(c + Vector2(-3, -4), c + Vector2(0, -8), Color(1, 0.95, 0.8, 0.8), 2.0)
		else:
			draw_colored_polygon(pts, Color(0.1, 0.07, 0.05, 0.6))
		pts.append(pts[0])
		draw_polyline(pts, Color(0.2, 0.12, 0.05, 0.9), 2.0, true)

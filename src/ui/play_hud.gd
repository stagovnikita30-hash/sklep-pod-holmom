class_name PlayHud
extends Control
## Игровой интерфейс этапа 1: метка захваченной цели и подсказка по клавишам.
## Метка — своя: кольцо с четырьмя засечками, слегка «дышит».

var player: Player
var _hint: Label
var _t := 0.0


func setup(p: Player) -> void:
	player = p
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint = UiKit.label("WASD — идти · Shift — бег · Пробел — перекат · с края на бегу — прыжок сам · Tab / средняя кнопка — захват цели, колесо — сменить цель · Esc — пауза", 16, Color(UiKit.INK, 0.55))
	_hint.position = Vector2(20, 0)
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_top = -36
	add_child(_hint)


func _process(dt: float) -> void:
	_t += dt
	queue_redraw()


func _draw() -> void:
	if player == null or player.lock_target == null or player.camera_rig == null:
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

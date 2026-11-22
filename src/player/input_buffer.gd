class_name InputBuffer
extends RefCounted
## Буфер нажатий: нажатие помнится window секунд; если за это время действие стало возможным — оно срабатывает.
## Помнится одно, последнее нажатие (новое вытесняет старое).

var window := 0.15
var _action := ""
var _time := -INF


func _init(window_sec: float = 0.15) -> void:
	window = window_sec


func push(action: String, now: float) -> void:
	_action = action
	_time = now


## Есть ли в буфере это действие, нажатое не раньше window секунд назад. Срабатывание очищает буфер.
func consume(action: String, now: float) -> bool:
	if _action == action and now - _time <= window:
		clear()
		return true
	return false


func peek(now: float) -> String:
	return _action if now - _time <= window else ""


func clear() -> void:
	_action = ""
	_time = -INF

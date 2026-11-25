class_name LevelExit
extends Interactable
## Переход на другой уровень. auto — сработает, когда герой войдёт (дверной проём); иначе — по E.

var to := ""
var spawn := ""
var auto := false
var half := Vector2(1.6, 0.8)
var _used := false
var _armed := false        # герой сперва должен быть снаружи (появился в проёме — не срабатывает)


func setup(title: String, to_: String, spawn_: String, auto_: bool, text: String = "Войти") -> LevelExit:
	name = title
	to = to_
	spawn = spawn_
	auto = auto_
	prompt = text
	reach = 2.4
	use_time = 0.0
	collision_layer = 0
	return self


func can_interact(_p: Player) -> bool:
	return not auto and not _used


func interact(_p: Player) -> void:
	_go()


func _physics_process(_dt: float) -> void:
	if not auto or _used:
		return
	var p := get_tree().get_first_node_in_group("player") as Player
	if p == null or p.state == Player.State.DEAD:
		return
	var l := to_local(p.global_position)
	var inside := absf(l.x) < half.x and absf(l.z) < half.y and absf(l.y) < 2.5
	if not inside:
		_armed = true
	elif _armed:
		_go()


func _go() -> void:
	_used = true
	Audio.play("ui_click", -6.0, 0.7)
	var lvl := get_parent() as Level
	if lvl != null:
		lvl.go_to(to, spawn)


func debug_state() -> Dictionary:
	return {"name": str(name), "used": _used}

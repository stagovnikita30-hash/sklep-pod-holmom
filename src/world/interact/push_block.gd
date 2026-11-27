class_name PushBlock
extends AnimatableBody3D
## Толкаемый ящик: герой упирается и толкает — сдвигается на 1 м по сетке, если путь свободен.
## Ветер (группа windable) толкает сразу на несколько клеток. Стоит на земле, не падает.
## Загнал в угол — отойди: когда герой дальше RESET_FAR, ящик возвращается на место. На плите (locked) стоит намертво.

signal moved(pos: Vector3)

const CELL := 1.0
const RESET_FAR := 16.0
var busy := false
var locked := false
var room := Rect2()         # комната ящика (xz): задана — возвращается, когда герой вышел из неё; иначе — когда далеко
var home := Vector3.ZERO
var _size := 1.0


## До входа в дерево: с включённой синхронизацией физика в первом же кадре вернула бы ящик в начало координат.
func _init() -> void:
	sync_to_physics = false


func setup(title: String, pos: Vector3, size: float = 1.0) -> PushBlock:
	name = title
	_size = size
	position = pos
	home = pos
	collision_layer = Player.LAYER_WORLD
	collision_mask = 0
	add_child(Prop.model("box_large.gltf.glb", size / 1.5))
	add_child(Prop.box_shape(Vector3(size, size, size)))
	add_to_group("windable")
	return self


func _physics_process(_dt: float) -> void:
	if busy or locked or position.is_equal_approx(home):
		return
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p == null or p.global_position.distance_to(home) < 2.0:
		return
	var left := p.global_position.distance_to(global_position) > RESET_FAR
	if room.size != Vector2.ZERO:
		left = not room.has_point(Vector2(p.global_position.x, p.global_position.z))
	if left:
		reset()


## Толкнуть на одну клетку вдоль dir (ось x или z). false — занят или упёрся.
func try_push(dir: Vector3) -> bool:
	if busy or locked:
		return false
	var d := SpellRules.snap_axis(dir)
	var dest := position + d * CELL
	if not _free(dest):
		return false
	busy = true
	Audio.play_at("push", global_position, -3.0, 0.85)
	var tw := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_property(self, "position", dest, 0.35).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func():
		busy = false
		moved.emit(global_position))
	return true


## Толчок ветром: до трёх клеток подряд, пока путь свободен.
func on_wind(dir: Vector3, _force: float) -> void:
	if busy or locked:
		return
	var d := SpellRules.snap_axis(dir)
	var steps := 0
	var pos := position
	while steps < 3 and _free(pos + d * CELL):
		pos += d * CELL
		steps += 1
	if steps == 0:
		return
	busy = true
	var dest := pos
	Audio.play_at("push", global_position, -1.0, 0.7)
	var tw := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_property(self, "position", dest, 0.28 * steps).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func():
		busy = false
		moved.emit(global_position))


## Свободна ли точка для ящика: проверка коробкой против мира, врагов и других ящиков (себя исключить).
func _free(pos: Vector3) -> bool:
	if not is_inside_tree():
		return false
	var q := PhysicsShapeQueryParameters3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3.ONE * _size * 0.9
	q.shape = b
	q.transform = Transform3D(Basis.IDENTITY, pos + Vector3.UP * _size * 0.5)
	q.collision_mask = Player.LAYER_WORLD | Player.LAYER_PLAYER     # враг на пути не держит ящик — его отодвинет
	q.exclude = [get_rid()]
	q.margin = 0.0
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func reset() -> void:
	position = home
	busy = false
	reset_physics_interpolation()


func debug_state() -> Dictionary:
	return {"name": str(name), "pos": [snappedf(position.x, 0.01), snappedf(position.y, 0.01), snappedf(position.z, 0.01)], "busy": busy, "locked": locked}

class_name Gate
extends StaticBody3D
## Решётка: опускается (открыта) или поднимается (закрыта). Открывают рычаг, плита, факелы — вызовом open().

signal opened

var is_open := false
var _panel: Node3D
var _height := 3.6
var _col: CollisionShape3D
var _tw: Tween


func setup(title: String, scale: float = 0.9) -> Gate:
	name = title
	collision_layer = Player.LAYER_WORLD
	collision_mask = 0
	_panel = Prop.model("wall_gated.gltf.glb", scale)
	_panel.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # двигает Tween по кадрам экрана
	add_child(_panel)
	_height = 4.05 * scale
	_col = Prop.box_shape(Vector3(4.0 * scale, 4.0 * scale, 0.9 * scale))
	add_child(_col)
	return self


func open() -> void:
	if is_open:
		return
	is_open = true
	Audio.play_at("wall_rise", global_position, -2.0, 0.9)
	Fx.shake(0.2)
	_move_to(-_height, 1.1)
	_tw.tween_callback(func(): _col.set_deferred("disabled", true))
	opened.emit()


## Сразу открыта (без движения и звука) — уровень загружен, а решётку уже открывали.
func open_now() -> void:
	is_open = true
	_panel.position.y = -_height
	_col.disabled = true


func close() -> void:
	if not is_open:
		return
	is_open = false
	_col.set_deferred("disabled", false)
	_move_to(0.0, 0.7)


## Старое движение отменяется: иначе рычаг, дёрнутый дважды, оставил бы закрытую решётку проходимой.
func _move_to(y: float, sec: float) -> void:
	if _tw != null:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_property(_panel, "position:y", y, sec).set_trans(Tween.TRANS_SINE)


func debug_state() -> Dictionary:
	return {"name": str(name), "open": is_open}

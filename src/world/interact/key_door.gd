class_name KeyDoor
extends Interactable
## Дверь, запертая на ключ: E — потратить ключ и открыть, нет ключа — подсказка.

var is_open := false
var id := ""
var item := "key"
var _leaf: Node3D
var _col: CollisionShape3D
var _frame: CollisionShape3D


func setup(title: String, id_: String, scale: float = 0.9, item_: String = "key") -> KeyDoor:
	name = title
	id = id_
	item = item_
	prompt = "Открыть ключом" if item == "key" else "Открыть багровым ключом"
	reach = 2.4
	var m := Prop.model("wall_doorway.glb", scale)
	add_child(m)
	_leaf = Prop.find_mesh(m, "wall_doorway_door")
	_col = Prop.box_shape(Vector3(1.8 * scale, 2.6 * scale, 0.5 * scale))
	add_child(_col)
	for side in [-1.0, 1.0]:
		var c := Prop.box_shape(Vector3(1.0 * scale, 4.0 * scale, 1.0 * scale))
		c.position.x = side * 1.5 * scale
		add_child(c)
	add_child(Prop.box_shape(Vector3(2.0 * scale, 1.2 * scale, 1.0 * scale), 3.4 * scale))
	if Game.has_flag("door_" + id):
		_open_now()
	return self


func can_interact(_p: Player) -> bool:
	return not is_open


func interact(_p: Player) -> void:
	if is_open:
		return
	if not Game.use_item(item):
		Game.toast.emit("Нужен ключ" if item == "key" else "Нужен багровый ключ")
		Audio.play_at("refusal", global_position, -6.0)
		return
	Game.set_flag("door_" + id)
	is_open = true
	Audio.play_at("door_open", global_position, -2.0, 0.9)      # скрип петель (CC0-запись, docs/THIRD_PARTY.md)
	Game.toast.emit("Дверь отперта")
	if _leaf != null:
		create_tween().tween_property(_leaf, "rotation:y", deg_to_rad(-105.0), 0.8).set_trans(Tween.TRANS_SINE)
	get_tree().create_timer(0.35, false).timeout.connect(func(): _col.disabled = true)


func _open_now() -> void:
	is_open = true
	_col.disabled = true
	if _leaf != null:
		_leaf.rotation.y = deg_to_rad(-105.0)


func debug_state() -> Dictionary:
	return {"name": str(name), "open": is_open}

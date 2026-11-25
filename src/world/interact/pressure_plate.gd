class_name PressurePlate
extends Node3D
## Нажимная плита: срабатывает, пока на ней стоит толкаемый ящик (или герой, если allow_player).
## Сигнал changed(нажата). latch — запомнить первое нажатие навсегда.

signal changed(pressed: bool)

var pressed := false
var latch := false
var allow_player := true
var _tile: MeshInstance3D
var _mat: StandardMaterial3D
var _radius := 0.55


func setup(title: String, latch_: bool = false, allow_player_: bool = true) -> PressurePlate:
	name = title
	latch = latch_
	allow_player = allow_player_
	_tile = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.15, 0.12, 1.15)
	_tile.mesh = bm
	_tile.position.y = 0.06
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.62, 0.55, 0.42)
	_mat.roughness = 0.85
	_tile.material_override = _mat
	add_child(_tile)
	return self


func _physics_process(_dt: float) -> void:
	if pressed and latch:
		return
	var on := false
	for n in get_tree().get_nodes_in_group("windable"):
		var b := n as PushBlock
		if b != null and not b.busy and Vector2(b.global_position.x - global_position.x, b.global_position.z - global_position.z).length() < _radius:
			on = true
			if latch:
				b.locked = true
	if allow_player and not on:
		var p := get_tree().get_first_node_in_group("player") as Player
		if p != null and Vector2(p.global_position.x - global_position.x, p.global_position.z - global_position.z).length() < _radius and p.is_on_floor():
			on = true
	if on == pressed:
		return
	pressed = on
	_mat.albedo_color = Color(0.85, 0.72, 0.35) if on else Color(0.62, 0.55, 0.42)
	create_tween().tween_property(_tile, "position:y", 0.0 if on else 0.06, 0.15)
	Audio.play_at("step", global_position, 0.0, 0.7)
	changed.emit(on)


func debug_state() -> Dictionary:
	return {"name": str(name), "pressed": pressed}

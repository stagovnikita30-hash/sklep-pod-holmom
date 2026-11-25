class_name Lever
extends Interactable
## Рычаг: E — переключить; сигнал toggled(включён). Рукоять наклоняется.

signal toggled(on: bool)

var on := false
var _handle: Node3D


func setup(title: String) -> Lever:
	name = title
	prompt = "Дёрнуть рычаг"
	reach = 1.9
	var base := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.5, 0.9, 0.5)
	base.mesh = bm
	base.position.y = 0.45
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.45, 0.45, 0.48)
	stone.roughness = 0.9
	base.material_override = stone
	add_child(base)
	_handle = Node3D.new()
	_handle.position.y = 0.9
	add_child(_handle)
	var rod := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.045
	cm.bottom_radius = 0.045
	cm.height = 0.8
	rod.mesh = cm
	rod.position.y = 0.4
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.3, 0.28, 0.27)
	iron.metallic = 0.6
	iron.roughness = 0.5
	rod.material_override = iron
	_handle.add_child(rod)
	var knob := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.1
	sm.height = 0.2
	knob.mesh = sm
	knob.position.y = 0.82
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.8, 0.22, 0.15)
	knob.material_override = red
	_handle.add_child(knob)
	_handle.rotation.x = deg_to_rad(38.0)
	add_child(Prop.box_shape(Vector3(0.6, 1.2, 0.6)))
	return self


func interact(_p: Player) -> void:
	on = not on
	Audio.play_at("prop", global_position, -3.0, 1.2 if on else 0.9)
	create_tween().tween_property(_handle, "rotation:x", deg_to_rad(-38.0 if on else 38.0), 0.25).set_trans(Tween.TRANS_BACK)
	toggled.emit(on)


func debug_state() -> Dictionary:
	return {"name": str(name), "on": on}

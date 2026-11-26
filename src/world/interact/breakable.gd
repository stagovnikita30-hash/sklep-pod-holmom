class_name Breakable
extends StaticBody3D
## Бочка или ящик: ломается от удара или огня, с шансом оставляет подбираемое (здоровье или ману).

var height := 1.0
var _radius := 0.5
var _broken := false
var drop := ""


func setup(file: String, scale: float, size: Vector3, drop_: String = "") -> Breakable:
	drop = drop_
	height = size.y
	_radius = size.x * 0.5
	collision_layer = Player.LAYER_WORLD
	collision_mask = 0
	add_child(Prop.model(file, scale))
	add_child(Prop.box_shape(size))
	add_to_group("hurtable")
	add_to_group("flammable")
	return self


func hurtbox() -> Dictionary:
	return {"base": global_position, "height": height, "radius": _radius}


func can_be_grabbed() -> bool:
	return false


func is_stunned() -> bool:
	return false


func is_dead() -> bool:
	return _broken


func take_hit(_hit: Dictionary) -> String:
	if _broken:
		return "ignored"
	_break()
	return "hit"


func ignite() -> void:
	if not _broken:
		Fx.fire_burst(get_parent(), global_position + Vector3.UP * 0.5, 1.0)
		_break()


func _break() -> void:
	_broken = true
	remove_from_group("hurtable")
	remove_from_group("flammable")
	Audio.play_at("break_wood", global_position, -1.0, randf_range(0.9, 1.1))
	Fx.shake(0.1)
	var p := Fx._burst(get_parent(), global_position + Vector3.UP * height * 0.5, 22, 0.6, 4.0, 1.0, Color(0.6, 0.42, 0.22), Color(0.4, 0.25, 0.12, 0.0), 0.28)
	p.gravity = Vector3(0, -9.0, 0)
	if drop != "":
		var pk := Pickup.new()
		get_parent().add_child(pk)
		pk.setup(drop, global_position + Vector3.UP * 0.4, 3 if drop == "coin" else 1)
	queue_free()


func debug_state() -> Dictionary:
	return {"name": str(name), "broken": _broken}

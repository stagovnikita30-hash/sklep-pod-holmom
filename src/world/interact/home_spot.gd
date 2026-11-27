class_name HomeSpot
extends Interactable
## Предмет в доме героя: кровать, сундук, стол, доска плотника. E — дело (Home.home_action).

var kind := ""


func setup(title: String, text: String, kind_: String, size: Vector3) -> HomeSpot:
	name = title
	prompt = text
	kind = kind_
	reach = 2.2
	use_time = 0.0
	add_child(Prop.box_shape(size))
	return self


func interact(_p: Player) -> void:
	var lvl := get_parent()
	if lvl != null and lvl.has_method("home_action"):
		lvl.call("home_action", kind)


func debug_state() -> Dictionary:
	return {"name": str(name), "kind": kind}

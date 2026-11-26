class_name Herb
extends Interactable
## Лунная трава: светится голубым, E — сорвать (+1 к вещи moon_herb). Сорванная не вырастает снова (флаг herb_<имя>).

var item := "moon_herb"
var _light: OmniLight3D


func setup(title: String) -> Herb:
	name = title
	prompt = "Сорвать лунную траву"
	reach = 2.0
	use_time = 0.5
	collision_layer = 0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.85, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.4, 0.75, 1.0)
	mat.emission_energy_multiplier = 2.2
	var stem := StandardMaterial3D.new()
	stem.albedo_color = Color(0.2, 0.45, 0.35)
	for i in 5:
		var a := TAU * i / 5.0
		var s := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.015
		cyl.bottom_radius = 0.025
		cyl.height = 0.5
		s.mesh = cyl
		s.material_override = stem
		s.position = Vector3(cos(a) * 0.12, 0.25, sin(a) * 0.12)
		s.rotation = Vector3(sin(a) * 0.25, 0.0, -cos(a) * 0.25)
		add_child(s)
		var bud := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.07
		sp.height = 0.14
		bud.mesh = sp
		bud.material_override = mat
		bud.position = Vector3(cos(a) * 0.2, 0.52, sin(a) * 0.2)
		add_child(bud)
	_light = OmniLight3D.new()
	_light.light_bake_mode = Light3D.BAKE_DISABLED
	_light.light_color = Color(0.5, 0.8, 1.0)
	_light.light_energy = 1.2
	_light.omni_range = 3.5
	_light.position.y = 0.6
	add_child(_light)
	return self


func interact(_p: Player) -> void:
	Game.add_item(item)
	Game.set_flag("herb_" + str(name))
	Audio.play_at("win", global_position, -8.0, 1.4)
	Game.toast.emit("Лунная трава: %d из 3" % Game.item_count(item))
	Fx.heal_burst(get_parent(), global_position + Vector3.UP * 0.4)
	queue_free()


func debug_state() -> Dictionary:
	return {"name": str(name)}

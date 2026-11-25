class_name Torch
extends StaticBody3D
## Факел: зажигается огнём (группа flammable), гаснет от ветра (группа windable).
## Сигнал lit_changed — для головоломок «зажги все факелы».

signal lit_changed(lit: bool)

var lit := false
var _unlit: Node3D
var _lit: Node3D
var _light: OmniLight3D
var _flame: CPUParticles3D


func setup(title: String, start_lit: bool = false, scale: float = 1.6) -> Torch:
	name = title
	collision_layer = Player.LAYER_WORLD
	collision_mask = 0
	_unlit = Prop.model("torch.gltf.glb", scale)
	_lit = Prop.model("torch_lit.gltf.glb", scale)
	_unlit.position.y = 0.4 * scale
	_lit.position.y = 0.4 * scale
	add_child(_unlit)
	add_child(_lit)
	add_child(Prop.box_shape(Vector3(0.5, 1.6, 0.5)))
	_light = OmniLight3D.new()
	_light.light_bake_mode = Light3D.BAKE_DISABLED   # мимо SDFGI: дешевле и без вспышек-артефактов
	_light.light_color = Color(1.0, 0.66, 0.3)
	_light.light_energy = 2.5
	_light.omni_range = 8.0
	_light.position.y = 1.7
	add_child(_light)
	_flame = Fx.fire_trail()
	_flame.position.y = 1.65
	_flame.amount = 18
	_flame.emitting = false
	add_child(_flame)
	add_to_group("flammable")
	add_to_group("windable")
	_show(start_lit)
	return self


func _show(v: bool) -> void:
	lit = v
	_unlit.visible = not v
	_lit.visible = v
	_light.visible = v
	_flame.emitting = v


func ignite() -> void:
	if lit:
		return
	_show(true)
	Audio.play_at("magic_fire", global_position, -6.0, 1.2)
	lit_changed.emit(true)


func extinguish() -> void:
	if not lit:
		return
	_show(false)
	Audio.play_at("fizzle", global_position, -6.0, 1.0)
	lit_changed.emit(false)


func on_wind(_dir: Vector3, _force: float) -> void:
	extinguish()


func debug_state() -> Dictionary:
	return {"name": str(name), "lit": lit}

class_name RestPoint
extends Interactable
## Место отдыха — жаровня: E — здоровье и мана полные, отсюда герой продолжит после гибели.

var lit := false
var _light: OmniLight3D
var _flame: CPUParticles3D


func setup(title: String) -> RestPoint:
	name = title
	prompt = "Отдохнуть"
	reach = 2.2
	use_time = 0.5
	var m := Prop.model("pillar.gltf.glb", 0.55)
	m.scale = Vector3(0.75, 0.22, 0.75)
	add_child(m)
	var bowl := Prop.model("torch_lit.gltf.glb", 1.8)
	bowl.position.y = 1.1
	add_child(bowl)
	add_child(Prop.box_shape(Vector3(1.0, 1.3, 1.0)))
	_light = OmniLight3D.new()
	_light.light_bake_mode = Light3D.BAKE_DISABLED
	_light.light_color = Color(0.5, 0.75, 1.0)
	_light.light_energy = 0.45
	_light.light_specular = 0.2
	_light.omni_range = 6.5
	_light.position.y = 2.5
	add_child(_light)
	_flame = Fx.fire_trail()
	_flame.position.y = 1.75
	_flame.amount = 22
	_flame.color_ramp = Fx._ramp(Color(0.5, 0.8, 1.0, 0.9), Color(0.15, 0.3, 0.9, 0.0))
	add_child(_flame)
	return self


## Свет сдвинуть к середине комнаты (в углу лампа засвечивает соседние стены). to — точка в мире.
func light_toward(to: Vector3, most: float = 1.4) -> void:
	var d := to - global_position
	d.y = 0.0
	_light.position = Vector3.UP * _light.position.y + (d.limit_length(most)).rotated(Vector3.UP, -global_rotation.y)


func interact(p: Player) -> void:
	p.hp = p.max_hp
	p.hp_changed.emit(p.hp, p.max_hp)
	p._give_mana(99.0)
	lit = true
	var lvl := get_parent() as Level
	if lvl != null:
		lvl.set_respawn(p.global_position, p.facing_yaw)
	Fx.heal_burst(get_parent(), p.global_position + Vector3.UP * 0.9)
	Audio.play_at("heal", global_position, -2.0, 0.9)
	create_tween().tween_property(_light, "light_energy", 1.0, 0.4)
	Game.toast.emit("Ты отдохнул. Если падёшь — очнёшься здесь")


func debug_state() -> Dictionary:
	return {"name": str(name), "lit": lit}

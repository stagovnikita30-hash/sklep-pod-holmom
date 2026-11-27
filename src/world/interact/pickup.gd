class_name Pickup
extends Node3D
## Подбираемое: сердце (здоровье +1), мана (+3), ключ, монеты и кристаллы (amount; кристаллы меняют в гильдии).
## Качается, крутится; касание героя — подобрать. Монеты и кристаллы в паре метров сами подлетают к герою.

var kind := "heart"
var amount := 1
var _t := 0.0
var _taken := false
var _base := Vector3.ZERO


func setup(kind_: String, pos: Vector3, n: int = 1) -> Pickup:
	kind = kind_
	amount = n
	_base = pos
	global_position = pos
	reset_physics_interpolation()
	match kind:
		"key":
			add_child(Prop.model("key.gltf.glb", 0.7))
		"coin":
			add_child(Prop.model("coin_stack_small.gltf.glb" if amount < 6 else "coin_stack_medium.gltf.glb", 0.9))
		"crystal":
			var g := _gem(Color(0.72, 0.35, 1.0))
			g.scale = Vector3(0.8, 1.25, 0.8)
			add_child(g)
		_:
			add_child(_gem(Color(1.0, 0.25, 0.28) if kind == "heart" else Color(0.3, 0.6, 1.0)))
	return self


## Самоцвет (сердце — красный, мана — синий): восьмигранник с лёгким свечением.
func _gem(col: Color) -> Node3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.22
	sm.height = 0.5
	sm.radial_segments = 4
	sm.rings = 2
	mi.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 1.5
	mat.roughness = 0.2
	mi.material_override = mat
	return mi


func _physics_process(dt: float) -> void:
	_t += dt
	position.y = _base.y + sin(_t * 3.0) * 0.12 + 0.35
	rotation.y += dt * 2.0
	if _taken:
		return
	var p := get_tree().get_first_node_in_group("player") as Player
	if p != null and kind in ["coin", "crystal"] and _t > 0.5 and p.global_position.distance_to(global_position) < 3.2:
		_base = _base.move_toward(p.global_position, 7.0 * dt)       # монеты сами летят к герою
	if p == null or p.global_position.distance_to(global_position) > 1.15 or _t < 0.4:
		return
	_taken = true
	match kind:
		"heart":
			p.heal(1)
		"mana":
			p._give_mana(3.0)
		"key":
			Game.add_item("key")
			Game.toast.emit("Ключ!")
		"coin":
			Game.add_item("coin", amount)
			Fx.float_text(get_parent(), global_position + Vector3.UP * 0.8, "+%d" % amount, Color(1.0, 0.85, 0.3))
		"crystal":
			Game.add_item("crystal", amount)
			Fx.float_text(get_parent(), global_position + Vector3.UP * 0.8, "+%d" % amount, Color(0.82, 0.55, 1.0))
	Audio.play_at("ui_click", global_position, -3.0, 1.4)
	Fx.heal_burst(get_parent(), global_position) if kind == "heart" else Fx.spark(get_parent(), global_position, "tell")
	queue_free()

class_name TrainingDummy
extends StaticBody3D
## Манекен для арены: модель врага-заглушки в стойке. Цель для захвата и для отработки ударов:
## принимает удары (вздрагивает, искры, звук), не умирает и не отвечает. Считает попадания.

var view: ActorView
var height := 1.7
var hits := 0
var _radius := 0.35


func setup(model_path: String, h: float, title: String) -> TrainingDummy:
	name = title
	height = h
	collision_layer = Player.LAYER_ACTORS
	collision_mask = 0
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	_radius = clampf(h * 0.2, 0.3, 0.8)
	cap.radius = _radius
	cap.height = maxf(h, cap.radius * 2.0)
	col.shape = cap
	col.position.y = cap.height * 0.5
	add_child(col)
	view = ActorView.new()
	add_child(view)
	view.setup(model_path, h, 180.0)
	view.show_items([])   # у готовых моделей в руках сразу несколько предметов — убираем
	if view.has_clip("Sword_Idle"):
		view.play("Sword_Idle", 0.0)
	add_to_group("lock_target")
	add_to_group("hurtable")
	return self


func lock_point() -> Vector3:
	return global_position + Vector3.UP * height * 0.72


func hurtbox() -> Dictionary:
	return {"base": global_position, "height": height, "radius": _radius}


func take_hit(hit: Dictionary) -> String:
	hits += 1
	Fx.spark(get_parent(), hit.get("pos", global_position + Vector3.UP), "hit")
	Audio.play_at("hit_wall", global_position, -4.0, randf_range(0.8, 0.95))
	view.restart("Hit_Chest", 0.04, 1.0)
	var tw := create_tween()
	tw.tween_interval(0.35)
	tw.tween_callback(func(): view.play("Sword_Idle", 0.2))
	return "hit"


func debug_state() -> Dictionary:
	return {"name": str(name), "hits": hits}


func is_stunned() -> bool:
	return false


func can_be_grabbed() -> bool:
	return false

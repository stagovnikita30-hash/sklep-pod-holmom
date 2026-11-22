class_name TrainingDummy
extends StaticBody3D
## Манекен для арены: модель врага-заглушки стоит в стойке и годится как цель для захвата.
## На этапе 2 его сменят настоящие враги.

var view: ActorView
var height := 1.7


func setup(model_path: String, h: float, title: String) -> TrainingDummy:
	name = title
	height = h
	collision_layer = Player.LAYER_ACTORS
	collision_mask = 0
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = clampf(h * 0.2, 0.3, 0.8)
	cap.height = maxf(h, cap.radius * 2.0)
	col.shape = cap
	col.position.y = cap.height * 0.5
	add_child(col)
	view = ActorView.new()
	add_child(view)
	view.setup(model_path, h, 180.0)   # модели из старого конвейера смотрят на +Z
	if view.has_clip("Sword_Idle"):
		view.play("Sword_Idle", 0.0)
	add_to_group("lock_target")
	return self


func lock_point() -> Vector3:
	return global_position + Vector3.UP * height * 0.72

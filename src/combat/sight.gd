class_name Sight
extends RefCounted
## Прямая видимость для ударов и взрывов: стена между бьющим и целью гасит удар.
## Сама цель и бьющий лучу не мешают (бочка и факел — тоже «мир»).


static func clear(world: World3D, from: Vector3, to: Vector3, ignore: Array = []) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to, Player.LAYER_WORLD)
	var rids: Array[RID] = []
	for n in ignore:
		if n is CollisionObject3D:
			rids.append((n as CollisionObject3D).get_rid())
	q.exclude = rids
	q.hit_from_inside = true
	return world.direct_space_state.intersect_ray(q).is_empty()


## Достаёт ли удар из точки from до цели с hurtbox (середина тела).
static func reaches(from: Vector3, target: Node3D, by: Node = null) -> bool:
	var hb: Dictionary = target.call("hurtbox")
	return clear(target.get_world_3d(), from, hb["base"] + Vector3.UP * float(hb["height"]) * 0.6, [target, by])

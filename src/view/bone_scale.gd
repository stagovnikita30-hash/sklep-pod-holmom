class_name BoneScale
extends SkeletonModifier3D
## После анимации меняет масштаб отдельных костей. scales: имя кости → множитель.
## - число (например 0.72): кость и всё, что ниже по иерархии, масштабируется целиком (так уменьшают голову или растят огра);
## - [x, y, z]: только сама кость, в её собственных осях (у таза, спины и груди KayKit X — вбок, Z — вперёд). Дети сохраняют
##   свою форму, но их начало сдвигается вместе с костью: узкая грудь сводит плечи, узкий таз сводит ноги.
##   Так худеет корпус, а руки, голова и ноги остаются прежними (GAME_BIBLE.md §3.1).
## Масштаб задаётся с нуля каждый кадр, поэтому не накапливается.

var scales := {}


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	# сначала целые множители (они задают масштаб позы), потом [x, y, z] — те правят базис, в т. ч. у детей
	for bone in scales.keys():
		var v0 = scales[bone]
		if not (v0 is Array or v0 is PackedFloat32Array):
			var i0 := sk.find_bone(bone)
			if i0 >= 0:
				sk.set_bone_pose_scale(i0, Vector3.ONE * float(v0))
	for bone in scales.keys():
		var i := sk.find_bone(bone)
		if i < 0:
			continue
		var v = scales[bone]
		if v is Array or v is PackedFloat32Array:
			var s := Vector3(float(v[0]), float(v[1]), float(v[2]))
			var p := sk.get_bone_pose(i)
			p.basis = p.basis * Basis.from_scale(s)
			sk.set_bone_pose(i, p)
			var inv := Basis.from_scale(Vector3(1.0 / s.x, 1.0 / s.y, 1.0 / s.z))
			for c in sk.get_bone_children(i):
				var pc := sk.get_bone_pose(c)
				pc.basis = inv * pc.basis
				sk.set_bone_pose(c, pc)
	# длиннее ноги — выше таз, чтобы ступни остались на земле (по левой ноге: бедро + голень, прибавка по Y)
	var lift := _leg_lift(sk, "upperleg.l") + _leg_lift(sk, "lowerleg.l")
	if lift != 0.0:
		var h := sk.find_bone("hips")
		if h >= 0:
			var ph := sk.get_bone_pose(h)
			ph.origin.y += lift
			sk.set_bone_pose(h, ph)


## Прибавка длины кости при масштабе [x, y, z] по Y: длина кости — расстояние до её ребёнка в покое.
func _leg_lift(sk: Skeleton3D, bone: String) -> float:
	var v = scales.get(bone)
	if not (v is Array or v is PackedFloat32Array):
		return 0.0
	var i := sk.find_bone(bone)
	if i < 0:
		return 0.0
	var kids := sk.get_bone_children(i)
	if kids.is_empty():
		return 0.0
	return sk.get_bone_rest(kids[0]).origin.length() * (float(v[1]) - 1.0)

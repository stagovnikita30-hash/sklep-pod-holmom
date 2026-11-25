class_name BoneScale
extends SkeletonModifier3D
## После анимации меняет масштаб отдельных костей (например, уменьшить «мультяшную» голову).
## scales: имя кости → множитель. Масштаб задаётся с нуля каждый кадр, поэтому не накапливается.

var scales := {}


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for bone in scales.keys():
		var i := sk.find_bone(bone)
		if i >= 0:
			sk.set_bone_pose_scale(i, Vector3.ONE * float(scales[bone]))

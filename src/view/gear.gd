class_name Gear
extends RefCounted
## Снаряжение-заглушки из примитивов: меч в правой руке, круглый щит на левом предплечье.
## Модели старого конвейера держат в правой руке свой предмет (кость weapon_r): его можно спрятать,
## сжав кость, а направление «куда смотрит клинок» взять по вершинам этого предмета.


## Спрятать предмет, привязанный к кости (сжать кость почти в точку). Клипы масштаб не трогают.
static func hide_bone(view: ActorView, bone: String) -> void:
	if view.skeleton == null:
		return
	var i := view.skeleton.find_bone(bone)
	if i >= 0:
		view.skeleton.set_bone_pose_scale(i, Vector3.ONE * 0.001)


## Меч в правой руке. Клинок — вдоль прежнего предмета в руке (или вперёд от кулака, если предмета нет).
static func attach_sword(view: ActorView) -> Node3D:
	var sk := view.skeleton
	if sk == null or sk.find_bone("hand_r") < 0:
		return null
	var hand_rest := sk.get_bone_global_rest(sk.find_bone("hand_r"))
	var dir := weapon_dir(sk, "weapon_r")
	var grip := hand_rest.origin
	var wi := sk.find_bone("weapon_r")
	if wi >= 0:
		grip = sk.get_bone_global_rest(wi).origin
	var att := BoneAttachment3D.new()
	att.bone_name = "hand_r"
	att.name = "SwordMount"
	sk.add_child(att)
	var s := 1.0 / maxf(0.001, view.model.scale.x)
	var sword := _sword_mesh(s)
	# в осях кисти: клинок вдоль dir, рукоять в точке хвата
	var local_dir := (hand_rest.basis.inverse() * dir).normalized()
	var local_grip := hand_rest.affine_inverse() * grip
	sword.transform = Transform3D(_basis_y_to(local_dir), local_grip)
	att.add_child(sword)
	return sword


## Щит на левом предплечье: лицевая сторона — туда, куда в позе покоя смотрит тыльная сторона руки (вверх).
static func attach_shield(view: ActorView) -> Node3D:
	var sk := view.skeleton
	if sk == null or sk.find_bone("lowerarm_l") < 0 or sk.find_bone("hand_l") < 0:
		return null
	var la := sk.find_bone("lowerarm_l")
	var rest := sk.get_bone_global_rest(la)
	var hand := sk.get_bone_global_rest(sk.find_bone("hand_l")).origin
	var mid := rest.origin.lerp(hand, 0.55)
	var att := BoneAttachment3D.new()
	att.bone_name = "lowerarm_l"
	att.name = "ShieldMount"
	sk.add_child(att)
	var s := 1.0 / maxf(0.001, view.model.scale.x)
	var shield := _shield_mesh(s)
	var normal := (rest.basis.inverse() * Vector3.UP).normalized()
	var local_mid := rest.affine_inverse() * (mid + Vector3.UP * 0.035)
	shield.transform = Transform3D(_basis_y_to(normal), local_mid)
	att.add_child(shield)
	return shield


## Направление предмета кости в пространстве скелета: от головы кости к центру вершин, привязанных к ней.
static func weapon_dir(skel: Skeleton3D, bone: String) -> Vector3:
	for mi in skel.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.skin == null or m.mesh == null:
			continue
		var bind := -1
		for b in m.skin.get_bind_count():
			if m.skin.get_bind_name(b) == bone:
				bind = b
		if bind < 0:
			continue
		var head: Vector3 = m.skin.get_bind_pose(bind).affine_inverse().origin
		var acc := Vector3.ZERO
		var n := 0
		for si in m.mesh.get_surface_count():
			var arr := m.mesh.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bs: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			var k := bs.size() / maxi(1, vs.size())
			for vi in range(0, vs.size(), 3):
				for j in k:
					if bs[vi * k + j] == bind and ws[vi * k + j] > 0.9:
						acc += vs[vi]
						n += 1
		if n > 20:
			var d := acc / n - head
			if d.length() > 0.001:
				return d.normalized()
	return Vector3.FORWARD


static func _basis_y_to(dir: Vector3) -> Basis:
	var y := dir.normalized()
	var ref := Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var x := ref.cross(y).normalized()
	var z := x.cross(y).normalized()
	return Basis(x, y, z)


static func _mat(c: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	return m


## Меч: рукоять вниз от хвата, гарда, клинок вверх по оси Y. s — поправка на масштаб модели.
static func _sword_mesh(s: float) -> Node3D:
	var root := Node3D.new()
	root.name = "Sword"
	var steel := _mat(Color(0.78, 0.8, 0.84), 0.85, 0.28)
	var leather := _mat(Color(0.3, 0.18, 0.1), 0.0, 0.8)
	var brass := _mat(Color(0.72, 0.56, 0.25), 0.8, 0.35)
	var parts := [
		[Vector3(0.035, 0.16, 0.035), Vector3(0, -0.02, 0), leather],
		[Vector3(0.2, 0.035, 0.05), Vector3(0, 0.07, 0), brass],
		[Vector3(0.055, 0.78, 0.016), Vector3(0, 0.47, 0), steel],
		[Vector3(0.05, 0.05, 0.05), Vector3(0, -0.11, 0), brass],
	]
	for p in parts:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = (p[0] as Vector3) * s
		mi.mesh = bm
		mi.material_override = p[2]
		mi.position = (p[1] as Vector3) * s
		root.add_child(mi)
	var tip := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(0.055, 0.1, 0.016) * s
	tip.mesh = pm
	tip.material_override = steel
	tip.position = Vector3(0, 0.91, 0) * s
	root.add_child(tip)
	return root


## Круглый щит: диск по оси Y с умбоном и ободом.
static func _shield_mesh(s: float) -> Node3D:
	var root := Node3D.new()
	root.name = "Shield"
	var wood := _mat(Color(0.45, 0.28, 0.14), 0.0, 0.75)
	var iron := _mat(Color(0.55, 0.55, 0.58), 0.8, 0.4)
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.3 * s
	cm.bottom_radius = 0.3 * s
	cm.height = 0.04 * s
	cm.radial_segments = 20
	disc.mesh = cm
	disc.material_override = wood
	root.add_child(disc)
	var rim := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.28 * s
	tm.outer_radius = 0.32 * s
	rim.mesh = tm
	rim.material_override = iron
	root.add_child(rim)
	var boss := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.07 * s
	sm.height = 0.07 * s
	boss.mesh = sm
	boss.material_override = iron
	boss.position = Vector3(0, 0.03, 0) * s
	root.add_child(boss)
	return root

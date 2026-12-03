class_name CharRig
extends RefCounted
## Тело своего конвейера (CHARACTER_PIPELINE.md): профиль из data/characters/profiles.json → скелет и клипы в игре.
##
## Скелет — те же имена и те же ОСИ костей, что у KayKit Rig_Medium (все модели KayKit, CC0), но свои длины звеньев.
## Поэтому поворотные дорожки клипов KayKit подходят новому телу как есть; меняются только позиции:
## постоянные позиции (плечо, бедро, слот руки) берутся у нас, движение таза масштабируется по высоте таза.
## Меш (Blender, tools/blender/gen_blockout.py) смоделирован вокруг суставов из joints(); здесь кожа
## перепривязывается к нашим позам покоя (bind = обратная глобальная поза покоя кости), так что оси костей
## из Blender не важны — важны только положения суставов.
##
## В игре тело — путь «char:<id>» вместо .glb (ActorView.setup, player.json → model, looks.json → base).

const PROFILES := "res://data/characters/profiles.json"
## Кости нашего скелета (без IK-костей KayKit: клипы их не используют для меша).
const BONES := ["root", "hips", "spine", "chest", "head",
	"upperarm.l", "lowerarm.l", "wrist.l", "hand.l", "handslot.l",
	"upperarm.r", "lowerarm.r", "wrist.r", "hand.r", "handslot.r",
	"upperleg.l", "lowerleg.l", "foot.l", "toes.l",
	"upperleg.r", "lowerleg.r", "foot.r", "toes.r"]

static var _profiles := {}
static var _ref := {}        # путь скелета-образца → {name: {"parent", "rest": Transform3D}}
static var _libs := {}       # id → AnimationLibrary (клипы перенесены один раз на тело)


static func profiles() -> Dictionary:
	if _profiles.is_empty():
		var t := FileAccess.get_file_as_string(PROFILES)
		var parsed = JSON.parse_string(t) if t != "" else null
		_profiles = parsed if parsed is Dictionary else {}
	return _profiles


static func profile(id: String) -> Dictionary:
	var p = profiles().get(id, {})
	return p if p is Dictionary else {}


## Позы покоя скелета-образца KayKit: имя → {"parent": имя, "rest": локальная поза}.
static func ref_rest(path: String = "") -> Dictionary:
	if path == "":
		path = str(profiles().get("_ref_skeleton", "res://assets/kaykit/skeletons/characters/Skeleton_Warrior.glb"))
	if _ref.has(path):
		return _ref[path]
	var out := {}
	if ResourceLoader.exists(path):
		var inst := (load(path) as PackedScene).instantiate()
		var sk := _find(inst, "Skeleton3D") as Skeleton3D
		if sk != null:
			for i in sk.get_bone_count():
				var p := sk.get_bone_parent(i)
				out[sk.get_bone_name(i)] = {"parent": sk.get_bone_name(p) if p >= 0 else "", "rest": sk.get_bone_rest(i)}
		inst.free()
	_ref[path] = out
	return out


## Суставы тела по профилю: имя кости → {"parent", "local": Transform3D, "global": Transform3D}.
## Оси (basis) — как у образца; смещения — свои длины вдоль тех же направлений.
static func joints(sk: Dictionary, ref: Dictionary) -> Dictionary:
	var out := {}
	for b in BONES:
		if not ref.has(b):
			continue
		var r: Dictionary = ref[b]
		var rest: Transform3D = r["rest"]
		var o := _offset(b, rest.origin, sk)
		var local := Transform3D(rest.basis, o)
		var par := str(r["parent"])
		var g := local
		if par != "" and out.has(par):
			g = (out[par]["global"] as Transform3D) * local
		out[b] = {"parent": par, "local": local, "global": g}
	return out


static func _offset(bone: String, ref_o: Vector3, sk: Dictionary) -> Vector3:
	var side := 1.0 if bone.ends_with(".l") else -1.0
	var base := bone.get_slice(".", 0)
	var dir := ref_o.normalized() if ref_o.length() > 0.0001 else Vector3.UP
	match base:
		"root":
			return Vector3.ZERO
		"hips":
			return Vector3(0.0, float(sk.get("hips_y", 0.5)), 0.0)
		"spine":
			return dir * float(sk.get("spine", 0.15))
		"chest":
			return dir * float(sk.get("chest", 0.23))
		"head":
			return dir * float(sk.get("neck", 0.2))
		"upperarm":
			var s: Array = sk.get("shoulder", [0.18, 0.15])
			return Vector3(side * float(s[0]), float(s[1]), ref_o.z)
		"lowerarm":
			return dir * float(sk.get("upperarm", 0.2))
		"wrist":
			return dir * float(sk.get("forearm", 0.18))
		"hand":
			return dir * float(sk.get("hand", 0.05))
		"handslot":
			return ref_o * (float(sk.get("hand", 0.05)) / 0.074)
		"upperleg":
			var h: Array = sk.get("hip", [0.09, 0.1])
			return Vector3(side * float(h[0]), float(h[1]), ref_o.z)
		"lowerleg":
			return dir * float(sk.get("thigh", 0.27))
		"foot":
			return dir * float(sk.get("shin", 0.25))
		"toes":
			return ref_o * float(sk.get("foot", 0.62))
	return ref_o


## Готовая модель тела: узел с Skeleton3D, мешем, предметами в руках и AnimationPlayer со всеми клипами.
## null — нет профиля или .glb (сначала tools/build_characters.ps1).
static func instantiate(id: String) -> Node3D:
	var pr := profile(id)
	var path := str(pr.get("glb", ""))
	if pr.is_empty() or not ResourceLoader.exists(path):
		push_error("Нет тела «%s» (%s) — собрать: tools/build_characters.ps1" % [id, path])
		return null
	var model := (load(path) as PackedScene).instantiate() as Node3D
	model.name = "Body_" + id
	var sk := _find(model, "Skeleton3D") as Skeleton3D
	if sk == null:
		return model
	var ref := ref_rest()
	var j := joints(pr.get("skeleton", {}), ref)
	apply_rest(sk, j)
	_attach_items(sk, pr.get("items", []))
	var ap := AnimationPlayer.new()
	ap.name = "AnimationPlayer"
	model.add_child(ap)
	ap.root_node = ap.get_path_to(model)
	var lib := library(id, sk, model.get_path_to(sk), pr, ref, j)
	if lib != null:
		ap.add_animation_library("", lib)
	return model


## Позы покоя из joints(); кожа всех мешей — к новым позам.
static func apply_rest(sk: Skeleton3D, j: Dictionary) -> void:
	for i in sk.get_bone_count():
		var nm := sk.get_bone_name(i)
		if j.has(nm):
			sk.set_bone_rest(i, j[nm]["local"])
	sk.reset_bone_poses()
	for mi in sk.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.skin == null:
			continue
		var skin := m.skin.duplicate() as Skin
		for b in skin.get_bind_count():
			var bn := str(skin.get_bind_name(b))
			var bi := sk.find_bone(bn) if bn != "" else skin.get_bind_bone(b)
			if bi < 0:
				continue
			skin.set_bind_pose(b, sk.get_bone_global_rest(bi).affine_inverse())
		m.skin = skin


## Клипы образцов (KayKit) на наше тело. Поворотные дорожки — как есть (оси костей совпадают);
## позиции: таз — движение относительно покоя × (наш таз / таз образца); остальные постоянные позиции и масштабы
## убираются (у кости остаётся наша поза покоя); дорожки костей, которых у нас нет (IK), — тоже.
static func library(id: String, sk: Skeleton3D, sk_path: NodePath, pr: Dictionary, ref: Dictionary, j: Dictionary) -> AnimationLibrary:
	if _libs.has(id):
		return _libs[id]
	var out := AnimationLibrary.new()
	var hips_ref: Vector3 = (ref.get("hips", {}).get("rest", Transform3D()) as Transform3D).origin
	var hips_ours: Vector3 = (j.get("hips", {}).get("local", Transform3D()) as Transform3D).origin
	var k := hips_ours.y / maxf(0.001, hips_ref.y)
	for src_path in pr.get("anim_sources", []):
		if not ResourceLoader.exists(str(src_path)):
			continue
		var inst := (load(str(src_path)) as PackedScene).instantiate()
		var ap := _find(inst, "AnimationPlayer") as AnimationPlayer
		if ap == null:
			inst.free()
			continue
		for an in ap.get_animation_list():
			var short := str(an).get_slice("/", str(an).get_slice_count("/") - 1)
			if out.has_animation(short):
				continue
			var a := ap.get_animation(an).duplicate(true) as Animation
			for t in range(a.get_track_count() - 1, -1, -1):
				var bone := str(a.track_get_path(t).get_concatenated_subnames())
				var typ := a.track_get_type(t)
				if bone == "" or sk.find_bone(bone) < 0 or typ == Animation.TYPE_SCALE_3D:
					a.remove_track(t)
					continue
				if typ == Animation.TYPE_POSITION_3D:
					if bone != "hips":
						a.remove_track(t)
						continue
					for kk in a.track_get_key_count(t):
						var v: Vector3 = a.track_get_key_value(t, kk)
						a.track_set_key_value(t, kk, hips_ours + (v - hips_ref) * k)
				a.track_set_path(t, NodePath(str(sk_path) + ":" + bone))
			out.add_animation(short, a)
		inst.free()
	_libs[id] = out
	return out


## Мечи, щиты, топоры из CC0-моделей KayKit — в слоты рук. src — .glb/.gltf; node — имя узла внутри (пусто — весь файл).
static func _attach_items(sk: Skeleton3D, items: Array) -> void:
	for it in items:
		var d: Dictionary = it
		var src := str(d.get("src", ""))
		if not ResourceLoader.exists(src):
			continue
		var bone := str(d.get("slot", "handslot.r"))
		if sk.find_bone(bone) < 0:
			continue
		var inst := (load(src) as PackedScene).instantiate() as Node3D
		var node: Node3D = inst
		var want := str(d.get("node", ""))
		if want != "":
			node = inst.find_child(want, true, false) as Node3D
			if node == null:
				inst.free()
				continue
			node.get_parent().remove_child(node)
			inst.free()
		node.name = want if want != "" else src.get_file().get_basename()
		node.transform = Transform3D.IDENTITY
		node.scale = Vector3.ONE * float(d.get("scale", 1.0))
		var att: BoneAttachment3D = sk.get_node_or_null(bone.replace(".", "_")) as BoneAttachment3D
		if att == null:
			att = BoneAttachment3D.new()
			att.name = bone.replace(".", "_")
			att.bone_name = bone
			sk.add_child(att)
		att.add_child(node)


## Мера «грузности» (GAME_BIBLE §3.1): ширина корпуса / высота от пола до основания шеи.
## Корпус — вершины, у которых главный вес на тазе, спине или груди (без рук, ног, головы и предметов).
static func torso_ratio(model: Node3D) -> float:
	var sk := _find(model, "Skeleton3D") as Skeleton3D
	if sk == null:
		return 0.0
	var torso := ["hips", "spine", "chest"]
	var lo := INF
	var hi := -INF
	for mi in sk.find_children("*", "MeshInstance3D", false, false):
		var m := mi as MeshInstance3D
		if m.mesh == null or m.skin == null:
			continue
		for s in m.mesh.get_surface_count():
			var arr := m.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bones = arr[Mesh.ARRAY_BONES]
			var weights = arr[Mesh.ARRAY_WEIGHTS]
			if bones == null or weights == null:
				continue
			var per := (bones as Array).size() / maxi(1, verts.size()) if bones is Array else (bones as PackedInt32Array).size() / maxi(1, verts.size())
			for v in verts.size():
				var best := -1
				var bw := 0.0
				for c in per:
					var w: float = weights[v * per + c]
					if w > bw:
						bw = w
						best = int(bones[v * per + c])
				if best < 0:
					continue
				var bind_bone := m.skin.get_bind_bone(best)
				var bn := str(m.skin.get_bind_name(best))
				var nm := bn if bn != "" else (sk.get_bone_name(bind_bone) if bind_bone >= 0 else "")
				if nm in torso:
					lo = minf(lo, verts[v].x)
					hi = maxf(hi, verts[v].x)
	var neck := sk.get_bone_global_rest(sk.find_bone("head")).origin.y if sk.find_bone("head") >= 0 else 1.0
	return (hi - lo) / maxf(0.001, neck) if hi > lo else 0.0


static func _find(n: Node, cls: String) -> Node:
	if n.is_class(cls):
		return n
	for c in n.get_children():
		var r := _find(c, cls)
		if r != null:
			return r
	return null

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
static var _scenes := {}     # id → PackedScene тел из profiles.json → _keep_loaded (враги, что появляются посреди боя)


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
	var ps: PackedScene = _scenes.get(id, null)
	if ps == null:
		ps = load(path) as PackedScene
		if id in profiles().get("_keep_loaded", []):
			_scenes[id] = ps
	var model := ps.instantiate() as Node3D
	model.name = "Body_" + id
	var sk := _find(model, "Skeleton3D") as Skeleton3D
	if sk == null:
		return model
	var ref := ref_rest()
	var j: Dictionary
	if str(pr.get("rig", "")) == "apose":
		j = apply_rest_apose(sk, ref)
	else:
		j = joints(pr.get("skeleton", {}), ref)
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


## Звенья рук и ног: при переходе из позы модели (A-поза) в позу покоя KayKit (T-поза) они поворачиваются вокруг
## своего сустава; корпус и голова остаются как есть.
const LIMB_ROOTS := ["upperarm.l", "upperarm.r", "upperleg.l", "upperleg.r"]
const CHAIN_CHILD := {"upperarm.l": "lowerarm.l", "lowerarm.l": "wrist.l", "wrist.l": "hand.l", "hand.l": "handslot.l",
	"upperarm.r": "lowerarm.r", "lowerarm.r": "wrist.r", "wrist.r": "hand.r", "hand.r": "handslot.r",
	"upperleg.l": "lowerleg.l", "lowerleg.l": "foot.l", "foot.l": "toes.l",
	"upperleg.r": "lowerleg.r", "lowerleg.r": "foot.r", "foot.r": "toes.r"}


## Модель капитана со скелетом в своей позе (руки вниз; tools/blender/rig_custom_char.py). Покой скелета — поза KayKit
## (оси костей образца, свои длины звеньев, руки и ноги повёрнуты в направлениях образца); кожа привязана так, что
## в покое руки поднимаются в T-позу, а клипы KayKit (повороты — абсолютные) играют на ней как на образце.
## Поворот звена R: от направления в модели к направлению образца, накопительно по цепочке (без лишнего скручивания).
## Возвращает суставы в формате joints() (для переноса клипов: высота таза).
static func apply_rest_apose(sk: Skeleton3D, ref: Dictionary) -> Dictionary:
	var pos_a := {}
	for i in sk.get_bone_count():
		pos_a[sk.get_bone_name(i)] = sk.get_bone_global_rest(i).origin
	var gk := {}      # глобальные оси образца
	for b in BONES:
		if not ref.has(b):
			continue
		var par := str(ref[b]["parent"])
		var lb: Basis = (ref[b]["rest"] as Transform3D).basis
		gk[b] = (gk[par] as Basis) * lb if gk.has(par) else lb
	var pos_t := {}
	var rot := {}     # Basis: поворот из позы модели в позу образца
	for b in BONES:
		if not pos_a.has(b) or not ref.has(b):
			continue
		var par := str(ref[b]["parent"])
		var prot: Basis = rot.get(par, Basis.IDENTITY)
		var in_limb := CHAIN_CHILD.values().has(b)
		if in_limb and pos_t.has(par):
			var len_a := ((pos_a[b] as Vector3) - (pos_a[par] as Vector3)).length()
			var dir_t: Vector3 = (gk[par] as Basis) * (ref[b]["rest"] as Transform3D).origin.normalized()
			pos_t[b] = (pos_t[par] as Vector3) + dir_t * len_a
		else:
			pos_t[b] = pos_a[b]
		var r := prot if (in_limb or b in LIMB_ROOTS) else Basis.IDENTITY
		var ch := str(CHAIN_CHILD.get(b, ""))
		if ch != "" and pos_a.has(ch) and ref.has(ch):
			var dir_a: Vector3 = r * ((pos_a[ch] as Vector3) - (pos_a[b] as Vector3)).normalized()
			var dir_t2: Vector3 = (gk[b] as Basis) * (ref[ch]["rest"] as Transform3D).origin.normalized()
			r = _swing(dir_a, dir_t2) * r
		rot[b] = r
	var out := {}
	for i in sk.get_bone_count():
		var nm := sk.get_bone_name(i)
		if not gk.has(nm):
			continue
		var par := str(ref[nm]["parent"])
		var g := Transform3D(gk[nm], pos_t[nm])
		var local := g
		if par != "" and gk.has(par):
			local = Transform3D(gk[par], pos_t[par]).affine_inverse() * g
		sk.set_bone_rest(i, local)
		out[nm] = {"parent": par, "local": local, "global": g}
	sk.reset_bone_poses()
	for mi in sk.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.skin == null:
			continue
		var skin := m.skin.duplicate() as Skin
		for b in skin.get_bind_count():
			var bn := str(skin.get_bind_name(b))
			if bn == "" and skin.get_bind_bone(b) >= 0:
				bn = sk.get_bone_name(skin.get_bind_bone(b))
			if not gk.has(bn) or not pos_a.has(bn):
				continue
			var ga := Transform3D((rot.get(bn, Basis.IDENTITY) as Basis).inverse() * (gk[bn] as Basis), pos_a[bn])
			skin.set_bind_pose(b, ga.affine_inverse())
		m.skin = skin
	return out


## Кратчайший поворот, переводящий направление a в b.
static func _swing(a: Vector3, b: Vector3) -> Basis:
	var an := a.normalized()
	var bn := b.normalized()
	var c := an.cross(bn)
	var d := clampf(an.dot(bn), -1.0, 1.0)
	if c.length() < 1e-6:
		if d > 0.0:
			return Basis.IDENTITY
		var ax := an.cross(Vector3.UP if absf(an.y) < 0.9 else Vector3.RIGHT).normalized()
		return Basis(ax, PI)
	return Basis(c.normalized(), acos(d))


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
	var tpl := _template(sk, sk_path, pr.get("anim_sources", []))
	var hips_path := NodePath(str(sk_path) + ":hips")
	for short in tpl.keys():
		var a: Animation = tpl[short]
		var t := a.find_track(hips_path, Animation.TYPE_POSITION_3D)
		if t >= 0:
			# своя копия только у клипов с движением таза: остальные дорожки одинаковы у всех тел
			a = a.duplicate(false) as Animation
			for kk in a.track_get_key_count(t):
				var v: Vector3 = a.track_get_key_value(t, kk)
				a.track_set_key_value(t, kk, hips_ours + (v - hips_ref) * k)
		out.add_animation(short, a)
	_libs[id] = out
	return out


static var _templates := {}   # путь скелета + кости + источники → {имя клипа: Animation}


## Клипы образцов, приведённые к нашим костям один раз на всех: дорожки чужих костей, масштабы и постоянные позиции
## убраны, пути — к нашему скелету; таз — значения образца (каждое тело пересчитывает их в library()).
## Раньше это делалось для каждого тела заново: ~0,3 с на первое появление каждого вида врага.
static func _template(sk: Skeleton3D, sk_path: NodePath, sources: Array) -> Dictionary:
	var bones := PackedStringArray()
	for i in sk.get_bone_count():
		bones.append(sk.get_bone_name(i))
	var key := str(sk_path) + "|" + ",".join(bones) + "|" + ",".join(PackedStringArray(sources))
	if _templates.has(key):
		return _templates[key]
	var have := {}
	for nm in bones:
		have[nm] = true
	var out := {}
	for src_path in sources:
		if not ResourceLoader.exists(str(src_path)):
			continue
		var inst := (load(str(src_path)) as PackedScene).instantiate()
		var ap := _find(inst, "AnimationPlayer") as AnimationPlayer
		if ap == null:
			inst.free()
			continue
		for an in ap.get_animation_list():
			var short := str(an).get_slice("/", str(an).get_slice_count("/") - 1)
			if out.has(short):
				continue
			var a := ap.get_animation(an).duplicate(true) as Animation
			for t in range(a.get_track_count() - 1, -1, -1):
				var bone := str(a.track_get_path(t).get_concatenated_subnames())
				var typ := a.track_get_type(t)
				if bone == "" or not have.has(bone) or typ == Animation.TYPE_SCALE_3D:
					a.remove_track(t)
					continue
				if typ == Animation.TYPE_POSITION_3D and bone != "hips":
					a.remove_track(t)
					continue
				a.track_set_path(t, NodePath(str(sk_path) + ":" + bone))
			out[short] = a
		inst.free()
	_templates[key] = out
	return out


## Заранее подготовить тела (клипы и ресурсы) — до боя, на загрузке уровня: первое появление вида врага без заминки.
## Без списка — тела из profiles.json → _keep_loaded (они же остаются в памяти между уровнями).
static func prewarm(ids: Array = []) -> void:
	if ids.is_empty():
		ids = profiles().get("_keep_loaded", [])
	for id in ids:
		if _libs.has(str(id)):
			continue
		var m := instantiate(str(id))
		if m != null:
			m.free()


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
		var rr: Array = d.get("rot", [0, 0, 0])
		node.rotation_degrees = Vector3(float(rr[0]), float(rr[1]), float(rr[2]))
		var pp: Array = d.get("pos", [0, 0, 0])
		node.position = Vector3(float(pp[0]), float(pp[1]), float(pp[2]))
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

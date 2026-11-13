class_name AnimLib
extends RefCounted
## Клипы движений из Quaternius Universal Animation Library (CC0, art/anim/UAL1_Standard.glb) и их перенос на наши скелеты.
## Кости источника названы как у манекена Unreal (pelvis, spine_01…03, neck_01, Head, clavicle_l, upperarm_l…).
## Перенос «по поворотам в мировых осях»: поворот кости в клипе относительно T-позы источника (клип A_TPose)
## становится поворотом нашей кости относительно её позы покоя. Оси двух скелетов сводятся по «рамке тела»
## (вверх — от таза к голове, влево — от правого плеча к левому), разница поз покоя рук и ног — поворотом по кратчайшей дуге.

const PATH := "res://art/anim/UAL1_Standard.glb"
const TPOSE := "A_TPose"

## Наша кость → кость источника. Наши spine_04/05 идут жёстко за spine_03.
const MAP := {
	"pelvis": "pelvis", "spine_01": "spine_01", "spine_02": "spine_02", "spine_03": "spine_03",
	"neck": "neck_01", "neck_01": "neck_01", "head": "Head", "Head": "Head",
	"clavicle_l": "clavicle_l", "upperarm_l": "upperarm_l", "lowerarm_l": "lowerarm_l", "hand_l": "hand_l",
	"clavicle_r": "clavicle_r", "upperarm_r": "upperarm_r", "lowerarm_r": "lowerarm_r", "hand_r": "hand_r",
	"thigh_l": "thigh_l", "calf_l": "calf_l", "foot_l": "foot_l", "ball_l": "ball_l",
	"thigh_r": "thigh_r", "calf_r": "calf_r", "foot_r": "foot_r", "ball_r": "ball_r",
}
## Для каких костей выравнивать направление позы покоя (рука, нога): кость → её дочерняя кость.
const ALIGN := {
	"clavicle_l": "upperarm_l", "upperarm_l": "lowerarm_l", "lowerarm_l": "hand_l",
	"clavicle_r": "upperarm_r", "upperarm_r": "lowerarm_r", "lowerarm_r": "hand_r",
	"thigh_l": "calf_l", "calf_l": "foot_l", "foot_l": "ball_l",
	"thigh_r": "calf_r", "calf_r": "foot_r", "foot_r": "ball_r",
}

static var _lib: AnimLib
var ok := false
var anims := {}       # имя клипа → Animation
var lengths := {}     # имя клипа → секунды
var parent := {}      # кость источника → родитель ("" у корня)
var rest_rot := {}    # кость → локальный поворот покоя (Quaternion)
var rest_pos := {}    # кость → локальное смещение покоя
var tracks := {}      # клип → {кость: {"rot": индекс трека, "pos": индекс}}
var t_rot := {}       # кость → глобальный поворот в T-позе
var t_pos := {}       # кость → глобальная позиция в T-позе
var frame := Basis()  # рамка тела источника (колонки: влево, вверх, вперёд)


static func get_lib() -> AnimLib:
	if _lib == null:
		_lib = AnimLib.new()
		_lib._load()
	return _lib


func _load() -> void:
	if not ResourceLoader.exists(PATH):
		return
	var scene := load(PATH) as PackedScene
	if scene == null:
		return
	var inst := scene.instantiate()
	var skel := _find(inst, "Skeleton3D") as Skeleton3D
	var player := _find(inst, "AnimationPlayer") as AnimationPlayer
	if skel == null or player == null:
		inst.free()
		return
	for i in skel.get_bone_count():
		var nm := skel.get_bone_name(i)
		var p := skel.get_bone_parent(i)
		parent[nm] = skel.get_bone_name(p) if p >= 0 else ""
		var r := skel.get_bone_rest(i)
		rest_rot[nm] = r.basis.get_rotation_quaternion()
		rest_pos[nm] = r.origin
	for an in player.get_animation_list():
		var a := player.get_animation(an)
		var short := str(an).get_slice("/", str(an).get_slice_count("/") - 1)
		anims[short] = a
		lengths[short] = a.length
		var tr := {}
		for t in a.get_track_count():
			var bone := str(a.track_get_path(t).get_concatenated_subnames())
			if bone == "":
				continue
			var d: Dictionary = tr.get(bone, {})
			match a.track_get_type(t):
				Animation.TYPE_ROTATION_3D:
					d["rot"] = t
				Animation.TYPE_POSITION_3D:
					d["pos"] = t
			tr[bone] = d
		tracks[short] = tr
	inst.free()
	if not anims.has(TPOSE):
		return
	# T-поза: глобальные повороты и позиции
	for b in parent.keys():
		_tpose_global(b)
	var up: Vector3 = (t_pos.get("Head", Vector3.UP) - t_pos.get("pelvis", Vector3.ZERO)).normalized()
	var left: Vector3 = (t_pos.get("upperarm_l", Vector3.RIGHT) - t_pos.get("upperarm_r", Vector3.ZERO)).normalized()
	frame = body_frame(left, up)
	ok = true


static func _find(n: Node, cls: String) -> Node:
	if n.is_class(cls):
		return n
	for c in n.get_children():
		var r := _find(c, cls)
		if r != null:
			return r
	return null


## Рамка тела: колонки — влево, вверх, вперёд (ортонормированные).
static func body_frame(left: Vector3, up: Vector3) -> Basis:
	var fwd := left.cross(up).normalized()
	var l2 := up.cross(fwd).normalized()
	return Basis(l2, up.normalized(), fwd)


func _tpose_global(b: String) -> void:
	if t_rot.has(b):
		return
	var a: Animation = anims[TPOSE]
	var tr: Dictionary = tracks[TPOSE].get(b, {})
	var lr: Quaternion = a.rotation_track_interpolate(tr["rot"], 0.0) if tr.has("rot") else rest_rot[b]
	var lp: Vector3 = a.position_track_interpolate(tr["pos"], 0.0) if tr.has("pos") else rest_pos[b]
	var p: String = parent[b]
	if p == "":
		t_rot[b] = lr
		t_pos[b] = lp
	else:
		_tpose_global(p)
		t_rot[b] = (t_rot[p] as Quaternion) * lr
		t_pos[b] = (t_pos[p] as Vector3) + (t_rot[p] as Quaternion) * lp


## Глобальные повороты нужных костей источника в клипе clip в момент t.
func global_rots(clip: String, t: float, bones: Array) -> Dictionary:
	var memo := {}
	var a: Animation = anims.get(clip)
	if a == null:
		return memo
	var tr: Dictionary = tracks[clip]
	for b in bones:
		_g(b, a, tr, t, memo)
	return memo


func _g(b: String, a: Animation, tr: Dictionary, t: float, memo: Dictionary) -> Quaternion:
	if memo.has(b):
		return memo[b]
	var d: Dictionary = tr.get(b, {})
	var lr: Quaternion = a.rotation_track_interpolate(d["rot"], t) if d.has("rot") else rest_rot.get(b, Quaternion.IDENTITY)
	var p: String = parent.get(b, "")
	var g := lr if p == "" else _g(p, a, tr, t, memo) * lr
	memo[b] = g
	return g


## Подготовка переноса для нашего скелета: соответствие костей, сведение осей, выравнивание поз покоя.
## Возвращает {} если перенос невозможен (нет нужных костей).
func bind(skel: Skeleton3D) -> Dictionary:
	if not ok:
		return {}
	var gpos := {}
	var grot := {}
	var order: Array = []
	for i in skel.get_bone_count():
		var g := skel.get_bone_global_rest(i)
		gpos[skel.get_bone_name(i)] = g.origin
		grot[skel.get_bone_name(i)] = g.basis.get_rotation_quaternion()
		order.append(skel.get_bone_name(i))
	var head := "head" if gpos.has("head") else "Head"
	for need in ["pelvis", head, "upperarm_l", "upperarm_r"]:
		if not gpos.has(need):
			return {}
	var ours := body_frame((gpos["upperarm_l"] - gpos["upperarm_r"]).normalized(), (gpos[head] - gpos["pelvis"]).normalized())
	var conv := Quaternion(ours * frame.inverse())  # оси источника → наши
	var align := {}
	for b in ALIGN.keys():
		var c: String = ALIGN[b]
		if gpos.has(b) and gpos.has(c) and t_pos.has(MAP.get(b, "")) and t_pos.has(MAP.get(c, "")):
			var d_ours: Vector3 = (gpos[c] - gpos[b]).normalized()
			var d_src: Vector3 = conv * ((t_pos[MAP[c]] - t_pos[MAP[b]]) as Vector3).normalized()
			if d_ours.length() > 0.5 and d_src.length() > 0.5:
				align[b] = Quaternion(d_ours, d_src)
	var par := {}
	for i in skel.get_bone_count():
		var p := skel.get_bone_parent(i)
		par[skel.get_bone_name(i)] = skel.get_bone_name(p) if p >= 0 else ""
	var src_bones: Array = []
	for b in order:
		if MAP.has(b) and t_rot.has(MAP[b]) and not src_bones.has(MAP[b]):
			src_bones.append(MAP[b])
	var prop := ""
	if gpos.has("weapon_r"):
		prop = "r"
	elif gpos.has("weapon_l"):
		prop = "l"
	return {"conv": conv, "align": align, "order": order, "parent": par, "src": src_bones, "ours": Quaternion(ours), "prop": prop}


## Кость той же роли с другой стороны тела (upperarm_l ↔ upperarm_r); у центральных — она сама.
static func other_side(b: String) -> String:
	if b.ends_with("_l"):
		return b.trim_suffix("_l") + "_r"
	if b.ends_with("_r"):
		return b.trim_suffix("_r") + "_l"
	return b


## Мировые повороты наших костей (относительно позы покоя) для клипа в момент t.
## mirror — клип зеркально (левая рука делает то, что в клипе делает правая): посох в другой руке.
func world_deltas(binding: Dictionary, clip: String, t: float, mirror: bool = false) -> Dictionary:
	var src: Array = binding["src"]
	if mirror:
		src = []
		for sb in binding["src"]:
			src.append(other_side(sb))
	var g := global_rots(clip, t, src)
	var conv: Quaternion = binding["conv"]
	var ours: Quaternion = binding["ours"]
	var fq := Quaternion(frame)
	var align: Dictionary = binding["align"]
	var par: Dictionary = binding["parent"]
	var w := {}
	for b in binding["order"]:
		var s: String = MAP.get(b, "")
		if mirror and s != "":
			s = other_side(s)
		if s != "" and g.has(s):
			var delta: Quaternion = (g[s] as Quaternion) * (t_rot[s] as Quaternion).inverse()
			var q: Quaternion
			if mirror:
				# поворот в осях тела, отражение по оси «влево», обратно в наши оси
				var d := fq.inverse() * delta * fq
				q = ours * Quaternion(d.x, -d.y, -d.z, d.w) * ours.inverse()
			else:
				q = conv * delta * conv.inverse()
			if align.has(b):
				q = q * (align[b] as Quaternion)
			w[b] = q
		else:
			var p: String = par.get(b, "")
			w[b] = w.get(p, Quaternion.IDENTITY)
	return w

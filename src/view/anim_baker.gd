class_name AnimBaker
extends RefCounted
## Запекает клипы Quaternius UAL (через AnimLib) в обычные Animation для нашего скелета:
## дальше их играет штатный AnimationPlayer (смешивание, скорость, петли — встроенные).
## Повороты костей берутся из AnimLib.world_deltas; таз опускается так, чтобы нижняя стопа стояла на полу
## (клипы сгибают колени, а позиции таза из источника мы не переносим).

const FPS := 30.0
const LOOPS := ["Idle", "Walk", "Jog_Fwd", "Sprint", "Jump", "Sword_Idle", "Crouch_Idle", "Crouch_Fwd", "Push", "Swim_Fwd",
	"Swim_Idle", "Idle_Talking", "Idle_Torch", "Pistol_Idle", "Spell_Simple_Idle", "Sitting_Idle", "Dance", "Walk_Formal"]
## В воздухе таз не прижимаем к «полу»: ноги поджаты, тело остаётся на месте.
const NO_DROP := ["Jump"]

## Кэш по пути модели: модели одного файла имеют одинаковый скелет, печь второй раз не нужно.
static var _cache := {}


## Библиотека анимаций для скелета skel; skel_path — путь к скелету от корня AnimationPlayer.
## key — ключ кэша (обычно путь к модели). Пусто/null — перенос невозможен.
static func bake(skel: Skeleton3D, skel_path: NodePath, clips: Array, key: String = "") -> AnimationLibrary:
	if key != "" and _cache.has(key):
		return _cache[key]
	var lib := AnimLib.get_lib()
	var binding := lib.bind(skel)
	if binding.is_empty():
		return null
	var bones := {}
	var gpos := {}
	for i in skel.get_bone_count():
		var par := skel.get_bone_parent(i)
		var nm := skel.get_bone_name(i)
		bones[nm] = {"i": i, "P": skel.get_bone_global_rest(par).basis if par >= 0 else Basis.IDENTITY, "rest": skel.get_bone_rest(i).basis}
		gpos[nm] = skel.get_bone_global_rest(i).origin
	var pelvis_i := skel.find_bone("pelvis")
	var pelvis_rest := Vector3.ZERO
	var pelvis_up := Vector3.UP
	if pelvis_i >= 0:
		pelvis_rest = skel.get_bone_rest(pelvis_i).origin
		var pp := skel.get_bone_parent(pelvis_i)
		pelvis_up = (skel.get_bone_global_rest(pp).basis.inverse() if pp >= 0 else Basis.IDENTITY) * Vector3.UP
	var out := AnimationLibrary.new()
	var order: Array = binding["order"]
	var par_of: Dictionary = binding["parent"]
	for clip in clips:
		if not lib.anims.has(clip):
			continue
		var length: float = lib.lengths[clip]
		var anim := Animation.new()
		anim.length = length
		anim.loop_mode = Animation.LOOP_LINEAR if clip in LOOPS else Animation.LOOP_NONE
		var track := {}
		for b in order:
			if not bones.has(b):
				continue
			var t := anim.add_track(Animation.TYPE_ROTATION_3D)
			anim.track_set_path(t, NodePath(str(skel_path) + ":" + str(b)))
			track[b] = t
		var pel_track := -1
		if pelvis_i >= 0:
			pel_track = anim.add_track(Animation.TYPE_POSITION_3D)
			anim.track_set_path(pel_track, NodePath(str(skel_path) + ":pelvis"))
		var n := maxi(1, ceili(length * FPS))
		for k in n + 1:
			var tt := minf(length, k / FPS)
			var w := lib.world_deltas(binding, clip, tt)
			for b in track.keys():
				var p: String = par_of.get(b, "")
				var wp: Quaternion = w.get(p, Quaternion.IDENTITY)
				var r := Basis(wp.inverse() * (w.get(b, Quaternion.IDENTITY) as Quaternion))
				var bd: Dictionary = bones[b]
				var pb: Basis = bd["P"]
				var local := pb.inverse() * r * pb * (bd["rest"] as Basis)
				anim.rotation_track_insert_key(track[b], tt, local.get_rotation_quaternion())
			if pel_track >= 0:
				var drop := 0.0 if clip in NO_DROP else _ground_drop(w, gpos, par_of)
				anim.position_track_insert_key(pel_track, tt, pelvis_rest - pelvis_up * drop)
		out.add_animation(clip, anim)
	if key != "":
		_cache[key] = out
	return out


## На сколько опустить (или поднять — отрицательное) таз, чтобы самая низкая кость тела оказалась на высоте
## самой низкой кости позы покоя (подошвы). В ходьбе это опорная стопа, в перекате — спина, голова или руки:
## тело катится по земле, а не уходит под неё. Позы считаются от таза (корень и таз не вращаются клипом).
static func _ground_drop(w: Dictionary, gpos: Dictionary, par_of: Dictionary) -> float:
	var posed := {}
	var lo_rest := INF
	var lo_pose := INF
	for b in gpos.keys():
		if b == "root" or str(b).begins_with("weapon"):
			continue
		var p := _posed(b, w, gpos, par_of, posed)
		lo_pose = minf(lo_pose, p.y)
		lo_rest = minf(lo_rest, (gpos[b] as Vector3).y)
	return lo_pose - lo_rest if lo_pose < INF and lo_rest < INF else 0.0


static func _posed(b: String, w: Dictionary, gpos: Dictionary, par_of: Dictionary, memo: Dictionary) -> Vector3:
	if memo.has(b):
		return memo[b]
	var p: String = par_of.get(b, "")
	var out: Vector3
	if p == "" or p == "root" or b == "pelvis" or not gpos.has(p):
		out = gpos[b]
	else:
		var pp := _posed(p, w, gpos, par_of, memo)
		out = pp + (w.get(p, Quaternion.IDENTITY) as Quaternion) * ((gpos[b] as Vector3) - (gpos[p] as Vector3))
	memo[b] = out
	return out

class_name AnimBaker
extends RefCounted
## Запекает клипы Quaternius UAL (через AnimLib) в обычные Animation для нашего скелета:
## дальше их играет штатный AnimationPlayer (смешивание, скорость, петли — встроенные).
## Повороты костей берутся из AnimLib.world_deltas; таз опускается так, чтобы нижняя стопа стояла на полу
## (клипы сгибают колени, а позиции таза из источника мы не переносим).

const FPS := 30.0
const LOOPS := ["Idle", "Walk", "Jog_Fwd", "Sprint", "Jump", "Sword_Idle", "Crouch_Idle", "Crouch_Fwd", "Push", "Swim_Fwd",
	"Swim_Idle", "Idle_Talking", "Idle_Torch", "Pistol_Idle", "Spell_Simple_Idle", "Sitting_Idle", "Dance", "Walk_Formal"]
const FOOT_CHAINS := [["pelvis", "thigh_l", "calf_l", "foot_l", "ball_l"], ["pelvis", "thigh_r", "calf_r", "foot_r", "ball_r"]]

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
				var drop := _foot_drop(w, gpos)
				anim.position_track_insert_key(pel_track, tt, pelvis_rest - pelvis_up * drop)
		out.add_animation(clip, anim)
	if key != "":
		_cache[key] = out
	return out


## На сколько опустить таз, чтобы нижняя стопа осталась на высоте стопы в позе покоя.
static func _foot_drop(w: Dictionary, gpos: Dictionary) -> float:
	var lo_rest := INF
	var lo_pose := INF
	for chain in FOOT_CHAINS:
		var pos: Vector3 = gpos.get(chain[0], Vector3.ZERO)
		for k in range(1, chain.size()):
			var b: String = chain[k]
			var pb: String = chain[k - 1]
			if not gpos.has(b) or not gpos.has(pb):
				break
			pos += (w.get(pb, Quaternion.IDENTITY) as Quaternion) * ((gpos[b] as Vector3) - (gpos[pb] as Vector3))
			if k >= 3:
				lo_rest = minf(lo_rest, (gpos[b] as Vector3).y)
				lo_pose = minf(lo_pose, pos.y)
	return lo_pose - lo_rest if lo_pose < INF and lo_rest < INF else 0.0

class_name ActorView
extends Node3D
## Внешний вид персонажа: модель .glb (скелет с именами костей как у манекена UE), высота, поворот,
## запечённые клипы UAL в AnimationPlayer. Логику не знает — ей говорят, что играть.

const CLIPS := ["Idle", "Walk", "Jog_Fwd", "Sprint", "Roll", "Jump_Start", "Jump", "Jump_Land", "Sword_Idle", "Sword_Attack",
	"Hit_Chest", "Hit_Head", "Death01", "Interact", "Push", "PickUp_Table", "Punch_Jab", "Punch_Cross", "Spell_Simple_Shoot"]

var model: Node3D
var skeleton: Skeleton3D
var player: AnimationPlayer
var current := ""
var height := 1.75


## path — модель, h — высота в метрах, yaw_deg — разворот модели, чтобы она смотрела на -Z (вперёд в Godot).
func setup(path: String, h: float, yaw_deg: float = 0.0) -> bool:
	height = h
	if not ResourceLoader.exists(path):
		push_error("Нет модели: " + path)
		return false
	var scene := load(path) as PackedScene
	model = scene.instantiate() as Node3D
	model.rotation_degrees.y = yaw_deg
	add_child(model)
	skeleton = _find_skeleton(model)
	var box := _bounds(model)
	var s := h / maxf(0.001, box.size.y)
	model.scale = Vector3.ONE * s
	model.position.y = -box.position.y * s
	for mi in _meshes(model):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if skeleton == null:
		return true
	player = AnimationPlayer.new()
	player.name = "Anim"
	model.add_child(player)
	player.root_node = NodePath("..")
	var lib := AnimBaker.bake(skeleton, model.get_path_to(skeleton), CLIPS, path)
	if lib != null:
		player.add_animation_library("", lib)
		play("Idle", 0.0)
	return true


func has_clip(clip: String) -> bool:
	return player != null and player.has_animation(clip)


## Включить клип с плавным переходом blend секунд. Тот же зацикленный клип — только скорость.
func play(clip: String, blend: float = 0.15, speed: float = 1.0) -> void:
	if player == null or not player.has_animation(clip):
		return
	if clip == current and player.is_playing():
		player.speed_scale = speed
		return
	current = clip
	player.speed_scale = speed
	player.play(clip, blend)


## Проиграть клип с начала, даже если он уже играет (удар, перекат).
func restart(clip: String, blend: float = 0.08, speed: float = 1.0) -> void:
	if player == null or not player.has_animation(clip):
		return
	current = clip
	player.speed_scale = speed
	player.play(clip, blend)
	player.seek(0.0, true)


## Проиграть клип с места from (секунды клипа) со скоростью speed — кусок клипа как отдельный приём.
func play_from(clip: String, from: float, speed: float = 1.0, blend: float = 0.06) -> void:
	if player == null or not player.has_animation(clip):
		return
	current = clip
	player.speed_scale = speed
	player.play(clip, blend)
	player.seek(clampf(from, 0.0, player.get_animation(clip).length), true)


## Застыть на последнем кадре клипа (смерть).
func hold_end(clip: String, blend: float = 0.1, speed: float = 1.0) -> void:
	if player == null or not player.has_animation(clip):
		return
	current = clip
	player.speed_scale = speed
	player.play(clip, blend)


func clip_length(clip: String) -> float:
	return player.get_animation(clip).length if has_clip(clip) else 0.0


static func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var r := _find_skeleton(c)
		if r != null:
			return r
	return null


static func _meshes(n: Node) -> Array:
	var out: Array = []
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		out.append_array(_meshes(c))
	return out


## Габариты модели в её собственных осях (по сеткам, без учёта анимации).
static func _bounds(root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mi in _meshes(root):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var b := _rel_xform(root, m) * m.mesh.get_aabb()
		if first:
			box = b
			first = false
		else:
			box = box.merge(b)
	return box


static func _rel_xform(root: Node3D, n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t

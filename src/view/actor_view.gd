class_name ActorView
extends Node3D
## Внешний вид персонажа. Два вида моделей:
##   «готовая» (KayKit): в .glb уже лежит AnimationPlayer с десятками клипов, скелет, предметы в руках;
##   «запечённая» (старые модели): клипы UAL запекаются на наш скелет (AnimBaker).
## Логику персонажа вид не знает — ему говорят, что играть, логическими именами (Idle, Jog_Fwd, Hit_Chest…):
## для готовых моделей имя переводится в клип KayKit по таблице ALIAS.

const CLIPS := ["Idle", "Walk", "Jog_Fwd", "Sprint", "Roll", "Jump_Start", "Jump", "Jump_Land", "Sword_Idle", "Sword_Attack",
	"Hit_Chest", "Hit_Head", "Death01", "Interact", "Push", "PickUp_Table", "Punch_Jab", "Punch_Cross", "Spell_Simple_Shoot"]
## Логическое имя → клип готовой модели (первый существующий из списка).
const ALIAS := {
	"Idle": ["Idle"], "Sword_Idle": ["Idle_Combat", "Idle"],
	"Walk": ["Walking_A"], "Walk_Back": ["Walking_Backwards"], "Jog_Slow": ["Running_B"], "Jog_Fwd": ["Running_A"],
	"Sprint": ["Running_A"],
	"Strafe_L": ["Running_Strafe_Left"], "Strafe_R": ["Running_Strafe_Right"],
	"Roll": ["Dodge_Forward"], "Dodge_F": ["Dodge_Forward"], "Dodge_B": ["Dodge_Backward"], "Dodge_L": ["Dodge_Left"], "Dodge_R": ["Dodge_Right"],
	"Jump_Start": ["Jump_Start"], "Jump": ["Jump_Idle"], "Jump_Land": ["Jump_Land"],
	"Sword_Attack": ["1H_Melee_Attack_Slice_Diagonal"], "Punch_Cross": ["1H_Melee_Attack_Stab"], "Punch_Jab": ["Unarmed_Melee_Attack_Punch_A"],
	"Hit_Chest": ["Hit_A"], "Hit_Head": ["Hit_B"], "Death01": ["Death_C_Skeletons", "Death_A"],
	"Interact": ["Interact"], "Push": ["Idle"], "PickUp_Table": ["PickUp"],
	"Spell_Simple_Enter": ["Spellcast_Raise"], "Spell_Simple_Idle": ["Blocking"], "Spell_Simple_Shoot": ["Spellcast_Shoot"],
}
const LOOP_CLIPS := ["Idle", "Idle_B", "Idle_Combat", "Walking_A", "Walking_B", "Walking_C", "Walking_Backwards", "Walking_D_Skeletons",
	"Running_A", "Running_B", "Running_C", "Running_Strafe_Left", "Running_Strafe_Right", "Jump_Idle", "Blocking", "Unarmed_Idle",
	"2H_Melee_Idle", "2H_Ranged_Aiming", "1H_Ranged_Aiming", "Spellcasting", "Sit_Floor_Idle", "Lie_Idle"]

var model: Node3D
var skeleton: Skeleton3D
var player: AnimationPlayer
var current := ""
var height := 1.75
var scene_mode := false    # готовая модель с собственным AnimationPlayer
var native_height := 1.0   # высота модели в её единицах (до масштаба)


## path — модель, h — высота в метрах, yaw_deg — разворот, чтобы она смотрела на -Z (вперёд в Godot).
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
	var embedded := _find_player(model)
	scene_mode = embedded != null and embedded.get_animation_list().size() >= 10
	var box := _bounds(model, scene_mode)
	native_height = box.size.y
	var s := h / maxf(0.001, box.size.y)
	model.scale = Vector3.ONE * s
	model.position.y = -box.position.y * s
	for mi in _meshes(model):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if scene_mode:
		player = embedded
		_prepare_scene_clips()
		play("Idle", 0.0)
		return true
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


## Клипы готовой модели: зациклить позы и ходьбу (в файлах KayKit петли не помечены).
func _prepare_scene_clips() -> void:
	for nm in player.get_animation_list():
		var short := str(nm).get_slice("/", str(nm).get_slice_count("/") - 1)
		if short in LOOP_CLIPS:
			player.get_animation(nm).loop_mode = Animation.LOOP_LINEAR


## Пропорции: уменьшить/увеличить кости (имя кости → множитель) поверх анимации.
func set_proportions(scales: Dictionary) -> void:
	if skeleton == null or scales.is_empty():
		return
	var m := BoneScale.new()
	m.name = "Proportions"
	m.scales = scales.duplicate()
	skeleton.add_child(m)


## Показать только нужные предметы в руках (остальные скрыть) — у рыцаря в модели сразу несколько щитов и мечей.
func show_items(names: Array) -> void:
	for mi in _meshes(model):
		var p := (mi as Node).get_parent()
		if p is BoneAttachment3D and str(p.name).begins_with("handslot"):
			mi.visible = str(mi.name) in names


## Надеть предмет (.gltf/.glb) в слот руки: bone — имя слота (handslot.r / handslot.l).
func attach_item(bone: String, path: String) -> Node3D:
	if skeleton == null or not ResourceLoader.exists(path):
		return null
	var b := skeleton.find_bone(bone)
	if b < 0:
		b = skeleton.find_bone(bone.replace(".", "_"))
	if b < 0:
		return null
	var att := BoneAttachment3D.new()
	att.bone_name = skeleton.get_bone_name(b)
	att.name = "Item_" + bone.replace(".", "_")
	skeleton.add_child(att)
	var it := (load(path) as PackedScene).instantiate() as Node3D
	att.add_child(it)
	return it


## Имя клипа в проигрывателе: само имя, иначе перевод по таблице, иначе "".
func resolve(clip: String) -> String:
	if player == null:
		return ""
	if player.has_animation(clip):
		return clip
	for nm in ALIAS.get(clip, []):
		if player.has_animation(nm):
			return nm
	return ""


func has_clip(clip: String) -> bool:
	return resolve(clip) != ""


## Включить клип с плавным переходом blend секунд. Тот же зацикленный клип — только скорость.
func play(clip: String, blend: float = 0.15, speed: float = 1.0) -> void:
	var nm := resolve(clip)
	if nm == "":
		return
	if nm == current and player.is_playing():
		player.speed_scale = speed
		return
	current = nm
	player.speed_scale = speed
	player.play(nm, blend)


## Проиграть клип с начала, даже если он уже играет (удар, перекат).
func restart(clip: String, blend: float = 0.08, speed: float = 1.0) -> void:
	var nm := resolve(clip)
	if nm == "":
		return
	current = nm
	player.speed_scale = speed
	player.play(nm, blend)
	player.seek(0.0, true)


## Проиграть клип с места from (секунды клипа) со скоростью speed — кусок клипа как отдельный приём.
## speed 0 — застыть на этом кадре.
func play_from(clip: String, from: float, speed: float = 1.0, blend: float = 0.06) -> void:
	var nm := resolve(clip)
	if nm == "":
		return
	current = nm
	player.speed_scale = maxf(0.0001, speed)
	player.play(nm, blend)
	player.seek(clampf(from, 0.0, player.get_animation(nm).length), true)


## Застыть на последнем кадре клипа (смерть).
func hold_end(clip: String, blend: float = 0.1, speed: float = 1.0) -> void:
	var nm := resolve(clip)
	if nm == "":
		return
	current = nm
	player.speed_scale = speed
	player.play(nm, blend)


func clip_length(clip: String) -> float:
	var nm := resolve(clip)
	return player.get_animation(nm).length if nm != "" else 0.0


## Вспышка модели (удар по врагу): на миг закрашивает поверхность цветом.
func flash(color: Color, sec: float = 0.12) -> void:
	for mi in _meshes(model):
		var m := mi as MeshInstance3D
		if m.material_overlay == null:
			var ov := StandardMaterial3D.new()
			ov.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			ov.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			ov.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			ov.albedo_color = Color(color, 0.0)
			m.material_overlay = ov
		var mat := m.material_overlay as StandardMaterial3D
		mat.albedo_color = Color(color.r, color.g, color.b, 0.75)
		var tw := m.create_tween()
		tw.tween_property(mat, "albedo_color", Color(color.r, color.g, color.b, 0.0), sec)


static func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var r := _find_skeleton(c)
		if r != null:
			return r
	return null


static func _find_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _find_player(c)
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


## Габариты модели в её собственных осях (по сеткам, без учёта анимации). skip_items — не считать предметы в руках.
static func _bounds(root: Node3D, skip_items: bool = false) -> AABB:
	var box := AABB()
	var first := true
	for mi in _meshes(root):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		if skip_items and m.get_parent() is BoneAttachment3D and str(m.get_parent().name).begins_with("handslot"):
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

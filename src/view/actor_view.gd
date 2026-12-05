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
var char_rig := false      # тело своего конвейера («char:<id>»): пропорции уже в меше, масштаб костей не нужен
var native_height := 1.0   # высота модели в её единицах (до масштаба)
## Шаг ног: у моделей капитана ноги короче, чем у тел, под которые подбирались скорости клипов ходьбы и бега.
## Клип ходьбы/бега ускоряется в (доля таза образца / своя доля таза) раз, чтобы ступни не скользили (0,75–1,6).
const REF_HIPS_FRAC := 0.287       # таз героя прежнего тела: 0,5 м при росте 1,74 м
const STRIDE_CLIPS := ["Walking_A", "Walking_B", "Walking_C", "Walking_Backwards", "Running_A", "Running_B", "Running_C",
	"Running_Strafe_Left", "Running_Strafe_Right", "Walking_D_Skeletons", "Walk", "Jog_Fwd", "Sprint"]
var stride_mul := 1.0


## path — модель, h — высота в метрах, yaw_deg — разворот, чтобы она смотрела на -Z (вперёд в Godot).
func setup(path: String, h: float, yaw_deg: float = 0.0) -> bool:
	height = h
	if path.begins_with("char:"):
		# тело своего конвейера (CharRig): скелет KayKit по осям, свои длины, клипы KayKit перенесены
		model = CharRig.instantiate(path.trim_prefix("char:"))
		if model == null:
			return false
		char_rig = true
	else:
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
	_rim_all(model)
	if char_rig and skeleton != null and skeleton.find_bone("hips") >= 0:
		var hips_y := skeleton.get_bone_global_rest(skeleton.find_bone("hips")).origin.y - box.position.y
		var frac := hips_y / maxf(0.001, box.size.y)
		stride_mul = clampf(REF_HIPS_FRAC / maxf(0.05, frac), 0.75, 1.6)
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


static var _bodies := {}


static func _load_bodies() -> Dictionary:
	if _bodies.is_empty():
		var t := FileAccess.get_file_as_string("res://data/bodies.json")
		var parsed = JSON.parse_string(t) if t != "" else null
		_bodies = parsed if parsed is Dictionary else {}
	return _bodies


## Масштабы костей телосложения из data/bodies.json (slim, lean) с пропорциями облика поверх. Пустое имя — только extra.
static func body_scales(body: String, extra: Dictionary = {}) -> Dictionary:
	var out := {}
	var preset = _load_bodies().get(body, {}) if body != "" else {}
	if preset is Dictionary:
		for k in preset.keys():
			out[k] = preset[k]
	for k in extra.keys():
		out[k] = extra[k]
	return out


## Телосложение жителя или спутника без облика (data/bodies.json → default_npc), если своё body не задано.
static func default_npc_body() -> String:
	return str(_load_bodies().get("default_npc", ""))


## Пропорции: уменьшить/увеличить кости (имя кости → множитель) поверх анимации.
func set_proportions(scales: Dictionary) -> void:
	if skeleton == null or scales.is_empty() or char_rig:
		return
	var m := BoneScale.new()
	m.name = "Proportions"
	m.scales = scales.duplicate()
	skeleton.add_child(m)


## Показать только нужные предметы в руках (остальные скрыть) — у рыцаря в модели сразу несколько щитов и мечей.
func show_items(names: Array) -> void:
	if char_rig:
		return   # у тел капитана в руках только то, что задано в профиле (data/characters/profiles.json → items)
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


## Облик персонажа из data/looks.json: предметы в руках, что спрятать, пропорции, перекраска, что прикрепить к костям,
## парение. Так из нескольких моделей KayKit получаются гоблин, огр, ведьма, голем и другие в одном стиле.
func apply_look(lk: Dictionary) -> void:
	if lk.has("items"):
		show_items(lk["items"])
	for nm in lk.get("hide", []):
		for mi in _meshes(model):
			if str(mi.name) == str(nm):
				(mi as Node3D).visible = false
	if lk.has("proportions") or lk.has("body"):
		set_proportions(body_scales(str(lk.get("body", "")), lk.get("proportions", {})))
	var rc: Dictionary = lk.get("recolor", {})
	if not rc.is_empty():
		if char_rig:
			_glow(rc)
		else:
			_recolor(rc)
	for a in lk.get("attach", []):
		_attach(a)
	var fl := float(lk.get("float", 0.0))
	if fl > 0.0:
		model.position.y += fl
		_bob = fl * 0.25


var _bob := 0.0
var _bob_t := 0.0
var _recolor_cache := {}


func _process(dt: float) -> void:
	if _bob > 0.0 and model != null:
		_bob_t += dt
		model.position.y += sin(_bob_t * 2.2) * _bob * dt * 2.2


## Тела капитана не перекрашиваются (свои текстуры): из перекраски берутся только кайма и свечение (второй проход),
## затемнение (val_mul) и прозрачность призрака (alpha). Материалы — копии на этот экземпляр: одно тело носят
## разные персонажи (тёмный рыцарь и упырь-воевода).
func _glow(rc: Dictionary) -> void:
	var g: ShaderMaterial = null
	if float(rc.get("rim", 0.0)) > 0.0 or float(rc.get("emission_energy", 0.0)) > 0.0:
		g = ShaderMaterial.new()
		g.shader = load("res://art/shaders/char_glow.gdshader") as Shader
		g.set_shader_parameter("rim", float(rc.get("rim", 0.0)))
		g.set_shader_parameter("rim_color", Color(str(rc.get("rim_color", "#a0c8ff"))))
		g.set_shader_parameter("emission", Color(str(rc.get("emission", "#000000"))))
		g.set_shader_parameter("emission_energy", float(rc.get("emission_energy", 0.0)))
	var val := float(rc.get("val_mul", 1.0))
	var alpha := float(rc.get("alpha", 1.0))
	for mi_n in _meshes(model):
		var mi := mi_n as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i) as BaseMaterial3D
			if m == null:
				continue
			var d := m.duplicate() as BaseMaterial3D
			if val < 0.999 or alpha < 0.999:
				d.albedo_color = Color(d.albedo_color.r * val, d.albedo_color.g * val, d.albedo_color.b * val, d.albedo_color.a * alpha)
			if alpha < 0.999:
				d.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
			if g != null:
				d.next_pass = g
			mi.set_surface_override_material(i, d)


func _recolor(rc: Dictionary) -> void:
	var sh := load("res://art/shaders/recolor_ghost.gdshader" if float(rc.get("alpha", 1.0)) < 0.999 else "res://art/shaders/recolor.gdshader") as Shader
	for mi_n in _meshes(model):
		var mi := mi_n as MeshInstance3D
		if mi.mesh == null or mi.mesh.get_surface_count() == 0:
			continue
		var src := mi.get_active_material(0) as BaseMaterial3D
		if src == null or src.albedo_texture == null:
			continue
		var key := src.albedo_texture.get_rid()
		if not _recolor_cache.has(key):
			var m := ShaderMaterial.new()
			m.shader = sh
			m.set_shader_parameter("tex", src.albedo_texture)
			if rc.has("skin"):
				m.set_shader_parameter("skin", Color(str(rc["skin"])))
				m.set_shader_parameter("skin_on", 1.0)
			for k in ["hue_shift", "sat_mul", "val_mul", "emission_energy", "alpha", "rim"]:
				if rc.has(k) and (k != "alpha" or float(rc[k]) < 0.999):
					m.set_shader_parameter(k, float(rc[k]))
			for k in ["metal", "emission", "rim_color"]:
				if rc.has(k):
					m.set_shader_parameter(k, Color(str(rc[k])))
			if not rc.has("rim"):
				m.set_shader_parameter("rim", 0.2)
				m.set_shader_parameter("rim_color", Color(1.0, 0.9, 0.78))
			_recolor_cache[key] = m
		mi.material_override = _recolor_cache[key]


## Прикрепить к кости модель или встроенную деталь: {"bone", "model" | "builtin", "pos", "rot", "scale", "color"}.
func _attach(a: Dictionary) -> void:
	if skeleton == null:
		return
	var b := skeleton.find_bone(str(a.get("bone", "head")))
	if b < 0:
		return
	var att := BoneAttachment3D.new()
	att.bone_name = skeleton.get_bone_name(b)
	skeleton.add_child(att)
	var node: Node3D
	if a.has("model") and ResourceLoader.exists(str(a["model"])):
		node = (load(str(a["model"])) as PackedScene).instantiate() as Node3D
	else:
		node = _builtin(str(a.get("builtin", "")), Color(str(a.get("color", "#c0392b"))))
	if node == null:
		return
	var p: Array = a.get("pos", [0, 0, 0])
	var r: Array = a.get("rot", [0, 0, 0])
	node.position = Vector3(float(p[0]), float(p[1]), float(p[2]))
	node.rotation_degrees = Vector3(float(r[0]), float(r[1]), float(r[2]))
	node.scale = Vector3.ONE * float(a.get("scale", 1.0))
	_rim_all(node)
	att.add_child(node)


## Встроенные детали: шляпка гриба, светящиеся глаза.
static func _builtin(kind: String, col: Color) -> Node3D:
	var root := Node3D.new()
	match kind:
		"mushroom_cap":
			var cap := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.5
			sm.height = 0.55
			sm.is_hemisphere = true
			cap.mesh = sm
			var m := StandardMaterial3D.new()
			m.albedo_color = col
			m.roughness = 0.6
			cap.material_override = m
			root.add_child(cap)
			var dot := StandardMaterial3D.new()
			dot.albedo_color = Color(0.96, 0.94, 0.88)
			for i in 6:
				var d := MeshInstance3D.new()
				var ds := SphereMesh.new()
				ds.radius = 0.07
				ds.height = 0.05
				d.mesh = ds
				d.material_override = dot
				var ang := TAU * i / 6.0
				d.position = Vector3(cos(ang) * 0.3, 0.32, sin(ang) * 0.3)
				root.add_child(d)
		"eyes":
			var em := StandardMaterial3D.new()
			em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			em.albedo_color = col
			for sx in [-1.0, 1.0]:
				var e := MeshInstance3D.new()
				var es := SphereMesh.new()
				es.radius = 0.06
				es.height = 0.12
				e.mesh = es
				e.material_override = em
				e.position = Vector3(sx * 0.14, 0.0, 0.0)
				root.add_child(e)
		"ears":
			# острые уши гоблина: торчат в стороны и чуть назад из-под капюшона
			for sx in [-1.0, 1.0]:
				var ear := _cone(0.13, 0.62, 4, col)
				ear.rotation_degrees = Vector3(-15.0, 0.0, -sx * 72.0)
				ear.position = Vector3(sx * 0.42, 0.0, 0.0)
				root.add_child(ear)
		"cone_hat":
			# высокий колпак гнома с полями
			var hat := _cone(0.5, 1.15, 8, col)
			hat.position = Vector3(0.0, 0.02, 0.0)
			hat.rotation_degrees = Vector3(-10.0, 0.0, 6.0)
			root.add_child(hat)
			var brim := _cyl(0.62, 0.62, 0.08, 10, col.darkened(0.25))
			root.add_child(brim)
		"tusks":
			# клыки огра из нижней челюсти, вверх и чуть в стороны
			for sx in [-1.0, 1.0]:
				var t := _cone(0.07, 0.3, 5, Color(0.95, 0.92, 0.8))
				t.position = Vector3(sx * 0.2, 0.0, 0.0)
				t.rotation_degrees = Vector3(-12.0, 0.0, -sx * 14.0)
				root.add_child(t)
		"horns":
			# рога: из макушки в стороны и вверх
			for sx in [-1.0, 1.0]:
				var h := _cone(0.14, 0.62, 6, col)
				h.position = Vector3(sx * 0.4, 0.0, 0.0)
				h.rotation_degrees = Vector3(-15.0, 0.0, -sx * 48.0)
				root.add_child(h)
		"crown":
			# корона вожака: золотой обруч с зубцами
			var band := _cyl(0.44, 0.4, 0.16, 10, col, 0.7)
			root.add_child(band)
			for i in 5:
				var ang := TAU * i / 5.0
				var sp := _cone(0.08, 0.2, 4, col, 0.7)
				sp.position = Vector3(cos(ang) * 0.38, 0.06, sin(ang) * 0.38)
				root.add_child(sp)
		"nose_ring":
			var ring := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 0.07
			tm.outer_radius = 0.11
			tm.rings = 10
			tm.ring_segments = 6
			ring.mesh = tm
			ring.material_override = _mat(col, 0.8)
			ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			root.add_child(ring)
		_:
			return null
	return root


static var _rim_mat: ShaderMaterial


## Контурный свет: второй проход у всех материалов персонажа (общий на всех; см. art/shaders/char_rim.gdshader).
static func rim_material() -> ShaderMaterial:
	if _rim_mat == null:
		_rim_mat = ShaderMaterial.new()
		_rim_mat.shader = load("res://art/shaders/char_rim.gdshader") as Shader
	return _rim_mat


static func _rim_all(root: Node) -> void:
	for mi_n in _meshes(root):
		var mi := mi_n as MeshInstance3D
		if mi.mesh == null:
			continue
		if mi.material_override is BaseMaterial3D:
			if (mi.material_override as BaseMaterial3D).next_pass == null:
				(mi.material_override as BaseMaterial3D).next_pass = rim_material()
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i) as BaseMaterial3D
			if m != null and m.next_pass == null:
				m.next_pass = rim_material()


static func _mat(col: Color, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.35 if metal > 0.0 else 0.65
	m.metallic = metal
	return m


## Конус (основание внизу, остриё вверх по +Y) в стиле KayKit: мало граней.
static func _cone(r: float, h: float, seg: int, col: Color, metal: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = seg
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = _mat(col, metal)
	# основание конуса — в точке крепления
	var holder := MeshInstance3D.new()
	mi.position = Vector3(0.0, h * 0.5, 0.0)
	holder.add_child(mi)
	return holder


static func _cyl(top: float, bottom: float, h: float, seg: int, col: Color, metal: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top
	cm.bottom_radius = bottom
	cm.height = h
	cm.radial_segments = seg
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = _mat(col, metal)
	return mi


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
	if stride_mul != 1.0 and nm in STRIDE_CLIPS:
		speed *= stride_mul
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
		if skip_items and _in_hand(root, m):
			continue
		var b := _rel_xform(root, m) * m.mesh.get_aabb()
		if first:
			box = b
			first = false
		else:
			box = box.merge(b)
	return box


## Предмет в руке (меш под слотом руки на любой глубине) — в габарит тела не входит.
static func _in_hand(root: Node, n: Node) -> bool:
	var cur := n.get_parent()
	while cur != null and cur != root:
		if cur is BoneAttachment3D and str(cur.name).begins_with("handslot"):
			return true
		cur = cur.get_parent()
	return false


static func _rel_xform(root: Node3D, n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t

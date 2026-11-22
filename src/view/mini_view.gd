class_name MiniView
extends Node3D
## Объёмная фигурка на столе. Собирается кодом из частей с суставами (таз, голова, руки, ноги)
## и оживает процедурной анимацией: стойка, шаг, удар, плетение, отдача, гибель.
## Модель выбирается полем "model" в data/enemies.json; цвет — полем "color".
## Если модели нет, а есть PNG в поле "art" — ставится картонный стэнди.

## Пресеты моделей. tint — какую часть красит поле "color" врага.
const MODELS := {
	"wizard": {"h": 0.98, "bulk": 1.0, "robe": true, "skin": "#e8c39e", "cloth": "#34479e", "trim": "#d9b45a", "head": "wizard", "weapon": "staff", "orb": "#9fd0ff"},
	"goblin": {"h": 0.72, "bulk": 0.95, "skin": "#6aa84f", "cloth": "#6b4a2b", "head": "goblin", "weapon": "dagger", "tint": "skin"},
	"ogre": {"h": 1.3, "bulk": 1.75, "skin": "#b98a62", "cloth": "#4d3b2a", "head": "ogre", "weapon": "club", "tint": "skin"},
	"skeleton": {"h": 1.0, "bulk": 0.62, "skin": "#e6e0d0", "cloth": "#d8d2c2", "head": "skull", "weapon": "bow"},
	"cultist": {"h": 1.0, "bulk": 1.0, "robe": true, "skin": "#120a16", "cloth": "#6b3a8a", "trim": "#c9a64a", "head": "hood", "weapon": "staff", "orb": "#ff8a3a", "tint": "cloth"},
	"echo": {"h": 1.45, "bulk": 1.25, "robe": true, "float": true, "skin": "#f2ead8", "cloth": "#1c1a2e", "trim": "#d9b45a", "head": "mask", "weapon": "tome", "orb": "#ffd27a"},
	"blot": {"blob": true, "h": 0.55, "skin": "#16162a", "tint": "skin"},
	# помощники ученика
	"golem": {"h": 1.25, "bulk": 1.9, "skin": "#8c8c96", "cloth": "#767680", "trim": "#6fcf5a", "head": "golem", "weapon": "none", "tint": "skin"},
	"knight": {"h": 1.05, "bulk": 1.3, "skin": "#c9d3ee", "cloth": "#8ea0cf", "trim": "#e8d28a", "head": "knight", "weapon": "sword", "tint": "cloth"},
	"imp": {"h": 0.6, "bulk": 0.8, "float": true, "skin": "#d8503a", "cloth": "#8a2d22", "head": "imp", "weapon": "none", "tint": "skin"},
	"gnome": {"h": 0.58, "bulk": 1.0, "skin": "#e8b89a", "cloth": "#3a5fb0", "trim": "#d9b45a", "head": "wizard", "weapon": "dagger", "tint": "cloth"},
	"altushka": {"h": 0.98, "bulk": 0.85, "robe": true, "skin": "#f3d9cd", "cloth": "#1e1b26", "trim": "#ff5fa8", "head": "alt", "weapon": "none"},
	"beast": {"special": "beast"},
	"wisp": {"special": "wisp"},
	"torchwisp": {"special": "torchwisp"},
	"cloud": {"special": "cloud"},
	"totem": {"special": "totem"},
	"dragon": {"special": "dragon"},
}

var entity_id := ""
var kind := "enemy"
var body := Node3D.new()
var hp_label: Label3D
var status_label: Label3D
var intent_label: Label3D
var top := 1.1
var unit := 1.0

var _hips: Node3D
var _head: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _robe: Node3D
var _blob: Node3D
var _orb_light: OmniLight3D
var _hips_y := 0.0
var _anim := "idle"
var _t := 0.0
var _phase := 0.0
var _arms_busy := false
var _lock_l := false
var _lock_r := false
var _floating := false
var _rigged := false
var _dead := false
var _h := 1.0


## Чем бьёт (меч, топор, дубина, кулаки, когти, лук, посох) — выбирает анимацию удара.
var weapon := ""


func setup(e: EntityState) -> void:
	entity_id = e.id
	kind = e.kind
	weapon = e.weapon
	unit = BoardView.TILE
	_phase = randf() * TAU
	add_child(body)
	body.scale = Vector3.ONE * unit * 1.28
	var col := Color(e.color)
	if e.kind == "prop":
		# предмет с моделью (статуя — каменная копия персонажа, бочки, ящики) стоит неподвижно
		if not _try_mesh(e, e.def_id == "statue"):
			_build_prop(e, col)
	elif _try_mesh(e):
		pass
	elif MODELS.has(e.model):
		_build_model(MODELS[e.model], col, e.kind)
	elif e.art != "" and ResourceLoader.exists(e.art):
		_build_standee(e, col)
	else:
		_build_model(MODELS["goblin"], col, e.kind)
	top *= unit * 1.28
	hp_label = _make_label(Vector3(0, top + 0.1, 0), 26, Color(1, 0.95, 0.85))
	status_label = _make_label(Vector3(0, top - 0.05, 0), 19, Color(0.75, 0.9, 1.0))
	intent_label = _make_label(Vector3(0, top + 0.27, 0), 22, Color(1.0, 0.62, 0.3))
	if e.kind == "player":
		body.rotation.y = PI / 2.0
	update_from(e)


func _make_label(pos: Vector3, size: int, col: Color) -> Label3D:
	var l := Label3D.new()
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.render_priority = 5
	l.font_size = size
	l.pixel_size = 0.0045
	l.outline_size = 12
	l.outline_modulate = Color(0, 0, 0, 0.85)
	l.modulate = col
	l.position = pos
	add_child(l)
	return l


# ---------------------------------------------------------------- детали

func _mat(c: Color, rough: float = 0.65, glow: float = 0.0, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	return m


func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi


func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


static func _sphere(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 20
	m.rings = 10
	return m


static func _capsule(r: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = maxf(h, r * 2.0)
	m.radial_segments = 16
	m.rings = 6
	return m


static func _cone(r_bottom: float, r_top: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.bottom_radius = r_bottom
	m.top_radius = r_top
	m.height = h
	m.radial_segments = 18
	m.rings = 1
	return m


static func _box(x: float, y: float, z: float) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = Vector3(x, y, z)
	return m


## Подставка миниатюры: тёмный диск с цветной кромкой (синяя у ученика, красная у врагов).
func _base(k: String, r: float = 0.34) -> void:
	_part(body, _cone(r, r * 0.94, 0.05), _mat(Color(0.07, 0.06, 0.06), 0.5), Vector3(0, 0.025, 0))
	var rim := Color(0.3, 0.5, 1.0) if k == "player" else (Color(0.3, 0.85, 0.4) if k == "ally" else Color(0.75, 0.2, 0.15))
	var ring := TorusMesh.new()
	ring.inner_radius = r * 0.93
	ring.outer_radius = r * 1.0
	ring.rings = 24
	ring.ring_segments = 6
	_part(body, ring, _mat(rim, 0.4, 0.6), Vector3(0, 0.045, 0), Vector3.ZERO, Vector3(1, 0.5, 1))


# ---------------------------------------------------------------- объёмные модели из картинок

var _mesh_pivot: Node3D
var _skel: Skeleton3D
var _walk_amp := 0.55
var _bones := {}      # имя кости -> {"i", "P" (глобальный базис родителя в покое), "rest" (локальный базис покоя)}
var _arm_down := {}   # имя плеча -> поворот, опускающий руку вдоль тела


static func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var r := _find_skeleton(c)
		if r != null:
			return r
	return null


## Скелет из Blender (имена костей как у манекена UE): готовим повороты и «руки вниз» для моделей в Т-позе.
func _setup_skeleton(skel: Skeleton3D) -> void:
	_skel = skel
	for i in skel.get_bone_count():
		var par := skel.get_bone_parent(i)
		_bones[skel.get_bone_name(i)] = {"i": i, "P": skel.get_bone_global_rest(par).basis if par >= 0 else Basis.IDENTITY, "rest": skel.get_bone_rest(i).basis}
	for side in ["_l", "_r"]:
		var ua := skel.find_bone("upperarm" + side)
		var la := skel.find_bone("lowerarm" + side)
		if ua >= 0 and la >= 0:
			var dir := (skel.get_bone_global_rest(la).origin - skel.get_bone_global_rest(ua).origin).normalized()
			var axis := dir.cross(Vector3.DOWN)
			var ang := dir.angle_to(Vector3.DOWN)
			_arm_down["upperarm" + side] = Basis(axis.normalized(), ang * 0.8) if axis.length() > 0.001 and ang > 0.05 else Basis.IDENTITY
	# прокси-узлы: готовые анимации выпада, плетения и отдачи крутят их, а мы читаем углы
	_arm_l = Node3D.new()
	_arm_r = Node3D.new()
	_hips = Node3D.new()
	# клипы движений (Quaternius UAL, CC0): если скелет подходит — дальше двигают они
	_rt = AnimLib.get_lib().bind(skel)
	if not _rt.is_empty():
		for i in skel.get_bone_count():
			_gpos[skel.get_bone_name(i)] = skel.get_bone_global_rest(i).origin
		_pelvis_i = skel.find_bone("pelvis")
		if _pelvis_i >= 0:
			_pelvis_rest = skel.get_bone_rest(_pelvis_i).origin
			var pp := skel.get_bone_parent(_pelvis_i)
			_pelvis_up = (skel.get_bone_global_rest(pp).basis.inverse() if pp >= 0 else Basis.IDENTITY) * Vector3.UP
		var wi := skel.find_bone("weapon_" + str(_rt.get("prop", "")))
		if wi >= 0:
			_wep_dir = _weapon_dir_from_skin(skel, "weapon_" + str(_rt.get("prop", "")))
		# ширина бёдер → насколько руки отведены от тела (коренастым — шире)
		if _gpos.has("thigh_l") and _gpos.has("thigh_r") and _gpos.has("head") and _gpos.has("foot_l"):
			var hh: float = maxf(0.1, (_gpos["head"] as Vector3).y - (_gpos["foot_l"] as Vector3).y)
			var hip: float = absf((_gpos["thigh_l"] as Vector3).x - (_gpos["thigh_r"] as Vector3).x) / hh
			_arm_spread = clampf(0.22 + (hip - 0.11) * 3.0, 0.2, 0.45)
		play_clip(_idle_clip())


# ---------------------------------------------------------------- клипы движений (перенос с библиотеки)

var _rt := {}            # привязка к AnimLib (пусто — двигаем кости из кода, как раньше)
var _gpos := {}          # кость → позиция в позе покоя (пространство скелета)
var _pelvis_i := -1
var _pelvis_rest := Vector3.ZERO
var _pelvis_up := Vector3.UP
const FOOT_CHAINS := [["pelvis", "thigh_l", "calf_l", "foot_l", "ball_l"], ["pelvis", "thigh_r", "calf_r", "foot_r", "ball_r"]]
var _clip := ""
var _clip_t := 0.0
var _clip_speed := 1.0
var _clip_loop := true
var _clip_hold := false
var _prev_w := {}        # позы для плавного перехода между клипами
var _last_w := {}
var _blend := 1.0
const BLEND_SEC := 0.18


## Стойка: спокойная у всех; у кого в руке посох или лук — рука с предметом вперёд (предмет стоит ровно).
func _idle_clip() -> String:
	return "Idle"


## Лук держат перед собой; меч, топор, дубина висят в опущенной руке клинком вниз;
## посох стоит на земле сбоку — рука как на листе (посох часто сросся с подолом, двигать его — рвать юбку).
func _holds_forward() -> bool:
	return _prop_side() != "" and not (weapon in ["sword", "axe", "club", "fists", "claws"]) and not _planted()


func _melee() -> bool:
	return _prop_side() != "" and weapon in ["sword", "axe", "club"]


const WEAPON_UP := Vector3(0.0, -0.45, 0.89)   # спокойный хват: остриё вперёд и к земле (пространство скелета: Y вверх, Z вперёд)
const SPINE_BONES := ["spine_01", "spine_02", "spine_03", "spine_04", "spine_05", "neck_01", "neck_02", "neck", "head", "Head"]
var _wep_dir := Vector3.DOWN   # куда смотрит предмет от кисти в позе покоя
var _wep_rel := Quaternion.IDENTITY


## Посох стоит на месте (как на листе, нижним концом на полу), а рука опускается вдоль него, насколько
## хватает длины руки: двухзвенная IK плеча и локтя к точке на посохе; локоть уходит наружу и назад.
func _staff_ik(w: Dictionary, drop: float) -> void:
	if not _planted():
		return
	var sd := _prop_side()
	var ua := "upperarm_" + sd
	var la := "lowerarm_" + sd
	var hd := "hand_" + sd
	var wb := "weapon_" + sd
	if not (_bones.has(wb) and _gpos.has(ua) and _gpos.has(la) and _gpos.has(hd)):
		return
	var rs: Vector3 = _gpos[ua]
	var re: Vector3 = _gpos[la]
	var rh: Vector3 = _gpos[hd]
	var l1 := rs.distance_to(re)
	var l2 := re.distance_to(rh)
	var s := _fk_pos(w, ua) - Vector3(0.0, drop, 0.0)
	var reach := (l1 + l2) * 0.97
	var hv := Vector2(rh.x - s.x, rh.z - s.z).length()
	var t := rh
	if hv < reach:
		t.y = minf(rh.y, maxf(s.y - reach * 0.85, s.y - sqrt(reach * reach - hv * hv)))
	var d := maxf(0.001, s.distance_to(t))
	var dir := (t - s) / d
	var ca := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var pole := Vector3(signf(rh.x - rs.x), -0.3, -0.6)
	var perp := (pole - dir * pole.dot(dir)).normalized()
	var e := s + l1 * (dir * ca + perp * sqrt(1.0 - ca * ca))
	var h := e + l2 * (t - e).normalized()
	w[ua] = Quaternion((re - rs).normalized(), (e - s).normalized())
	w[la] = Quaternion((rh - re).normalized(), (h - e).normalized())
	w[hd] = w[la]
	w[wb] = Quaternion.IDENTITY
	# посох остаётся там же, где на листе: кисть «перехватила» его ниже
	var hb: Basis = Basis(w[hd] as Quaternion) * (_bones[wb]["P"] as Basis)
	var i := int(_bones[wb]["i"])
	_skel.set_bone_pose_position(i, _skel.get_bone_rest(i).origin + hb.inverse() * (rh - h))


## Положение кости в позе (в осях модели) по цепочке от корня: прямая кинематика по мировым поворотам w.
func _fk_pos(w: Dictionary, bone: String) -> Vector3:
	var par: Dictionary = _rt["parent"]
	var chain: Array = []
	var cur := bone
	while cur != "":
		chain.push_front(cur)
		cur = str(par.get(cur, ""))
	var pos: Vector3 = _gpos.get(chain[0], Vector3.ZERO)
	for k in range(1, chain.size()):
		var pb: String = chain[k - 1]
		if not _gpos.has(chain[k]) or not _gpos.has(pb):
			break
		pos += (w.get(pb, Quaternion.IDENTITY) as Quaternion) * ((_gpos[chain[k]] as Vector3) - (_gpos[pb] as Vector3))
	return pos


## Спокойная рука: плечо вниз, чуть в сторону и вперёд, локоть слегка согнут; swing — мах вперёд-назад (радианы).
var _arm_drawn := {}   # сторона -> рука на листе уже опущена (её не трогаем)
var _arm_spread := 0.22
var _pose_drawn := false   # из данных: mesh_pose = "drawn"


## Куда от кисти лежит оружие: центр вершин, целиком привязанных к кости оружия, относительно её начала (в кисти).
func _weapon_dir_from_skin(skel: Skeleton3D, bone: String) -> Vector3:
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
	return Vector3.DOWN


func _arm_calm(w: Dictionary, sd: String, swing: float) -> void:
	var ua := "upperarm_" + sd
	var la := "lowerarm_" + sd
	var hd := "hand_" + sd
	if not (_gpos.has(ua) and _gpos.has(la) and _gpos.has(hd)):
		return
	var side := 1.0 if sd == "l" else -1.0
	var rot := Basis(Vector3.RIGHT, -swing)
	var tu: Vector3 = rot * Vector3(side * _arm_spread, -1.0, 0.05).normalized()
	var tl: Vector3 = rot * Vector3(side * _arm_spread * 0.55, -1.0, 0.32).normalized()
	var du: Vector3 = ((_gpos[la] as Vector3) - (_gpos[ua] as Vector3)).normalized()
	var dl: Vector3 = ((_gpos[hd] as Vector3) - (_gpos[la] as Vector3)).normalized()
	var qu := Quaternion(du, tu)
	var ql := Quaternion(dl, tl)
	_arm_drawn[sd] = du.dot(Vector3.DOWN) > 0.9 or _pose_drawn   # на листе рука почти вертикально — не трогаем
	if _arm_drawn[sd]:
		# на листе руки уже опущены: оставляем как нарисовано (никаких растяжек), только лёгкий мах на ходу
		qu = Quaternion(Vector3.RIGHT, -swing)
		ql = qu
	w[ua] = qu
	w[la] = ql
	w[hd] = ql
	if w.has("clavicle_" + sd):
		w["clavicle_" + sd] = Quaternion.IDENTITY


## Рука не уходит за спину: если плечо в клипе смотрит назад, вся рука поворачивается вокруг плеча чуть вперёд.
func _arm_forward(w: Dictionary, sd: String) -> void:
	var ua := "upperarm_" + sd
	var la := "lowerarm_" + sd
	if not w.has(ua) or not _gpos.has(ua) or not _gpos.has(la):
		return
	var d0: Vector3 = ((_gpos[la] as Vector3) - (_gpos[ua] as Vector3)).normalized()
	var d: Vector3 = (w[ua] as Quaternion) * d0
	if d.z >= 0.12:
		return
	var tgt := Vector3(d.x, d.y, 0.12).normalized()
	var q := Quaternion(d.normalized(), tgt)
	for nm in ["upperarm_", "lowerarm_", "hand_"]:
		if w.has(nm + sd):
			w[nm + sd] = q * (w[nm + sd] as Quaternion)


func _planted() -> bool:
	return _prop_side() != "" and weapon in ["staff", "magic"]


const HOLD_CLIP := "Spell_Simple_Idle"   # в клипе вперёд вытянута левая рука
## В каких клипах работает левая рука (остальные — правая); если предмет в другой руке — клип зеркалим.
const LEFT_HAND_CLIPS := ["Spell_Simple_Idle", "Spell_Simple_Enter", "Spell_Simple_Exit", "Spell_Simple_Shoot"]
const ARM_BONES := ["clavicle", "upperarm", "lowerarm", "hand", "weapon"]
const SWING_CLIPS := ["Sword_Attack", "Punch_Jab", "Punch_Cross"]
const ARM_ACT_K := 0.4   # доля движения руки из клипа в ударе и колдовстве
## Сколько движения ног и таза брать из клипа: у фигурок длинные юбки и плащи, широкая стойка их рвёт.
const LEG_K := {"Idle": 0.2, "Spell_Simple_Idle": 0.35, "Walk": 0.7, "Sword_Attack": 0.45, "Punch_Jab": 0.5, "Punch_Cross": 0.5, "Pistol_Shoot": 0.4, "Spell_Simple_Shoot": 0.4, "Hit_Chest": 0.5, "Hit_Head": 0.5}
const LEG_BONES := ["pelvis", "thigh_l", "calf_l", "foot_l", "ball_l", "thigh_r", "calf_r", "foot_r", "ball_r"]


func _prop_side() -> String:
	return str(_rt.get("prop", ""))


func _mirror_for(clip: String) -> bool:
	var side := _prop_side()
	if side == "":
		return false
	if _planted():
		return (clip in LEFT_HAND_CLIPS) == (side == "l")   # посох стоит — колдует свободная рука
	return (clip in LEFT_HAND_CLIPS) != (side == "l")


## Включить клип: loop — по кругу, иначе один раз; hold — застыть на последнем кадре (смерть).
func play_clip(name_: String, loop: bool = true, speed: float = 1.0, hold: bool = false) -> void:
	var lib := AnimLib.get_lib()
	if _rt.is_empty() or not lib.anims.has(name_):
		return
	if name_ == _clip and loop and _clip_loop:
		return
	_prev_w = _last_w.duplicate()
	_blend = 0.0 if not _prev_w.is_empty() else 1.0
	_clip = name_
	_clip_t = 0.0
	_clip_speed = speed
	_clip_loop = loop
	_clip_hold = hold


func _base_clip() -> String:
	if _tpose_k > 0.5:
		return AnimLib.TPOSE
	if _anim == "walk":
		return "Walk"
	return _idle_clip()


## Кадр клипа на наш скелет: мировые повороты костей → локальные позы (родитель раньше ребёнка).
func _animate_clip(delta: float) -> void:
	var lib := AnimLib.get_lib()
	if _clip_loop and _clip != _base_clip() and not _dead:
		play_clip(_base_clip())
	_clip_t += delta * _clip_speed
	var length: float = lib.lengths.get(_clip, 1.0)
	var t := _clip_t
	if _clip_loop:
		t = fposmod(_clip_t, maxf(0.01, length))
	elif _clip_t >= length:
		if _clip_hold:
			t = length
		else:
			play_clip(_base_clip())
			t = 0.0
	var w := lib.world_deltas(_rt, _clip, t, _mirror_for(_clip))
	# в покое и на ходу руки спокойно опущены (своя поза, не из клипа: в клипах руки уходят назад и вширь),
	# на ходу — небольшой мах; в ударе, выстреле, колдовстве и при попадании — как в клипе
	if _clip == "Walk" or _clip == "Idle":
		var swing := 0.0
		if _clip == "Walk":
			swing = sin(TAU * t / maxf(0.01, length)) * 0.3
		for sd in ["l", "r"]:
			_arm_calm(w, sd, (swing if sd == "l" else -swing) + sin(_t * 1.3 + _phase) * 0.02)
		# корпус и голова прямо: наклоны клипа у фигурок в шлемах и плащах выглядят как сутулость
		for b in SPINE_BONES:
			if w.has(b):
				w[b] = Quaternion.IDENTITY.slerp(w[b], 0.3)
	else:
		# удар, выстрел, колдовство, попадание: рука проходит только часть пути клипа от спокойной позы —
		# иначе плащ, рукава и украшения шлема, частично привязанные к руке, растягиваются
		var calm := w.duplicate()
		for sd in ["l", "r"]:
			_arm_calm(calm, sd, 0.0)
		for sd in ["l", "r"]:
			for nm in ["upperarm_", "lowerarm_", "hand_"]:
				var b: String = nm + sd
				if w.has(b) and calm.has(b):
					w[b] = (calm[b] as Quaternion).slerp(w[b], ARM_ACT_K)
		for b in SPINE_BONES:
			if w.has(b):
				w[b] = Quaternion.IDENTITY.slerp(w[b], 0.25)   # плащ привязан к тазу: сильный разворот торса рвёт его
	# оружие: посох и лук стоят ровно (как на листе); меч, топор, дубина — клинком вперёд-вверх; в ударе идёт за кистью
	var ws := "weapon_" + _prop_side()
	if _prop_side() != "" and w.has(ws):
		if _clip in SWING_CLIPS:
			if _melee() and _wep_rel != Quaternion.IDENTITY:
				w[ws] = (w["hand_" + _prop_side()] as Quaternion) * _wep_rel
		elif _melee() and weapon != "club" and not _arm_drawn.get(_prop_side(), false):
			w[ws] = Quaternion(_wep_dir, WEAPON_UP)
			_wep_rel = (w["hand_" + _prop_side()] as Quaternion).inverse() * (w[ws] as Quaternion)
		else:
			w[ws] = Quaternion.IDENTITY
			if _melee():
				_wep_rel = (w["hand_" + _prop_side()] as Quaternion).inverse()
	var lk: float = LEG_K.get(_clip, 1.0)
	if lk < 1.0:
		var al: Dictionary = _rt["align"]
		for b in LEG_BONES:
			if w.has(b):
				var still: Quaternion = al.get(b, Quaternion.IDENTITY)
				w[b] = still.slerp(w[b], lk)
	_apply_kick(w, delta)
	if _blend < 1.0:
		_blend = minf(1.0, _blend + delta / BLEND_SEC)
		for b in w.keys():
			if _prev_w.has(b):
				w[b] = (_prev_w[b] as Quaternion).slerp(w[b], _blend)
	_last_w = w
	# стопы на пол: клип сгибает колени, а таз мы не опускаем — считаем, на сколько поднялась нижняя стопа
	if _pelvis_i >= 0:
		var lo_rest := INF
		var lo_pose := INF
		for chain in FOOT_CHAINS:
			var pos: Vector3 = _gpos.get(chain[0], Vector3.ZERO)
			for k in range(1, chain.size()):
				var b: String = chain[k]
				var pb: String = chain[k - 1]
				if not _gpos.has(b) or not _gpos.has(pb):
					break
				pos += (w.get(pb, Quaternion.IDENTITY) as Quaternion) * ((_gpos[b] as Vector3) - (_gpos[pb] as Vector3))
				if k >= 3:
					lo_rest = minf(lo_rest, (_gpos[b] as Vector3).y)
					lo_pose = minf(lo_pose, pos.y)
		var drop := lo_pose - lo_rest if lo_pose < INF and lo_rest < INF else 0.0
		_skel.set_bone_pose_position(_pelvis_i, _pelvis_rest - _pelvis_up * drop)
		_staff_ik(w, drop)
	var par: Dictionary = _rt["parent"]
	for b in _rt["order"]:
		var p: String = par.get(b, "")
		var wp: Quaternion = w.get(p, Quaternion.IDENTITY)
		_pose(b, Basis(wp.inverse() * (w[b] as Quaternion)))
	_mesh_pivot.position.y = lerpf(_mesh_pivot.position.y, 0.0, delta * 8.0)
	_update_bow()


## Повернуть кость на world-поворот r (оси модели: X вправо, Y вверх, Z вперёд), не трогая остальных.
func _pose(bone: String, r: Basis) -> void:
	var b: Dictionary = _bones.get(bone, {})
	if b.is_empty():
		return
	var p: Basis = b["P"]
	var local := p.inverse() * r * p * (b["rest"] as Basis)
	_skel.set_bone_pose_rotation(int(b["i"]), local.get_rotation_quaternion())


func _animate_skeleton(delta: float) -> void:
	if not _rt.is_empty():
		_animate_clip(delta)
		return
	var walk := _anim == "walk"
	var sw := sin(_t * 11.0) * (_walk_amp if walk else 0.0)
	if not _arms_busy:
		_arm_l.rotation.x = -sw * 0.9 + sin(_t * 2.0 + _phase) * 0.04
		_arm_r.rotation.x = sw * 0.9 - sin(_t * 2.0 + _phase) * 0.04
	var al := _arm_l.rotation.x * (1.0 - _tpose_k)
	var ar := _arm_r.rotation.x * (1.0 - _tpose_k)
	# Т-поза: «руки вниз» плавно снимается, остаётся поза покоя модели — руки в стороны
	var down_l := (_arm_down.get("upperarm_l", Basis.IDENTITY) as Basis).slerp(Basis.IDENTITY, _tpose_k)
	var down_r := (_arm_down.get("upperarm_r", Basis.IDENTITY) as Basis).slerp(Basis.IDENTITY, _tpose_k)
	# боковой мах (дубина, натяжение лука) — поворот вокруг оси «вперёд»
	_pose("upperarm_l", Basis(Vector3.BACK, _arm_l.rotation.z) * Basis(Vector3.RIGHT, al) * down_l)
	_pose("upperarm_r", Basis(Vector3.BACK, _arm_r.rotation.z) * Basis(Vector3.RIGHT, ar) * down_r)
	_pose("lowerarm_l", Basis(Vector3.RIGHT, minf(al, 0.0) * 0.35))
	_pose("lowerarm_r", Basis(Vector3.RIGHT, minf(ar, 0.0) * 0.35))
	_pose("thigh_l", Basis(Vector3.RIGHT, sw))
	_pose("thigh_r", Basis(Vector3.RIGHT, -sw))
	_pose("calf_l", Basis(Vector3.RIGHT, maxf(0.0, sw) * 0.9))
	_pose("calf_r", Basis(Vector3.RIGHT, maxf(0.0, -sw) * 0.9))
	var lean := _hips.rotation.x + (0.08 if walk else 0.0)
	_pose("spine_01", Basis(Vector3.RIGHT, lean * 0.4))
	# поворот корпуса при замахе (меч, дубина, лук)
	_pose("spine_03", Basis(Vector3.UP, _hips.rotation.y) * Basis(Vector3.RIGHT, lean * 0.4 + sin(_t * 1.6 + _phase) * 0.012))
	_pose("head", Basis(Vector3.UP, sin(_t * 0.8 + _phase) * 0.18))
	# фигурка пружинит на ходу и чуть покачивается
	if walk:
		_mesh_pivot.position.y = absf(sin(_t * 11.0)) * 0.035
	else:
		_mesh_pivot.position.y = lerpf(_mesh_pivot.position.y, 0.0, delta * 8.0)



static func _collect_aabb(n: Node, xf: Transform3D, acc: Array) -> void:
	var here := xf
	if n is Node3D:
		here = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var box: AABB = here * (n as MeshInstance3D).mesh.get_aabb()
		acc.append(box if acc.is_empty() else (acc[0] as AABB).merge(box))
		if acc.size() > 1:
			acc.remove_at(0)
	for c in n.get_children():
		_collect_aabb(c, here, acc)


static func _find_texture(n: Node) -> Texture2D:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var mesh := (n as MeshInstance3D).mesh
		for i in mesh.get_surface_count():
			var bm := mesh.surface_get_material(i) as BaseMaterial3D
			if bm != null and bm.albedo_texture != null:
				return bm.albedo_texture
	for c in n.get_children():
		var t := _find_texture(c)
		if t != null:
			return t
	return null


static func _paint_vertex_colors(n: Node, mat: Material) -> void:
	if n is MeshInstance3D:
		(n as MeshInstance3D).material_override = mat
	for c in n.get_children():
		_paint_vertex_colors(c, mat)


## Модель из картинки (Hunyuan3D): масштаб по высоте, центр по ногам, цвета вершин. false — файла нет.
func _try_mesh(e: EntityState, stone: bool = false) -> bool:
	if e.mesh == "" or not ResourceLoader.exists(e.mesh):
		return false
	var scene := load(e.mesh) as PackedScene
	if scene == null:
		return false
	var inst := scene.instantiate()
	var acc: Array = []
	_collect_aabb(inst, Transform3D.IDENTITY, acc)
	if acc.is_empty():
		inst.queue_free()
		return false
	var box: AABB = acc[0]
	var s := e.mesh_h * 1.2 / maxf(0.001, box.size.y)
	var holder := Node3D.new()
	holder.rotation.y = deg_to_rad(e.mesh_yaw)
	body.add_child(holder)
	var model := Node3D.new()
	model.add_child(inst)
	var c := box.get_center()
	model.scale = Vector3.ONE * s
	# люстра висит, туча парит: модель поднята над клеткой
	var lift := 1.45 if e.hanging else (1.15 if e.model == "cloud" else 0.0)
	model.position = Vector3(-c.x * s, 0.06 - box.position.y * s + lift, -c.z * s)
	holder.add_child(model)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _find_texture(inst)
	mat.roughness = 0.8
	mat.metallic = 0.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# стол освещён тускло: чуть подсвечиваем саму текстуру, чтобы лица и рисунок на броне читались
	mat.emission_enabled = true
	mat.emission_texture = mat.albedo_texture
	mat.emission_energy_multiplier = 0.45
	if stone:
		# камень: серый, шершавый, без подсветки текстуры — форма читается светом
		mat.albedo_texture = null
		mat.albedo_color = Color(0.66, 0.65, 0.62)
		mat.roughness = 1.0
		mat.emission_enabled = true   # в полумраке пещеры камень всё равно читается
		mat.emission_texture = null
		mat.emission = Color(0.16, 0.16, 0.15)
	if e.def_id == "powder_barrel":
		# пороховая бочка (заглушка на модели масляной): красная, с тлеющим фитилём сверху — видно, что взорвётся
		mat.albedo_color = Color(1.0, 0.45, 0.35)
		mat.emission = Color(0.35, 0.05, 0.02)
		var fuse := MeshInstance3D.new()
		var fm := CylinderMesh.new()
		fm.top_radius = 0.015
		fm.bottom_radius = 0.02
		fm.height = 0.18
		fuse.mesh = fm
		var fmat := StandardMaterial3D.new()
		fmat.albedo_color = Color(0.15, 0.1, 0.05)
		fuse.material_override = fmat
		fuse.position = Vector3(0.05, e.mesh_h * 1.2 + 0.12, 0)
		fuse.rotation.z = 0.35
		holder.add_child(fuse)
		var spark := OmniLight3D.new()
		spark.light_color = Color(1.0, 0.55, 0.15)
		spark.light_energy = 0.9
		spark.omni_range = 0.6
		spark.position = fuse.position + Vector3(0.04, 0.1, 0)
		holder.add_child(spark)
	_paint_vertex_colors(inst, mat)
	_mesh_pivot = holder
	var sk := _find_skeleton(inst) if e.kind != "prop" else null
	_walk_amp = e.walk_amp
	_pose_drawn = e.mesh_pose == "drawn"
	if sk != null:
		_setup_skeleton(sk)
		# на подставке по центру стоит тело (таз), а не рамка вместе с посохом в вытянутой руке
		if _pelvis_i >= 0:
			var xf := Transform3D.IDENTITY
			var cur: Node = sk
			while cur != null:
				if cur is Node3D:
					xf = (cur as Node3D).transform * xf
				if cur == inst:
					break
				cur = cur.get_parent()
			var pc: Vector3 = xf * sk.get_bone_global_rest(_pelvis_i).origin
			model.position.x = -pc.x * s
			model.position.z = -pc.z * s
	if e.kind != "prop":   # у предметов нет подставки фишки
		_base(e.kind, clampf(maxf(box.size.x, box.size.z) * s * 0.42, 0.26, 0.5))
	top = e.mesh_h * 1.2 + 0.12 + lift
	_h = e.mesh_h
	_rigged = e.kind != "prop"   # предметы не дышат и не покачиваются
	if sk != null and weapon == "bow" and _prop_side() != "" and not _pose_drawn:
		_make_bow()   # руки «как на листе» — лук свой, с листа; иначе — аккуратный лук игры
	return true


var _bow: Node3D
var _bow_hand := -1


## Тонкий лук из картинки восстанавливается плохо (белый зигзаг): прячем его (кость предмета сжимаем в точку)
## и даём в руку аккуратный лук — дуга из двух плеч и тетива. Лук стоит ровно и смотрит туда же, куда фигурка.
func _make_bow() -> void:
	var side := _prop_side()
	var wi := _skel.find_bone("weapon_" + side)
	_bow_hand = _skel.find_bone("hand_" + side)
	if wi < 0 or _bow_hand < 0:
		return
	_skel.set_bone_pose_scale(wi, Vector3.ONE * 0.001)
	var h := _h * 1.2
	_bow = Node3D.new()
	add_child(_bow)
	var wood := _mat(Color(0.24, 0.15, 0.09), 0.75)
	for sg in [1.0, -1.0]:
		_part(_bow, _cone(h * 0.011, h * 0.018, h * 0.2), wood, Vector3(0, sg * h * 0.1, -h * 0.012), Vector3(-sg * 0.12, 0, 0))
		_part(_bow, _cone(h * 0.006, h * 0.011, h * 0.1), wood, Vector3(0, sg * h * 0.235, -h * 0.045), Vector3(-sg * 0.55, 0, 0))
	_part(_bow, _cone(h * 0.02, h * 0.02, h * 0.07), _mat(Color(0.12, 0.08, 0.06), 0.9), Vector3.ZERO)
	_part(_bow, _cone(h * 0.0025, h * 0.0025, h * 0.56), _mat(Color(0.85, 0.82, 0.72), 0.6), Vector3(0, 0, -h * 0.07))


func _update_bow() -> void:
	if _bow == null or _bow_hand < 0:
		return
	_bow.global_position = _skel.global_transform * _skel.get_bone_global_pose(_bow_hand).origin
	_bow.global_basis = Basis(body.global_basis.get_rotation_quaternion())


# ---------------------------------------------------------------- модели существ

func _build_model(p: Dictionary, col: Color, k: String) -> void:
	_h = float(p.get("h", 1.0))
	var skin := Color(str(p.get("skin", "#cccccc")))
	var cloth := Color(str(p.get("cloth", "#555555")))
	if k != "player":
		if str(p.get("tint", "")) == "skin":
			skin = col
		elif str(p.get("tint", "")) == "cloth":
			cloth = col
	if p.has("special"):
		MiniExtra.build_special(self, str(p["special"]), col)
		return
	if p.get("blob", false):
		_build_blob(skin)
		return
	_build_humanoid(p, skin, cloth, k)


## Слизь: целиком процедурная — круглая приплюснутая сфера, равномерно глянцевая со всех сторон,
## глаза по кругу (у чёрной — фиолетовые), подтёки у основания. Пружинит в _process.
func _build_blob(skin: Color) -> void:
	_base("enemy", 0.32)
	_blob = _pivot(body, Vector3(0, 0.03, 0))
	var dark := skin.get_luminance() < 0.15
	var goo := StandardMaterial3D.new()
	goo.albedo_color = Color(0.015, 0.01, 0.02) if dark else skin
	goo.roughness = 0.04
	goo.metallic = 0.15
	goo.metallic_specular = 1.0
	goo.clearcoat_enabled = true
	goo.clearcoat = 1.0
	goo.clearcoat_roughness = 0.05
	goo.rim_enabled = true
	goo.rim = 0.35
	goo.rim_tint = 0.6
	if not dark:
		goo.emission_enabled = true
		goo.emission = skin
		goo.emission_energy_multiplier = 0.6
	var ball := SphereMesh.new()
	ball.radius = 0.3
	ball.height = 0.6
	ball.radial_segments = 48
	ball.rings = 24
	_part(_blob, ball, goo, Vector3(0, 0.2, 0), Vector3.ZERO, Vector3(1, 0.7, 1))
	# подтёки и капли у основания
	for i in 7:
		var ang := TAU * i / 7.0 + 0.3
		var drip := _part(_blob, _sphere(0.06), goo, Vector3(cos(ang) * 0.27, 0.05, sin(ang) * 0.27), Vector3.ZERO, Vector3(1, 0.45, 1))
		drip.scale *= randf_range(0.7, 1.3)
	# глаза по кругу: фиолетовые светящиеся с чёрным зрачком
	var iris := _mat(Color(0.65, 0.3, 1.0) if dark else Color(1.0, 0.9, 0.4), 0.2, 2.4)
	var pupil := _mat(Color(0.01, 0.0, 0.02), 0.1)
	for i in 6:
		var a := TAU * i / 6.0 + (0.5 if i % 2 == 0 else 0.0)
		var y := 0.22 + (0.07 if i % 2 == 0 else -0.01)
		var r := 0.29 if i % 2 == 0 else 0.3
		var p := Vector3(sin(a) * r * 0.97, y, cos(a) * r * 0.97)
		var es := 0.045 if i % 2 == 0 else 0.035
		_part(_blob, _sphere(es), iris, p)
		_part(_blob, _sphere(es * 0.45), pupil, p + Vector3(sin(a), 0, cos(a)) * es * 0.8)
	_rigged = true
	top = 0.62


func _build_humanoid(p: Dictionary, skin: Color, cloth: Color, k: String) -> void:
	var h := _h
	var bulk := float(p.get("bulk", 1.0))
	var robe: bool = p.get("robe", false)
	_floating = p.get("float", false)
	var trim := Color(str(p.get("trim", "#2b2118")))
	var head_kind := str(p.get("head", "goblin"))
	var weapon := str(p.get("weapon", "none"))
	var tr := 0.125 * bulk * h
	var leg := h * (0.3 if head_kind in ["goblin", "ogre", "golem"] else 0.36)
	var torso := h * 0.32
	var head_r := h * (0.2 if head_kind == "goblin" else (0.17 if head_kind in ["ogre", "golem"] else (0.2 if head_kind == "imp" else 0.14)))
	var arm_len := h * 0.31
	var ar := tr * 0.34
	var cloth_m := _mat(cloth, 0.8)
	var skin_m := _mat(skin, 0.6)
	var dark_m := _mat(cloth.darkened(0.45), 0.85)
	var lift := 0.05 + (0.16 * h if _floating else 0.0)

	_base(k, clampf(tr * 2.6, 0.26, 0.42))
	_hips_y = lift + leg
	_hips = _pivot(body, Vector3(0, _hips_y, 0))

	if robe:
		_robe = _pivot(body, Vector3(0, lift, 0))
		var skirt_h := leg + torso * 0.25
		_part(_robe, _cone(tr * 2.1, tr * 1.0, skirt_h), cloth_m, Vector3(0, skirt_h / 2.0, 0))
		_part(_robe, _cone(tr * 2.14, tr * 2.1, h * 0.035), _mat(trim, 0.45, 0.0, 0.5), Vector3(0, h * 0.02, 0))
		if _floating:
			# рваный подол: несколько клиньев, свисающих вниз
			for i in 7:
				var a := i * TAU / 7.0
				_part(_robe, _cone(0.0, tr * 0.55, h * 0.16), cloth_m, Vector3(cos(a) * tr * 1.5, -h * 0.07, sin(a) * tr * 1.5))
	else:
		for side in [-1.0, 1.0]:
			var lp := _pivot(body, Vector3(side * tr * 0.5, _hips_y, 0))
			_part(lp, _capsule(tr * 0.4, leg), dark_m if head_kind != "skull" else skin_m, Vector3(0, -leg / 2.0, 0))
			_part(lp, _box(tr * 0.85, h * 0.05, tr * 1.6), _mat(Color(0.16, 0.11, 0.08), 0.9), Vector3(0, -leg + h * 0.025, tr * 0.3))
			if side < 0.0:
				_leg_l = lp
			else:
				_leg_r = lp

	# туловище
	if head_kind == "skull":
		_part(_hips, _capsule(tr * 0.35, torso), skin_m, Vector3(0, torso / 2.0, 0))
		for i in 4:
			_part(_hips, _box(tr * 2.1, h * 0.022, tr * 1.3), skin_m, Vector3(0, torso * (0.42 + i * 0.15), 0))
		_part(_hips, _box(tr * 1.6, h * 0.05, tr * 1.1), skin_m, Vector3(0, h * 0.02, 0))
	else:
		_part(_hips, _capsule(tr, torso + tr), cloth_m, Vector3(0, torso / 2.0, 0))
		_part(_hips, _cone(tr * 1.04, tr * 1.04, h * 0.04), _mat(trim, 0.45, 0.0, 0.4), Vector3(0, h * 0.02, 0))
	if head_kind == "ogre":
		_part(_hips, _sphere(tr * 1.12), skin_m, Vector3(0, torso * 0.3, tr * 0.3))
	MiniExtra.shoulders(self, head_kind, tr, torso, skin_m, cloth, trim)
	if head_kind == "mask":
		for side in [-1.0, 1.0]:
			_part(_hips, _sphere(tr * 0.7), _mat(trim, 0.35, 0.0, 0.7), Vector3(side * tr * 1.15, torso * 0.95, 0), Vector3.ZERO, Vector3(1.2, 0.7, 1.0))

	# руки
	var sleeve := cloth_m if (robe or head_kind == "ogre") else skin_m
	if head_kind == "ogre":
		sleeve = skin_m
	for side in [-1.0, 1.0]:
		var ap := _pivot(_hips, Vector3(side * (tr + ar * 0.7), torso * 0.9, 0))
		ap.rotation.z = side * 0.13
		_part(ap, _capsule(ar, arm_len), sleeve, Vector3(0, -arm_len / 2.0, 0))
		var hand := _pivot(ap, Vector3(0, -arm_len, 0))
		hand.name = "Hand"
		_part(hand, _sphere(ar * 1.3), skin_m, Vector3.ZERO)
		if side < 0.0:
			_arm_l = ap
		else:
			_arm_r = ap

	# голова
	_head = _pivot(_hips, Vector3(0, torso + head_r * 0.82, 0))
	match head_kind:
		"wizard":
			_head_wizard(head_r, skin_m, cloth, trim)
		"goblin":
			_head_goblin(head_r, skin_m, skin)
		"ogre":
			_head_ogre(head_r, skin_m, skin, cloth)
		"skull":
			_head_skull(head_r, skin_m)
		"hood":
			_head_hood(head_r, cloth_m, cloth, Color(str(p.get("orb", "#ff8a3a"))))
		"mask":
			_head_mask(head_r, cloth_m, skin, trim)
		"golem":
			MiniExtra.head_golem(self, head_r, skin_m, trim)
		"knight":
			MiniExtra.head_knight(self, head_r, cloth, trim)
		"imp":
			MiniExtra.head_imp(self, head_r, skin_m, skin, h)
		"alt":
			MiniExtra.head_alt(self, head_r, skin_m, trim)
	_weapon(weapon, h, Color(str(p.get("orb", "#ffffff"))), trim)

	_rigged = true
	var hat := head_r * (2.6 if head_kind == "wizard" else 1.0)
	top = _hips_y + torso + head_r * 1.8 + hat * 0.6 + 0.05


func _eyes(r: float, mat: Material, x: float, y: float, z: float, size: float) -> void:
	for sx in [-1.0, 1.0]:
		_part(_head, _sphere(r * size), mat, Vector3(sx * x * r, y * r, z * r))


func _head_wizard(r: float, skin_m: Material, cloth: Color, trim: Color) -> void:
	_part(_head, _sphere(r), skin_m, Vector3.ZERO)
	_eyes(r, _mat(Color(0.08, 0.06, 0.05)), 0.36, 0.08, 0.9, 0.12)
	_part(_head, _sphere(r * 0.14), skin_m, Vector3(0, -0.12 * r, 0.98 * r))
	var hat_m := _mat(cloth.darkened(0.25), 0.85)
	var hat := _pivot(_head, Vector3(0, r * 0.55, 0))
	hat.rotation = Vector3(-0.22, 0, 0.08)
	_part(hat, _cone(r * 1.7, r * 1.6, r * 0.12), hat_m, Vector3(0, 0, 0))
	_part(hat, _cone(r * 1.0, r * 0.12, r * 2.1), hat_m, Vector3(0, r * 1.05, 0))
	_part(hat, _cone(r * 1.03, r * 0.95, r * 0.22), _mat(trim, 0.4, 0.0, 0.5), Vector3(0, r * 0.14, 0))
	_part(hat, _sphere(r * 0.2), _mat(trim, 0.3, 1.2), Vector3(0, r * 2.15, 0))
	# шарф ученика
	var scarf := TorusMesh.new()
	scarf.inner_radius = r * 0.55
	scarf.outer_radius = r * 0.95
	scarf.rings = 16
	scarf.ring_segments = 8
	_part(_head, scarf, _mat(Color(0.7, 0.18, 0.15), 0.9), Vector3(0, -r * 0.85, 0), Vector3.ZERO, Vector3(1, 0.8, 1))


func _head_goblin(r: float, skin_m: Material, skin: Color) -> void:
	_part(_head, _sphere(r), skin_m, Vector3.ZERO, Vector3.ZERO, Vector3(1.08, 0.9, 1.0))
	for sx in [-1.0, 1.0]:
		_part(_head, _cone(r * 0.34, 0.0, r * 1.5), skin_m, Vector3(sx * r * 1.45, r * 0.3, -r * 0.1), Vector3(0.25, 0, -sx * 1.25))
	_part(_head, _cone(r * 0.2, 0.0, r * 0.75), _mat(skin.darkened(0.15), 0.6), Vector3(0, -r * 0.05, r * 1.2), Vector3(PI / 2.0, 0, 0))
	_eyes(r, _mat(Color(1.0, 0.85, 0.2), 0.3, 1.8), 0.4, 0.2, 0.84, 0.19)
	_eyes(r, _mat(Color(0.05, 0.03, 0.02)), 0.4, 0.2, 0.99, 0.08)
	_part(_head, _box(r * 0.75, r * 0.07, r * 0.1), _mat(Color(0.12, 0.05, 0.05)), Vector3(0, -r * 0.48, r * 0.83))
	for sx in [-1.0, 1.0]:
		_part(_head, _cone(r * 0.06, 0.0, r * 0.2), _mat(Color(0.95, 0.93, 0.85)), Vector3(sx * r * 0.22, -r * 0.4, r * 0.88))


func _head_ogre(r: float, skin_m: Material, skin: Color, cloth: Color) -> void:
	_part(_head, _sphere(r), skin_m, Vector3.ZERO)
	_part(_head, _box(r * 1.45, r * 0.7, r * 1.3), _mat(skin.darkened(0.1), 0.65), Vector3(0, -r * 0.55, r * 0.18))
	for sx in [-1.0, 1.0]:
		_part(_head, _cone(r * 0.13, 0.0, r * 0.5), _mat(Color(0.95, 0.93, 0.85), 0.4), Vector3(sx * r * 0.45, -r * 0.18, r * 0.84))
		_part(_head, _sphere(r * 0.3), skin_m, Vector3(sx * r * 1.0, r * 0.05, 0), Vector3.ZERO, Vector3(0.5, 1, 0.8))
	_part(_head, _box(r * 1.3, r * 0.2, r * 0.35), _mat(skin.darkened(0.3), 0.7), Vector3(0, r * 0.4, r * 0.78))
	_eyes(r, _mat(Color(0.05, 0.04, 0.03)), 0.36, 0.2, 0.9, 0.11)
	_part(_head, _sphere(r * 0.22), _mat(skin.darkened(0.12), 0.6), Vector3(0, -r * 0.05, r * 0.98))
	_part(_head, _cone(r * 0.42, r * 0.36, r * 0.4), _mat(cloth.lightened(0.1), 0.9), Vector3(r * 0.2, r * 1.05, 0), Vector3(0, 0, -0.2))


func _head_skull(r: float, bone_m: Material) -> void:
	_part(_head, _sphere(r), bone_m, Vector3.ZERO, Vector3.ZERO, Vector3(1, 1.05, 1.05))
	_part(_head, _box(r * 1.0, r * 0.45, r * 0.85), bone_m, Vector3(0, -r * 0.85, r * 0.15))
	_eyes(r, _mat(Color(0.02, 0.02, 0.03)), 0.38, 0.08, 0.74, 0.3)
	_eyes(r, _mat(Color(0.4, 0.85, 1.0), 0.3, 3.0), 0.38, 0.08, 0.96, 0.1)
	_part(_head, _cone(r * 0.12, 0.0, r * 0.25), _mat(Color(0.02, 0.02, 0.03)), Vector3(0, -r * 0.3, r * 0.95))
	for i in 4:
		_part(_head, _box(r * 0.04, r * 0.3, r * 0.04), _mat(Color(0.05, 0.05, 0.05)), Vector3((i - 1.5) * r * 0.2, -r * 0.78, r * 0.58))
	# рваный капюшон
	var hood := _mat(Color(0.2, 0.2, 0.27), 0.95)
	_part(_head, _sphere(r * 1.12), hood, Vector3(0, r * 0.12, -r * 0.3), Vector3.ZERO, Vector3(1.05, 1.0, 0.9))


func _head_hood(r: float, cloth_m: Material, cloth: Color, eye: Color) -> void:
	_part(_head, _sphere(r * 1.18), cloth_m, Vector3.ZERO)
	_part(_head, _cone(r * 0.75, 0.0, r * 1.2), cloth_m, Vector3(0, r * 0.75, -r * 0.65), Vector3(-0.9, 0, 0))
	_part(_head, _sphere(r * 0.88), _mat(Color(0.03, 0.02, 0.04), 1.0), Vector3(0, -r * 0.05, r * 0.42))
	_eyes(r, _mat(eye, 0.3, 4.0), 0.3, 0.02, 1.22, 0.11)
	_part(_head, _cone(r * 1.25, r * 1.2, r * 0.1), _mat(cloth.darkened(0.3), 0.9), Vector3(0, -r * 0.9, 0))


func _head_mask(r: float, cloth_m: Material, bone: Color, trim: Color) -> void:
	_part(_head, _sphere(r * 1.2), cloth_m, Vector3.ZERO)
	_part(_head, _sphere(r), _mat(bone, 0.35), Vector3(0, 0, r * 0.62), Vector3.ZERO, Vector3(0.82, 1.08, 0.42))
	var gold := _mat(trim, 0.3, 3.0)
	for sx in [-1.0, 1.0]:
		_part(_head, _box(r * 0.3, r * 0.07, r * 0.06), gold, Vector3(sx * r * 0.3, r * 0.18, r * 1.02), Vector3(0, 0, -sx * 0.18))
	_part(_head, _box(r * 0.05, r * 0.5, r * 0.05), _mat(Color(0.1, 0.08, 0.12)), Vector3(0, -r * 0.4, r * 1.0))
	for i in 5:
		var a := (i - 2) * 0.42
		_part(_head, _cone(r * 0.1, 0.0, r * 0.75), _mat(trim, 0.3, 0.8, 0.8), Vector3(sin(a) * r * 1.05, r * 1.0 + cos(a) * r * 0.25, 0), Vector3(0, 0, -a))
	var halo := TorusMesh.new()
	halo.inner_radius = r * 1.75
	halo.outer_radius = r * 1.9
	halo.rings = 32
	halo.ring_segments = 6
	_part(_head, halo, _mat(trim, 0.3, 2.5), Vector3(0, r * 0.25, -r * 0.9), Vector3(PI / 2.0, 0, 0))


func _hand(arm: Node3D) -> Node3D:
	return arm.get_node("Hand") as Node3D


func _weapon(kind_: String, h: float, orb: Color, trim: Color) -> void:
	match kind_:
		"dagger":
			var hand := _hand(_arm_r)
			_part(hand, _box(h * 0.035, h * 0.03, h * 0.3), _mat(Color(0.75, 0.76, 0.8), 0.25, 0.0, 0.9), Vector3(0, 0, h * 0.17))
			_part(hand, _box(h * 0.12, h * 0.03, h * 0.03), _mat(Color(0.3, 0.2, 0.1)), Vector3(0, 0, h * 0.03))
		"club":
			var hand2 := _hand(_arm_r)
			var club := _pivot(hand2, Vector3.ZERO)
			club.rotation.x = 1.25
			_part(club, _cone(h * 0.035, h * 0.095, h * 0.62), _mat(Color(0.36, 0.24, 0.13), 0.9), Vector3(0, h * 0.26, 0))
			for i in 5:
				var a := i * TAU / 5.0
				_part(club, _cone(h * 0.02, 0.0, h * 0.07), _mat(Color(0.7, 0.7, 0.72), 0.3, 0.0, 0.8),
					Vector3(cos(a) * h * 0.09, h * 0.48, sin(a) * h * 0.09), Vector3(sin(a) * 1.5, 0, -cos(a) * 1.5))
		"staff":
			_lock_r = true
			_arm_r.rotation.x = -0.55
			var hand3 := _hand(_arm_r)
			var staff := _pivot(hand3, Vector3.ZERO)
			staff.rotation.x = 0.55
			_part(staff, _cone(h * 0.02, h * 0.024, h * 1.15), _mat(Color(0.33, 0.21, 0.11), 0.85), Vector3(0, h * 0.2, 0))
			_part(staff, _cone(h * 0.05, h * 0.02, h * 0.07), _mat(trim, 0.35, 0.0, 0.7), Vector3(0, h * 0.78, 0))
			_part(staff, _sphere(h * 0.075), _mat(orb, 0.2, 5.0), Vector3(0, h * 0.87, 0))
			_orb_light = OmniLight3D.new()
			_orb_light.light_color = orb
			_orb_light.light_energy = 0.7
			_orb_light.omni_range = 2.2
			_orb_light.position = Vector3(0, h * 0.87, 0)
			staff.add_child(_orb_light)
		"bow":
			_lock_l = true
			_arm_l.rotation.x = -1.25
			var hand4 := _hand(_arm_l)
			var bow := _pivot(hand4, Vector3.ZERO)
			bow.rotation.x = 1.25
			var wood := _mat(Color(0.3, 0.2, 0.12), 0.8)
			_part(bow, _cone(h * 0.014, h * 0.02, h * 0.32), wood, Vector3(0, h * 0.15, -h * 0.04), Vector3(-0.3, 0, 0))
			_part(bow, _cone(h * 0.02, h * 0.014, h * 0.32), wood, Vector3(0, -h * 0.15, -h * 0.04), Vector3(0.3, 0, 0))
			_part(bow, _cone(h * 0.004, h * 0.004, h * 0.6), _mat(Color(0.9, 0.9, 0.85)), Vector3(0, 0, -h * 0.09))
			# колчан за спиной
			_part(_hips, _cone(h * 0.045, h * 0.04, h * 0.3), _mat(Color(0.25, 0.15, 0.1)), Vector3(h * 0.06, h * 0.2, -h * 0.1), Vector3(0, 0, -0.35))
		"sword":
			MiniExtra.weapon_sword(self, h, trim)
		"tome":
			var book := _pivot(_hips, Vector3(_h * 0.36, _h * 0.3, _h * 0.3))
			book.rotation = Vector3(-0.5, -0.4, 0)
			_part(book, _box(h * 0.16, h * 0.02, h * 0.22), _mat(Color(0.25, 0.08, 0.1), 0.7), Vector3(-h * 0.08, 0, 0), Vector3(0, 0, 0.25))
			_part(book, _box(h * 0.16, h * 0.02, h * 0.22), _mat(Color(0.25, 0.08, 0.1), 0.7), Vector3(h * 0.08, 0, 0), Vector3(0, 0, -0.25))
			_part(book, _box(h * 0.28, h * 0.012, h * 0.19), _mat(orb, 0.4, 2.2), Vector3(0, h * 0.02, 0))
			_orb_light = OmniLight3D.new()
			_orb_light.light_color = orb
			_orb_light.light_energy = 0.8
			_orb_light.omni_range = 2.4
			book.add_child(_orb_light)


## Картонный стэнди: PNG с прозрачностью на подставке.
func _build_standee(e: EntityState, _col: Color) -> void:
	_base(e.kind)
	var tex: Texture2D = load(e.art)
	var spr := Sprite3D.new()
	spr.texture = tex
	var height := 1.25
	spr.pixel_size = height / float(maxi(1, tex.get_height()))
	spr.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	spr.double_sided = true
	spr.shaded = true
	spr.position = Vector3(0, height / 2.0 + 0.07, 0)
	body.add_child(spr)
	top = height + 0.15


# ---------------------------------------------------------------- предметы

func _build_prop(e: EntityState, col: Color) -> void:
	if MiniExtra.build_prop(self, e, col):
		return
	match e.def_id:
		"oil_barrel":
			_part(body, _cone(0.25, 0.25, 0.6), _mat(col, 0.8), Vector3(0, 0.3, 0))
			_part(body, _cone(0.275, 0.275, 0.3), _mat(col.lightened(0.06), 0.8), Vector3(0, 0.3, 0))
			for y in [0.1, 0.5]:
				_part(body, _cone(0.268, 0.268, 0.045), _mat(Color(0.2, 0.2, 0.22), 0.3, 0.0, 0.8), Vector3(0, y, 0))
			_part(body, _cone(0.22, 0.22, 0.02), _mat(Color(0.12, 0.09, 0.03), 0.1, 0.0, 0.4), Vector3(0, 0.6, 0))
			top = 0.85
		"chandelier":
			var ring := TorusMesh.new()
			ring.inner_radius = 0.26
			ring.outer_radius = 0.33
			_part(body, ring, _mat(col, 0.3, 0.0, 0.8), Vector3(0, 1.85, 0))
			_part(body, _cone(0.015, 0.015, 1.6), _mat(Color(0.3, 0.3, 0.3)), Vector3(0, 2.65, 0))
			var flame_mat := _mat(Color(1, 0.7, 0.3), 0.5, 4.0)
			for i in 4:
				var a := i * PI / 2.0
				var p := Vector3(cos(a) * 0.3, 1.94, sin(a) * 0.3)
				_part(body, _cone(0.03, 0.03, 0.14), _mat(Color(0.95, 0.92, 0.85)), p)
				_part(body, _sphere(0.035), flame_mat, p + Vector3(0, 0.1, 0), Vector3.ZERO, Vector3(1, 1.5, 1))
			var light := OmniLight3D.new()
			light.light_color = Color(1, 0.7, 0.4)
			light.light_energy = 0.8
			light.omni_range = 2.5
			light.position = Vector3(0, 1.9, 0)
			body.add_child(light)
			top = 2.2
		"font":
			_part(body, _cone(0.2, 0.26, 0.14), _mat(col.darkened(0.2), 0.7), Vector3(0, 0.07, 0))
			_part(body, _cone(0.1, 0.12, 0.26), _mat(col, 0.7), Vector3(0, 0.25, 0))
			_part(body, _cone(0.36, 0.14, 0.2), _mat(col, 0.7), Vector3(0, 0.45, 0))
			_part(body, _cone(0.32, 0.32, 0.02), _mat(Color(0.2, 0.45, 0.9), 0.05, 0.5), Vector3(0, 0.55, 0))
			top = 0.85
		"bookshelf":
			_part(body, _box(0.8, 1.1, 0.3), _mat(col, 0.85), Vector3(0, 0.55, 0))
			var book_cols := [Color(0.5, 0.12, 0.1), Color(0.14, 0.25, 0.42), Color(0.22, 0.36, 0.16), Color(0.55, 0.42, 0.15), Color(0.35, 0.16, 0.4)]
			for row in 3:
				_part(body, _box(0.72, 0.03, 0.31), _mat(col.darkened(0.3), 0.85), Vector3(0, 0.2 + row * 0.33, 0.01))
				for i in 7:
					var bh := 0.2 + fmod(i * 0.37 + row * 0.21, 0.08)
					_part(body, _box(0.075, bh, 0.2), _mat(book_cols[(i + row * 2) % book_cols.size()], 0.8),
						Vector3(-0.3 + i * 0.1, 0.22 + row * 0.33 + bh / 2.0, 0.07))
			top = 1.3
		"brazier":
			for i in 3:
				var a := i * TAU / 3.0
				_part(body, _cone(0.018, 0.018, 0.5), _mat(Color(0.18, 0.17, 0.18), 0.4, 0.0, 0.8),
					Vector3(cos(a) * 0.14, 0.24, sin(a) * 0.14), Vector3(sin(a) * 0.3, 0, -cos(a) * 0.3))
			_part(body, _cone(0.14, 0.26, 0.16), _mat(col, 0.4, 0.0, 0.8), Vector3(0, 0.52, 0))
			_part(body, _cone(0.22, 0.22, 0.03), _mat(Color(1.0, 0.35, 0.08), 0.6, 3.5), Vector3(0, 0.6, 0))
			_part(body, _sphere(0.09), _mat(Color(1.0, 0.6, 0.15), 0.5, 5.0), Vector3(0, 0.7, 0), Vector3.ZERO, Vector3(1, 1.6, 1))
			var bl := OmniLight3D.new()
			bl.light_color = Color(1.0, 0.5, 0.2)
			bl.light_energy = 1.2
			bl.omni_range = 3.0
			bl.position = Vector3(0, 0.8, 0)
			body.add_child(bl)
			_orb_light = bl
			top = 1.0
		_:
			_part(body, _box(0.55, 0.5, 0.55), _mat(col, 0.85), Vector3(0, 0.25, 0))
			_part(body, _box(0.6, 0.06, 0.6), _mat(col.darkened(0.3), 0.85), Vector3(0, 0.5, 0))
			top = 0.8


# ---------------------------------------------------------------- подписи

func update_from(e: EntityState) -> void:
	if e.kind == "prop":
		hp_label.text = e.name
		hp_label.modulate = Color(0.9, 0.82, 0.6)
		hp_label.font_size = 23
		status_label.text = ""
		return
	var t := "%s  ♥%d" % [e.name, e.hp]
	if e.ward > 0:
		t += "  ◈%d" % e.ward
	if e.kind == "ally":
		hp_label.modulate = Color(0.72, 1.0, 0.78)
		if e.lifetime > 0:
			t += "  ⏳%d" % e.lifetime
	hp_label.text = t
	var parts := PackedStringArray()
	for s in e.status_list():
		parts.append("%s %d" % [Balance.status_name(s), int(e.statuses[s])])
	status_label.text = " · ".join(parts)


func set_intent(text: String) -> void:
	intent_label.text = text


## Сила Т-позы 0..1: руки разводятся в стороны (у моделей с костями — к позе покоя, она и есть Т-поза).
var _tpose_k := 0.0


## Раскинуть руки и держать, потом опустить: «Что ты мне сделал?»
func tpose(hold: float = 2.2) -> void:
	var tw := create_tween()
	tw.tween_property(self, "_tpose_k", 1.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(hold)
	tw.tween_property(self, "_tpose_k", 0.0, 0.5)
	if not _rigged and _arm_l != null and _arm_r != null:
		# простая фигурка: руки вверх-в стороны
		_arms_busy = true
		var arm := create_tween().set_parallel(true)
		arm.tween_property(_arm_l, "rotation:z", 1.4, 0.35)
		arm.tween_property(_arm_r, "rotation:z", -1.4, 0.35)
		arm.chain().tween_interval(hold)
		arm.chain().tween_property(_arm_l, "rotation:z", 0.0, 0.5)
		arm.parallel().tween_property(_arm_r, "rotation:z", 0.0, 0.5)
		arm.chain().tween_callback(func(): _arms_busy = false)


# ---------------------------------------------------------------- анимация

func _process(delta: float) -> void:
	_t += delta
	if _orb_light != null:
		_orb_light.light_energy = lerpf(_orb_light.light_energy, 0.8, delta * 3.0) + sin(_t * 9.0 + _phase) * 0.02
	if not _rigged or (_dead and _rt.is_empty()):
		return
	if _skel != null:
		_animate_skeleton(delta)
		return
	if _mesh_pivot != null:
		if _anim == "walk":
			_mesh_pivot.position.y = absf(sin(_t * 12.0)) * 0.07
			_mesh_pivot.rotation.x = lerpf(_mesh_pivot.rotation.x, 0.1, delta * 10.0)
		else:
			_mesh_pivot.position.y = lerpf(_mesh_pivot.position.y, sin(_t * 2.0 + _phase) * 0.012, delta * 8.0)
			_mesh_pivot.rotation.x = lerpf(_mesh_pivot.rotation.x, 0.0, delta * 8.0)
			_mesh_pivot.rotation.z = sin(_t * 1.2 + _phase) * 0.02
		return
	if _blob != null:
		var k := 1.0 + sin(_t * (9.0 if _anim == "walk" else 2.6) + _phase) * (0.16 if _anim == "walk" else 0.05)
		_blob.scale = Vector3(1.0 / sqrt(k), k, 1.0 / sqrt(k))
		_blob.position.y = 0.05 + (absf(sin(_t * 9.0)) * 0.12 if _anim == "walk" else 0.0)
		return
	var bob := sin(_t * 2.2 + _phase)
	if _anim == "walk":
		var s := sin(_t * 13.0)
		if _leg_l != null:
			_leg_l.rotation.x = s * 0.75
			_leg_r.rotation.x = -s * 0.75
		if _robe != null:
			_robe.rotation.x = 0.1
			_robe.rotation.z = s * 0.06
		if not _arms_busy:
			if not _lock_l:
				_arm_l.rotation.x = -s * 0.6
			if not _lock_r:
				_arm_r.rotation.x = s * 0.6
		_hips.position.y = _hips_y + absf(cos(_t * 13.0)) * 0.035 * _h
		_hips.rotation.x = 0.12
		_head.rotation.y = 0.0
	else:
		if _leg_l != null:
			_leg_l.rotation.x = lerpf(_leg_l.rotation.x, 0.0, delta * 12.0)
			_leg_r.rotation.x = lerpf(_leg_r.rotation.x, 0.0, delta * 12.0)
		if _robe != null:
			_robe.rotation.x = lerpf(_robe.rotation.x, 0.0, delta * 8.0)
			_robe.rotation.z = sin(_t * 1.3 + _phase) * 0.02
		if not _arms_busy:
			if not _lock_l:
				_arm_l.rotation.x = lerpf(_arm_l.rotation.x, bob * 0.07, delta * 8.0)
			if not _lock_r:
				_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -bob * 0.07, delta * 8.0)
		var hover := sin(_t * 1.7 + _phase) * 0.06 * _h if _floating else 0.0
		_hips.position.y = _hips_y + bob * 0.008 * _h + hover
		if _robe != null and _floating:
			_robe.position.y = 0.05 + 0.16 * _h + hover
		_hips.rotation.x = lerpf(_hips.rotation.x, 0.0, delta * 8.0)
		_head.rotation.y = sin(_t * 0.8 + _phase) * 0.22
		_head.rotation.x = sin(_t * 1.1 + _phase) * 0.04


## Повернуть фигурку лицом к точке на столе.
func face(p: Vector3, instant: bool = false) -> void:
	var d := p - position
	d.y = 0.0
	if d.length() < 0.05 or kind == "prop":
		return
	var yaw := atan2(d.x, d.z)
	if instant:
		body.rotation.y = yaw
		return
	var cur := body.rotation.y
	create_tween().tween_property(body, "rotation:y", cur + wrapf(yaw - cur, -PI, PI), 0.14)


## Оглядеться: неспешно повернуться на случайный угол (стоящий на посту враг смотрит по сторонам).
func look_around() -> void:
	if kind != "enemy" or body == null:
		return
	var cur := body.rotation.y
	var tw := create_tween()
	tw.tween_property(body, "rotation:y", cur + randf_range(-1.3, 1.3), randf_range(0.9, 1.6)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Пройти по точкам пути шагом.
## Спрашивает у стола, что под ногами в точке: {surface, occluded}. Задаёт TableView.
var step_cb := Callable()


func walk_path(points: Array, speed: float = 2.4) -> void:
	_anim = "walk"
	for p in points:
		face(p)
		var tw := create_tween()
		tw.tween_property(self, "position", p, maxf(0.14, position.distance_to(p) / speed))
		# шаг: по поверхности клетки или полу комнаты, из точки мира (громче рядом, глуше за стеной)
		var info: Dictionary = step_cb.call(p) if step_cb.is_valid() else {}
		Audio.step(to_global(p), str(info.get("surface", "")), bool(info.get("occluded", false)))
		await tw.finished
	_anim = "idle"


## Скольжение от толчка: без шагов, с отдачей.
func slide_path(points: Array, dur: float = 0.1) -> void:
	_lean(-0.5, 0.08)
	for p in points:
		var tw := create_tween()
		tw.tween_property(self, "position", p, dur).set_trans(Tween.TRANS_LINEAR)
		await tw.finished
	_lean(0.0, 0.2)


func _lean(angle: float, dur: float) -> void:
	var node: Node3D = _hips if _hips != null else body
	create_tween().tween_property(node, "rotation:x", angle, dur)


func blink_to(p: Vector3, on_arrive: Callable = Callable()) -> void:
	var s := body.scale
	var tw := create_tween()
	tw.tween_property(body, "scale", Vector3(0.01, s.y * 1.6, 0.01), 0.18)
	await tw.finished
	position = p
	if on_arrive.is_valid():
		on_arrive.call()
	var tw2 := create_tween()
	tw2.tween_property(body, "scale", s, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tw2.finished


## Последовательность поз: каждый шаг — [длительность, [[узел, "свойство", значение], …]], внутри шага всё одновременно.
func _anim_steps(steps: Array) -> Tween:
	var tw := create_tween()
	for st in steps:
		var dur: float = st[0]
		var first := true
		for t in st[1]:
			var node: Node3D = t[0]
			if node == null:
				continue
			if first:
				tw.tween_property(node, str(t[1]), t[2], dur).set_trans(Tween.TRANS_QUAD)
				first = false
			else:
				tw.parallel().tween_property(node, str(t[1]), t[2], dur).set_trans(Tween.TRANS_QUAD)
		if first:
			tw.tween_interval(dur)
	return tw


## Удар по оружию: меч — косой рубящий с поворотом корпуса, топор — сверху двумя руками,
## дубина — широкий боковой мах, кулаки — два тычка, когти — бросок вперёд. Слизь — прыжок-плевок.
func lunge(toward: Vector3) -> void:
	face(toward)
	var start := position
	var dir := toward - position
	dir.y = 0
	dir = dir.normalized()
	var reach := 0.3
	var hit_at := 0.12
	if not _rt.is_empty():
		match weapon:
			"sword", "axe", "club", "staff":
				play_clip("Sword_Attack", false, 1.35)
				hit_at = 0.32
			"claws":
				play_clip("Punch_Cross", false, 1.2)
				hit_at = 0.2
			_:
				play_clip("Punch_Jab" if randf() < 0.5 else "Punch_Cross", false, 1.2)
				hit_at = 0.18
	elif _arm_r != null and not _lock_r and _blob == null:
		_arms_busy = true
		var R := _arm_r
		var L := _arm_l
		var H := _hips
		var steps: Array = []
		match weapon:
			"axe":
				steps = [[0.2, [[R, "rotation:x", -3.0], [L, "rotation:x", -3.0], [H, "rotation:x", -0.22]]],
					[0.08, [[R, "rotation:x", 0.25], [L, "rotation:x", 0.25], [H, "rotation:x", 0.4]]],
					[0.14, []], [0.22, [[R, "rotation:x", 0.0], [L, "rotation:x", 0.0], [H, "rotation:x", 0.0]]]]
				hit_at = 0.22
				reach = 0.36
			"club":
				steps = [[0.18, [[R, "rotation:x", -1.4], [R, "rotation:z", -1.2], [H, "rotation:y", -0.6]]],
					[0.1, [[R, "rotation:z", 1.0], [H, "rotation:y", 0.65], [R, "rotation:x", -1.1]]],
					[0.12, []], [0.22, [[R, "rotation:x", 0.0], [R, "rotation:z", 0.0], [H, "rotation:y", 0.0]]]]
				hit_at = 0.2
				reach = 0.34
			"sword":
				steps = [[0.14, [[R, "rotation:x", -2.6], [R, "rotation:z", -0.5], [H, "rotation:y", -0.35]]],
					[0.08, [[R, "rotation:x", -0.2], [R, "rotation:z", 0.45], [H, "rotation:y", 0.35]]],
					[0.1, []], [0.18, [[R, "rotation:x", 0.0], [R, "rotation:z", 0.0], [H, "rotation:y", 0.0]]]]
				hit_at = 0.15
			"fists":
				steps = [[0.07, [[R, "rotation:x", -1.6]]], [0.07, [[R, "rotation:x", 0.0], [L, "rotation:x", -1.6]]],
					[0.09, [[L, "rotation:x", 0.0]]]]
				hit_at = 0.06
				reach = 0.24
			"claws":
				steps = [[0.12, [[R, "rotation:x", -2.0], [L, "rotation:x", -2.0], [H, "rotation:x", -0.2]]],
					[0.08, [[R, "rotation:x", -0.6], [L, "rotation:x", -0.6], [H, "rotation:x", 0.35]]],
					[0.18, [[R, "rotation:x", 0.0], [L, "rotation:x", 0.0], [H, "rotation:x", 0.0]]]]
				reach = 0.45
			_:
				steps = [[0.14, [[R, "rotation:x", -2.7]]], [0.09, [[R, "rotation:x", -0.5]]], [0.12, []]]
		var arm := _anim_steps(steps)
		arm.tween_callback(func(): _arms_busy = false)
	elif _blob != null:
		var sq := create_tween()
		sq.tween_property(_blob, "scale", Vector3(1.25, 0.7, 1.25), 0.1)
		sq.tween_property(_blob, "scale", Vector3(0.85, 1.25, 0.85), 0.1)
		sq.tween_property(_blob, "scale", Vector3.ONE, 0.15)
		reach = 0.45
	var tw := create_tween()
	tw.tween_interval(hit_at)
	tw.tween_property(self, "position", start + dir * reach * unit, 0.09)
	tw.tween_property(self, "position", start, 0.16)
	await tw.finished


## Ближний бой: пинок (нога вперёд, корпус чуть назад), удар кулаком или посохом — с выпадом к цели.
func melee(toward: Vector3, mode: String) -> void:
	face(toward)
	var start := position
	var dir := toward - position
	dir.y = 0
	dir = dir.normalized()
	var hit_at := 0.18
	if mode == "kick":
		_kick_t = KICK_SEC
		hit_at = KICK_SEC * 0.45
	elif mode == "combo" and not _rt.is_empty():
		# двоечка: джеб — короткий выпад, затем кросс
		play_clip("Punch_Jab", false, 1.5)
		var t1 := create_tween()
		t1.tween_interval(0.12)
		t1.tween_property(self, "position", start + dir * 0.18 * unit, 0.07)
		t1.tween_property(self, "position", start, 0.1)
		await t1.finished
		play_clip("Punch_Cross", false, 1.4)
		hit_at = 0.14
	elif not _rt.is_empty():
		if mode == "staff":
			play_clip("Sword_Attack", false, 1.4)
			hit_at = 0.3
		else:
			play_clip("Punch_Cross", false, 1.25)
	var tw := create_tween()
	tw.tween_interval(hit_at)
	tw.tween_property(self, "position", start + dir * 0.28 * unit, 0.08)
	tw.tween_property(self, "position", start, 0.18)
	await tw.finished


const KICK_SEC := 0.5
var _kick_t := 0.0


## Пинок поверх клипа: правое бедро и голень уходят вперёд-вверх и возвращаются (синус по времени пинка).
func _apply_kick(w: Dictionary, delta: float) -> void:
	if _kick_t <= 0.0:
		return
	_kick_t = maxf(0.0, _kick_t - delta)
	var k := sin(PI * (1.0 - _kick_t / KICK_SEC))
	var lift := Quaternion(Vector3.RIGHT, -1.35 * k)
	for b in ["thigh_r", "calf_r", "foot_r"]:
		if w.has(b):
			w[b] = lift * (w[b] as Quaternion)
	for b in ["spine_01", "spine_02"]:
		if w.has(b):
			w[b] = Quaternion(Vector3.RIGHT, 0.18 * k) * (w[b] as Quaternion)


## Блок щитом: руки скрещиваются перед собой.
func block() -> void:
	if _arm_l == null or _arm_r == null:
		return
	_arms_busy = true
	var tw := _anim_steps([[0.08, [[_arm_l, "rotation:x", -1.7], [_arm_r, "rotation:x", -1.7], [_arm_l, "rotation:z", 0.5], [_arm_r, "rotation:z", -0.5]]],
		[0.25, []], [0.18, [[_arm_l, "rotation:x", 0.0], [_arm_r, "rotation:x", 0.0], [_arm_l, "rotation:z", 0.0], [_arm_r, "rotation:z", 0.0]]]])
	tw.tween_callback(func(): _arms_busy = false)


## Полёт от толчка: дуга с кувырком, приземление с приседанием. on_land — пыль и звук в сцене.
func fly_to(dest: Vector3, on_land: Callable = Callable()) -> void:
	var a := position
	var h := 0.55 + a.distance_to(dest) * 0.12
	var dur := 0.38 + a.distance_to(dest) * 0.05
	var flip := -TAU if kind != "prop" else -PI
	play_clip("Jump", true)
	var tw := create_tween()
	tw.tween_method(_fly_step.bind(a, dest, h, flip), 0.0, 1.0, dur)
	await tw.finished
	play_clip("Jump_Land", false, 1.4)
	body.rotation.x = 0.0
	if on_land.is_valid():
		on_land.call()
	var s := body.scale
	var land := create_tween()
	land.tween_property(body, "scale", s * Vector3(1.25, 0.7, 1.25), 0.06)
	land.tween_property(body, "scale", s, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await land.finished


func _fly_step(t: float, a: Vector3, b: Vector3, h: float, flip: float) -> void:
	position = a.lerp(b, t) + Vector3(0, sin(t * PI) * h, 0)
	body.rotation.x = flip * t


## Выстрел: лучник натягивает тетиву, колдун делает пасс руками; остальные — рука вперёд.
func aim(toward: Vector3) -> void:
	face(toward)
	if not _rt.is_empty():
		play_clip("Pistol_Shoot" if weapon == "bow" else "Spell_Simple_Shoot", false, 1.3)
		await get_tree().create_timer(0.35).timeout
		return
	if _arm_l != null and _arm_r != null and _blob == null:
		_arms_busy = true
		var tw: Tween
		if weapon == "bow":
			tw = _anim_steps([[0.12, [[_arm_l, "rotation:x", -1.55], [_arm_r, "rotation:x", -1.5]]],
				[0.2, [[_arm_r, "rotation:z", 0.8], [_hips, "rotation:y", -0.25]]],
				[0.06, [[_arm_r, "rotation:z", -0.2]]],
				[0.2, [[_arm_l, "rotation:x", 0.0], [_arm_r, "rotation:x", 0.0], [_arm_r, "rotation:z", 0.0], [_hips, "rotation:y", 0.0]]]])
		else:
			tw = _anim_steps([[0.14, [[_arm_l, "rotation:x", -2.3], [_arm_r, "rotation:x", -2.0], [_hips, "rotation:x", 0.12]]],
				[0.1, [[_arm_l, "rotation:x", -1.4], [_arm_r, "rotation:x", -1.5], [_hips, "rotation:x", -0.18]]],
				[0.22, [[_arm_l, "rotation:x", 0.0], [_arm_r, "rotation:x", -0.55 if _lock_r else 0.0], [_hips, "rotation:x", 0.0]]]])
		tw.tween_callback(func(): _arms_busy = false)
		await get_tree().create_timer(0.36 if weapon == "bow" else 0.24).timeout
		return
	if _hips != null:
		var tw2 := create_tween()
		tw2.tween_property(_hips, "rotation:x", -0.18, 0.12)
		tw2.tween_property(_hips, "rotation:x", 0.0, 0.2)
	await get_tree().create_timer(0.16).timeout


## Плетение заклинания: руки вверх, посох вспыхивает.
func cast(toward: Vector3) -> void:
	face(toward)
	play_clip("Spell_Simple_Shoot", false, 1.1)
	if _mesh_pivot != null:
		var hop := create_tween()
		hop.tween_property(_mesh_pivot, "position:y", 0.18, 0.15).set_ease(Tween.EASE_OUT)
		hop.tween_property(_mesh_pivot, "position:y", 0.0, 0.25).set_ease(Tween.EASE_IN)
	if _orb_light != null:
		_orb_light.light_energy = 6.0
	if _arm_l == null:
		return
	_arms_busy = true
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_arm_l, "rotation:x", -2.5, 0.2).set_ease(Tween.EASE_OUT)
	if not _lock_r:
		tw.tween_property(_arm_r, "rotation:x", -2.5, 0.2).set_ease(Tween.EASE_OUT)
	else:
		tw.tween_property(_arm_r, "rotation:x", -1.3, 0.2).set_ease(Tween.EASE_OUT)
	tw.chain().tween_interval(0.35)
	tw.chain().tween_property(_arm_l, "rotation:x", 0.0, 0.25)
	tw.parallel().tween_property(_arm_r, "rotation:x", -0.55 if _lock_r else 0.0, 0.25)
	tw.chain().tween_callback(func(): _arms_busy = false)


## Отдача от удара.
func shake() -> void:
	play_clip("Hit_Chest" if randf() < 0.6 else "Hit_Head", false, 1.3)
	var s := body.scale
	var tw := create_tween()
	tw.tween_property(body, "scale", s * Vector3(1.18, 0.86, 1.18), 0.05)
	tw.tween_property(body, "scale", s, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _hips != null:
		var lean := create_tween()
		lean.tween_property(_hips, "rotation:x", -0.45, 0.06)
		lean.tween_property(_hips, "rotation:x", 0.0, 0.2)
	else:
		var rock := create_tween()
		rock.tween_property(body, "rotation:z", 0.2, 0.05)
		rock.tween_property(body, "rotation:z", -0.2, 0.08)
		rock.tween_property(body, "rotation:z", 0.0, 0.08)
	await tw.finished


## Смерть. mode: flatten — расплющивается (кровь делает сцена), crumble — рассыпается (кости, камни — куски делает сцена),
## splash — слизь растекается, poof — развеивается, break — предмет разваливается на куски (куски делает сцена).
func die(mode: String = "") -> void:
	_dead = true
	intent_label.text = ""
	status_label.text = ""
	hp_label.text = ""
	if mode == "":
		mode = "splash" if _blob != null else ("break" if kind == "prop" else "flatten")
	if not _rt.is_empty() and mode == "flatten":
		play_clip("Death01", false, 1.4, true)  # сначала падает, потом расплющивается
		await get_tree().create_timer(0.75).timeout
	var tw := create_tween()
	var s := body.scale
	match mode:
		"splash":
			var node: Node3D = _blob if _blob != null else body
			tw.tween_property(node, "scale", Vector3(1.9, 0.04, 1.9), 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_interval(0.9)
		"crumble", "break":
			# сама фигурка исчезает почти сразу: её место занимают разлетающиеся куски
			tw.tween_property(body, "scale", s * Vector3(1.1, 0.02, 1.1), 0.1)
		"poof":
			tw.tween_property(body, "scale", s * 1.25, 0.1)
			tw.tween_property(body, "scale", Vector3(0.01, 0.01, 0.01), 0.18)
		_:
			# расплющивается: короткий удар вниз, «блин» и долгая пауза — лужа крови успевает растечься
			tw.tween_property(body, "scale", s * Vector3(1.15, 0.8, 1.15), 0.06)
			tw.tween_property(body, "scale", s * Vector3(1.45, 0.1, 1.45), 0.16).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
			tw.tween_interval(1.3)
	tw.tween_property(self, "scale", Vector3(0.01, 0.01, 0.01), 0.3)
	await tw.finished
	visible = false


func run_off(dir: Vector3) -> void:
	intent_label.text = ""
	await walk_path([position + dir * 1.2 * unit, position + dir * 2.6 * unit], 4.5)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3(0.01, 0.01, 0.01), 0.2)
	await tw.finished
	visible = false

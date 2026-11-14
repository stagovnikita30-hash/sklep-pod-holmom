class_name DiceView
extends Node3D
## Кубик d20 на столе: икосаэдр с числами на всех двадцати гранях.
## После броска кубик ложится выпавшей гранью к игроку. Результат считают правила — сцена только показывает.

const RADIUS := 0.4
## Куда смотрит выпавшая грань: вверх и немного к камере.
const SHOW_DIR := Vector3(0.0, 0.8, 0.6)

var die := Node3D.new()
var number := Label3D.new()
var extra := Label3D.new()
var _mat := StandardMaterial3D.new()
var _normals: Array = []  # нормаль грани с числом i+1
var _ups: Array = []  # «верх» надписи на этой грани
var _rest := Vector3(0, RADIUS * 0.8, 0)


func _ready() -> void:
	var mesh_node := MeshInstance3D.new()
	mesh_node.mesh = _build(RADIUS)
	_mat.albedo_color = Color(0.9, 0.86, 0.74)
	_mat.roughness = 0.3
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh_node.material_override = _mat
	die.add_child(mesh_node)
	die.position = _rest
	add_child(die)
	_orient(20)
	for l in [number, extra]:
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.render_priority = 6
		l.outline_size = 14
		l.outline_modulate = Color(0, 0, 0, 0.9)
		l.pixel_size = 0.006
		add_child(l)
	number.font_size = 84
	number.position = Vector3(0, 1.25, 0)
	number.text = "d20"
	visible = false   # кубик появляется только на бросок, а не висит всё время в углу кадра
	number.modulate = Color(0.95, 0.9, 0.75, 0.6)
	extra.font_size = 30
	extra.position = Vector3(0, 0.82, 0.4)
	extra.text = ""


## Собирает икосаэдр и ставит число на каждую грань.
func _build(r: float) -> ArrayMesh:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var v := [
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1),
	]
	var f := [
		[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11],
		[1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9],
		[4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1],
	]
	# числа раскиданы так, чтобы большие и малые чередовались
	var order := [20, 2, 17, 4, 15, 7, 12, 9, 14, 5, 1, 19, 3, 18, 6, 13, 8, 11, 16, 10]
	_normals.resize(20)
	_ups.resize(20)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in f.size():
		var a: Vector3 = v[f[i][0]].normalized() * r
		var b: Vector3 = v[f[i][1]].normalized() * r
		var c: Vector3 = v[f[i][2]].normalized() * r
		var center := (a + b + c) / 3.0
		var n := center.normalized()
		for p in [a, c, b]:
			st.set_normal(n)
			st.add_vertex(p)
		var up := (a - center).normalized()
		var num := int(order[i])
		_normals[num - 1] = n
		_ups[num - 1] = up
		var l := Label3D.new()
		l.text = str(num) + ("." if num == 6 or num == 9 else "")
		l.font_size = 64
		l.pixel_size = r * 0.0052
		l.modulate = Color(0.16, 0.08, 0.05)
		l.outline_size = 0
		l.double_sided = false
		l.shaded = false
		l.transform = Transform3D(Basis.looking_at(-n, up), center * 1.012)
		die.add_child(l)
	return st.commit()


## Поворот, при котором грань с числом смотрит на игрока и число стоит ровно.
func _target_quat(num: int) -> Quaternion:
	var n: Vector3 = _normals[clampi(num, 1, 20) - 1]
	var up: Vector3 = _ups[clampi(num, 1, 20) - 1]
	var dir := SHOW_DIR.normalized()
	var q := Quaternion(n, dir)
	var screen_up := (Vector3.UP - dir * Vector3.UP.dot(dir)).normalized()
	var cur_up := (q * up)
	cur_up = (cur_up - dir * cur_up.dot(dir)).normalized()
	var twist := Quaternion(dir, cur_up.signed_angle_to(screen_up, dir))
	return (twist * q).normalized()


func _orient(num: int) -> void:
	die.quaternion = _target_quat(num)


## Анимация броска: кубик подлетает, кувыркается, падает и ложится нужной гранью.
var _hide_tw: Tween


func roll(rolls: Array, natural: int, outcome: String) -> void:
	if _hide_tw != null and _hide_tw.is_valid():
		_hide_tw.kill()
	visible = true
	scale_fade(1.0)
	extra.text = ""
	number.modulate = Color(0.95, 0.9, 0.75, 0.0)
	_mat.emission_enabled = false
	Audio.play("dice_roll")
	var from_q := die.quaternion
	var spin_axis := Vector3(randf_range(-1, 1), randf_range(-0.4, 0.4), randf_range(-1, 1)).normalized()
	var turns := randf_range(2.5, 3.5) * TAU
	var end_q := _target_quat(natural)
	var fly := create_tween()
	fly.tween_property(die, "position", _rest + Vector3(0.5, 1.5, -0.3), 0.32).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	fly.tween_property(die, "position", _rest + Vector3(0.15, 0.0, -0.1), 0.3).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	fly.tween_property(die, "position", _rest + Vector3(0.05, 0.3, 0.0), 0.12).set_ease(Tween.EASE_OUT)
	fly.tween_property(die, "position", _rest, 0.12).set_ease(Tween.EASE_IN)
	var spin := create_tween()
	spin.tween_method(func(k: float): die.quaternion = (Quaternion(spin_axis, turns * k) * from_q).normalized(), 0.0, 1.0, 0.66)
	await spin.finished
	var mid_q := die.quaternion
	var settle := create_tween()
	settle.tween_method(func(k: float): die.quaternion = mid_q.slerp(end_q, k), 0.0, 1.0, 0.22).set_ease(Tween.EASE_OUT)
	await fly.finished
	die.quaternion = end_q
	var col := Color(Balance.OUTCOME_COLORS.get(outcome, "#ffffff"))
	number.text = str(natural)
	number.modulate = col
	if rolls.size() > 1:
		extra.text = "преимущество: %d и %d" % [int(rolls[0]), int(rolls[1])]
	if outcome == "crit":
		Audio.play("dice_crit")
	elif outcome == "fumble":
		Audio.play("dice_fumble")
	var pulse := create_tween()
	number.scale = Vector3.ONE * 0.4
	pulse.tween_property(number, "scale", Vector3.ONE * 1.35, 0.12)
	pulse.tween_property(number, "scale", Vector3.ONE, 0.2)
	_mat.emission_enabled = true
	_mat.emission = col
	_mat.emission_energy_multiplier = 0.35 if outcome in ["success", "fail"] else 0.9
	await pulse.finished
	# результат видно пару секунд, потом кубик уходит со стола
	_hide_tw = create_tween()
	_hide_tw.tween_interval(2.2)
	_hide_tw.tween_method(scale_fade, 1.0, 0.0, 0.35)
	_hide_tw.tween_callback(func(): visible = false)


func scale_fade(k: float) -> void:
	die.scale = Vector3.ONE * maxf(0.01, k)
	number.modulate.a = k if number.text != "d20" else 0.6 * k
	extra.modulate.a = k


func idle() -> void:
	_mat.emission_enabled = false
	number.text = "d20"
	number.modulate = Color(0.95, 0.9, 0.75, 0.6)
	extra.text = ""

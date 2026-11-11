class_name DiceView
extends Node3D
## Кубик d20 на столе: икосаэдр, бросок, число и цвет исхода.

var die := MeshInstance3D.new()
var number := Label3D.new()
var extra := Label3D.new()
var _mat := StandardMaterial3D.new()


func _ready() -> void:
	die.mesh = _icosahedron(0.36)
	_mat.albedo_color = Color(0.92, 0.88, 0.78)
	_mat.roughness = 0.35
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	die.material_override = _mat
	die.position = Vector3(0, 0.36, 0)
	add_child(die)
	for l in [number, extra]:
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.render_priority = 6
		l.outline_size = 14
		l.outline_modulate = Color(0, 0, 0, 0.9)
		l.pixel_size = 0.006
		add_child(l)
	number.font_size = 96
	number.position = Vector3(0, 1.05, 0)
	number.text = "d20"
	number.modulate = Color(0.95, 0.9, 0.75)
	extra.font_size = 34
	extra.position = Vector3(0, 0.62, 0.35)
	extra.text = ""


## Анимация броска. Результат уже посчитан правилами — сцена только показывает.
func roll(rolls: Array, natural: int, outcome: String) -> void:
	extra.text = ""
	number.modulate = Color(0.95, 0.9, 0.75)
	Audio.play("dice_roll")
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(die, "position:y", 1.3, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(die, "rotation", die.rotation + Vector3(randf_range(6, 12), randf_range(6, 12), randf_range(3, 8)), 0.9)
	tw.chain().tween_property(die, "position:y", 0.36, 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BOUNCE)
	for i in 12:
		number.text = str(randi_range(1, 20))
		await get_tree().create_timer(0.07).timeout
	await tw.finished
	number.text = str(natural)
	var col := Color(Balance.OUTCOME_COLORS.get(outcome, "#ffffff"))
	number.modulate = col
	if rolls.size() > 1:
		extra.text = "преимущество: %d и %d" % [int(rolls[0]), int(rolls[1])]
	if outcome == "crit":
		Audio.play("dice_crit")
	elif outcome == "fumble":
		Audio.play("dice_fumble")
	var pulse := create_tween()
	pulse.tween_property(number, "scale", Vector3.ONE * 1.5, 0.12)
	pulse.tween_property(number, "scale", Vector3.ONE, 0.2)
	_mat.emission_enabled = true
	_mat.emission = col
	_mat.emission_energy_multiplier = 0.6
	await pulse.finished


func idle() -> void:
	_mat.emission_enabled = false
	number.modulate = Color(0.95, 0.9, 0.75, 0.6)


static func _icosahedron(r: float) -> ArrayMesh:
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
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face in f:
		var a: Vector3 = v[face[0]].normalized() * r
		var b: Vector3 = v[face[1]].normalized() * r
		var c: Vector3 = v[face[2]].normalized() * r
		var n := (c - a).cross(b - a).normalized()
		# Godot: передняя грань — по часовой стрелке при взгляде снаружи
		for p in [a, c, b]:
			st.set_normal(-n)
			st.add_vertex(p)
	return st.commit()

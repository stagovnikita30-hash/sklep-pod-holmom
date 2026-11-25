class_name SignPost
extends Interactable
## Табличка: E — прочитать надпись (внизу экрана).

var text := ""


func setup(title: String, text_: String) -> SignPost:
	name = title
	text = text_
	prompt = "Прочитать"
	reach = 1.9
	use_time = 0.0
	var post := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.1, 1.2, 0.1)
	post.mesh = bm
	post.position.y = 0.6
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.42, 0.29, 0.17)
	wood.roughness = 0.9
	post.material_override = wood
	add_child(post)
	var board := MeshInstance3D.new()
	var bm2 := BoxMesh.new()
	bm2.size = Vector3(1.1, 0.6, 0.08)
	board.mesh = bm2
	board.position = Vector3(0, 1.25, 0.06)
	var wood2 := StandardMaterial3D.new()
	wood2.albedo_color = Color(0.72, 0.54, 0.34)
	wood2.emission_enabled = true
	wood2.emission = Color(0.25, 0.18, 0.1)
	wood2.emission_energy_multiplier = 0.4
	wood2.roughness = 0.9
	board.material_override = wood2
	add_child(board)
	for k in 3:                  # «строчки» на доске
		var ln := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3([0.8, 0.86, 0.5][k], 0.05, 0.02)
		ln.mesh = lm
		ln.material_override = wood
		ln.position = Vector3(0, 1.4 - k * 0.15, 0.1)
		add_child(ln)
	add_child(Prop.box_shape(Vector3(1.0, 1.6, 0.25)))
	return self


func interact(_p: Player) -> void:
	Audio.play("ui_quill", -8.0)
	Game.say.emit(text)


func debug_state() -> Dictionary:
	return {"name": str(name)}

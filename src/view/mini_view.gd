class_name MiniView
extends Node3D
## Фишка на столе: пешка из примитивов или картонный стэнди из PNG.
## Анимации — подскок и наклон, будто фишку двигает рука.

var entity_id := ""
var kind := "enemy"
var body := Node3D.new()
var hp_label: Label3D
var status_label: Label3D
var intent_label: Label3D
var top := 1.1
var body_scale := 1.0


func setup(e: EntityState) -> void:
	entity_id = e.id
	kind = e.kind
	add_child(body)
	var col := Color(e.color)
	if e.kind == "prop":
		_build_prop(e, col)
	else:
		if e.art != "" and ResourceLoader.exists(e.art):
			_build_standee(e, col)
		else:
			_build_pawn(e, col)
	hp_label = _make_label(Vector3(0, top + 0.12, 0), 32, Color(1, 0.95, 0.85))
	status_label = _make_label(Vector3(0, top - 0.08, 0), 22, Color(0.75, 0.9, 1.0))
	intent_label = _make_label(Vector3(0, top + 0.36, 0), 30, Color(1.0, 0.62, 0.3))
	update_from(e)


func _make_label(pos: Vector3, size: int, col: Color) -> Label3D:
	var l := Label3D.new()
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.render_priority = 5
	l.font_size = size
	l.pixel_size = 0.0047
	l.outline_size = 12
	l.outline_modulate = Color(0, 0, 0, 0.85)
	l.modulate = col
	l.position = pos
	add_child(l)
	return l


func _mat(c: Color, rough: float = 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _mesh(mesh: Mesh, mat: Material, pos: Vector3, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	(parent if parent != null else body).add_child(mi)
	return mi


func _base(col: Color) -> void:
	var base := CylinderMesh.new()
	base.top_radius = 0.33
	base.bottom_radius = 0.36
	base.height = 0.07
	_mesh(base, _mat(col.darkened(0.6), 0.4), Vector3(0, 0.035, 0))


func _build_pawn(e: EntityState, col: Color) -> void:
	var s := 1.0
	if e.def_id == "ogre":
		s = 1.3
	elif e.def_id == "goblin":
		s = 0.8
	body_scale = s
	body.scale = Vector3.ONE * s
	_base(col)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.11
	cone.bottom_radius = 0.27
	cone.height = 0.6
	_mesh(cone, _mat(col), Vector3(0, 0.37, 0))
	var head := SphereMesh.new()
	head.radius = 0.17
	head.height = 0.34
	_mesh(head, _mat(col.lightened(0.15)), Vector3(0, 0.78, 0))
	if e.kind == "player":
		var hat := CylinderMesh.new()
		hat.top_radius = 0.0
		hat.bottom_radius = 0.22
		hat.height = 0.42
		_mesh(hat, _mat(Color(0.2, 0.18, 0.45)), Vector3(0, 1.05, 0))
		var brim := CylinderMesh.new()
		brim.top_radius = 0.3
		brim.bottom_radius = 0.3
		brim.height = 0.03
		_mesh(brim, _mat(Color(0.2, 0.18, 0.45)), Vector3(0, 0.86, 0))
	top = 1.15 * s + (0.3 if e.kind == "player" else 0.0)


## Картонный стэнди: PNG с прозрачностью на подставке.
func _build_standee(e: EntityState, col: Color) -> void:
	_base(col)
	var tex: Texture2D = load(e.art)
	var spr := Sprite3D.new()
	spr.texture = tex
	var height := 1.6 if e.def_id == "ogre" else 1.25
	spr.pixel_size = height / float(maxi(1, tex.get_height()))
	spr.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	spr.double_sided = true
	spr.shaded = true
	spr.position = Vector3(0, height / 2.0 + 0.07, 0)
	body.add_child(spr)
	top = height + 0.15


func _build_prop(e: EntityState, col: Color) -> void:
	match e.def_id:
		"oil_barrel":
			var c := CylinderMesh.new()
			c.top_radius = 0.27
			c.bottom_radius = 0.27
			c.height = 0.62
			_mesh(c, _mat(col, 0.8), Vector3(0, 0.31, 0))
			for y in [0.12, 0.5]:
				var band := CylinderMesh.new()
				band.top_radius = 0.285
				band.bottom_radius = 0.285
				band.height = 0.05
				_mesh(band, _mat(Color(0.2, 0.2, 0.22), 0.3), Vector3(0, y, 0))
			top = 0.85
		"chandelier":
			var ring := TorusMesh.new()
			ring.inner_radius = 0.26
			ring.outer_radius = 0.33
			_mesh(ring, _mat(col, 0.3), Vector3(0, 1.85, 0))
			var chain := CylinderMesh.new()
			chain.top_radius = 0.015
			chain.bottom_radius = 0.015
			chain.height = 1.4
			_mesh(chain, _mat(Color(0.3, 0.3, 0.3)), Vector3(0, 2.55, 0))
			var flame_mat := _mat(Color(1, 0.7, 0.3))
			flame_mat.emission_enabled = true
			flame_mat.emission = Color(1, 0.6, 0.2)
			flame_mat.emission_energy_multiplier = 4.0
			for i in 4:
				var a := i * PI / 2.0
				var candle := CylinderMesh.new()
				candle.top_radius = 0.03
				candle.bottom_radius = 0.03
				candle.height = 0.14
				var p := Vector3(cos(a) * 0.3, 1.94, sin(a) * 0.3)
				_mesh(candle, _mat(Color(0.95, 0.92, 0.85)), p)
				var fl := SphereMesh.new()
				fl.radius = 0.03
				fl.height = 0.07
				_mesh(fl, flame_mat, p + Vector3(0, 0.1, 0))
			var light := OmniLight3D.new()
			light.light_color = Color(1, 0.7, 0.4)
			light.light_energy = 0.8
			light.omni_range = 2.5
			light.position = Vector3(0, 1.9, 0)
			body.add_child(light)
			top = 2.2
		"font":
			var bowl := CylinderMesh.new()
			bowl.top_radius = 0.36
			bowl.bottom_radius = 0.22
			bowl.height = 0.5
			_mesh(bowl, _mat(col, 0.7), Vector3(0, 0.25, 0))
			var water := CylinderMesh.new()
			water.top_radius = 0.32
			water.bottom_radius = 0.32
			water.height = 0.02
			var wm := _mat(Color(0.2, 0.45, 0.9), 0.05)
			wm.emission_enabled = true
			wm.emission = Color(0.2, 0.45, 0.9)
			wm.emission_energy_multiplier = 0.4
			_mesh(water, wm, Vector3(0, 0.49, 0))
			top = 0.8
		"bookshelf":
			var b := BoxMesh.new()
			b.size = Vector3(0.8, 1.1, 0.32)
			_mesh(b, _mat(col, 0.8), Vector3(0, 0.55, 0))
			top = 1.3
		_:
			var box := BoxMesh.new()
			box.size = Vector3(0.6, 0.6, 0.6)
			_mesh(box, _mat(col), Vector3(0, 0.3, 0))
			top = 0.85


func update_from(e: EntityState) -> void:
	if e.kind == "prop":
		hp_label.text = e.name
		hp_label.modulate = Color(0.9, 0.82, 0.6)
		hp_label.font_size = 26
		status_label.text = ""
		return
	var t := "%s  ♥%d" % [e.name, e.hp]
	if e.ward > 0:
		t += "  ◈%d" % e.ward
	hp_label.text = t
	var parts := PackedStringArray()
	for s in e.status_list():
		parts.append("%s %d" % [Balance.status_name(s), int(e.statuses[s])])
	status_label.text = " · ".join(parts)


func set_intent(text: String) -> void:
	intent_label.text = text


## Прыжок по клеткам пути.
func hop_path(points: Array, dur: float = 0.22) -> void:
	for p in points:
		var tw := create_tween()
		tw.tween_property(self, "position", p, dur).set_trans(Tween.TRANS_SINE)
		var up := create_tween()
		up.tween_property(body, "position:y", 0.35, dur * 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		up.tween_property(body, "position:y", 0.0, dur * 0.5).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		var tilt := create_tween()
		tilt.tween_property(body, "rotation:z", 0.18, dur * 0.5)
		tilt.tween_property(body, "rotation:z", 0.0, dur * 0.5)
		Audio.play("step", -6.0, randf_range(0.9, 1.1))
		await tw.finished


## Скольжение (толчок) без подскока.
func slide_path(points: Array, dur: float = 0.12) -> void:
	for p in points:
		var tw := create_tween()
		tw.tween_property(self, "position", p, dur).set_trans(Tween.TRANS_LINEAR)
		await tw.finished


func blink_to(p: Vector3) -> void:
	var tw := create_tween()
	tw.tween_property(body, "scale", Vector3(0.01, 1.5, 0.01), 0.18)
	await tw.finished
	position = p
	var tw2 := create_tween()
	tw2.tween_property(body, "scale", Vector3.ONE * body_scale, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tw2.finished


func lunge(toward: Vector3) -> void:
	var start := position
	var dir := (toward - position)
	dir.y = 0
	var tw := create_tween()
	tw.tween_property(self, "position", start + dir.normalized() * 0.35, 0.1)
	tw.tween_property(self, "position", start, 0.14)
	await tw.finished


func shake() -> void:
	var tw := create_tween()
	for i in 3:
		tw.tween_property(body, "rotation:z", 0.25, 0.04)
		tw.tween_property(body, "rotation:z", -0.25, 0.04)
	tw.tween_property(body, "rotation:z", 0.0, 0.04)
	await tw.finished


func die() -> void:
	intent_label.text = ""
	status_label.text = ""
	hp_label.text = ""
	var tw := create_tween()
	tw.tween_property(body, "rotation:x", -PI / 2.0, 0.3).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.25)
	tw.tween_property(self, "scale", Vector3(0.01, 0.01, 0.01), 0.25)
	await tw.finished
	visible = false


func run_off(dir: Vector3) -> void:
	intent_label.text = ""
	await hop_path([position + dir * 1.2, position + dir * 2.6], 0.2)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3(0.01, 0.01, 0.01), 0.2)
	await tw.finished
	visible = false

class_name ArenaStub
extends RefCounted
## Этап 0: серая арена-заготовка — пол, столбы, небо, солнце и медленная облётная камера.
## На этапе 1 её сменит тестовая арена с героем.


static func build() -> Node3D:
	var root := Node3D.new()
	root.name = "ArenaStub"
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.32, 0.52, 0.82)
	sky_mat.sky_horizon_color = Color(0.78, 0.84, 0.9)
	sky_mat.ground_horizon_color = Color(0.6, 0.62, 0.6)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.ssao_enabled = true
	e.glow_enabled = true
	e.fog_enabled = true
	e.fog_density = 0.004
	env.environment = e
	root.add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	root.add_child(sun)

	var ground := _box(Vector3(80, 1, 80), Color(0.42, 0.5, 0.36))
	ground.position = Vector3(0, -0.5, 0)
	root.add_child(ground)
	for i in 8:
		var a := TAU * i / 8.0
		var pillar := _box(Vector3(1.2, 4.0 + (i % 3), 1.2), Color(0.62, 0.6, 0.56))
		pillar.position = Vector3(cos(a) * 12.0, (4.0 + (i % 3)) * 0.5, sin(a) * 12.0)
		root.add_child(pillar)

	var cam := Camera3D.new()
	cam.set_script(_orbit_script())
	root.add_child(cam)
	cam.current = true
	return root


static func _box(size: Vector3, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	mesh.material = mat
	mi.mesh = mesh
	body.add_child(mi)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	return body


static func _orbit_script() -> GDScript:
	var s := GDScript.new()
	s.source_code = """extends Camera3D
var t := 0.0
func _process(dt: float) -> void:
	t += dt * 0.15
	position = Vector3(cos(t) * 22.0, 9.0, sin(t) * 22.0)
	look_at(Vector3(0, 2, 0))
"""
	s.reload()
	return s

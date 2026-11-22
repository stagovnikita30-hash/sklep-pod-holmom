extends Node
## Отклик ударов («сочность»): стоп-кадр, тряска камеры, искры.
## Стоп-кадр замедляет время и возвращает его по реальным часам; при наложении возвращает только последний вызов.
## Тряску ведёт камера (CameraRig.add_trauma) — здесь только рассылка.

signal trauma_added(amount: float)

const SLOW := 0.05
var _stop_id := 0
var stopping := false
var shake_strength := 1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func hitstop(duration: float) -> void:
	if duration <= 0.0:
		return
	_stop_id += 1
	var my_id := _stop_id
	stopping = true
	Engine.time_scale = SLOW
	await get_tree().create_timer(duration, true, false, true).timeout
	if my_id == _stop_id:
		Engine.time_scale = 1.0
		stopping = false


## Немедленно вернуть нормальное время (смерть героя, выход в меню).
func reset() -> void:
	_stop_id += 1
	Engine.time_scale = 1.0
	stopping = false


## Прогрев: по искре каждого вида глубоко под землёй при загрузке уровня — шейдеры частиц
## компилируются заранее, первый удар не подтормаживает.
func prewarm(parent: Node) -> void:
	for k in ["hit", "block", "parry", "blood", "tell"]:
		spark(parent, Vector3(0, -60, 0), k)


static var _dot: GradientTexture2D


## Круглая мягкая точка для искр.
static func _dot_texture() -> GradientTexture2D:
	if _dot == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.35, Color(1, 1, 1, 0.9))
		_dot = GradientTexture2D.new()
		_dot.gradient = g
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(0.5, 0.0)
		_dot.width = 64
		_dot.height = 64
	return _dot


func shake(amount: float) -> void:
	if amount > 0.0:
		trauma_added.emit(amount * shake_strength)


## Искры в точке: kind = hit (жёлтые), block (серые), parry (голубые, крупные, со вспышкой), blood.
func spark(parent: Node, pos: Vector3, kind: String = "hit") -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.lifetime = 0.32
	p.amount = 14
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.08
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 6.5
	p.gravity = Vector3(0, -9.0, 0)
	p.scale_amount_min = 0.04
	p.scale_amount_max = 0.09
	var col := Color(1.0, 0.82, 0.4)
	match kind:
		"block":
			col = Color(0.85, 0.85, 0.8)
			p.amount = 10
		"parry":
			col = Color(0.65, 0.85, 1.0)
			p.amount = 28
			p.initial_velocity_max = 9.0
			p.scale_amount_max = 0.12
		"blood":
			col = Color(0.55, 0.05, 0.05)
			p.gravity = Vector3(0, -14.0, 0)
		"tell":
			# блик оружия перед ударом врага — подсказка для парирования
			col = Color(1.0, 0.95, 0.7)
			p.amount = 8
			p.initial_velocity_min = 0.5
			p.initial_velocity_max = 1.5
			p.gravity = Vector3.ZERO
			p.scale_amount_min = 0.12
			p.scale_amount_max = 0.2
			p.lifetime = 0.25
	var grad := Gradient.new()
	grad.set_color(0, Color(col, 1.0))
	grad.set_color(1, Color(col, 0.0))
	p.color_ramp = grad
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true   # иначе частица теряет масштаб и рисуется квадратом 1×1 м
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = _dot_texture()
	mat.emission_enabled = kind != "blood"
	mat.emission = col
	mat.emission_energy_multiplier = 2.0
	quad.material = mat
	p.mesh = quad
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	if kind == "parry":
		var light := OmniLight3D.new()
		light.light_color = col
		light.light_energy = 3.0
		light.omni_range = 4.0
		p.add_child(light)
		var tw := light.create_tween()
		tw.tween_property(light, "light_energy", 0.0, 0.25)
	get_tree().create_timer(1.0, false).timeout.connect(p.queue_free)

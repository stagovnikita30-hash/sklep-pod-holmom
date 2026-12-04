class_name GlyphPlaque
extends Node3D
## Подвешенная на цепи табличка (DUNGEONS_AND_PUZZLES.md §5.3, находка для кольца III). Висит высоко у стены, к залу
## повёрнута пустой бронзовой стороной; знак — на обороте, к стене. Мечом не достать — надо попасть броском кинжала
## (в том числе рикошетом) или ударить порывом ветра: табличка закручивается на цепи, цепь качается и звенит,
## а когда раскрутка уляжется, табличка остаётся развёрнутой знаком в зал (зацеп щёлкает). Тогда знак можно прочесть
## снизу (ClueStone). Табличку можно захватить (Tab) — быстрый бросок кинжала летит прямо в неё. Узел стоит в точке
## подвеса; цепь — SwingingChain (своя физика и звук).

signal turned

var links := 14
var chain: SwingingChain
var plate: Node3D          ## пластина со знаком на обороте
var angle := 0.0
var spin := 0.0
var target := 0.0
var is_turned := false
var hits := 0
var _holder: Node3D
var _snd: AudioStreamPlayer3D
var glyph := "wave"
var ring := 3


func setup(g: String, ring_: int, links_: int) -> GlyphPlaque:
	glyph = g
	ring = ring_
	links = links_
	name = "Табличка"
	return self


func _ready() -> void:
	chain = SwingingChain.new()
	chain.name = "Цепь"
	chain.links = links
	chain.weight = ""
	chain.setup()
	add_child(chain)
	_holder = Node3D.new()
	_holder.name = "Пластина"
	add_child(_holder)
	# лицо (в зал, +z узла): бронзовый диск без знака
	var front := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.38
	cm.bottom_radius = 0.38
	cm.height = 0.05
	cm.radial_segments = 20
	front.mesh = cm
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.45, 0.32, 0.18)
	bm.metallic = 0.8
	bm.roughness = 0.45
	front.material_override = bm
	front.rotation_degrees.x = 90.0
	_holder.add_child(front)
	# оборот (к стене, −z): каменная пластинка со знаком и засечками
	plate = GlyphArt.plate(glyph, 0.42, Color(0.55, 0.8, 1.0), 0.0, ring)
	plate.rotation_degrees.y = 180.0
	plate.position = Vector3(0, 0, -0.05)
	_holder.add_child(plate)
	_snd = SfxBank.player3d(self, {"unit_size": 4.0, "max_distance": 28.0}, "Щелчок")
	add_to_group("hurtable")
	add_to_group("windable")
	add_to_group("lock_target")          # Tab — захватить взглядом, быстрый бросок кинжала летит в неё
	if Game.has_flag("dg_plaque_turned"):
		angle = PI
		target = PI
		is_turned = true
		remove_from_group("lock_target")


func _physics_process(dt: float) -> void:
	if chain == null:
		return
	var tip := chain.tip_global()
	_holder.global_position = tip + Vector3.DOWN * 0.42
	# раскрутка: затухающее вращение, к концу — пружина к цели (оборот в зал, если раскрутили сильно)
	# (раскрутка ложится за 3–5 с: дольше игрок не ждёт и решает, что попал зря)
	spin = move_toward(spin, 0.0, dt * 3.5)
	if absf(spin) < 2.0:
		var err := wrapf(target - angle, -PI, PI)
		spin += err * dt * 14.0
		spin *= exp(-dt * 3.5)
	angle += spin * dt
	_holder.global_rotation = Vector3(0, global_rotation.y + angle, 0)
	if not is_turned and target != 0.0 and absf(wrapf(target - angle, -PI, PI)) < 0.1 and absf(spin) < 0.3:
		is_turned = true
		SfxBank.play(_snd, "mech_click", 0.8, 0.0, -3.0)
		Game.set_flag("dg_plaque_turned")
		remove_from_group("lock_target")
		Trace.line("plaque turned")
		turned.emit()


## Отладка (F9): сразу развернуть знаком в зал.
func force_turn() -> void:
	if is_turned:
		return
	angle = PI
	target = PI
	spin = 0.0
	is_turned = true
	Game.set_flag("dg_plaque_turned")
	remove_from_group("lock_target")
	turned.emit()


func hurtbox() -> Dictionary:
	var c := _holder.global_position if _holder != null else global_position
	return {"base": c + Vector3.DOWN * 0.45, "height": 0.9, "radius": 0.45}


## Точка захвата (Tab) и прицела быстрого броска — середина пластины.
func lock_point() -> Vector3:
	return _holder.global_position if _holder != null else global_position


func can_be_grabbed() -> bool:
	return false


func is_stunned() -> bool:
	return false


func is_dead() -> bool:
	return false


func forward_dir() -> Vector3:
	return Vector3.ZERO


func take_hit(hit: Dictionary) -> String:
	hits += 1
	var dir: Vector3 = hit.get("travel", Vector3.ZERO)
	var at: Vector3 = hit.get("pos", _holder.global_position)
	_kick(dir if dir != Vector3.ZERO else -global_basis.z, at)
	return "hit"


func on_wind(dir: Vector3, _force: float) -> void:
	_kick(dir, _holder.global_position)


func _kick(dir: Vector3, at: Vector3) -> void:
	spin += signf(randf() - 0.5) * 11.0 + 4.0
	if not is_turned:
		target = PI
	chain.push_at(at, dir.normalized() * 3.0, true)
	SfxBank.play(_snd, "chain_clink", 1.1, 0.0, 0.0)
	Audio.play_at("hit_wall", at, -6.0, 1.6)


func debug_state() -> Dictionary:
	return {"angle": angle, "spin": spin, "turned": is_turned, "hits": hits}

class_name HollowWall
extends StaticBody3D
## Заделанный проём (DUNGEONS_AND_PUZZLES.md §5.2; правила — PuzzleRules.wall_hit). Три одинаковые на вид кладки,
## одна пустая: удар мечом по ней звучит гулко и низко (свой звук wall_hollow), из швов сыплется пыль; по сплошной —
## сухой короткий стук (hit_stone) и искра. У пустой тянет сквозняк — тихий свист (amb_draught) из щели, пыль
## втягивается в швы, пламя свечей рядом клонится к ней (уровень зовёт CaveFire.set_draft). Пустая рушится
## с hollow_hits ударов (или от взрыва бочки), открывая нишу с находкой; сплошная не поддаётся никогда.
## Оси: лицо кладки смотрит в +z узла, низ y = 0, ширина w, высота h.

signal crumbled

var hollow := false
var w := 2.2
var h := 2.6
var hits := 0
var hollow_knocks := 0
var solid_knocks := 0
var broken := false
var cfg: Dictionary = {}
var _view: MeshInstance3D
var _shape: CollisionShape3D
var _snd: AudioStreamPlayer3D
var _draft: AudioStreamPlayer3D
var _dust: CPUParticles3D


func setup(title: String, hollow_: bool, w_: float, h_: float, cfg_: Dictionary) -> HollowWall:
	name = title
	hollow = hollow_
	w = w_
	h = h_
	cfg = cfg_
	collision_layer = Player.LAYER_WORLD
	collision_mask = 0
	var kit := MeshKit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(title)
	StoneKit.masonry_wall(kit, Transform3D(Basis.IDENTITY, Vector3(0, 0, 0)), w, h, 0.5, StoneKit.WARM.darkened(0.18), rng)
	StoneKit.block(kit, Transform3D(Basis.IDENTITY, Vector3(0, h + 0.2, 0.05)), Vector3(w + 0.6, 0.4, 0.7), StoneKit.STONE, rng, 0.07)
	_view = CaveLook.mason_instance(kit, "Вид")
	add_child(_view)
	_shape = CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(w + 0.2, h, 0.55)
	_shape.shape = bs
	_shape.position = Vector3(0, h * 0.5, 0)
	add_child(_shape)
	add_to_group("hurtable")
	add_to_group("hollow_walls")
	return self


func _ready() -> void:
	_snd = SfxBank.player3d(self, {"unit_size": 6.0, "max_distance": 30.0}, "Стук")
	_snd.position = Vector3(0, h * 0.5, 0.3)
	if hollow:
		_draft = SfxBank.player3d(self, {"unit_size": 2.0, "max_distance": 9.0, "volume_db": -14.0}, "Сквозняк")
		_draft.position = Vector3(0, h * 0.6, 0.2)
		_draft.finished.connect(func() -> void:
			if not broken:
				SfxBank.play(_draft, "amb_draught", 1.3, 0.0, -14.0))
		SfxBank.play(_draft, "amb_draught", 1.3, 0.0, -14.0)
		# пылинки втягивает в швы
		_dust = CPUParticles3D.new()
		_dust.name = "Втягивает"
		_dust.amount = 14
		_dust.lifetime = 2.2
		_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_dust.emission_box_extents = Vector3(w * 0.6, h * 0.4, 0.4)
		_dust.direction = Vector3(0, 0, -1)
		_dust.spread = 12.0
		_dust.initial_velocity_min = 0.15
		_dust.initial_velocity_max = 0.35
		_dust.gravity = Vector3.ZERO
		_dust.scale_amount_min = 0.015
		_dust.scale_amount_max = 0.03
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
		g.colors = PackedColorArray([Color(0.8, 0.78, 0.7, 0.0), Color(0.8, 0.78, 0.7, 0.7), Color(0.8, 0.78, 0.7, 0.0)])
		_dust.color_ramp = g
		_dust.mesh = Fx._quad(Color(0.8, 0.8, 0.75), false)
		_dust.position = Vector3(0, h * 0.5, 0.7)
		add_child(_dust)


func hurtbox() -> Dictionary:
	# середина лица кладки, чуть в сторону зала — луч «видимости» удара не упирается в скалу за ней
	return {"base": global_position + global_basis.z * 0.45 + Vector3.UP * 0.2, "height": h * 0.8, "radius": w * 0.45}


func can_be_grabbed() -> bool:
	return false


func is_stunned() -> bool:
	return false


func is_dead() -> bool:
	return broken


func take_hit(hit: Dictionary) -> String:
	if broken:
		return "ignored"
	var kind := str(hit.get("kind", ""))
	var blast := kind in ["explosion", "blast", "keg"] or int(hit.get("damage", 1)) >= 4
	var r := PuzzleRules.wall_hit(hollow, hits, cfg, blast)
	hits = int(r["hits"])
	var at: Vector3 = hit.get("pos", global_position + Vector3.UP * h * 0.5)
	if str(r["sound"]) == "hollow":
		hollow_knocks += 1
		SfxBank.play(_snd, "wall_hollow", randf_range(0.95, 1.05), 0.0, 0.0)
		var p := Fx._burst(get_parent(), at, 16, 1.2, 0.6, 0.6, Color(0.6, 0.56, 0.5, 0.8), Color(0.5, 0.47, 0.42, 0.0), 0.25, false)
		p.gravity = Vector3(0, -2.5, 0)
		Fx.shake(0.12)
	else:
		solid_knocks += 1
		SfxBank.play(_snd, "hit_stone", randf_range(1.25, 1.4), 0.0, -2.0)
		Fx.spark(get_parent(), at, "block")
	Trace.line("wall %s hit %s (%d)" % [name, str(r["sound"]), hits])
	if bool(r["crumble"]):
		crumble()
	return "hit" if hollow else "ignored"


func crumble() -> void:
	if broken or not hollow:
		return
	broken = true
	_view.visible = false
	_shape.disabled = true
	collision_layer = 0
	remove_from_group("hurtable")
	if _dust != null:
		_dust.emitting = false
	if _draft != null:
		_draft.stop()
	SfxBank.play(_snd, "break_stone", 0.85, 0.0, 2.0)
	var c := global_position + Vector3.UP * h * 0.5
	var p := Fx._burst(get_parent(), c, 40, 1.6, 4.0, 1.2, Color(0.5, 0.47, 0.44), Color(0.4, 0.38, 0.35, 0.0), 0.9, false)
	p.gravity = Vector3(0, -6.0, 0)
	Fx.dust_ring(get_parent(), global_position + global_basis.z * 0.6, w)
	Fx.shake(0.45)
	# обломки на полу
	var kit := MeshKit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(name) + "rubble")
	StoneKit.rubble(kit, Vector3(0, 0, 0.6), w * 0.55, 14, StoneKit.WARM.darkened(0.2), rng)
	var mi := CaveLook.mason_instance(kit, "Обломки")
	add_child(mi)
	Game.set_flag("dg_wall_open")
	crumbled.emit()


func debug_state() -> Dictionary:
	return {"name": str(name), "hollow": hollow, "hits": hits, "broken": broken, "hollow_knocks": hollow_knocks, "solid_knocks": solid_knocks}

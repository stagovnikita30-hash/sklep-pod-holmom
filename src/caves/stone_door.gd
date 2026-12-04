class_name StoneDoor
extends Node3D
## Каменная дверь-плита подземелья (DUNGEONS_AND_PUZZLES.md §4.5): плита из тёсаных блоков в каменной раме уходит
## вверх в паз (style "lift") или катится вбок в стену (style "roll", круглая дверь «Дешифровки»). Ход плавный
## (разгон-торможение), столкновение плиты двигается с ней (AnimatableBody3D — проход закрыт по-настоящему, открытая
## никого не выталкивает рывком), свой AudioStreamPlayer3D: скрежет на ходу, глухой удар в конце, пыль и толчок камеры.
## Механизм-головоломка может приподнять плиту на долю (set_hint) — видно и слышно, что «что-то сработало».
## Закрытая дверь, к которой подошёл герой, коротко дребезжит и даёт подсказку hint (как двери Mini Ninjas:
## подсказка + звук запертого по зоне у двери) — не чаще раза в hint_gap с.
## Оси: проём в плоскости z = 0 шириной width, высотой height от пола y = 0. Своя плита: art/custom/stone_door.glb.

signal opened
signal closed

var width := 3.0
var height := 3.2
var style := "lift"
var hint := ""
var is_open := false
var amount := 0.0          ## 0 — закрыта, 1 — открыта
var moving := false
var _from := 0.0
var _to := 0.0
var _t := 0.0
var _dur := 2.2
var _slab: AnimatableBody3D
var _snd: AudioStreamPlayer3D
var _hint_t := 0.0
var _near_was := false
var cfg: Dictionary = {}


func setup(title: String, w: float, h: float, style_: String, cfg_: Dictionary) -> StoneDoor:
	name = title
	width = w
	height = h
	style = style_
	cfg = cfg_
	_dur = float(cfg.get("open_sec", 2.2))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(title)
	# рама: косяки и перемычка (неподвижны)
	var frame := StaticBody3D.new()
	frame.name = "Рама"
	frame.collision_layer = Player.LAYER_WORLD
	frame.collision_mask = 0
	var fk := MeshKit.new()
	for sx: float in [-1.0, 1.0]:
		StoneKit.block(fk, Transform3D(Basis.IDENTITY, Vector3(sx * (w * 0.5 + 0.35), h * 0.5, 0)), Vector3(0.7, h, 0.9), StoneKit.STONE.darkened(0.05), rng, 0.07)
		_col(frame, Vector3(sx * (w * 0.5 + 0.35), h * 0.5, 0), Vector3(0.7, h, 0.9))
	StoneKit.block(fk, Transform3D(Basis.IDENTITY, Vector3(0, h + 0.35, 0)), Vector3(w + 1.6, 0.7, 1.0), StoneKit.STONE, rng, 0.08)
	_col(frame, Vector3(0, h + 0.35, 0), Vector3(w + 1.6, 0.7, 1.0))
	frame.add_child(CaveLook.mason_instance(fk, "Вид"))
	add_child(frame)
	# плита
	_slab = AnimatableBody3D.new()
	_slab.name = "Плита"
	_slab.sync_to_physics = false
	_slab.collision_layer = Player.LAYER_WORLD
	_slab.collision_mask = 0
	var custom := ModelOverrides.instance("stone_door" if style == "lift" else "decode_door")
	if custom != null:
		_slab.add_child(custom)
	else:
		var sk := MeshKit.new()
		if style == "roll":
			# круглая дверь: каменный диск с ободом
			sk.cylinder(Transform3D(Basis(Vector3(1, 0, 0), PI * 0.5), Vector3(0, h * 0.5, 0.3)), w * 0.5, w * 0.5, 0.6, 28, StoneKit.STONE.darkened(0.08))
			sk.cylinder(Transform3D(Basis(Vector3(1, 0, 0), PI * 0.5), Vector3(0, h * 0.5, 0.36)), w * 0.5 + 0.06, w * 0.5 + 0.06, 0.16, 28, StoneKit.DARK)
		else:
			StoneKit.masonry_wall(sk, Transform3D(Basis.IDENTITY, Vector3.ZERO), w - 0.05, h - 0.05, 0.42, StoneKit.STONE.darkened(0.1), rng)
			for i in 3:          # кованые полосы
				sk.box(Transform3D(Basis.IDENTITY, Vector3(0, h * (0.2 + 0.3 * i), 0.24)), Vector3(w - 0.1, 0.08, 0.04), Color(0.15, 0.14, 0.14))
		_slab.add_child(CaveLook.mason_instance(sk, "Вид"))
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(w, h, 0.5)
	cs.shape = bs
	cs.position = Vector3(0, h * 0.5, 0)
	_slab.add_child(cs)
	add_child(_slab)
	_snd = SfxBank.player3d(self, cfg, "Звук")
	_snd.position = Vector3(0, h * 0.5, 0)
	return self


func _col(body: Node3D, c: Vector3, s: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = s
	cs.shape = bs
	cs.position = c
	body.add_child(cs)


func open() -> void:
	if is_open and not moving and amount >= 1.0:
		return
	is_open = true
	_start(1.0)
	opened.emit()


func close() -> void:
	if not is_open and amount <= 0.0:
		return
	is_open = false
	_start(0.0)
	closed.emit()


## Приподнять закрытую плиту на долю k (отклик механизма, проход не открывается).
func set_hint(k: float) -> void:
	if is_open:
		return
	_start(clampf(k, 0.0, 0.25))


func set_open_now(v: bool) -> void:
	is_open = v
	amount = 1.0 if v else 0.0
	moving = false
	_apply()


func _start(to: float) -> void:
	_from = amount
	_to = to
	_t = 0.0
	moving = true
	SfxBank.play(_snd, str(cfg.get("sound_move", "stone_grind")), 1.0 if style == "lift" else 0.85, 0.0, float(cfg.get("volume_db", 0.0)))
	if absf(_to - _from) > 0.5:
		Fx.shake(0.25)


func _physics_process(dt: float) -> void:
	if moving:
		_t += dt / maxf(0.1, _dur * maxf(0.25, absf(_to - _from)))
		var k := clampf(_t, 0.0, 1.0)
		var e := k * k * (3.0 - 2.0 * k)
		amount = lerpf(_from, _to, e)
		_apply()
		if k >= 1.0:
			moving = false
			_snd.stop()
			SfxBank.play(_snd, str(cfg.get("sound_stop", "stone_thud")), 1.0, 0.0, float(cfg.get("volume_db", 0.0)))
			if absf(_to - _from) > 0.5:
				Fx.dust_ring(get_parent(), global_position, width * 0.6)
				Fx.shake(0.35)
	_hint_tick(dt)


func _apply() -> void:
	if style == "roll":
		_slab.position = Vector3(-amount * (width + 0.3), 0, 0)
		_slab.rotation.z = amount * (width + 0.3) / (width * 0.5)
	else:
		_slab.position = Vector3(0, amount * (height + 0.2), 0)


func _hint_tick(dt: float) -> void:
	_hint_t -= dt
	if is_open or hint == "":
		return
	var pl := get_tree().get_first_node_in_group("player") as Node3D
	if pl == null:
		return
	var d := pl.global_position.distance_to(global_position)
	var near := d < float(cfg.get("hint_r", 3.2))
	if near and not _near_was and _hint_t <= 0.0:
		_hint_t = float(cfg.get("hint_gap", 20.0))
		SfxBank.play(_snd, str(cfg.get("sound_locked", "door_rattle")), 0.7, 0.0, -6.0)
		var lvl := _level()
		if lvl != null and lvl.hud != null:
			lvl.hud.show_tip(hint)
	_near_was = near


func _level() -> Level:
	var n: Node = self
	while n != null and not (n is Level):
		n = n.get_parent()
	return n as Level


func debug_state() -> Dictionary:
	return {"name": str(name), "open": is_open, "amount": amount, "moving": moving}

class_name DripPlates
extends Node3D
## «Капельная плита» (DUNGEONS_AND_PUZZLES.md §5.5, правила DripPlateRules): поле плит в галерее; капли со свода падают
## только на ловушки (капель ставит уровень — CaveDrip над каждой). Где герой — по x/z (прыжок и рывок ловушку не
## перескакивают); смена места → DripPlateRules.step. Ловушка: плита щёлкает и проседает, из щелей бьют шипы (урон
## и отброс ко входу; перекат урон проносит, но попытка всё равно сорвана). Дошёл чисто — сигнал solved.
## Оси узла: +Z — вдоль галереи от входа к выходу, +X — поперёк; узел — на краю ряда 0, посередине поля.

signal solved
signal trapped(cell: Vector2i)

var rows := 6
var lanes := 3
var plate := 0.9
var entry := 1.8
var exit_len := 1.4
var traps: Array = []
var damage := 1
var knockback := 5.0
var state := "idle"
var where := "out"
var cur := Vector2i(-1, -1)
var fails := 0
var _plates := {}                # Vector2i → MeshInstance3D
var _spikes := {}                # Vector2i → Node3D
var _push: Node3D                # откуда «бьёт» ловушка: впереди героя, отброс — ко входу
var _rng := RandomNumberGenerator.new()


func setup(cfg: Dictionary) -> DripPlates:
	name = "Капельные_плиты"
	rows = int(cfg.get("rows", 6))
	lanes = int(cfg.get("lanes", 3))
	plate = float(cfg.get("plate", 0.9))
	entry = float(cfg.get("entry", 1.8))
	exit_len = float(cfg.get("exit", 1.4))
	traps = cfg.get("traps", [])
	damage = int(cfg.get("damage", 1))
	knockback = float(cfg.get("knockback", 5.0))
	_rng.seed = 41
	return self


## Центр плиты в осях узла (y = 0).
func cell_local(c: Vector2i) -> Vector3:
	return Vector3((c.y + 0.5) * plate - lanes * plate * 0.5, 0.0, (c.x + 0.5) * plate)


## Построить плиты и шипы (после add_child и постановки на место). floor_at(точка мира) → высота пола в мире.
func build(floor_at: Callable) -> void:
	var iron := DungeonProps.iron()
	for r in rows:
		for l in lanes:
			var c := Vector2i(r, l)
			var lc := cell_local(c)
			var fy := float(floor_at.call(to_global(lc))) - global_position.y
			var kit := MeshKit.new()
			var col := StoneKit.STONE.darkened(_rng.randf_range(0.0, 0.12))
			StoneKit.block(kit, Transform3D(Basis(Vector3.UP, _rng.randf_range(-0.03, 0.03)), Vector3(0, -0.12, 0)),
				Vector3(plate - 0.07, 0.2, plate - 0.07), col, _rng, 0.03)
			var mi := CaveLook.mason_instance(kit, "Плита_%d_%d" % [r, l])
			mi.position = lc + Vector3(0, fy + 0.06, 0)
			add_child(mi)
			_plates[c] = mi
			if DripPlateRules.is_trap(c, traps):
				var sp := Node3D.new()
				sp.name = "Шипы_%d_%d" % [r, l]
				var sk := MeshKit.new()
				for i in 3:
					for j in 3:
						var p := Vector3((i - 1) * plate * 0.28, 0, (j - 1) * plate * 0.28)
						sk.cone(Transform3D(Basis.IDENTITY, p), 0.045, 0.5, 6, Color.WHITE)
				var smi := MeshInstance3D.new()
				smi.mesh = sk.commit()
				smi.material_override = iron
				sp.add_child(smi)
				sp.position = lc + Vector3(0, fy - 0.55, 0)
				sp.visible = false
				add_child(sp)
				_spikes[c] = sp
	_push = Node3D.new()
	_push.name = "Толчок"
	add_child(_push)


func _physics_process(_dt: float) -> void:
	if state == "solved":
		return
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p == null:
		return
	var lp := global_transform.affine_inverse() * p.global_position
	if absf(lp.y) > 2.5:              # другой этаж (над галереей или под ней)
		return
	var loc := DripPlateRules.locate(Vector2(lp.x, lp.z), rows, lanes, plate, entry, exit_len)
	var w := str(loc["where"])
	var c: Vector2i = loc["cell"]
	if w == where and c == cur:
		return
	where = w
	cur = c
	var r := DripPlateRules.step(state, w, c, traps)
	state = str(r["state"])
	match str(r["event"]):
		"trap":
			_spring(c, p)
		"solved":
			Audio.play_at("mech_solved", global_position, -2.0)
			Trace.line("drip plates: solved, fails %d" % fails)
			solved.emit()


## Ловушка сработала: плита проседает, шипы бьют, герою — урон и отброс ко входу.
func _spring(c: Vector2i, p: Node3D) -> void:
	fails += 1
	trapped.emit(c)
	Trace.line("drip plates: trap %s" % str(c))
	var pl: MeshInstance3D = _plates.get(c)
	if pl != null:
		var y0 := pl.position.y
		var tw := create_tween()
		tw.tween_property(pl, "position:y", y0 - 0.06, 0.06)
		tw.tween_interval(0.7)
		tw.tween_property(pl, "position:y", y0, 0.3)
	var sp: Node3D = _spikes.get(c)
	if sp != null:
		var y1 := sp.position.y
		sp.visible = true
		var ts := create_tween()
		ts.tween_property(sp, "position:y", y1 + 0.55, 0.07)
		ts.tween_interval(0.6)
		ts.tween_property(sp, "position:y", y1, 0.3)
		ts.tween_callback(func() -> void: sp.visible = false)
	Audio.play_at("break_metal", to_global(cell_local(c)), -6.0, 1.4)
	var hero := p as Player
	if hero != null:
		_push.global_position = p.global_position + global_basis.z.normalized() * 1.0
		hero.receive_hit({"source": _push, "damage": damage, "knockback": knockback, "kind": "trap",
			"pos": p.global_position + Vector3.UP * 0.3, "unblockable": true})


func force_solve() -> void:
	if state == "solved":
		return
	state = "solved"
	solved.emit()


func debug_state() -> Dictionary:
	return {"state": state, "where": where, "cell": str(cur), "fails": fails}

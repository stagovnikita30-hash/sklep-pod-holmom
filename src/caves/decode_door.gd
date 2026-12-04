class_name DecodeDoor
extends Node3D
## Ключевая дверь «Дешифровка» (DUNGEONS_AND_PUZZLES.md §5.3; правила — PuzzleRules.decode). Круглая каменная дверь
## Инкубатора с тремя кольцами знаков (по 6 на кольце); над дверью — каменный указатель: какой знак сейчас вверху,
## тот и выбран. Перед дверью три рукояти I–III (E — повернуть своё кольцо на один знак, плавно, со щелчком).
## Кольцо «отзывается» (знак наверху светится голубым) только если оно верно И его находка прочитана — без находок
## перебор ничего не подсказывает. Все три верны и прочитаны — гул, кольца вспыхивают, дверь откатывается в стену,
## событие сюжета heir_mechanism, флаг dg_door_decoded. Верно, но не прочитано — глухой гул и подсказка.

signal decoded

const COUNT := 6

var answer: Array = []           # номера знаков (GlyphArt.ORDER) для колец I–III
var flags: Array = []            # флаги прочитанных находок для колец I–III
var dials: Array = [0, 0, 0]
var door: StoneDoor
var is_open := false
var turns := 0
var _rings: Array = []           # Node3D колец
var _ring_angle: Array = [0.0, 0.0, 0.0]
var _plates: Array = []          # [кольцо][знак] → пластина
var _snd: AudioStreamPlayer3D
var _handles: Array = []
var _cfg: Dictionary = {}
var _last_reason := ""


func setup(answer_glyphs: Array, flags_: Array, start: Array, cfg: Dictionary) -> DecodeDoor:
	name = "ДверьДешифровки"
	_cfg = cfg
	for g in answer_glyphs:
		answer.append(PuzzleRules.glyph_index(str(g), GlyphArt.ORDER))
	flags = flags_
	dials = start.duplicate()
	var w := float(cfg.get("width", 3.6))
	door = StoneDoor.new().setup("Плита", w, w, "roll", cfg)
	door.hint = str(cfg.get("hint", ""))
	add_child(door)
	var slab := door.get_node("Плита") as Node3D
	var radii := [0.62, 1.12, 1.58]
	for k in 3:
		var ring := Node3D.new()
		ring.name = "Кольцо%d" % (k + 1)
		ring.position = Vector3(0, w * 0.5, 0.64)
		slab.add_child(ring)
		var band := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = radii[k] - 0.2
		tm.outer_radius = radii[k] + 0.2
		tm.rings = 32
		tm.ring_segments = 6
		band.mesh = tm
		band.rotation_degrees.x = 90.0
		band.scale = Vector3(1, 0.25, 1)
		band.material_override = CaveLook.masonry()
		ring.add_child(band)
		var row: Array = []
		for i in COUNT:
			var a := PI * 0.5 + TAU * i / COUNT
			var pl := GlyphArt.plate(GlyphArt.ORDER[i], 0.24 if k == 0 else 0.3, Color(0.5, 0.8, 1.0), 0.0)
			pl.position = Vector3(cos(a) * radii[k], sin(a) * radii[k], 0.06)
			pl.rotation.z = a - PI * 0.5
			ring.add_child(pl)
			row.append(pl)
		_plates.append(row)
		_rings.append(ring)
	# указатель над дверью
	var kit := MeshKit.new()
	kit.cone(Transform3D(Basis(Vector3(1, 0, 0), PI), Vector3(0, w + 0.55, 0.6)), 0.16, 0.32, 4, StoneKit.WARM)
	add_child(CaveLook.mason_instance(kit, "Указатель"))
	for k in 3:
		var hd := DecodeHandle.new().setup(self, k, Vector3((k - 1) * 1.5, 0, 1.9))
		add_child(hd)
		_handles.append(hd)
	_snd = SfxBank.player3d(self, {"unit_size": 6.0, "max_distance": 40.0}, "Гул")
	_snd.position = Vector3(0, w * 0.5, 0.5)
	for k in 3:
		_ring_angle[k] = -TAU * int(dials[k]) / COUNT
		(_rings[k] as Node3D).rotation.z = _ring_angle[k]
	if Game.has_flag("dg_door_decoded"):
		dials = answer.duplicate()
		for k in 3:
			_ring_angle[k] = -TAU * int(dials[k]) / COUNT
			(_rings[k] as Node3D).rotation.z = _ring_angle[k]
		is_open = true
		door.set_open_now(true)
	_refresh(false)
	return self


func read_flags() -> Array:
	var out: Array = []
	for f in flags:
		out.append(Game.has_flag(str(f)))
	return out


func turn(k: int) -> void:
	if is_open or door.moving:
		return
	dials[k] = PuzzleRules.dial_next(int(dials[k]), COUNT)
	turns += 1
	SfxBank.play(_snd, "ring_click", 0.9 + 0.12 * k, 0.0, -2.0)
	Trace.line("decode ring %d -> %s" % [k + 1, GlyphArt.ORDER[int(dials[k])]])
	_refresh(true)


func _refresh(sound: bool) -> void:
	var r := PuzzleRules.decode(dials, answer, read_flags())
	for k in 3:
		for i in COUNT:
			var on := i == int(dials[k]) and bool(r["resonant"][k])
			GlyphArt.set_glow(_plates[k][i], 0.9 if on else (0.08 if i == int(dials[k]) else 0.0))
	if is_open:
		for k in 3:
			GlyphArt.set_glow(_plates[k][int(dials[k])], 1.0)
		return
	if bool(r["opens"]):
		_open(sound)
	elif sound and str(r["reason"]) == "unread" and _last_reason != "unread":
		SfxBank.play(_snd, "glyph_hum", 0.6, 0.0, -4.0)
		var lv := _level()
		if lv != null and lv.hud != null:
			lv.hud.show_tip(str(_cfg.get("unread_hint", "Кольца встали верно, но знаки молчат — их надо прочесть.")))
	_last_reason = str(r["reason"])


func _open(sound: bool) -> void:
	is_open = true
	for k in 3:
		GlyphArt.set_glow(_plates[k][int(dials[k])], 1.0)
	if sound:
		SfxBank.play(_snd, "glyph_hum", 1.0, 0.0, 2.0)
		Fx.shake(0.3)
		await get_tree().create_timer(1.1, false).timeout
	door.open()
	Game.set_flag("dg_door_decoded")
	var lv := _level()
	if lv != null and lv.story != null:
		lv.story.event({"on": "signal", "arg": "dg_door_decoded"})
	Trace.line("decode door opened (%d turns)" % turns)
	decoded.emit()


func _physics_process(dt: float) -> void:
	for k in 3:
		var want := -TAU * int(dials[k]) / COUNT
		var cur: float = _ring_angle[k]
		var diff := wrapf(want - cur, -PI, PI)
		cur += diff * (1.0 - exp(-dt * 9.0))
		_ring_angle[k] = cur
		(_rings[k] as Node3D).rotation.z = cur


## Сценарии: повернуть кольца сразу в ответ (решатель) — проверка, что решение существует.
func solve_now() -> void:
	var steps := PuzzleRules.decode_solve(dials, answer, COUNT)
	for k in 3:
		for i in int(steps[k]):
			turn(k)


func _level() -> Level:
	var n: Node = self
	while n != null and not (n is Level):
		n = n.get_parent()
	return n as Level


func debug_state() -> Dictionary:
	return {"dials": dials.duplicate(), "answer": answer.duplicate(), "read": read_flags(), "open": is_open, "turns": turns}

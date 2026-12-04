class_name FireOrder
extends Node3D
## Головоломка «Порядок огней» (DUNGEONS_AND_PUZZLES.md §5.1; правила — PuzzleRules.fire_step).
## Жаровни со знаками на подставках; фреска в тёмной нише показывает порядок знаков засечками 1–4 — прочесть её
## можно, только осветив нишу (свечи на подоконнике ниши: E или заклинание огня). Зажигать жаровни можно чем угодно.
## Верная жаровня — щелчок механизма, дверь чуть приподнимается (видно и слышно, что дело идёт); неверная —
## скрежет, все жаровни через мгновение гаснут (сброс, застрять нельзя). Всё верно — дверь уходит вверх,
## на фреске проступает пятый знак (находка для кольца I двери «Дешифровки»), флаг dg_fire_solved.

signal solved

var order: Array = []
var braziers: Array = []         # CaveFire со знаком
var door: StoneDoor
var clue: ClueStone
var state := {"n": 0}
var is_solved := false
var fails := 0
var _snd: AudioStreamPlayer3D
var _busy := false


func setup(order_: Array, braziers_: Array, door_: StoneDoor, clue_: ClueStone) -> FireOrder:
	name = "ПорядокОгней"
	order = order_
	braziers = braziers_
	door = door_
	clue = clue_
	for b: CaveFire in braziers:
		b.lit_changed.connect(_on_lit.bind(b))
	return self


func _ready() -> void:
	_snd = SfxBank.player3d(self, {"unit_size": 6.0, "max_distance": 40.0})
	if Game.has_flag("dg_fire_solved"):
		_finish(false)


func _on_lit(lit: bool, b: CaveFire) -> void:
	if is_solved or _busy:
		return
	if not lit:
		if int(state["n"]) > 0:              # погасили посреди — механизм сбрасывается
			_wrong()
		return
	var r := PuzzleRules.fire_step(state, b.glyph, order)
	state = {"n": int(r["n"])}
	match str(r["result"]):
		"progress":
			SfxBank.play(_snd, "mech_click", 1.0 + 0.08 * int(state["n"]), 0.0, -2.0)
			if door != null:
				door.set_hint(0.04 * int(state["n"]))
		"solved":
			_finish(true)
		"wrong":
			_wrong()


func _wrong() -> void:
	fails += 1
	state = {"n": 0}
	_busy = true
	SfxBank.play(_snd, "mech_wrong", 1.0, 0.0, 0.0)
	if door != null:
		door.set_hint(0.0)
	Game.set_flag("dg_fire_fail_%d" % mini(fails, 2))
	Trace.line("fire order wrong (%d)" % fails)
	await get_tree().create_timer(0.7, false).timeout
	for b: CaveFire in braziers:
		b.set_lit(false, "reset")
	_busy = false


func _finish(sound: bool) -> void:
	is_solved = true
	state = {"n": order.size()}
	for b: CaveFire in braziers:
		b.toggle_by_hand = false
		if not b.lit:
			b._show(true, false)
	if door != null:
		if sound:
			door.open()
		else:
			door.set_open_now(true)
	if clue != null:
		clue.reveal()
	if sound:
		SfxBank.play(_snd, "mech_solved", 1.0, 0.0, 0.0)
		Game.set_flag("dg_fire_solved")
		Trace.line("fire order solved")
	solved.emit()


## Сценарии и отладка: решить сразу.
func force_solve() -> void:
	if not is_solved:
		_finish(true)


func debug_state() -> Dictionary:
	return {"n": int(state["n"]), "solved": is_solved, "fails": fails}

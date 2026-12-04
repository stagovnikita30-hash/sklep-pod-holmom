class_name DarkDoorPuzzle
extends Node
## «Тёмная дверь» (DUNGEONS_AND_PUZZLES.md §5.4, правила DarkDoorRules): у каменной плиты горят свечи (CaveFire, руками
## не гасятся). Погасли все разом — плита уходит вверх и больше не закрывается. Погасшая свеча сама вспыхивает через
## relight с (гасить по одной не успеть) — нужен один порыв ветра с верного расстояния.

signal opened

var door: StoneDoor
var candles: Array = []          # CaveFire
var relight := 3.0
var flag := ""
var done := false
var gusts := 0                   # сколько раз свечи гасли (проверки)
var _out: Array = []             # секунд погашена (< 0 — горит)


func setup(door_: StoneDoor, candles_: Array, relight_: float, flag_: String) -> DarkDoorPuzzle:
	name = "Тёмная_дверь"
	door = door_
	candles = candles_
	relight = relight_
	flag = flag_
	for i in candles.size():
		var f: CaveFire = candles[i]
		f.toggle_by_hand = false
		_out.append(-1.0 if f.lit else 0.0)
		f.lit_changed.connect(_on_lit.bind(i))
	return self


func lit_count() -> int:
	var n := 0
	for f: CaveFire in candles:
		if f.lit:
			n += 1
	return n


func _on_lit(v: bool, i: int) -> void:
	_out[i] = -1.0 if v else 0.0
	if v or done:
		return
	gusts += 1
	var lit: Array = []
	for f: CaveFire in candles:
		lit.append(f.lit)
	if DarkDoorRules.is_dark(lit):
		open_now()


## Свечи вспыхивают сами и после того, как плита ушла вверх (ниша не остаётся в темноте).
func _process(dt: float) -> void:
	for i in DarkDoorRules.tick(_out, dt, relight):
		(candles[i] as CaveFire).set_lit(true, "ghost")


func open_now(quiet: bool = false) -> void:
	if done:
		return
	done = true
	if quiet:
		door.set_open_now(true)
	else:
		door.open()
	if flag != "":
		Game.set_flag(flag)
	Trace.line("dark door: open")
	opened.emit()


func debug_state() -> Dictionary:
	return {"open": done, "lit": lit_count(), "gusts": gusts}

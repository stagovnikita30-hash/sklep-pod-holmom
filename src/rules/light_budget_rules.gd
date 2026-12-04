class_name LightBudgetRules
extends RefCounted
## Бюджет теней подземелий (DUNGEONS_AND_PUZZLES.md §3.5, числа Ghost of a Tale — docs/refs/REFS_NOTES.md):
## огней на зал много, но тени дают только N ближайших к камере (2–4), остальные светят без теней.
## Гистерезис hold: огонь, у которого тень уже есть, считается ближе на hold м — на границе тени не мигают.


## Номера огней, которым дать тень. pos — точки огней, on — горит ли (1/0), from — камера, n — сколько теней,
## max_d — дальше тени не нужны (м), prev — у кого тень была на прошлом шаге.
static func pick(pos: PackedVector3Array, on: PackedByteArray, from: Vector3, n: int, max_d: float,
		prev: PackedInt32Array = PackedInt32Array(), hold: float = 1.5) -> PackedInt32Array:
	var cand: Array = []
	for i in pos.size():
		if i < on.size() and on[i] == 0:
			continue
		var d := pos[i].distance_to(from)
		if d > max_d:
			continue
		if prev.has(i):
			d -= hold
		cand.append([d, i])
	cand.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	var out := PackedInt32Array()
	for c in cand:
		if out.size() >= n:
			break
		out.append(int(c[1]))
	out.sort()
	return out

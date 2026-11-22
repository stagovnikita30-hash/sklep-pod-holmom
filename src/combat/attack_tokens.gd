class_name AttackTokens
extends RefCounted
## Очередь атак (как в DOOM 2016): одновременно на героя нападают не больше N врагов каждого вида.
## Враг просит жетон до замаха, отдаёт после восстановления; без жетона — кружит на расстоянии.

var limits := {"melee": 1, "ranged": 2}
var _held := {}   # владелец (id) → вид


func _init(lim: Dictionary = {}) -> void:
	if not lim.is_empty():
		limits = lim.duplicate()


func request(owner_id: int, kind: String) -> bool:
	if _held.has(owner_id):
		return _held[owner_id] == kind
	if count(kind) >= int(limits.get(kind, 1)):
		return false
	_held[owner_id] = kind
	return true


func release(owner_id: int) -> void:
	_held.erase(owner_id)


func has(owner_id: int) -> bool:
	return _held.has(owner_id)


func count(kind: String) -> int:
	var n := 0
	for k in _held.values():
		if k == kind:
			n += 1
	return n


func clear() -> void:
	_held.clear()

class_name VampireRules
extends RefCounted
## Каст вампиризма (COMBAT_AND_AI.md §5.4): враг встаёт, перед ним — щит крови, к герою тянется нить; пока каст идёт,
## враг лечится, а герой теряет здоровье. Сорвать каст можно только попаданием в спину — а спиной враг к герою
## не поворачивается, поэтому в спину достаёт лишь снаряд, отскочивший от стены (рикошет). Прямой удар или бросок
## в лицо щит гасит. Не сорвал за cast_sec — враг вылечился. Сорвал — долгое оглушение (окно уязвимости).
## Это тип удара в данных ("type": "vampire"), не код одного босса: «Жертва» из задания 8 подключает его так же.
## Чистые функции под тесты; числа — data/combat.json → enemies.<тип>.attacks.<id>.


## Срывает ли попадание hit = {bounces, from_behind, kind} каст.
static func interrupts(hit: Dictionary, atk: Dictionary) -> bool:
	if not bool(hit.get("from_behind", false)):
		return false
	if bool(atk.get("need_ricochet", true)):
		return int(hit.get("bounces", 0)) >= int(atk.get("min_bounces", 1))
	return true


## Гасит ли щит крови это попадание (всё, что не срывает каст).
static func shield_absorbs(hit: Dictionary, atk: Dictionary) -> bool:
	return not interrupts(hit, atk)


## Сколько здоровья враг вернул и сколько герой потерял за кусок каста [t0, t1] (секунды от начала нити).
## Лечение — heal_per_sec, сток с героя — по drain_tick секунд по drain единиц (целые сердца).
static func tick(t0: float, t1: float, atk: Dictionary, hero_in_range: bool) -> Dictionary:
	var heal := float(atk.get("heal_per_sec", 3.0)) * maxf(0.0, t1 - t0)
	var drain := 0
	if hero_in_range:
		var step := maxf(0.05, float(atk.get("drain_tick", 1.0)))
		drain = int(floor(t1 / step)) - int(floor(t0 / step))
		drain *= int(atk.get("drain", 1))
	return {"heal": heal, "drain": drain}


## Достаёт ли нить героя: ближе range и (если нужна видимость) линия свободна.
static func in_range(dist: float, sees: bool, atk: Dictionary) -> bool:
	return dist <= float(atk.get("drain_range", 9.0)) and (sees or not bool(atk.get("need_sight", true)))

class_name TrialRules
extends RefCounted
## Оценка испытания (повторный бой с боссом): S — без урона и быстрее par; A — урон ≤ 3 и не дольше 1,5 par;
## B — без гибели; C — с гибелью. Чистая логика под тест.


static func grade(sec: float, damage: int, deaths: int, par: float) -> String:
	if deaths > 0:
		return "C"
	if damage == 0 and sec <= par:
		return "S"
	if damage <= 3 and sec <= par * 1.5:
		return "A"
	return "B"


static func clock(sec: float) -> String:
	var s := int(round(sec))
	return "%d:%02d" % [s / 60, s % 60]


## Лучше ли новый итог старого: оценка выше, при равной — быстрее.
static func better(new_r: Dictionary, old_r: Dictionary) -> bool:
	if old_r.is_empty():
		return true
	var order := "SABC"
	var a := order.find(str(new_r.get("grade", "C")))
	var b := order.find(str(old_r.get("grade", "C")))
	if a != b:
		return a < b
	return float(new_r.get("sec", 999)) < float(old_r.get("sec", 999))

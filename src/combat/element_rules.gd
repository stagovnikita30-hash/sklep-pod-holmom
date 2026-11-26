class_name ElementRules
extends RefCounted
## Слабости и стойкости врагов к оружию героя. Стихий у героя три: меч (blade), огонь (fire), ветер (wind).
## В данных врага: "weak", "resist", "immune" — списки стихий.
## weak — урон и сбивание стойки ×2; resist — ×0,5 (дробь копится у врага: каждый второй удар мечом проходит);
## immune — не берёт совсем (искра, как по щиту).

const WEAK := 2.0
const RESIST := 0.5


## Стихия удара по его виду: огонь и ветер — сами по себе, служебные (сценарий, стрела) — без стихии, остальное — меч.
static func element_of(hit_kind: String) -> String:
	match hit_kind:
		"fire", "wind":
			return hit_kind
		"script", "arrow", "hazard", "":
			return ""
	return "blade"


## Множитель урона: 0 — не берёт, 0,5 — стоек, 2 — слабость, 1 — обычный.
static func scale(element: String, d: Dictionary) -> float:
	if element == "":
		return 1.0
	if element in d.get("immune", []):
		return 0.0
	if element in d.get("weak", []):
		return WEAK
	if element in d.get("resist", []):
		return RESIST
	return 1.0


## Целый урон с учётом множителя и накопленной дроби: {"damage": int, "frac": float}.
static func apply(damage: int, k: float, frac: float) -> Dictionary:
	var total := float(damage) * k + frac
	var out := floori(total + 0.0001)
	return {"damage": out, "frac": maxf(0.0, total - out)}

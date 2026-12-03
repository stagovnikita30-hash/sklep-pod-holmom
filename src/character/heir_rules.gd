class_name HeirRules
extends RefCounted
## Герой — последний Наследник архитектора темницы (рамка: STORY_AND_QUESTS.md §6.1, CHARACTER_PIPELINE.md §8).
## Древние механизмы (алтари, печати, подъёмники) отвечают только крови архитектора и только своему «кругу»:
## круг механизма (tier) ≤ ранг Наследника (heir_rank из веток развития). Знаки на механизме читаются по одному —
## это и есть «дешифровка»; ветка «Наследие» ускоряет чтение (decode_mul). Чистая логика, тест — test_heir.
##
## Механизм в данных: {"id", "tier": 1..3, "glyphs": число знаков, "kind": "altar"|"seal"|"lift", "flag": флаг Game по открытию}.


## Отвечает ли механизм герою.
static func can_operate(mech: Dictionary, stats: Dictionary) -> bool:
	return int(stats.get("heir_rank", 1)) >= int(mech.get("tier", 1))


## Сколько секунд читать все знаки механизма.
static func decode_time(mech: Dictionary, stats: Dictionary, d: Dictionary) -> float:
	var per := float(d.get("heir", {}).get("sec_per_glyph", 0.55))
	return float(mech.get("glyphs", 4)) * per / maxf(0.1, float(stats.get("decode_mul", 1.0)))


## Сколько знаков уже прочитано за t секунд чтения.
static func glyphs_lit(t: float, mech: Dictionary, stats: Dictionary, d: Dictionary) -> int:
	var total := int(mech.get("glyphs", 4))
	var T := decode_time(mech, stats, d)
	if T <= 0.0:
		return total
	return clampi(int(floor(t / T * total + 0.0001)), 0, total)


## Подсказка игроку, почему механизм молчит.
static func refusal(mech: Dictionary, stats: Dictionary, d: Dictionary) -> String:
	if can_operate(mech, stats):
		return ""
	var names: Array = d.get("heir", {}).get("tier_names", [])
	var t := int(mech.get("tier", 1))
	var nm: String = str(names[t]) if t < names.size() else str(t)
	return "Механизм молчит: нужен %s (ветка «Наследие»)" % nm

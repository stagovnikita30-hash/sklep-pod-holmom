class_name Hints
extends RefCounted
## Подсказки Мастера новичку: после нескольких промахов подряд — по причине промаха (стена, далеко, бросок, нет урона).
## Чистая логика: что считать промахом и когда пора подсказать. Тексты — data/narration.json → hints.

var streak := 0
var last_kind := ""
var cooldown := 0   # сколько заклинаний молчать после подсказки


## Почему заклинание «не попало»: "" — попало. refusal — текст отказа ("" если заклинание сработало).
static func miss_kind(refusal: String, outcome: String, card: Dictionary, events: Array, board: BoardState) -> String:
	if refusal != "":
		if refusal == SpellSchema.WALL_BLOCKS:
			return "wall"
		if refusal.begins_with("Слишком далеко"):
			return "far"
		return ""   # «не понял» — не промах, а непонятые слова
	if outcome == "fail" or outcome == "fumble":
		return "fail"
	var wants_damage := false
	for e in card.get("effects", []):
		if str(e.get("type", "")) == "damage" and str(e.get("target", "")) not in ["self", board.player_id]:
			wants_damage = true
	if not wants_damage:
		return ""
	for ev in events:
		if str(ev.get("type", "")) == "damage" and int(ev.get("amount", 0)) > 0:
			var t := board.get_entity(str(ev.get("target", "")))
			if t != null and t.kind == "enemy":
				return ""
	return "weak"   # ударил, но урона нет: устойчивость, щит, связь


## Отметить заклинание. Вернёт вид подсказки, когда промахов подряд стало Balance.HINT_STREAK, иначе "".
func note(kind: String) -> String:
	if cooldown > 0:
		cooldown -= 1
	if kind == "":
		streak = 0
		return ""
	streak += 1
	last_kind = kind
	if streak >= Balance.HINT_STREAK and cooldown == 0:
		streak = 0
		cooldown = Balance.HINT_COOLDOWN
		return kind
	return ""

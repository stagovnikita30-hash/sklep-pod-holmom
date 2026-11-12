class_name SpellSchema
extends RefCounted
## Контракт «одно заклинание — один JSON». Проверка, обрезка чисел, схема для Gemini.
## ИИ предлагает, движок решает: всё, что не из списков, отбрасывается.

const DEFAULT_REFUSAL := "Слушающий молчит. Эти слова не имеют силы."
const EMPTY_REFUSAL := "Слушающий не нашёл, к чему приложить эти слова. Назови цель и действие."
const TARGETLESS := ["heal", "ward", "teleport"]


## Возвращает проверенное намерение или {} если разбирать нечего.
static func validate(raw, board: BoardState) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = raw
	var out := {}
	out["understood"] = RulesUtil.to_bool(d.get("understood", true), true)
	out["refusal"] = RulesUtil.clip(str(d.get("refusal", "")), 200)
	var school := str(d.get("school", "")).to_lower()
	if not Balance.SCHOOLS.has(school):
		school = _school_from_effects(d.get("effects", []))
	out["school"] = school
	var title := RulesUtil.clip(str(d.get("title", "")), 40)
	out["title"] = title if title != "" else "Безымянное плетение"
	out["keywords"] = _keywords(d.get("keywords", []), board)
	out["creativity"] = clampi(RulesUtil.to_int(d.get("creativity", 0), 0), 0, 3)
	out["effects"] = _effects(d.get("effects", []), board, school, false)
	out["fumble"] = _effects(d.get("fumble", []), board, school, true)
	out["narration"] = _narration(d.get("narration", {}))
	out["reaction"] = _reaction(d.get("reaction", {}), board)
	if out["understood"] and (out["effects"] as Array).is_empty():
		out["understood"] = false
		if out["refusal"] == "":
			out["refusal"] = EMPTY_REFUSAL
	if not out["understood"] and out["refusal"] == "":
		out["refusal"] = DEFAULT_REFUSAL
	return out


## Запасные модели иногда не пишут стихию на верхнем уровне — берём её из первого эффекта со стихией.
static func _school_from_effects(effects) -> String:
	if typeof(effects) == TYPE_ARRAY:
		for e in effects:
			if typeof(e) == TYPE_DICTIONARY:
				var es := str(e.get("school", "")).to_lower()
				if Balance.SCHOOLS.has(es) and es != "force":
					return es
	return "force"


## Ключевые слова — слова магии; имена существ и предметов не тлеют.
static func _keywords(v, board: BoardState) -> Array:
	var out: Array = []
	if typeof(v) != TYPE_ARRAY:
		return out
	var names := {}
	for e in board.entities.values():
		for t in RulesUtil.tokenize(e.name + " " + str(e.def_id).replace("_", " ")):
			names[RulesUtil.stem(t)] = true
	for k in v:
		var w := RulesUtil.norm_word(str(k))
		if w != "" and w.length() <= 24 and not out.has(w) and not names.has(RulesUtil.stem(w)):
			out.append(w)
		if out.size() >= 3:
			break
	return out


static func _narration(v) -> Dictionary:
	var out := {"crit": "", "success": "", "fail": "", "fumble": ""}
	if typeof(v) == TYPE_DICTIONARY:
		for k in out.keys():
			out[k] = RulesUtil.clip(str(v.get(k, "")), 300)
	return out


static func _reaction(v, board: BoardState) -> Dictionary:
	var out := {"speaker": "", "line": ""}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	var sp := board.resolve_target(v.get("speaker", ""))
	var e := board.get_entity(sp)
	if e != null and e.kind == "enemy":
		out["speaker"] = sp
		out["line"] = RulesUtil.clip(str(v.get("line", "")), 120)
	return out


static func _effects(v, board: BoardState, school: String, is_fumble: bool) -> Array:
	var out: Array = []
	if typeof(v) != TYPE_ARRAY:
		return out
	for item in v:
		if out.size() >= Balance.MAX_EFFECTS:
			break
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var e := _effect(item, board, school, is_fumble)
		if not e.is_empty():
			out.append(e)
	return out


static func _effect(item: Dictionary, board: BoardState, school: String, is_fumble: bool) -> Dictionary:
	var t := str(item.get("type", "")).to_lower()
	if not Balance.EFFECT_TYPES.has(t):
		return {}
	var raw_target := str(item.get("target", "")).strip_edges()
	var target := board.resolve_target(raw_target)
	if is_fumble:
		target = board.player_id
	elif raw_target != "" and target == "":
		return {}  # цель названа, но такой на доске нет
	if target == "":
		if t in TARGETLESS:
			target = board.player_id
		else:
			var near := board.nearest_enemy_to(board.player().cell)
			if near == null:
				return {}
			target = near.id
	var ent := board.get_entity(target)
	var e := {"type": t, "target": target}
	var radius := clampi(RulesUtil.to_int(item.get("radius", 0), 0), 0, Balance.RADIUS_MAX)
	match t:
		"damage":
			e["power"] = clampi(RulesUtil.to_int(item.get("power", 2), 2), Balance.POWER_MIN, Balance.POWER_MAX)
			e["radius"] = radius
			var es := str(item.get("school", school)).to_lower()
			e["school"] = es if Balance.SCHOOLS.has(es) else school
			if is_fumble:
				e["power"] = mini(int(e["power"]), Balance.FUMBLE_SELF_DAMAGE_MAX)
				e["radius"] = 0
		"status":
			var st := str(item.get("status", "")).to_lower()
			if not Balance.STATUSES.has(st):
				return {}
			e["status"] = st
			e["turns"] = clampi(RulesUtil.to_int(item.get("turns", 2), 2), 1, Balance.STATUS_MAX_TURNS)
			e["radius"] = 0 if is_fumble else radius
		"push":
			if ent == null or ent.kind != "enemy":
				return {}
			e["distance"] = clampi(RulesUtil.to_int(item.get("distance", 1), 1), 1, Balance.PUSH_MAX)
		"surface":
			var su := str(item.get("surface", "")).to_lower()
			if not Balance.SURFACES.has(su):
				return {}
			e["surface"] = su
			e["radius"] = 0 if is_fumble else radius
			e["turns"] = clampi(RulesUtil.to_int(item.get("turns", Balance.SURFACE_BASE_TURNS), Balance.SURFACE_BASE_TURNS), 1, Balance.SURFACE_MAX_TURNS)
		"heal", "ward":
			if ent == null or not ent.is_creature():
				return {}
			e["power"] = clampi(RulesUtil.to_int(item.get("power", 2), 2), Balance.POWER_MIN, Balance.POWER_MAX)
		"teleport":
			if ent == null or not ent.is_creature():
				return {}
			var c := RulesUtil.str_to_cell(str(item.get("cell", item.get("destination", ""))))
			if c == RulesUtil.INVALID:
				return {}
			e["cell"] = RulesUtil.cell_to_str(c)
		"use":
			if ent == null or ent.kind != "prop" or not ent.actions.has("use"):
				return {}
	return e


## Схема структурированного ответа для Gemini (generationConfig.responseSchema).
static func response_schema() -> Dictionary:
	var s := {"type": "STRING"}
	var i := {"type": "INTEGER"}
	var effect := {
		"type": "OBJECT",
		"properties": {
			"type": {"type": "STRING", "enum": Balance.EFFECT_TYPES},
			"target": s,
			"power": i,
			"radius": i,
			"turns": i,
			"distance": i,
			"status": {"type": "STRING", "enum": Balance.STATUSES},
			"surface": {"type": "STRING", "enum": Balance.SURFACES},
			"school": {"type": "STRING", "enum": Balance.SCHOOLS},
			"cell": s,
		},
		"required": ["type", "target"],
	}
	return {
		"type": "OBJECT",
		"properties": {
			"understood": {"type": "BOOLEAN"},
			"refusal": s,
			"title": s,
			"school": {"type": "STRING", "enum": Balance.SCHOOLS},
			"keywords": {"type": "ARRAY", "items": s},
			"creativity": i,
			"effects": {"type": "ARRAY", "items": effect},
			"fumble": {"type": "ARRAY", "items": effect},
			"narration": {
				"type": "OBJECT",
				"properties": {"crit": s, "success": s, "fail": s, "fumble": s},
				"required": ["crit", "success", "fail", "fumble"],
			},
			"reaction": {"type": "OBJECT", "properties": {"speaker": s, "line": s}},
		},
		"required": ["understood", "refusal", "title", "school", "keywords", "creativity", "effects", "fumble", "narration"],
		"propertyOrdering": ["understood", "refusal", "title", "school", "keywords", "creativity", "effects", "fumble", "narration", "reaction"],
	}

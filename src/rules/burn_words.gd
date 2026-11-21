class_name BurnWords
extends RefCounted
## Какие слова заклинания могут тлеть. Только смысловые: стихия, состояние, поверхность (корни из data/lexicon.json,
## кроме «силы» — она общая). Никогда не тлеют служебные слова, траектория, общие («магия», «сила»), имена целей,
## глаголы действия и слова, которым почти нечем найти замену (lexicon.json → burn.never).

## Школы, слова которых не тлеют: «сила», «удар», «волшебный» — общие слова, не стихия.
const SKIP_SCHOOLS := ["force"]

var _allow: Array = []   # корни, которые могут тлеть
var _never: Array = []   # корни, которые не тлеют никогда
## Общий экземпляр по data/lexicon.json (грузится при первом обращении).
static var _shared: BurnWords = null


static func shared() -> BurnWords:
	if _shared == null:
		var lex = JSON.parse_string(FileAccess.get_file_as_string("res://data/lexicon.json"))
		_shared = from_lexicon(lex if typeof(lex) == TYPE_DICTIONARY else {})
	return _shared


static func from_lexicon(lex: Dictionary) -> BurnWords:
	var bw := BurnWords.new()
	for sec in ["schools", "statuses", "surfaces"]:
		var d: Dictionary = lex.get(sec, {})
		for k in d.keys():
			if sec == "schools" and SKIP_SCHOOLS.has(k):
				continue
			var v = d[k]
			var roots: Array = v.get("roots", []) if typeof(v) == TYPE_DICTIONARY else (v if typeof(v) == TYPE_ARRAY else [])
			for r in roots:
				var s := RulesUtil.norm_word(str(r))
				if s != "" and not s.contains(" ") and not bw._allow.has(s):
					bw._allow.append(s)
	var burn: Dictionary = lex.get("burn", {})
	for r in burn.get("never", []) + burn.get("verbs", []):
		bw._never.append(RulesUtil.norm_word(str(r)))
	return bw


## Окончания, с которыми совпадает короткий корень из 1–2 букв («яд» → «яда», «ядом», но не «ядро»).
const SHORT_ENDINGS := ["", "а", "у", "е", "ы", "ом", "ов", "ами", "ах", "ам"]


## Корень подходит: слово начинается с него; короткий корень — только с обычным окончанием.
static func _match(word: String, root: String) -> bool:
	if not word.begins_with(root):
		return false
	return root.length() >= 3 or SHORT_ENDINGS.has(word.substr(root.length()))


func can_burn(word: String) -> bool:
	var w := RulesUtil.norm_word(word)
	if w.length() < 2:
		return false
	for end in ["ть", "ться", "чь", "чься"]:
		if w.length() > end.length() + 2 and w.ends_with(end):
			return false   # глагол действия в начальной форме («поджечь», «заморозить»)
	for r in _never:
		if _match(w, r):
			return false
	for r in _allow:
		if _match(w, r):
			return true
	return false


func filter(words: Array) -> Array:
	var out: Array = []
	for w in words:
		if can_burn(str(w)):
			out.append(w)
	return out

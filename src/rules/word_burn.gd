class_name WordBurn
extends RefCounted
## Тлеющие слова: ключевое слово заклинания тлеет три хода и делает повтор дороже.

var burning := {}  # основа -> {"word": как показать, "turns": int}
var seen := {}  # основа -> true: слова, уже звучавшие в забеге
## На сколько ходов быстрее остывают слова (улучшение «Холодная голова»).
var cut := 0


func _stems(keywords: Array) -> Array:
	var out: Array = []
	for k in keywords:
		var s := RulesUtil.stem(str(k))
		if s != "" and not out.has(s):
			out.append(s)
	return out


func penalty(keywords: Array) -> int:
	var p := 0
	for s in _stems(keywords):
		if burning.has(s):
			p += Balance.BURN_PENALTY
	return mini(p, Balance.BURN_PENALTY_MAX)


func burning_in(keywords: Array) -> Array:
	var out: Array = []
	for k in keywords:
		if burning.has(RulesUtil.stem(str(k))):
			out.append(str(k))
	return out


func has_fresh(keywords: Array) -> bool:
	for s in _stems(keywords):
		if not seen.has(s):
			return true
	return false


func is_burning(word: String) -> bool:
	return burning.has(RulesUtil.stem(word))


## Старые слова остывают на ход, новые загораются на BURN_TURNS ходов.
func commit(keywords: Array) -> void:
	tick()
	for k in keywords:
		var s := RulesUtil.stem(str(k))
		if s == "" or not BurnWords.shared().can_burn(str(k)):
			continue   # тлеют только смысловые слова — что бы ни пришло (старое сохранение, любой путь)
		burning[s] = {"word": RulesUtil.norm_word(str(k)), "turns": maxi(1, Balance.BURN_TURNS - cut)}
		seen[s] = true


func tick() -> void:
	for s in burning.keys():
		burning[s]["turns"] = int(burning[s]["turns"]) - 1
		if int(burning[s]["turns"]) <= 0:
			burning.erase(s)


## Убрать то, что тлеть не должно (сохранения до 22.11 могли принести «бросок», «призыв», «голем»).
func prune() -> void:
	for s in burning.keys():
		if not BurnWords.shared().can_burn(str(burning[s]["word"])):
			burning.erase(s)


func list() -> Array:
	var out: Array = []
	for s in burning.keys():
		out.append({"word": burning[s]["word"], "turns": burning[s]["turns"]})
	return out


func duplicate_state() -> WordBurn:
	var w := WordBurn.new()
	w.burning = burning.duplicate(true)
	w.seen = seen.duplicate()
	return w

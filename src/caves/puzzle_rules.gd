class_name PuzzleRules
extends RefCounted
## Головоломки подземелья — чистая логика и решатели (DUNGEONS_AND_PUZZLES.md §5; тесты — test_dungeon_puzzles).
## Узлы мира (жаровни, стена, табличка, кольца двери) только спрашивают эти правила.
##
## 1. «Порядок огней»: жаровни со знаками надо зажечь в порядке, который нарисован на фреске (видна, только если
##    зажечь свечи у ниши). Ошибка — все жаровни гаснут (механизм сбрасывается), застрять нельзя.
## 2. «Пустая стена»: из трёх похожих заделанных проёмов пустой звучит гулко, у него тянет сквозняк (пламя свечей
##    клонится к нему). Пустой рушится с hollow_hits ударов (или от взрыва); сплошной не поддаётся.
## 3. «Дешифровка»: три кольца на круглой двери; верные знаки — с трёх находок (фреска после огней, табличка в нише
##    за пустой стеной, оборотная сторона подвешенной таблички — её надо развернуть броском кинжала или ветром).
##    Кольцо отзывается, только если его знак прочитан; дверь открывается, когда верны все три и все прочитаны.


# ---------------------------------------------------------------- 1. порядок огней

## Зажгли жаровню со знаком glyph. state = {"n": сколько верных подряд}. Ответ: {"n", "result": progress|wrong|solved|ignored}.
static func fire_step(state: Dictionary, glyph: String, order: Array) -> Dictionary:
	var n := int(state.get("n", 0))
	if n >= order.size():
		return {"n": n, "result": "ignored"}
	if glyph == str(order[n]):
		n += 1
		return {"n": n, "result": "solved" if n >= order.size() else "progress"}
	return {"n": 0, "result": "wrong"}


## Решатель: порядок нажатий (знаки) от сброшенного состояния.
static func fire_solve(order: Array) -> Array:
	return order.duplicate()


## Проверка данных: все знаки порядка есть среди жаровен и не повторяются.
static func fire_valid(order: Array, braziers: Array) -> bool:
	var seen := {}
	for g in order:
		if not braziers.has(g) or seen.has(g):
			return false
		seen[g] = true
	return not order.is_empty()


# ---------------------------------------------------------------- 2. пустая стена

## Удар по стене: hits — сколько уже было. Ответ: {"hits", "sound": hollow|solid, "crumble": bool}.
static func wall_hit(hollow: bool, hits: int, cfg: Dictionary, blast: bool = false) -> Dictionary:
	if not hollow:
		return {"hits": hits, "sound": "solid", "crumble": false}
	var need := int(cfg.get("hollow_hits", 3))
	var h := hits + (need if blast else 1)
	return {"hits": h, "sound": "hollow", "crumble": h >= need}


## Сквозняк у свечи: насколько сильно клонится пламя к пустой стене (0..1) на расстоянии d.
static func draft(d: float, cfg: Dictionary) -> float:
	var r := float(cfg.get("draft_r", 6.0))
	return clampf(1.0 - d / maxf(0.1, r), 0.0, 1.0)


# ---------------------------------------------------------------- 3. дешифровка

## Следующий знак кольца (по кругу из glyph_count).
static func dial_next(i: int, count: int) -> int:
	return (i + 1) % maxi(1, count)


## Состояние двери. dials — номера знаков на кольцах; answer — нужные номера; read — прочитана ли находка кольца.
## Ответ: {"resonant": [bool] — кольцо верно и знак прочитан, "opens": bool, "reason": ""|unread|wrong}.
static func decode(dials: Array, answer: Array, read: Array) -> Dictionary:
	var res: Array = []
	var all_ok := true
	var all_read := true
	for k in answer.size():
		var ok := k < dials.size() and int(dials[k]) == int(answer[k])
		var rd := k < read.size() and bool(read[k])
		res.append(ok and rd)
		all_ok = all_ok and ok
		all_read = all_read and rd
	var reason := ""
	if not all_ok:
		reason = "wrong"
	elif not all_read:
		reason = "unread"
	return {"resonant": res, "opens": all_ok and all_read, "reason": reason}


## Решатель: сколько поворотов каждого кольца от текущего положения до ответа.
static func decode_solve(dials: Array, answer: Array, count: int) -> Array:
	var out: Array = []
	for k in answer.size():
		out.append(posmod(int(answer[k]) - int(dials[k]), maxi(1, count)))
	return out


## Номер знака по имени в общем круге (GlyphArt.ORDER).
static func glyph_index(g: String, order: Array) -> int:
	return order.find(g)

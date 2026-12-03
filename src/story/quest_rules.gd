class_name QuestRules
extends RefCounted
## Правила заданий поверх Game.quests (id → этап, 0 — не начато) и data/quests.json.
## Чистая логика: события «начато / обновлено / выполнено», правило «только вперёд», строки журнала.
##
## Запись задания в data/quests.json: {"title", "stages": {"1": текст, …}, "done": этап}
## и необязательно: "on_stage": {"2": [id реплик]} — что сказать при переходе на этап (играет StoryDirector),
## "act": номер акта, "giver": кто дал, "where": ориентир (для журнала и документации).


## Можно ли поставить этап: задания идут только вперёд (повтор триггера не откатывает этап).
static func can_set(current: int, to: int) -> bool:
	return to > current


## События по разнице двух снимков Game.quests: [{quest, from, to, kind}], kind = start | update | done.
static func events(old: Dictionary, now: Dictionary, data: Dictionary) -> Array:
	var out: Array = []
	var keys := now.keys()
	keys.sort()
	for id in keys:
		var a := int(old.get(id, 0))
		var b := int(now.get(id, 0))
		if a == b or b <= 0:
			continue
		var q: Dictionary = data.get(str(id), {})
		var kind := "update"
		if a <= 0:
			kind = "start"
		if q.has("done") and b >= int(q["done"]):
			kind = "done"
		out.append({"quest": str(id), "from": a, "to": b, "kind": kind})
	return out


## Короткая надпись о событии задания.
static func notice(ev: Dictionary, data: Dictionary) -> String:
	var title := str(data.get(str(ev.get("quest", "")), {}).get("title", ev.get("quest", "")))
	match str(ev.get("kind", "")):
		"start":
			return "Новое задание: " + title
		"done":
			return "Задание выполнено: " + title
	return "Задание обновлено: " + title


## Реплики, которые задание просит сказать на этом этапе (quests.json → on_stage).
static func stage_lines(data: Dictionary, quest: String, stage: int) -> Array:
	var v = data.get(quest, {}).get("on_stage", {}).get(str(stage), [])
	return v if v is Array else [v]


## Журнал: [{id, title, text, done}] для начатых заданий, сначала незавершённые.
static func journal(data: Dictionary, state: Dictionary) -> Array:
	var open: Array = []
	var closed: Array = []
	for id in data.keys():
		if str(id).begins_with("_"):
			continue
		var st := int(state.get(id, 0))
		if st <= 0:
			continue
		var q: Dictionary = data[id]
		var row := {"id": str(id), "title": str(q.get("title", id)), "text": str(q.get("stages", {}).get(str(st), "")),
			"done": st >= int(q.get("done", 999))}
		(closed if row["done"] else open).append(row)
	return open + closed

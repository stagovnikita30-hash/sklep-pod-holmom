class_name DialogueVars
extends RefCounted
## Переменные разговоров Dialogic → состояние игры (автозагрузка Game):
##   {quest.<id>} — этап задания (число), {flag.<id>} — флаг, {item.<id>} — сколько вещей, {spell.<id>} — знает ли заклинание.


static func get_var(nm: String) -> Variant:
	var kind := nm.get_slice(".", 0)
	var id := nm.substr(kind.length() + 1)
	match kind:
		"quest":
			return Game.quest(id)
		"flag":
			return Game.has_flag(id)
		"item":
			return Game.item_count(id)
		"spell":
			return Game.knows(id)
	push_warning("разговор: неизвестная переменная " + nm)
	return 0


static func set_var(nm: String, v) -> void:
	var kind := nm.get_slice(".", 0)
	var id := nm.substr(kind.length() + 1)
	match kind:
		"quest":
			Game.set_quest(id, int(v))
		"flag":
			Game.set_flag(id, bool(v))
		"item":
			Game.add_item(id, int(v) - Game.item_count(id))
		"spell":
			if bool(v):
				Game.learn(id)
		_:
			push_warning("разговор: неизвестная переменная " + nm)

extends Node
## Состояние мира: флаги (сундуки открыты, двери отперты, задания), ключи и прочие предметы.
## Этап 3: минимум; сохранение на диск — этап 5.

signal changed
signal toast(text: String)      # короткая надпись «Ключ!», «Нужен ключ»
signal say(text: String)        # текст таблички (окно внизу)

var flags := {}
var items := {"key": 0}


func reset() -> void:
	flags = {}
	items = {"key": 0}
	changed.emit()


func set_flag(id: String, value: bool = true) -> void:
	flags[id] = value
	changed.emit()


func has_flag(id: String) -> bool:
	return bool(flags.get(id, false))


func add_item(id: String, n: int = 1) -> void:
	items[id] = int(items.get(id, 0)) + n
	changed.emit()


func item_count(id: String) -> int:
	return int(items.get(id, 0))


## Потратить предмет (ключ). true — был и потрачен.
func use_item(id: String, n: int = 1) -> bool:
	if item_count(id) < n:
		return false
	items[id] = item_count(id) - n
	changed.emit()
	return true

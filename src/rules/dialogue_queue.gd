class_name DialogueQueue
extends RefCounted
## Очередь реплик окна говорящего. Чистая логика: tick(dt) возвращает события, окно их рисует.
##  - сюжетная (story) реплика прерывает более слабую; фоновая (ambient) в очередь не встаёт вообще;
##  - реплики одной важности идут по очереди, окно не мигает: между репликами нет события «idle»;
##  - «idle» приходит, когда очередь опустела (окно плавно гаснет).
## События: {"type": "start", "line"}, {"type": "emotion", "emotion"}, {"type": "idle"}.

const MAX_PENDING := 6

var lang := "ru"
var allowed: Array = Dialogue.DEFAULT_EMOTIONS
var current: Dictionary = {}
var pending: Array = []
var _t := 0.0
var _dur := 0.0
var _emotion := ""
var _events: Array = []


func is_idle() -> bool:
	return current.is_empty()


func time() -> float:
	return _t


## Поставить реплику. true — принята (играет или ждёт), false — отброшена.
func push(line: Dictionary) -> bool:
	var r := Dialogue.rank(str(line.get("priority", "normal")))
	if current.is_empty():
		_start(line)
		return true
	var cur_r := Dialogue.rank(str(current.get("priority", "normal")))
	if r > cur_r:
		_start(line)   # сюжетная прерывает; прерванная пропадает, ждущие слабее неё остаются
		return true
	if r == 0:
		return false   # фон не копится
	if pending.size() >= MAX_PENDING:
		return false
	pending.append(line)
	pending.sort_custom(func(a: Dictionary, b: Dictionary): return Dialogue.rank(str(a.get("priority", "normal"))) > Dialogue.rank(str(b.get("priority", "normal"))))
	return true


## Пропустить текущую реплику; следующая из очереди начинается сразу.
func skip() -> void:
	if current.is_empty():
		return
	_next()


## Сбросить всё (смена комнаты, выход в меню).
func clear() -> void:
	pending.clear()
	if not current.is_empty():
		current = {}
		_events.append({"type": "idle"})


func tick(dt: float) -> Array:
	if not current.is_empty():
		_t += dt
		if _t >= _dur:
			_next()
		else:
			var e := Dialogue.emotion_at(current, _t, allowed)
			if e != _emotion:
				_emotion = e
				_events.append({"type": "emotion", "emotion": e})
	var out := _events
	_events = []
	return out


func _next() -> void:
	if pending.is_empty():
		current = {}
		_events.append({"type": "idle"})
	else:
		_start(pending.pop_front())


func _start(line: Dictionary) -> void:
	current = line
	_t = 0.0
	_dur = Dialogue.duration(line, lang)
	_emotion = Dialogue.emotion_at(line, 0.0, allowed)
	_events.append({"type": "start", "line": line})

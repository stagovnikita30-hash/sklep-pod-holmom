class_name DtlRunner
extends RefCounted
## Проигрывание разобранного разговора (Dtl.parse) шаг за шагом. Чистая логика: переменные и сигналы — через Callable,
## поэтому правила проверяются тестом без игры. next() отдаёт то, что надо показать: реплику, выбор или конец;
## set, if, signal, jump выполняются по дороге сами.

var get_var: Callable        # (имя) → значение
var set_var: Callable        # (имя, значение)
var on_signal: Callable      # (arg)
var _nodes: Array = []
var _stack: Array = []       # [{body, i}]
var _labels := {}
var _options: Array = []     # видимые варианты текущего выбора


func start(nodes: Array) -> void:
	_nodes = nodes
	_labels.clear()
	for i in nodes.size():
		if str(nodes[i]["t"]) == "label":
			_labels[str(nodes[i]["name"])] = i
	_stack = [{"body": nodes, "i": 0}]
	_options = []


## Следующее для показа: {"t": "say", who, emotion, text} | {"t": "choice", "options": [текст…]} | {"t": "end"}.
func next() -> Dictionary:
	for _guard in 5000:
		if _stack.is_empty():
			return {"t": "end"}
		var f: Dictionary = _stack.back()
		var body: Array = f["body"]
		if int(f["i"]) >= body.size():
			_stack.pop_back()
			continue
		var n: Dictionary = body[int(f["i"])]
		f["i"] = int(f["i"]) + 1
		match str(n["t"]):
			"say":
				return {"t": "say", "who": str(n["who"]), "emotion": str(n["emotion"]), "text": Dtl.fill(str(n["text"]), get_var, false)}
			"choice":
				_options = []
				for o in n["options"]:
					if Dtl.check(str(o["cond"]), get_var):
						_options.append(o)
				if _options.is_empty():
					continue
				var texts: Array = []
				for o in _options:
					texts.append(Dtl.fill(str(o["text"]), get_var, false))
				return {"t": "choice", "options": texts}
			"if":
				for br in n["branches"]:
					if Dtl.check(str(br["cond"]), get_var):
						_stack.append({"body": br["body"], "i": 0})
						break
			"set":
				_apply_set(str(n["var"]), str(n["op"]), n["value"])
			"signal":
				if on_signal.is_valid():
					on_signal.call(str(n["arg"]))
			"jump":
				var lb := str(n["label"])
				if not _labels.has(lb):
					push_warning("разговор: нет метки " + lb)
					_stack.clear()
				else:
					_stack = [{"body": _nodes, "i": int(_labels[lb]) + 1}]
			"end":
				_stack.clear()
	push_warning("разговор: зациклился")
	return {"t": "end"}


## Выбрать вариант (с нуля) после next() → choice.
func choose(i: int) -> void:
	if i < 0 or i >= _options.size():
		return
	var o: Dictionary = _options[i]
	_options = []
	_stack.append({"body": o["body"], "i": 0})


func _apply_set(nm: String, op: String, value) -> void:
	var v = value
	if op != "=":
		var cur = get_var.call(nm)
		var a := float(cur) if (cur is int or cur is float or cur is bool) else 0.0
		var b := float(value) if (value is int or value is float) else 0.0
		var r := a + b if op == "+=" else a - b
		v = int(r) if is_equal_approx(r, roundf(r)) else r
	set_var.call(nm, v)

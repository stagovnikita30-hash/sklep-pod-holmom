class_name Dtl
extends RefCounted
## Разбор разговоров в текстовом формате Dialogic (.dtl) — подмножество, которое нужно игре. Чистая логика, без сцены.
## Файлы правятся в редакторе Dialogic или руками; показывает их своё окно (DialogueBox), код Dialogic в игре не нужен.
##
## Поддерживается (отступ — табуляция или 4 пробела):
##   Имя: текст              — реплика; "Имя с пробелом" (эмоция): текст; строка без «Имя:» — слова рассказчика
##   - Вариант               — выбор; вложенные строки — что будет; «- Вариант | [if {quest.bell} == 1]» — вариант по условию
##   if {item.moon_herb} >= 3:   elif …:   else:   — ветки
##   set {quest.bell} = 1    (=, +=, -=; значение — число, true/false, "строка")
##   [signal arg="ring_bell"]   [end_timeline]   label имя   jump имя
##   join/leave/update и прочие команды Dialogic пропускаются.

const _TEXT_RE := "^(?:\"(?<qn>[^\"]+)\"|(?<n>[^(:\\s\"]+))\\s*(?:\\((?<p>[^)]*)\\))?\\s*:\\s*(?<text>.*)$"
const _ARG_RE := "(?<k>\\w+)\\s*=\\s*\"(?<v>[^\"]*)\""
const _SET_RE := "^set\\s*\\{(?<name>[^}]+)\\}\\s*(?<op>\\+=|-=|=)\\s*(?<value>.*)$"


static func load_file(path: String) -> Array:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Нет разговора: " + path)
		return []
	return parse(f.get_as_text())


static func parse(text: String) -> Array:
	var lines: Array = []
	for raw in text.replace("\r", "").split("\n"):
		var s := str(raw)
		var ind := 0
		while true:
			if s.begins_with("\t"):
				s = s.substr(1)
				ind += 1
			elif s.begins_with("    "):
				s = s.substr(4)
				ind += 1
			else:
				break
		s = s.strip_edges()
		if s == "" or s.begins_with("#"):
			continue
		lines.append({"ind": ind, "s": s})
	var pos := [0]
	return _block(lines, pos, 0)


static func _block(lines: Array, pos: Array, ind: int) -> Array:
	var out: Array = []
	while pos[0] < lines.size():
		var ln: Dictionary = lines[pos[0]]
		if int(ln["ind"]) < ind:
			break
		var s := str(ln["s"])
		pos[0] += 1
		if int(ln["ind"]) > ind:
			continue                                  # лишний отступ без хозяина — пропускаем
		if s.begins_with("- "):
			var opt := _option(s.substr(2))
			opt["body"] = _block(lines, pos, ind + 1)
			if not out.is_empty() and str(out.back()["t"]) == "choice" and not bool(out.back().get("closed", false)):
				(out.back()["options"] as Array).append(opt)
			else:
				out.append({"t": "choice", "options": [opt]})
			continue
		if not out.is_empty() and str(out.back()["t"]) == "choice":
			out.back()["closed"] = true
		if s.begins_with("if ") and s.ends_with(":"):
			out.append({"t": "if", "branches": [{"cond": s.substr(3, s.length() - 4).strip_edges(), "body": _block(lines, pos, ind + 1)}]})
		elif (s.begins_with("elif ") and s.ends_with(":")) or s == "else:":
			var cond := "" if s == "else:" else s.substr(5, s.length() - 6).strip_edges()
			var body := _block(lines, pos, ind + 1)
			if not out.is_empty() and str(out.back()["t"]) == "if":
				(out.back()["branches"] as Array).append({"cond": cond, "body": body})
		elif s.begins_with("set "):
			var r := RegEx.create_from_string(_SET_RE).search(s)
			if r != null:
				out.append({"t": "set", "var": r.get_string("name").strip_edges(), "op": r.get_string("op"), "value": _value(r.get_string("value"))})
		elif s.begins_with("label "):
			out.append({"t": "label", "name": s.substr(6).split("(")[0].strip_edges()})
		elif s.begins_with("jump "):
			var target := s.substr(5).strip_edges()
			out.append({"t": "jump", "label": target.get_slice("/", target.get_slice_count("/") - 1)})
		elif s.begins_with("["):
			var sc := _shortcode(s)
			match str(sc["name"]):
				"signal":
					out.append({"t": "signal", "arg": str(sc["args"].get("arg", ""))})
				"end_timeline":
					out.append({"t": "end"})
		elif s.begins_with("join ") or s.begins_with("leave ") or s.begins_with("update "):
			continue
		else:
			out.append(_say(s))
	return out


static func _say(s: String) -> Dictionary:
	var r := RegEx.create_from_string(_TEXT_RE).search(s)
	if r == null:
		return {"t": "say", "who": "", "emotion": "", "text": s.replace("\\:", ":")}
	var who := r.get_string("qn") if r.get_string("qn") != "" else r.get_string("n")
	return {"t": "say", "who": who, "emotion": r.get_string("p").strip_edges(), "text": r.get_string("text").strip_edges().replace("\\:", ":")}


static func _option(s: String) -> Dictionary:
	var text := s
	var cond := ""
	var at := s.find("[if ")
	if at >= 0:
		text = s.substr(0, at)
		var close := s.rfind("]")
		cond = s.substr(at + 4, close - at - 4).strip_edges()
	return {"text": text.strip_edges().trim_suffix("|").strip_edges(), "cond": cond}


static func _shortcode(s: String) -> Dictionary:
	var inner := s.trim_prefix("[").trim_suffix("]").strip_edges()
	var nm := inner.get_slice(" ", 0)
	var args := {}
	for m in RegEx.create_from_string(_ARG_RE).search_all(inner):
		args[m.get_string("k")] = m.get_string("v")
	return {"name": nm, "args": args}


static func _value(v: String) -> Variant:
	var s := v.strip_edges()
	if s == "true" or s == "false":
		return s == "true"
	if s.begins_with("\"") and s.ends_with("\"") and s.length() >= 2:
		return s.substr(1, s.length() - 2)
	if s.is_valid_int():
		return int(s)
	if s.is_valid_float():
		return float(s)
	return s


## Подставить значения {переменных} в строку условия или текста. get_var(имя) → значение.
static func fill(s: String, get_var: Callable, quote_strings: bool) -> String:
	var out := s
	for m in RegEx.create_from_string("\\{(?<v>[^}]+)\\}").search_all(s):
		var v = get_var.call(m.get_string("v").strip_edges())
		var lit := str(v)
		if v is bool:
			lit = "true" if v else "false"
		elif v is String and quote_strings:
			lit = "\"" + str(v).replace("\"", "'") + "\""
		out = out.replace(m.get_string(), lit)
	return out


## Условие Dialogic: «{quest.bell} == 1 and {flag.shard}». Ошибка в условии — ложь.
static func check(cond: String, get_var: Callable) -> bool:
	if cond.strip_edges() == "":
		return true
	var e := Expression.new()
	if e.parse(fill(cond, get_var, true)) != OK:
		return false
	var r = e.execute()
	if e.has_execute_failed():
		return false
	return bool(r)

class_name JsonExtract
extends RefCounted
## Достаёт первый JSON-объект из ответа модели: снимает ```json-ограду и мусор вокруг.


static func parse(text: String) -> Variant:
	var t := text.strip_edges()
	if t == "":
		return null
	var start := t.find("{")
	var end := t.rfind("}")
	if start < 0 or end <= start:
		return null
	var json := JSON.new()
	if json.parse(t.substr(start, end - start + 1)) != OK:
		return null
	return json.data

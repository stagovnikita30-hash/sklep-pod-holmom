extends Node
## Этап M1: прогон пробных заклинаний через настоящую цепочку ИИ на песочнице.
## Запуск: Godot..._console.exe --headless --path . res://tests/ai_eval.tscn -- [--file=tests/ai_spells.txt] [--out=build/ai_eval.md] [--delay=4.5] [--offline]
## Каждое заклинание разбирается на свежей доске. Отчёт — Markdown-таблица.

var file := "res://tests/ai_spells.txt"
var out := "res://build/ai_eval.md"
var delay := 4.5
var force_offline := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--file="):
			file = a.trim_prefix("--file=")
		elif a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--delay="):
			delay = a.trim_prefix("--delay=").to_float()
		elif a == "--offline":
			force_offline = true
		elif a.begins_with("--endpoint="):
			# имитация пропавшей сети: недоступный адрес облака
			AiService._gemini.endpoint = a.trim_prefix("--endpoint=")
		elif a.begins_with("--model="):
			AiService._gemini.models = [a.trim_prefix("--model=")]
	var spells: Array = []
	for line in Content.read_text(file).split("\n"):
		var t := line.strip_edges()
		if t != "" and not t.begins_with("#"):
			spells.append(t)
	print("Заклинаний: %d, облако: %s" % [spells.size(), AiService.cloud_state()])
	var rows := PackedStringArray()
	var stats := {"cloud": 0, "server": 0, "offline": 0, "understood": 0, "fast": 0}
	var times: Array = []
	for i in spells.size():
		var spell: String = spells[i]
		var enc := Encounter.new()
		enc.setup(Content.room("sandbox"), Content.enemies, Content.props, 7, {}, Content.summons)
		var res: Dictionary
		AiService._cloud_off_until = 0  # мерим облако, а не паузу после сбоев
		if force_offline:
			res = {"intent": AiService.offline(spell, enc.board), "source": "offline", "ms": 0, "error": ""}
		else:
			res = await AiService.interpret(spell, enc.board, enc.burn)
		var intent: Dictionary = res["intent"]
		stats[res["source"]] = int(stats[res["source"]]) + 1
		times.append(int(res["ms"]))
		if int(res["ms"]) < 3000:
			stats["fast"] = int(stats["fast"]) + 1
		var what := ""
		var nums := ""
		if intent.get("understood", false):
			stats["understood"] = int(stats["understood"]) + 1
			var card := enc.prepare(intent)
			var eff := PackedStringArray()
			for e in intent["effects"]:
				eff.append(_plain(SpellCard.describe_effect(e, enc.board)))
			what = "**%s** (%s, выдумка %d, образность %d, полёт %s, форма %s): %s" % [intent["title"], Balance.school_name(intent["school"]), int(intent["creativity"]), int(intent.get("detail", 0)), str(intent.get("path", "")), str(intent.get("form", "")), "; ".join(eff)]
			nums = "%d / %d" % [int(card["cost"]), int(card["dc"])]
			var kw := ", ".join(PackedStringArray(intent.get("keywords", [])))
			what += "<br>слова: " + kw + "<br>успех: " + _cell(str(intent["narration"].get("success", "")))
			var r: Dictionary = intent.get("reaction", {})
			if str(r.get("line", "")) != "":
				what += "<br>реплика %s: %s" % [r["speaker"], _cell(str(r["line"]))]
		else:
			what = "отказ: " + _cell(str(intent.get("refusal", "")))
		var err := str(res.get("error", ""))
		rows.append("| %d | %s | %s %d мс%s | %s | %s |" % [i + 1, _cell(spell), res["source"], int(res["ms"]),
			(" ⚠ " + _cell(RulesUtil.clip(err, 80))) if err != "" else "", nums, what])
		var u: Dictionary = AiService._gemini.last_usage
		print("%2d. [%s %4d мс | вход %d, выход %d, мысли %d] %s → %s" % [i + 1, res["source"], int(res["ms"]), int(u.get("in", 0)), int(u.get("out", 0)), int(u.get("think", 0)), spell, _plain(what).substr(0, 100)])
		if not force_offline and i < spells.size() - 1 and res["source"] == "cloud":
			await get_tree().create_timer(delay).timeout
	times.sort()
	var median: int = times[times.size() / 2] if not times.is_empty() else 0
	var summary := "Облако %d · сервер %d · офлайн %d · понято %d из %d · быстрее 3 с: %d · медиана %d мс" % [
		stats["cloud"], stats["server"], stats["offline"], stats["understood"], spells.size(), stats["fast"], median]
	print(summary)
	print("Модели: %s, упрощение формата: %s" % [str(AiService._gemini.models), str(AiService._gemini._format_level)])
	var md := "# Прогон пробных заклинаний\n\n%s\n\nМодель: %s\n\n| # | Заклинание | Источник | Цена / DC | Что вышло |\n|---|---|---|---|---|\n%s\n" % [
		summary, str(AiService._gemini.last_model), "\n".join(rows)]
	var f := FileAccess.open(out, FileAccess.WRITE)
	if f != null:
		f.store_string(md)
		f.close()
		print("Отчёт: ", ProjectSettings.globalize_path(out))
	get_tree().quit()


static func _plain(bb: String) -> String:
	var re := RegEx.new()
	re.compile("\\[[^\\]]*\\]")
	return re.sub(bb, "", true)


static func _cell(s: String) -> String:
	return s.replace("|", "/").replace("\n", " ")

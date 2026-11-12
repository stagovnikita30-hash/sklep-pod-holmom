extends Node
## Пробник офлайн-разбора: читает фразы из tests/probe_phrases.txt (по одной на строку),
## печатает, какие эффекты получились. Запуск: Godot --headless --path . res://tests/probe.tscn
## Комната: -- --room=sandbox (по умолчанию probe_room — стол со шкафом и тремя врагами).


func _ready() -> void:
	var room_id := "probe_room"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--room="):
			room_id = a.trim_prefix("--room=")
	for line in Content.read_text("res://tests/probe_phrases.txt").split("\n"):
		var phrase := line.strip_edges()
		if phrase == "" or phrase.begins_with("#"):
			continue
		var enc := Encounter.new()
		enc.setup(Content.room(room_id), Content.enemies, Content.props, 5, {}, Content.summons)
		if phrase.begins_with("!"):
			# «!убитый» — перед фразой гоблин из комнаты уже пал
			phrase = phrase.substr(1)
			for e in enc.board.active_enemies():
				if e.def_id == "goblin":
					Effects.deal_damage(enc.board, e, 99, "force", [])
					break
		var raw := OfflineInterpreter.interpret(phrase, enc.board, Content.offline_pack())
		var v := SpellSchema.validate(raw, enc.board)
		if not v.get("understood", false):
			print("%-58s → ОТКАЗ" % phrase)
			continue
		var parts := PackedStringArray()
		for e in v["effects"]:
			var d: Dictionary = e.duplicate()
			d.erase("pts")
			var bits := PackedStringArray()
			for k in d.keys():
				if k == "type":
					continue
				bits.append("%s=%s" % [k, str(d[k])])
			parts.append("%s(%s)" % [d["type"], ",".join(bits)])
		print("%-58s → «%s» [%s%s] %s" % [phrase, v["title"], v["school"], " ЛЕГЕНДА" if v.get("epic_requested", false) else "", " + ".join(parts)])
	get_tree().quit()

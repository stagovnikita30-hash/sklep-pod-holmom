extends SceneTree
## Проверка этапа 9: у каждого врага, жителя, спутника и героя тело ставится (char:c_*), и все клипы, названные в данных
## (ключи *clip*, anim, work, attack), есть у тела. Без окна:
##   godot --headless --path . --script res://tools/check_custom_clips.gd
## Печатает «CLIPS OK» или список нехваток; код выхода 1 при нехватке.

var _bad := 0


func _initialize() -> void:
	var combat: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/combat.json"))
	for id in combat.get("enemies", {}).keys():
		var d: Dictionary = combat["enemies"][id]
		var look := _look(d)
		_check("враг " + str(id), str(look.get("base", d.get("model", ""))), d)
	var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	for n in world.get("npcs", []):
		_check("житель " + str(n.get("name", "")), str(n.get("model", "")), n)
	var comp: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/companions.json"))
	for k in comp.keys():
		if str(k).begins_with("_"):
			continue
		_check("спутник " + str(k), str(comp[k].get("model", "")), comp[k])
	var pl: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/player.json"))
	var pc: Dictionary = combat.get("player", {})
	_check("герой", str(pl.get("model", "")), pc)
	_check("голем", str(_look({"look": "golem"}).get("base", "")), {})
	print("CLIPS OK" if _bad == 0 else "CLIPS BAD %d" % _bad)
	quit(0 if _bad == 0 else 1)


## Как Enemy.look_of (сам Enemy под --script не собирается: нет автозагрузок).
func _look(d: Dictionary) -> Dictionary:
	if str(d.get("look", "")) == "":
		return {}
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/looks.json"))
	return all.get(str(d["look"]), {})


func _check(who: String, model: String, d: Dictionary) -> void:
	if not model.begins_with("char:"):
		print("НЕ ТЕЛО КАПИТАНА: ", who, " → ", model)
		_bad += 1
		return
	var v := ActorView.new()
	root.add_child(v)
	if not v.setup(model, 1.75, 180.0):
		print("НЕТ ТЕЛА: ", who, " → ", model)
		_bad += 1
		v.free()
		return
	var names := {}
	_collect(d, names)
	for c in names.keys():
		if not v.has_clip(str(c)):
			print("нет клипа «%s»: %s (%s)" % [c, who, model])
			_bad += 1
	for c in ["Idle", "Walk", "Death_A", "Hit_A"]:
		if not v.has_clip(c):
			print("нет базового клипа «%s»: %s (%s)" % [c, who, model])
			_bad += 1
	v.free()


func _collect(o: Variant, out: Dictionary, key: String = "") -> void:
	if o is Dictionary:
		for k in o.keys():
			_collect(o[k], out, str(k))
	elif o is Array:
		for x in o:
			_collect(x, out, key)
	elif o is String:
		var k := key.to_lower()
		if (k.contains("clip") or k == "anim" or k == "work") and not k.contains("speed") and not k.contains("from") and str(o) != "":
			out[str(o)] = true

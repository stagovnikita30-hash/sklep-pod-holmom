class_name EntityState
extends RefCounted
## Состояние одной фишки на столе: ученик, враг или предмет.

var id := ""
var kind := "enemy"  # player / enemy / prop
var def_id := ""
var name := ""
var cell := Vector2i.ZERO
var hp := 1
var max_hp := 1
var ward := 0
var damage := 0
var behavior := "melee"  # melee / ranged
var speed := 1
var attack_range := 1
var weak: Array = []
var resist: Array = []
var tags: Array = []
var coward := false
var heavy := false
var blocks := true
var hanging := false
## Предмет: {"use": {"text": "...", "effects": [...], "consume": true}}
var actions := {}
## Предмет: стихии, удар которых запускает действие use (например, огонь по бочке).
var on_hit: Array = []
## Статусы, которые на существо не действуют.
var immune: Array = []
## Эффект, который срабатывает на клетке при гибели: {"type": "surface", "surface": "oil", ...}
var on_death := {}
## Особые свойства: "word_eater" — лечится от тлеющих слов в заклинании ученика.
var traits: Array = []
## Имя объёмной модели (src/view/mini_view.gd): goblin, ogre, skeleton, cultist, blot, echo, wizard.
var model := ""
var statuses := {}  # имя статуса -> оставшиеся ходы
var alive := true
var fled := false
var color := "#888888"
var art := ""


func is_active() -> bool:
	return alive and not fled


func is_creature() -> bool:
	return kind == "player" or kind == "enemy"


func has_status(s: String) -> bool:
	return int(statuses.get(s, 0)) > 0


func is_controlled() -> bool:
	for s in Balance.CONTROL_STATUSES:
		if has_status(s):
			return true
	return false


func status_list() -> Array:
	var out: Array = []
	for s in statuses.keys():
		if int(statuses[s]) > 0:
			out.append(s)
	return out


func duplicate_state() -> EntityState:
	var e := EntityState.new()
	for p in ["id", "kind", "def_id", "name", "cell", "hp", "max_hp", "ward", "damage", "behavior", "speed",
			"attack_range", "coward", "heavy", "blocks", "hanging", "alive", "fled", "color", "art", "model"]:
		e.set(p, get(p))
	e.weak = weak.duplicate()
	e.resist = resist.duplicate()
	e.tags = tags.duplicate()
	e.actions = actions.duplicate(true)
	e.on_hit = on_hit.duplicate()
	e.immune = immune.duplicate()
	e.on_death = on_death.duplicate(true)
	e.traits = traits.duplicate()
	e.statuses = statuses.duplicate()
	return e


## Собирает существо или предмет из записи data/enemies.json или data/props.json.
static func from_def(new_id: String, def_id_: String, def: Dictionary, kind_: String, c: Vector2i) -> EntityState:
	var e := EntityState.new()
	e.id = new_id
	e.kind = kind_
	e.def_id = def_id_
	e.name = str(def.get("name", def_id_))
	e.cell = c
	e.max_hp = RulesUtil.to_int(def.get("hp", 3), 3)
	e.hp = e.max_hp
	e.damage = RulesUtil.to_int(def.get("damage", 0), 0)
	e.behavior = str(def.get("behavior", "melee"))
	e.speed = RulesUtil.to_int(def.get("speed", 1), 1)
	e.attack_range = RulesUtil.to_int(def.get("range", 1), 1)
	e.weak = Array(def.get("weak", [])).duplicate()
	e.resist = Array(def.get("resist", [])).duplicate()
	e.tags = Array(def.get("tags", [])).duplicate()
	e.coward = RulesUtil.to_bool(def.get("coward", false), false)
	e.heavy = RulesUtil.to_bool(def.get("heavy", false), false)
	e.blocks = RulesUtil.to_bool(def.get("blocks", true), true)
	e.hanging = RulesUtil.to_bool(def.get("hanging", false), false)
	e.actions = Dictionary(def.get("actions", {})).duplicate(true)
	e.on_hit = Array(def.get("on_hit", [])).duplicate()
	e.color = str(def.get("color", "#888888"))
	e.art = str(def.get("art", ""))
	e.model = str(def.get("model", ""))
	e.immune = Array(def.get("immune", [])).duplicate()
	e.on_death = Dictionary(def.get("on_death", {})).duplicate(true)
	e.traits = Array(def.get("traits", [])).duplicate()
	if e.hanging:
		e.blocks = false
	return e

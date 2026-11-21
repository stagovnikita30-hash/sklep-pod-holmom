class_name EntityState
extends RefCounted
## Состояние одной фишки на столе: ученик, враг или предмет.

var id := ""
var kind := "enemy"  # player / ally (помощник ученика) / enemy / prop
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
## Стихия ударов существа (оружие врагов — physical, дух огня — fire).
var school := ""
## Помощник или стена исчезают сами через столько ходов (0 — не исчезают).
var lifetime := 0
## Стена: предмет с запасом прочности, который можно разбить.
var wall := false
## Высокий предмет (статуя, шкаф): закрывает выстрел, как стена.
var tall := false
## Вес предмета: чем тяжелее, тем сильнее удар, если его швырнуть.
var mass := 0
## Зона: каждый ход действует на цель {"effects": [...], "who": "nearest_enemy|player|all_enemies"}.
var zone := {}
## Реплики для озвучки: {"death": [...], "hurt": [...], "taunt": [...], "spawn": [...]}.
var lines := {}
var voice := {}
## Умения босса: link (связать с другими), rocks (град камней), telekinesis (швырнуть предмет), hand (невидимая рука).
var abilities: Array = []
var cooldowns := {}
## Босс «связан» с этими существами: пока кто-то из них жив, весь урон по боссу делится между ними.
var link_ids: Array = []
var link_done := false
var linked_by := ""
## Враг заметил ученика (увидел, услышал заклинание, получил удар). Пока нет — стоит и не смотрит на него.
var alerted := false
## Приказ ученика помощнику: {"mode": attack|guard|move, "at": id или клетка, "turns": сколько ходов ещё}.
var order := {}
## Материал предмета (Balance.MATERIALS): как он разваливается и звучит.
var material := ""
## Чем бьёт существо: sword, axe, club, fists, claws, bow, staff, magic — для анимации удара.
var weapon := ""
## Статус, который удар существа накладывает на цель: {"status": "slowed", "turns": 1, "chance": 0.5}.
var hit_status := {}
## Объёмная модель из картинки: res://art/models/<имя>.glb, высота в метрах (до масштаба стола), поворот и «пружинка» шара.
var mesh := ""
var mesh_h := 1.0
var mesh_yaw := 0.0
var mesh_pose := ""   # "drawn" — руки и оружие в покое ровно как на листе (широкий раскрытый плащ рвётся от любого поворота рук)
var squash := false
## Размах ног при ходьбе: у длиннополых мантий мал, у гоблинов велик.
var walk_amp := 0.55


func is_active() -> bool:
	return alive and not fled


func is_creature() -> bool:
	return kind == "player" or kind == "enemy" or kind == "ally"


## Сторона ученика: он сам и его помощники.
func is_friend() -> bool:
	return kind == "player" or kind == "ally"


func attack_school() -> String:
	return school if school != "" else "physical"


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
			"attack_range", "coward", "heavy", "blocks", "hanging", "alive", "fled", "color", "art", "model", "school", "lifetime", "wall", "tall", "mass", "link_done", "linked_by", "alerted", "material", "weapon", "mesh", "mesh_h", "mesh_yaw", "mesh_pose", "squash", "walk_amp"]:
		e.set(p, get(p))
	e.order = order.duplicate()
	e.weak = weak.duplicate()
	e.resist = resist.duplicate()
	e.tags = tags.duplicate()
	e.actions = actions.duplicate(true)
	e.on_hit = on_hit.duplicate()
	e.immune = immune.duplicate()
	e.on_death = on_death.duplicate(true)
	e.traits = traits.duplicate()
	e.zone = zone.duplicate(true)
	e.lines = lines.duplicate(true)
	e.voice = voice.duplicate(true)
	e.abilities = abilities.duplicate()
	e.cooldowns = cooldowns.duplicate()
	e.link_ids = link_ids.duplicate()
	e.hit_status = hit_status.duplicate()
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
	e.school = str(def.get("school", ""))
	e.lifetime = RulesUtil.to_int(def.get("lifetime", 0), 0)
	e.wall = RulesUtil.to_bool(def.get("wall", false), false)
	e.tall = RulesUtil.to_bool(def.get("tall", false), false)
	e.mass = RulesUtil.to_int(def.get("mass", 0), 0)
	e.zone = Dictionary(def.get("zone", {})).duplicate(true)
	e.lines = Dictionary(def.get("lines", {})).duplicate(true)
	e.voice = Dictionary(def.get("voice", {})).duplicate(true)
	e.abilities = Array(def.get("abilities", [])).duplicate()
	e.hit_status = Dictionary(def.get("hit_status", {})).duplicate(true)
	e.mesh = str(def.get("mesh", ""))
	e.mesh_h = float(def.get("mesh_h", 1.0))
	e.mesh_yaw = float(def.get("mesh_yaw", 0.0))
	e.mesh_pose = str(def.get("mesh_pose", ""))
	e.squash = RulesUtil.to_bool(def.get("squash", false), false)
	e.walk_amp = float(def.get("walk_amp", 0.55))
	e.material = str(def.get("material", ""))
	e.weapon = str(def.get("weapon", ""))
	if e.hanging:
		e.blocks = false
	return e


## Часть карты: скала (terrain_wall) или низкая кладка (terrain_low). Не двигается, не гибнет, не цель.
func is_terrain() -> bool:
	return def_id.begins_with("terrain_")

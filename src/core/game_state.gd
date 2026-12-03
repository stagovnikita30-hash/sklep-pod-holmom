extends Node
## Состояние мира между уровнями: флаги (сундуки, двери, решётки, задания), ключи и предметы, выученные заклинания,
## здоровье и мана героя. Сбрасывает только новая игра. Сохранение на диск — этап 5.

signal changed
signal toast(text: String)      # короткая надпись «Ключ!», «Нужен ключ»
signal say(text: String)        # текст таблички (окно внизу)

const START_SPELLS := ["fire", "heal"]

var flags := {}
var items := {"key": 0}
var spells := {}            # id → true
var quests := {}            # id → этап (0 — не начато)
var hero := {}              # hp, mana — при переходе между уровнями
var hp_bonus := 0           # прибавка к здоровью (осколок зари)
var dev_run := false        # сценарий или бот: рекорды испытаний на диск не пишем
var trial := {}             # идёт испытание (data/trials.json): {"id", "nightmare"}; пусто — обычная игра
var clock := 9.0            # час суток (0..24): игровой час — минута настоящего времени (SkyCycle)
var day := 1
var weather_force := ""     # погода задана вручную (сценарий, проверка); пусто — по расписанию дней
var chest := {}             # сундук в доме героя: вещь → сколько (зелья, еда, кристаллы)
var house_level := 1        # дом: 1 — комната, 2 — уютный (камин, полка), 3 — добрый (кладовая: утром хлеб)
var fed := 0.0              # сытость: сколько секунд ещё по сердцу восстанавливается (Player)
var progress := {"xp": 0, "unlocked": []}   # ветки развития (ProgressionRules, data/progression.json)
const SAVE_PATH := "user://adventure_save.json"
const FOOD := {"bread": {"name": "Хлеб", "heal": 3, "fed": 120.0}, "pie": {"name": "Пирог", "heal": 6, "fed": 240.0},
	"fish": {"name": "Рыба", "heal": 4, "fed": 160.0}}
const STORABLE := ["potion", "bread", "pie", "fish", "crystal", "moon_herb"]
const MIN_PER_HOUR := 1.0


func _init() -> void:
	reset()


## Новая игра. all_spells — тренировочная арена.
func reset(all_spells: bool = false) -> void:
	flags = {}
	items = {"key": 0, "potion": 1, "coin": 0}
	quests = {}
	hero = {}
	hp_bonus = 0
	trial = {}
	clock = 12.0 if dev_run else 9.0         # сценарии и боты — в полдень
	chest = {}
	house_level = 1
	fed = 0.0
	day = 1
	weather_force = ""
	progress = {"xp": 0, "unlocked": []}
	spells = {}
	for s in (["fire", "wind", "ward", "heal", "golem"] if all_spells else START_SPELLS):
		spells[s] = true
	changed.emit()


func set_flag(id: String, value: bool = true) -> void:
	flags[id] = value
	changed.emit()


func has_flag(id: String) -> bool:
	return bool(flags.get(id, false))


func add_item(id: String, n: int = 1) -> void:
	items[id] = int(items.get(id, 0)) + n
	changed.emit()


## Опыт за победу (ветки развития); новые очки — в ProgressionRules.free_points.
func add_xp(n: int) -> void:
	progress["xp"] = int(progress.get("xp", 0)) + maxi(0, n)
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


func knows(spell: String) -> bool:
	return bool(spells.get(spell, false))


func learn(spell: String) -> void:
	spells[spell] = true
	changed.emit()


func quest(id: String) -> int:
	return int(quests.get(id, 0))


func set_quest(id: String, stage: int) -> void:
	quests[id] = stage
	changed.emit()


# ---------------------------------------------------------------- герой между уровнями

func store_hero(p: Player) -> void:
	hero = {"hp": maxi(1, p.hp), "mana": p.mana}


func restore_hero(p: Player) -> void:
	p.max_hp += hp_bonus
	p.hp = clampi(int(hero.get("hp", p.max_hp)), 1, p.max_hp)
	p.mana = clampf(float(hero.get("mana", p.max_mana)), 0.0, p.max_mana)


func add_hp_bonus(n: int, p: Player) -> void:
	hp_bonus += n
	if is_instance_valid(p):
		p.max_hp += n
		p.hp = p.max_hp
		p.hp_changed.emit(p.hp, p.max_hp)
	changed.emit()


## Часы идут, пока игра не на паузе. В сценариях и у ботов (dev_run) — стоят: время задаёт сценарий.
func _process(dt: float) -> void:
	if dev_run:
		return
	advance(dt / (MIN_PER_HOUR * 60.0))


## Перевести часы вперёд на hours (сон в кровати — до утра).
func advance(hours: float) -> void:
	clock += hours
	while clock >= 24.0:
		clock -= 24.0
		day += 1


# ---------------------------------------------------------------- сохранение (сон в кровати; «Продолжить» в меню)

func snapshot() -> Dictionary:
	return {"version": 1, "flags": flags, "items": items, "quests": quests, "spells": spells, "hp_bonus": hp_bonus,
		"clock": clock, "day": day, "chest": chest, "house_level": house_level, "progress": progress}


func restore(d: Dictionary) -> void:
	flags = d.get("flags", {})
	items = d.get("items", {})
	quests = d.get("quests", {})
	spells = d.get("spells", {})
	hp_bonus = int(d.get("hp_bonus", 0))
	clock = float(d.get("clock", 9.0))
	day = int(d.get("day", 1))
	chest = d.get("chest", {})
	house_level = int(d.get("house_level", 1))
	var pg = d.get("progress", {})       # старые сохранения — без веток развития
	progress = {"xp": int(pg.get("xp", 0)) if pg is Dictionary else 0, "unlocked": (pg.get("unlocked", []) if pg is Dictionary else [])}
	for k in items.keys():
		items[k] = int(items[k])
	for k in quests.keys():
		quests[k] = int(quests[k])
	for k in chest.keys():
		chest[k] = int(chest[k])
	hero = {}
	changed.emit()


## Записать игру (где — уровень и точка появления). В сценариях и у ботов не пишем.
func save_game(level_id: String, spawn: String) -> bool:
	if dev_run:
		return false
	var d := snapshot()
	d["level"] = level_id
	d["spawn"] = spawn
	d["date"] = Time.get_datetime_string_from_system(false, true)
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(d, "  "))
	return true


static func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


static func load_save() -> Dictionary:
	if not has_save():
		return {}
	var v = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	return v if v is Dictionary else {}


## Положить в сундук / взять из сундука (n вещей или сколько есть). Возвращает, сколько перенесено.
func to_chest(id: String, n: int) -> int:
	var k := mini(n, item_count(id))
	if k <= 0:
		return 0
	items[id] = item_count(id) - k
	chest[id] = int(chest.get(id, 0)) + k
	changed.emit()
	return k


func from_chest(id: String, n: int) -> int:
	var k := mini(n, int(chest.get(id, 0)))
	if k <= 0:
		return 0
	chest[id] = int(chest.get(id, 0)) - k
	items[id] = item_count(id) + k
	changed.emit()
	return k

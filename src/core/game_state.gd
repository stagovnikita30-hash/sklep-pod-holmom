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
	day = 1
	weather_force = ""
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

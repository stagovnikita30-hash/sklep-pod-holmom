class_name Balance
extends RefCounted
## Все числа баланса и списки правил в одном месте.
## Правила, ИИ и интерфейс берут отсюда стихии, статусы, поверхности и типы эффектов.

# --- Поле и ученик ---
const BOARD_W := 9
const BOARD_H := 7
const PLAYER_HP := 20
const PLAYER_MANA := 10
const MANA_REGEN := 3
## Лечение между комнатами забега.
const ROOM_HEAL := 8
## Сколько здоровья «пожиратель слов» получает за каждое тлеющее слово в заклинании.
const WORD_EATER_HEAL := 2

# --- Бросок, цена, сложность ---
const ROLL_BONUS := 2
const DC_BASE := 6
const DC_MIN := 5
const DC_MAX := 19
const COST_MULT := 0.75
const COST_MIN := 1
const COST_MAX := 10
const MAX_EFFECTS := 3

const CRIT_MULT := 1.5
const CRIT_EXTRA_TURNS := 1
const CRIT_MANA_REFUND := 2
const FUMBLE_SELF_DAMAGE_MAX := 3

# --- Тлеющие слова и выдумка ---
const BURN_TURNS := 3
const BURN_PENALTY := 2
const BURN_PENALTY_MAX := 6
const FRESH_BONUS := 1
## Снижение сложности за оценку выдумки 0..3.
const CREATIVITY_DC := [0, 1, 2, 2]
## С этой оценки бросаются два кубика и берётся лучший.
const CREATIVITY_ADVANTAGE := 3

# --- Диапазоны эффектов ---
const POWER_MIN := 1
const POWER_MAX := 5
const RADIUS_MAX := 2
const STATUS_MAX_TURNS := 3
const SURFACE_BASE_TURNS := 3
const SURFACE_MAX_TURNS := 6
const PUSH_MAX := 3
const PUSH_WALL_DAMAGE := 2

# --- Урон и реакции ---
const WEAK_MULT := 1.5
const RESIST_MULT := 0.5
const MARKED_BONUS := 2
const BURNING_TICK := 1
const WET_LIGHTNING_BONUS := 2
const SHATTER_BONUS := 3
const OIL_FIRE_BONUS := 2
const SURFACE_STATUS_TURNS := 2
## Шанс промаха стрелка по цели, стоящей в тумане.
const FOG_MISS_CHANCE := 0.5

## Статусы ученика не лишают его хода, а усложняют плетение.
const PLAYER_STATUS_DC := {
	"stunned": 3, "frozen": 3, "asleep": 3,
	"blinded": 2, "charmed": 2, "feared": 2,
	"slowed": 1, "rooted": 1,
}
const PLAYER_STATUS_DC_MAX := 4

const SCHOOLS := ["fire", "frost", "water", "lightning", "earth", "wind", "light", "shadow", "nature", "mind", "force"]
const SCHOOL_NAMES := {
	"fire": "огонь", "frost": "холод", "water": "вода", "lightning": "молния",
	"earth": "земля", "wind": "ветер", "light": "свет", "shadow": "тень",
	"nature": "природа", "mind": "разум", "force": "сила", "physical": "оружие",
}
const SCHOOL_COLORS := {
	"fire": "#ff7a33", "frost": "#8fd8ff", "water": "#3f8cff", "lightning": "#f4e04d",
	"earth": "#b08850", "wind": "#c9f0d8", "light": "#fff3b0", "shadow": "#9a6bd6",
	"nature": "#6fcf5a", "mind": "#ff8fd0", "force": "#d9d9d9", "physical": "#cccccc",
}

const STATUSES := ["burning", "wet", "frozen", "stunned", "slowed", "rooted", "charmed", "feared", "blinded", "asleep", "oiled", "marked"]
const STATUS_NAMES := {
	"burning": "горит", "wet": "мокрый", "frozen": "заморожен", "stunned": "оглушён",
	"slowed": "замедлен", "rooted": "опутан", "charmed": "очарован", "feared": "напуган",
	"blinded": "ослеплён", "asleep": "спит", "oiled": "в масле", "marked": "отмечен",
}
## Тяжесть статуса для расчёта очков заклинания.
const STATUS_SEVERITY := {
	"burning": 2, "wet": 1, "frozen": 3, "stunned": 3, "slowed": 1, "rooted": 2,
	"charmed": 3, "feared": 2, "blinded": 2, "asleep": 2, "oiled": 1, "marked": 1,
}
## Статусы, при которых существо пропускает ход.
const CONTROL_STATUSES := ["frozen", "stunned", "asleep"]

const SURFACES := ["fire", "water", "ice", "oil", "fog"]
const SURFACE_NAMES := {"fire": "огонь", "water": "вода", "ice": "лёд", "oil": "масло", "fog": "туман"}
const SURFACE_COLORS := {"fire": "#ff6a1a", "water": "#2f7dff", "ice": "#b8ecff", "oil": "#3a2a10", "fog": "#bfc6cc"}
## Какой статус получает существо, стоящее на поверхности.
const SURFACE_STATUS := {"fire": "burning", "water": "wet", "ice": "slowed", "oil": "oiled", "fog": "blinded"}
## Какой стихией поверхность «бьёт» по клетке при появлении.
const SURFACE_SCHOOL := {"fire": "fire", "water": "water", "ice": "frost"}

const EFFECT_TYPES := ["damage", "status", "push", "surface", "heal", "ward", "teleport", "use"]
const EFFECT_NAMES := {
	"damage": "урон", "status": "статус", "push": "толчок", "surface": "поверхность",
	"heal": "лечение", "ward": "щит", "teleport": "перенос", "use": "предмет",
}

const OUTCOME_NAMES := {"crit": "Критический успех", "success": "Успех", "fail": "Провал", "fumble": "Дикая магия"}
const OUTCOME_COLORS := {"crit": "#ffd84a", "success": "#7be07b", "fail": "#c9c9c9", "fumble": "#ff5a5a"}


static func school_name(s: String) -> String:
	return SCHOOL_NAMES.get(s, s)


static func status_name(s: String) -> String:
	return STATUS_NAMES.get(s, s)


static func surface_name(s: String) -> String:
	return SURFACE_NAMES.get(s, s)

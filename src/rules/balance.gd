class_name Balance
extends RefCounted
## Все числа баланса и списки правил в одном месте.
## Правила, ИИ и интерфейс берут отсюда стихии, статусы, поверхности и типы эффектов.

# --- Поле и ученик ---
const BOARD_W := 11
const BOARD_H := 8
const PLAYER_HP := 20
## Запас маны в начале забега (бот баланса: 15 вместо 10, см. docs/PLAN_1122.md).
const PLAYER_MANA := 15
## Каждая пройденная комната забега: +столько к запасу маны.
const ROOM_MANA_BONUS := 5
## Улучшения из сундука: «Глубокий колодец» и «Крепкая кожа».
const UPGRADE_MANA := 4
const UPGRADE_HP := 4
## Вкладывать лишнюю ману можно больше по мере забега: +1 к пределу за каждые столько пройденных комнат.
const BOOST_PER_ROOMS := 2
## Сколько клеток ученик может пройти за ход (правая кнопка мыши), не тратя ход на заклинание.
## Шаг ученика за ход: одна клетка (решение капитана), колдовать после шага можно.
const MOVE_POINTS := 1
## Пока ни один враг не заметил ученика, он идёт по пещере свободно: до стольких клеток за шаг, ход не кончается.
const EXPLORE_STEPS := 12
## Как далеко видит ученик в темноте пещеры (клеток).
const SIGHT_RADIUS := 10   # видно дальше, чем видят враги (5): врага замечаешь раньше, чем он тебя
## Блуждающий факел рядом — обзор шире на столько клеток.
const TORCH_SIGHT := 3
## Объёмная модель ученика, собранная из картинки (если файла нет, фигурка собирается кодом).
const PLAYER_MESH := "res://art/models/student.glb"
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
const COST_MAX := 16
## Многоходовки дороже: +столько маны за каждое действие сверх двух и за каждый лишний удар залпа или серии.
const MULTI_EFFECT_MANA := 1
## Заклинание — не длиннее стольких предложений (длинное эссе обрезается).
const SPELL_MAX_SENTENCES := 3
const MAX_EFFECTS := 5
## Залп: несколько ударов (стихии или цели) в одной фразе летят по очереди, каждый слабее на VOLLEY_CUT за каждый лишний
## выстрел (сила × (1 − 0,15·(N−1)), не меньше 1). Вложенная мана добавляет силу каждому выстрелу, но стоит N за единицу.
const VOLLEY_CUT := 0.15
const VOLLEY_MAX := 4
## Вид заклинания, который описывает ИИ (поле visual): движок собирает снаряд из этих деталей.
const VIS_SHAPES := ["orb", "lance", "spike", "rod", "ring", "beam", "swarm", "blade", "star", "skull"]
const VIS_TRAILS := ["none", "sparks", "smoke", "rings", "flame", "frost", "petals"]
const VIS_IMPACTS := ["burst", "explosion", "shatter", "splash", "vortex", "pillar"]
## Легендарное заклинание: больше эффектов и сильнее числа, но полностью срабатывает только на 20.
const EPIC_MAX_EFFECTS := 5
const EPIC_POWER_MAX := 9
const EPIC_RADIUS_MAX := 3
const EPIC_MIN_WORDS := 10
const EPIC_MIN_CREATIVITY := 2
## Сколько помощников ученика может стоять на столе одновременно.
const EPIC_MANA_SHARE := 0.8
const MAX_ALLIES := 3
## Внимание врагов: видят ученика или помощника на SIGHT_RANGE клеток по прямой видимости;
## заклинание слышно на NOISE_RADIUS клеток; заметивший враг кричит своим в радиусе ALERT_SHOUT.
## Дальность заклинаний: слова слышны на столько клеток от ученика (диагональ — тоже одна клетка).
const SPELL_RANGE := 8
const SIGHT_RANGE := 5   # капитан 23.11: 8 — замечали слишком рано; модельки видны с 10 (SIGHT_RADIUS)
const NOISE_RADIUS := 9
const ALERT_SHOUT := 3
## Связующий архиепископ: фраза «Что ты мне сделал?» не чаще раза в столько ходов.
const ABSORB_LINE_COOLDOWN := 4
## След чёрной слизи: сколько клеток позади и сколько ходов лежит.
const TRAIL_CELLS := 3
const TRAIL_TURNS := 3
## Материалы предметов: от них зависит, как предмет разваливается и звучит.
const MATERIALS := ["wood", "stone", "metal", "glass", "ice", "plant", "magic"]
const WALL_MAX_LEN := 6
const WALL_BASE_TURNS := 5
const CONJURE_MAX := 3
const HURL_MASS_DAMAGE := 2
## Босс с телекинезом бросает первый предмет не раньше, чем через столько ходов после выхода (0 — сразу).
const BOSS_TK_DELAY := 2
## Предел урона от предмета, который бросил враг (у ученика — без предела, кроме общего 7).
const ENEMY_HURL_MAX := 3
## Невидимая рука босса: урон и на сколько клеток отбрасывает (о стену — +PUSH_WALL_DAMAGE за каждую несделанную клетку).
const HAND_DAMAGE := 2
## Связующий: культисты появляются вне обзора на этом расстоянии и сбегаются на это кольцо вокруг ученика.
const RUN_FROM := 9
const RUN_TO := 5
const HAND_PUSH := 1
const POISON_TICK := 1
const BLEED_TICK := 1

const CRIT_MULT := 1.5
const CRIT_EXTRA_TURNS := 1
const CRIT_MANA_REFUND := 2
const FUMBLE_SELF_DAMAGE_MAX := 3

# --- Траектория и образность (по смыслу описания, решает ИИ; офлайн — по корням) ---
## Как летит снаряд: прямо или в обход прямой видимости (навесом, сверху, из-под земли, в обход).
const PATHS := ["direct", "arc", "above", "below", "around"]
const PATH_NAMES := {"direct": "прямо", "arc": "навесом", "above": "сверху", "below": "из-под земли", "around": "в обход"}
## Непрямой полёт к цели, которую не видно, — сложнее на столько.
const INDIRECT_DC := 2
## Образность 0–3: 1 — сложность −1; 2 — ещё +1 к силе главного удара; 3 — ещё побочный эффект стихии на цель.
const DETAIL_DC := [0, 1, 1, 1]
const DETAIL_POWER_AT := 2
const DETAIL_SIDE_AT := 3
## Выдумка и образность вместе снижают сложность не больше чем на столько.
const DC_BONUS_MAX := 3
## Голая фраза («каменная пуля», образность 0) — главный удар на столько слабее (не меньше 1).
const PLAIN_POWER_CUT := 1
## Побочный эффект подробного описания: статус стихии на 1 ход.
const DETAIL_SIDE_STATUS := {
	"fire": "burning", "frost": "slowed", "water": "wet", "lightning": "marked", "earth": "slowed",
	"wind": "marked", "light": "blinded", "shadow": "feared", "nature": "poisoned", "mind": "feared", "force": "marked",
}

# --- Форма удара (поле form от ИИ, по смыслу описания) ---
## single — один удар; pierce — насквозь, задевает стоящих в линию за целью; cross — расходится крестом от цели;
## series — серия ударов подряд, каждый слабее одиночного, вместе чуть сильнее.
const FORMS := ["single", "pierce", "cross", "series"]
const FORM_NAMES := {"single": "одиночный", "pierce": "насквозь", "cross": "крестом", "series": "серия"}
## Пробивание: снаряд летит дальше цели на столько клеток (до высокой стены), каждый следующий враг получает на 1 меньше.
const PIERCE_LEN := 4
## Пробивание дороже: очков (мана) и сложности.
const PIERCE_PTS := 2
const PIERCE_DC := 1
## Крест: длина лучей от цели (радиус удара добавляется к ней); каждая клетка луча стоит как радиус.
const CROSS_ARM := 1
## Серия: 2–4 удара; вместе сила × SERIES_TOTAL (одиночный 3 → серия 2+1+1).
const SERIES_MIN := 2
const SERIES_MAX := 4
const SERIES_TOTAL := 1.25

# --- Взрывы ---
## Взрыв: урон всем в радиусе (и ученику, если рядом), на кольцо дальше — на 1 слабее; отбрасывает на клетку;
## ломает лёгкие предметы (масса не больше EXPLODE_BREAK_MASS). Взрывная магия (стихия blast) всегда с радиусом ≥ 1.
const EXPLODE_PUSH := 1
const EXPLODE_BREAK_MASS := 3
## Цепочка взрывов (бочка подрывает бочку) — не длиннее стольких звеньев.
const EXPLODE_CHAIN_MAX := 4

# --- Подсказки новичку ---
## После стольких промахов подряд (стена, далеко, бросок не прошёл, нет урона) Мастер подсказывает.
const HINT_STREAK := 3
## И потом молчит столько заклинаний.
const HINT_COOLDOWN := 4
## Ученик отвечает на окрик или издёвку видимого врага — не чаще раза в столько ходов.
const REPLY_EVERY := 3

# --- Предметы ---
## Шанс, что павший враг уронит зелье (лечения или маны пополам); босс роняет зелье лечения всегда.
const LOOT_CHANCE := 0.15
## С чем начинается забег.
const START_ITEMS := {"potion_heal": 1}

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
## Сколько маны можно вложить сверх цены: каждая — +1 к силе (урон, лечение, щит) или +1 ход (статус, поверхность).
const MANA_BOOST_MAX := 3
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

## Стихии, которые игрок видит в списке слов (physical — только оружие врагов).
const SCHOOLS := ["fire", "frost", "water", "lightning", "earth", "wind", "light", "shadow", "nature", "mind", "force", "blast"]
const SCHOOL_NAMES := {
	"fire": "огонь", "frost": "холод", "water": "вода", "lightning": "молния",
	"earth": "земля", "wind": "ветер", "light": "свет", "shadow": "тень",
	"nature": "природа", "mind": "разум", "force": "сила", "blast": "взрыв", "physical": "оружие",
}
const SCHOOL_COLORS := {
	"fire": "#ff7a33", "frost": "#8fd8ff", "water": "#3f8cff", "lightning": "#f4e04d",
	"earth": "#b08850", "wind": "#c9f0d8", "light": "#fff3b0", "shadow": "#9a6bd6",
	"nature": "#6fcf5a", "mind": "#ff8fd0", "force": "#d9d9d9", "blast": "#ffa23a", "physical": "#cccccc",
}

const STATUSES := ["burning", "wet", "frozen", "stunned", "slowed", "rooted", "charmed", "feared", "blinded", "asleep", "oiled", "marked", "poisoned", "bleeding"]
const STATUS_NAMES := {
	"burning": "горит", "wet": "мокрый", "frozen": "заморожен", "stunned": "оглушён",
	"slowed": "замедлен", "rooted": "опутан", "charmed": "очарован", "feared": "напуган",
	"blinded": "ослеплён", "asleep": "спит", "oiled": "в масле", "marked": "отмечен",
	"poisoned": "отравлен", "bleeding": "кровоточит",
}
## Тяжесть статуса для расчёта очков заклинания.
const STATUS_SEVERITY := {
	"burning": 2, "wet": 1, "frozen": 3, "stunned": 3, "slowed": 1, "rooted": 2,
	"charmed": 3, "feared": 2, "blinded": 2, "asleep": 2, "oiled": 1, "marked": 1, "poisoned": 2, "bleeding": 2,
}
## Статусы, при которых существо пропускает ход.
const CONTROL_STATUSES := ["frozen", "stunned", "asleep"]

const SURFACES := ["fire", "water", "ice", "oil", "fog", "mud", "lava", "vines", "poison", "slime", "bog"]
const SURFACE_NAMES := {"fire": "огонь", "water": "вода", "ice": "лёд", "oil": "масло", "fog": "туман", "mud": "грязь", "lava": "лава", "vines": "лианы", "poison": "ядовитый газ", "slime": "чёрная слизь", "bog": "трясина"}
const SURFACE_COLORS := {"fire": "#ff6a1a", "water": "#2f7dff", "ice": "#b8ecff", "oil": "#3a2a10", "fog": "#bfc6cc", "mud": "#5e4128", "lava": "#ff3d00", "vines": "#3f9a3a", "poison": "#a6d63c", "slime": "#120a18", "bog": "#8c8a4a"}
## Какой статус получает существо, стоящее на поверхности.
const SURFACE_STATUS := {"fire": "burning", "water": "wet", "ice": "slowed", "oil": "oiled", "fog": "blinded", "mud": "slowed", "lava": "burning", "vines": "rooted", "poison": "poisoned", "slime": "slowed", "bog": "rooted"}
## Трясина: вошедший увязает на столько ходов; заклинание всегда ложится пятном не меньше 3×3.
const BOG_ROOT_TURNS := 2
const BOG_MIN_RADIUS := 1
## Какой стихией поверхность «бьёт» по клетке при появлении.
const SURFACE_SCHOOL := {"fire": "fire", "water": "water", "ice": "frost"}

const EFFECT_TYPES := ["damage", "status", "push", "surface", "heal", "ward", "teleport", "use", "summon", "wall", "conjure", "hurl", "order", "melee"]
## Ближний бой ученика (враг вплотную, без маны): kick — пинок (отбрасывает на клетку), punch — кулаком, staff — посохом.
const MELEE_MODES := ["kick", "punch", "staff", "combo"]
const MELEE_POWER := {"kick": 1, "punch": 2, "staff": 2, "combo": 1}
## Зачарованный удар (school у melee): +1 к силе и что делает стихия после удара. Воздушный пинок — в прыжке с 2–3 клеток
## и далеко отбрасывает; «волшебный» (force) — просто сильнее и дальше.
const MELEE_STATUS := {"fire": ["burning", 2], "frost": ["frozen", 1], "lightning": ["stunned", 1], "water": ["wet", 2],
	"nature": ["rooted", 1], "shadow": ["blinded", 1], "light": ["blinded", 1], "mind": ["feared", 1], "earth": ["slowed", 1]}
const MELEE_LEAP := 3
## Приказ помощнику: attack — бить названного врага, guard — держаться у ученика и бить подошедших, move — идти на клетку.
const ORDER_MODES := ["attack", "guard", "move"]
const ORDER_TURNS := 3
## Двойник слышит ученика не дальше стольких клеток: повторяет его боевые заклинания (вполсилы) и слушает приказы.
const CLONE_HEAR := 6
const CLONE_ECHO := 0.5
const EFFECT_NAMES := {
	"damage": "урон", "status": "статус", "push": "толчок", "surface": "поверхность",
	"heal": "лечение", "ward": "щит", "teleport": "перенос", "use": "предмет",
	"summon": "призыв", "wall": "стена", "conjure": "предмет из воздуха", "hurl": "бросок предмета", "order": "приказ", "melee": "ближний бой",
}
## Материалы стены и формы призванных предметов.
const WALL_MATERIALS := ["stone", "ice", "thorns", "fire"]
const WALL_NAMES := {"stone": "каменная стена", "ice": "ледяная стена", "thorns": "стена шипов", "fire": "стена огня"}
const OBJECT_SHAPES := ["ball", "box", "cake", "bottle", "blade", "skull", "rock", "book", "star"]
const CONJURE_MODES := ["throw", "place"]
## Картинка по умолчанию для формы предмета, если ИИ не прислал свою (icon).
const SHAPE_ICONS := {"ball": "🔮", "box": "📦", "cake": "🧁", "bottle": "🧪", "blade": "🗡️", "skull": "💀", "rock": "🪨", "book": "📖", "star": "⭐"}

const OUTCOME_NAMES := {"crit": "Критический успех", "success": "Успех", "fail": "Провал", "fumble": "Дикая магия"}
const OUTCOME_COLORS := {"crit": "#ffd84a", "success": "#7be07b", "fail": "#c9c9c9", "fumble": "#ff5a5a"}


static func school_name(s: String) -> String:
	return SCHOOL_NAMES.get(s, s)


static func status_name(s: String) -> String:
	return STATUS_NAMES.get(s, s)


static func surface_name(s: String) -> String:
	return SURFACE_NAMES.get(s, s)

## Реплики Ученика: как часто он комментирует удар по себе и павшего врага (0..1).
const STUDENT_HURT_LINE_CHANCE := 0.4
const STUDENT_KILL_LINE_CHANCE := 0.5

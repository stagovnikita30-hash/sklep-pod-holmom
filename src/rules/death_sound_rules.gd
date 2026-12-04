class_name DeathSoundRules
extends RefCounted
## Какой звук смерти у персонажа (data/living_world.json → death_sounds, FOLIAGE_AND_AMBIENCE.md §13). Чистые функции.
## Классы: hero — герой; brute — громила (вид в brute_kinds, босс, много здоровья или высокий рост); light — остальные.

const CFG_KEY := "death_sounds"


static func cfg() -> Dictionary:
	return ModelOverrides.cfg().get(CFG_KEY, {})


## Класс врага по его описанию из combat.json.
static func klass(kind: String, def: Dictionary, c: Dictionary) -> String:
	if kind in c.get("light_kinds", []):
		return "light"
	if kind in c.get("brute_kinds", []) or bool(def.get("boss", false)):
		return "brute"
	if int(def.get("hp", 0)) >= int(c.get("brute_hp", 15)):
		return "brute"
	if float(def.get("height", 0.0)) >= float(c.get("brute_height", 2.3)):
		return "brute"
	return "light"


## Класс голоса смерти: поле death_sound в описании вида (mage, boss…) важнее; босс — boss_class из настроек
## (свой долгий рёв); иначе обычный класс light/brute. Класс тела (klass) для веса и распада не меняется.
static func voice_class(kind: String, def: Dictionary, c: Dictionary) -> String:
	if def.has("death_sound"):
		return str(def["death_sound"])
	if bool(def.get("boss", false)) and c.has("boss_class"):
		return str(c["boss_class"])
	return klass(kind, def, c)


## Имя события звука (audio/sfx/<имя>.wav).
static func event(cls: String, c: Dictionary) -> String:
	if cls == "hero":
		return str(c.get("prefix", "death_")) + str(c.get("hero", "hero"))
	return str(c.get("prefix", "death_")) + cls


## Оставить ли неречевой «крик» вида вместе с синтезом (стук костей, камня — звук тела, а не голос).
static func keep_material_cry(cry_event: String, c: Dictionary) -> bool:
	return cry_event in c.get("material_cries", [])

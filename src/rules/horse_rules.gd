class_name HorseRules
extends RefCounted
## Чистые правила лошади (WORLD_GEN_PLAN.md §7): покупка, овёс, ускорение. Без узлов — проверяются тестами.
## Числа — data/overworld.json → horse.
##   Покупка: хватает монет — списать цену; не хватает — отказ, ничего не списано.
##   Овёс: мера стоит feed_price, с собой не больше feed_carry_max мер.
##   Кормёжка: съедает меру и даёт скорость × boost_mul ровно на boost_sec. Пока ускорение действует, лошадь сыта:
##   новая мера не берётся (не тратится и не продлевает). Так ускорение нельзя держать постоянно — каждая минута
##   стоит feed_price монет (дороже улучшения дома).

enum Gait { STAND, WALK, TROT, GALLOP }
const EPS := 0.0005          # остаток таймера меньше полкадра — уже ноль (сумма шагов физики не даёт ровно 0)


static func buy(coins: int, owned: bool, cfg: Dictionary) -> Dictionary:
	var price := int(cfg.get("price", 120))
	if owned:
		return {"ok": false, "coins": coins, "reason": "owned"}
	if coins < price:
		return {"ok": false, "coins": coins, "reason": "coins"}
	return {"ok": true, "coins": coins - price, "reason": ""}


static func buy_feed(coins: int, carried: int, cfg: Dictionary) -> Dictionary:
	var price := int(cfg.get("feed_price", 45))
	if carried >= int(cfg.get("feed_carry_max", 3)):
		return {"ok": false, "coins": coins, "carried": carried, "reason": "full"}
	if coins < price:
		return {"ok": false, "coins": coins, "carried": carried, "reason": "coins"}
	return {"ok": true, "coins": coins - price, "carried": carried + 1, "reason": ""}


static func feed(carried: int, boost_left: float, cfg: Dictionary) -> Dictionary:
	if boost_left > 0.0:
		return {"ok": false, "carried": carried, "boost_left": boost_left, "reason": "fed"}
	if carried <= 0:
		return {"ok": false, "carried": carried, "boost_left": boost_left, "reason": "empty"}
	return {"ok": true, "carried": carried - 1, "boost_left": float(cfg.get("boost_sec", 60.0)), "reason": ""}


## Таймер ускорения после шага физики dt.
static func tick(boost_left: float, dt: float) -> float:
	var r := boost_left - dt
	return 0.0 if r < EPS else r


static func boost_mul(boost_left: float, cfg: Dictionary) -> float:
	return float(cfg.get("boost_mul", 2.0)) if boost_left > 0.0 else 1.0


## Скорость шага (м/с) с учётом корма.
static func speed(gait: int, boost_left: float, cfg: Dictionary) -> float:
	var base := 0.0
	match gait:
		Gait.WALK:
			base = float(cfg.get("walk_speed", 3.6))
		Gait.TROT:
			base = float(cfg.get("trot_speed", 8.0))
		Gait.GALLOP:
			base = float(cfg.get("gallop_speed", 13.0))
	return base * boost_mul(boost_left, cfg)


## Шаг по вводу: стик/клавиши слабо — шаг, сильно — рысь, с Shift — галоп.
static func gait_for(input_len: float, sprint: bool) -> int:
	if input_len < 0.1:
		return Gait.STAND
	if input_len < 0.55:
		return Gait.WALK
	return Gait.GALLOP if sprint else Gait.TROT


## Можно ли шагнуть вперёд: земля впереди не обрыв (ниже ledge_drop) и вода там не глубже water_max_depth.
static func can_step(here_y: float, ahead_floor_y: float, ahead_water_y: float, cfg: Dictionary) -> bool:
	if is_nan(ahead_floor_y) or here_y - ahead_floor_y > float(cfg.get("ledge_drop", 3.5)):
		return false
	return ahead_water_y - ahead_floor_y <= float(cfg.get("water_max_depth", 1.0))


static func reason_text(reason: String, cfg: Dictionary) -> String:
	match reason:
		"coins":
			return "Не хватает монет"
		"owned":
			return "Лошадь уже твоя"
		"full":
			return "Больше %d мер овса не унести" % int(cfg.get("feed_carry_max", 3))
		"fed":
			return "Лошадь сыта — овёс подождёт"
		"empty":
			return "Нет овса — купи у конюшни"
	return ""

class_name VictimRules
extends RefCounted
## «Жертва» — босс Инкубатора (DUNGEONS_AND_PUZZLES.md §6; тесты — test_victim_rules). Чистая логика.
##
## Пленник прикован цепями посреди Инкубатора: коконы пьют его кровь, здоровье утекает само (bleed_per_sec), а он,
## обезумев, тянет жизнь из героя кастом вампиризма (VampireCast, общий с упырём этапа 7: щит крови спереди,
## сорвать — только кинжалом, отскочившим в спину). Чем дольше бой, тем меньше у него крови — но каст её возвращает.
## На доле choice_at (10 %) здоровья он падает на колени: утечка, каст и удары останавливаются, урон ниже порога
## не проходит. Выбор героя: ЛКМ (удар) — добить, E — снять цепи. Удары в первые grace с после падения не считаются
## (связка, начатая раньше, не решает за игрока).


static func choice_floor(max_hp: int, cfg: Dictionary) -> int:
	return maxi(1, ceili(float(max_hp) * float(cfg.get("choice_at", 0.1))))


## Урон по пленнику до выбора: не ниже порога. Ответ: {"hp", "reached": дошли до порога}.
static func apply_damage(hp: int, dmg: int, max_hp: int, cfg: Dictionary) -> Dictionary:
	var fl := choice_floor(max_hp, cfg)
	var left := maxi(fl, hp - maxi(0, dmg))
	return {"hp": left, "reached": left <= fl}


## Утечка крови за dt: hp_f — дробное здоровье. Не ниже порога; во время выбора — стоит.
static func bleed(hp_f: float, dt: float, max_hp: int, cfg: Dictionary, choosing: bool) -> float:
	if choosing:
		return hp_f
	var fl := float(choice_floor(max_hp, cfg))
	return maxf(fl, hp_f - float(cfg.get("bleed_per_sec", 0.6)) * dt)


## Лечение со стороны (каст вампиризма прибавляет к целому hp): рост целого сверх выставленного в прошлом кадре
## переносится в дробное здоровье. Сравнивать с ceil(hp_f) нельзя — на самом пороге (hp_f = 8,0, hp ещё 9) это
## ложное «лечение», и кровь никогда не дотекает до выбора.
static func healed(hp_f: float, hp: int, hp_seen: int, max_hp: int) -> float:
	if hp > hp_seen:
		return minf(float(max_hp), hp_f + float(hp - hp_seen))
	return hp_f


## Засчитывать ли удар как «добить» (прошло grace с после падения на колени).
static func kill_counts(since_kneel: float, cfg: Dictionary) -> bool:
	return since_kneel >= float(cfg.get("grace", 0.8))


## Итог выбора: флаг, концовка, этап задания, событие сюжета.
static func outcome(choice: String, cfg: Dictionary) -> Dictionary:
	var e: Dictionary = cfg.get("endings", {}).get(choice, {})
	return {
		"flag": "victim_" + ("killed" if choice == "kill" else "spared"),
		"ending": str(e.get("id", choice)),
		"quest_stage": int(cfg.get("quest_done_stage", 4)),
		"signal": "dg_victim_" + ("killed" if choice == "kill" else "spared"),
	}


## Наполнение коконов (0..1): сколько крови утекло от начала боя к порогу.
static func pods_fill(hp_f: float, max_hp: int, cfg: Dictionary) -> float:
	var fl := float(choice_floor(max_hp, cfg))
	return clampf((float(max_hp) - hp_f) / maxf(1.0, float(max_hp) - fl), 0.0, 1.0)

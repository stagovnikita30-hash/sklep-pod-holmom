class_name AudioRules
extends RefCounted
## Правила звука без самого звука: профиль события, выбор варианта без повтора подряд,
## случайный разброс высоты и громкости, выбор канала (кто звучит, кого вытесняем).
## Чистая логика: случайные числа приходят снаружи (тест подставляет свои); играет Audio.
## Данные — data/audio.json.

const BUILTIN := {"pitch": [0.96, 1.04], "vol": [-1.0, 0.0], "max": 4, "gap": 0.04, "priority": 1}


## Профиль события: events[имя] → самая длинная подходящая группа по префиксу → defaults.
static func profile(cfg: Dictionary, event: String) -> Dictionary:
	var p: Dictionary = BUILTIN.duplicate(true)
	p.merge(cfg.get("defaults", {}), true)
	var found: Dictionary = {}
	var events: Dictionary = cfg.get("events", {})
	if events.has(event):
		found = events[event]
	else:
		var best := ""
		for g in cfg.get("groups", {}).keys():
			if event.begins_with(str(g)) and str(g).length() > best.length():
				best = str(g)
		if best != "":
			found = cfg["groups"][best]
	p.merge(found, true)
	return p


## Номер варианта 0..count-1, не равный last (если вариантов больше одного). r — случайное число 0..1.
static func pick_variant(count: int, last: int, r: float) -> int:
	if count <= 1:
		return 0
	var idx := mini(int(r * float(count - 1)), count - 2)
	if last >= 0 and last < count and idx >= last:
		idx += 1
	return idx


## Разброс: {pitch, vol} внутри диапазонов профиля. r1, r2 — случайные 0..1.
static func jitter(prof: Dictionary, r1: float, r2: float) -> Dictionary:
	var pr: Array = prof.get("pitch", [1.0, 1.0])
	var vr: Array = prof.get("vol", [0.0, 0.0])
	return {
		"pitch": lerpf(float(pr[0]), float(pr[1]), r1),
		"vol": lerpf(float(vr[0]), float(vr[1]), r2),
	}


## Какой канал взять для нового звука. slots: [{busy, event, priority, start}], now — секунды.
## Вернёт номер канала или -1 (звук не играем):
##  - слишком частый повтор того же события (gap) — отбрасываем;
##  - уже звучит max копий этого события — важный (priority 2) вытесняет самую старую копию, остальные отбрасываются;
##  - есть свободный канал — берём его;
##  - свободных нет — вытесняем самый слабый и старый звук, но только не важнее нового.
static func choose_voice(slots: Array, now: float, event: String, prof: Dictionary) -> int:
	var prio := int(prof.get("priority", 1))
	var max_same := maxi(1, int(prof.get("max", 4)))
	var gap := float(prof.get("gap", 0.0))
	var same := 0
	var oldest_same := -1
	var free := -1
	for i in slots.size():
		var s: Dictionary = slots[i]
		if not bool(s.get("busy", false)):
			if free < 0:
				free = i
			continue
		if str(s.get("event", "")) == event:
			if now - float(s.get("start", 0.0)) < gap:
				return -1
			same += 1
			if oldest_same < 0 or float(s["start"]) < float(slots[oldest_same]["start"]):
				oldest_same = i
	if same >= max_same:
		return oldest_same if prio >= 2 else -1
	if free >= 0:
		return free
	var victim := -1
	for i in slots.size():
		var s: Dictionary = slots[i]
		var sp := int(s.get("priority", 1))
		if sp > prio:
			continue
		if victim < 0:
			victim = i
			continue
		var vp := int(slots[victim].get("priority", 1))
		if sp < vp or (sp == vp and float(s.get("start", 0.0)) < float(slots[victim].get("start", 0.0))):
			victim = i
	return victim


## Какой звук шагов: поверхность клетки (вода, лёд, грязь…) важнее пола комнаты. Возвращает ключ вроде "stone", "mud", "water".
static func step_surface(cfg: Dictionary, cell_surface: String, floor_type: String) -> String:
	var steps: Dictionary = cfg.get("steps", {})
	var m: Dictionary = steps.get("surface_map", {})
	if cell_surface != "" and m.has(cell_surface):
		return str(m[cell_surface])
	return floor_type if floor_type != "" else str(steps.get("default_floor", "stone"))


## Пол комнаты по биому (data/audio.json → floors).
static func floor_of(cfg: Dictionary, biome: String) -> String:
	return str(cfg.get("floors", {}).get(biome, cfg.get("steps", {}).get("default_floor", "stone")))


## Поправка шага по поверхности: {pitch, vol} (множитель и дБ). Нет записи — без поправки.
static func step_tweak(cfg: Dictionary, surface: String) -> Dictionary:
	var t: Dictionary = cfg.get("steps", {}).get("tweak", {}).get(surface, {})
	return {"pitch": float(t.get("pitch", 1.0)), "vol": float(t.get("vol", 0.0))}


## Звук за стеной: источник не виден из клетки ученика (visible — клетки из BoardState.visible_cells).
static func occluded(visible: Dictionary, cell: Vector2i) -> bool:
	return not visible.is_empty() and not visible.has(cell)


## Бой ещё идёт? Последнее боевое событие было не позже hold секунд назад.
static func combat_active(last_ping: float, now: float, hold: float) -> bool:
	return now - last_ping <= hold


## Название боевой темы: battle_<тема комнаты>, если такой файл есть, иначе общая battle.
static func battle_theme(base: String, exists: Callable) -> String:
	var specific := "battle_%s" % base
	return specific if exists.call(specific) else "battle"

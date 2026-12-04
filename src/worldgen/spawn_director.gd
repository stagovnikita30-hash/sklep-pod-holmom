class_name SpawnDirector
extends Node
## Режиссёр врагов верхнего мира (FOLIAGE_AND_AMBIENCE.md §12): лагеря-отряды в логичных местах генератора — у руин,
## у концов мостов, на подходе к пещерам (за зоной входа), на опушке у дороги. Лагерь спит (врагов нет вовсе), пока
## герой не подойдёт: ближе near_dist; или ближе activate_dist и лагерь виден; или герой прошёл триггер на дороге
## перед лагерем (как отряд + TriggerBox в Mini Ninjas). Далеко и не в бою — снова спит (враги убираются, убитые
## не возвращаются). Никогда: в зоне точки появления героя, у входов в пещеры, в поселениях и у конюшни; ближе
## min_player_dist к герою. Числа — data/living_world.json → spawn. Чистые правила — SpawnRules.

const STATE_DORMANT := "спит"
const STATE_AWAKE := "бодрствует"
const STATE_CLEARED := "разбит"

var level: Level
var gen: WorldGen
var terrain: OverworldTerrain
var cfg: Dictionary = {}
var zones: Array = []
var camps: Array = []
var enabled := true
var stats := {"woken": 0, "slept": 0, "spawned": 0, "skipped_close": 0}
var _t := 0.0
var _clock := 0.0


func setup(level_: Level, gen_: WorldGen, cfg_: Dictionary) -> SpawnDirector:
	name = "Враги"
	level = level_
	gen = gen_
	terrain = gen.t
	cfg = cfg_
	_register_kinds()
	zones = build_zones(gen, cfg)
	camps = SpawnRules.pick_camps(candidates(gen, cfg), zones, cfg, gen.seed_value)
	for c in camps:
		c["state"] = STATE_DORMANT
		c["alive"] = []
		for _m in c["members"]:
			c["alive"].append(true)
		c["nodes"] = []
		c["trigger"] = _trigger_for(c["c"])
		c["triggered"] = false
		c["cleared_at"] = 0.0
		var cc: Vector2 = c["c"]
		c["y"] = terrain.height(cc.x, cc.y)
	Trace.line("spawn camps %d zones %d" % [camps.size(), zones.size()])
	return self


## Зоны без врагов: точка появления, входы в пещеры, поселения (+запас), конюшня.
static func build_zones(g: WorldGen, c: Dictionary) -> Array:
	var out: Array = [{"c": Vector2(g.spawn.x, g.spawn.z), "r": float(c.get("safe_spawn_r", 60.0)), "kind": "spawn"}]
	for cv in g.caves:
		var p: Vector3 = cv["pos"]
		out.append({"c": Vector2(p.x, p.z), "r": float(c.get("safe_entrance_r", 22.0)), "kind": "entrance"})
	for st in g.settlements:
		out.append({"c": st["c"], "r": float(st.get("radius", 50.0)) + float(c.get("safe_settlement_pad", 25.0)), "kind": "settlement"})
	if not g.stable.is_empty():
		out.append({"c": g.stable["c"], "r": float(c.get("safe_stable_r", 30.0)), "kind": "stable"})
	return out


## Места-кандидаты под лагеря из раскладки генератора.
static func candidates(g: WorldGen, c: Dictionary) -> Array:
	var t := g.t
	var out: Array = []
	var add := func(p: Vector2, site: String, score: float) -> void:
		if not t.inside(p.x, p.y) or t.water_at(p.x, p.y) > t.height(p.x, p.y) or t.is_gorge(p.x, p.y):
			return
		if t.slope(p.x, p.y) > 0.35 or t.is_busy(p.x, p.y) or p.length() > g.play:
			return
		out.append({"c": p, "site": site, "score": score})
	for lm in g.landmarks:
		if not lm.has("pos"):
			continue
		var lp: Vector3 = lm["pos"]
		if str(lm["kind"]) == "ruin":
			for k in 6:                                  # у стен руины, не внутри
				var a := TAU * k / 6.0
				add.call(Vector2(lp.x, lp.z) + Vector2(cos(a), sin(a)) * 11.0, "ruin", 1.0)
		elif str(lm["kind"]) in ["watchtower", "great_tree"]:
			for k in 4:
				var a := TAU * k / 4.0 + 0.4
				add.call(Vector2(lp.x, lp.z) + Vector2(cos(a), sin(a)) * 14.0, "road", 0.8)
	for br in g.bridges:                                # голова моста: отряд стережёт переправу
		var a: Vector3 = br["a"]
		var b: Vector3 = br["b"]
		var dir := Vector2(b.x - a.x, b.z - a.z).normalized()
		add.call(Vector2(a.x, a.z) - dir * 12.0 + Vector2(-dir.y, dir.x) * 5.0, "bridge", 1.0)
		add.call(Vector2(b.x, b.z) + dir * 12.0 + Vector2(dir.y, -dir.x) * 5.0, "bridge", 1.0)
	for cv in g.caves:                                  # подход к пещере — за зоной входа
		var p: Vector3 = cv["pos"]
		var fc: Vector2 = cv["facing"]
		add.call(Vector2(p.x, p.z) + fc * (float(c.get("safe_entrance_r", 22.0)) + 10.0), "cave", 1.0)
	var k := 0
	for tr in g.trees:                                  # опушка у дороги: дерево в 8–20 м от полотна
		k += 1
		if k % 23 != 0:
			continue
		var p: Vector3 = tr["p"]
		var rd := t.road_d[t.near_idx(p.x, p.z)]
		if rd > 8.0 and rd < 20.0:
			add.call(Vector2(p.x, p.z) + Vector2(2.5, 1.5), "forest", 0.7)
	for r in g.roads:                                   # просто дорога, реже
		var pts: PackedVector3Array = r["pts"]
		var step := maxi(1, int(70.0 / 4.0))
		for i in range(step, pts.size() - step, step):
			add.call(Vector2(pts[i].x, pts[i].z) + Vector2(6.0, 0.0), "road", 0.4)
	return out


## Триггер на дороге перед лагерем: точка дороги на расстоянии ≈ trigger_ahead от лагеря (ближайшая к этому числу).
func _trigger_for(cc: Vector2) -> Vector2:
	var want := float(cfg.get("trigger_ahead", 40.0))
	var best := Vector2.INF
	var err := INF
	for r in gen.roads:
		for p in (r["pts"] as PackedVector3Array):
			var d := Vector2(p.x, p.z).distance_to(cc)
			if d < want * 0.6 or d > want * 1.4:
				continue
			if absf(d - want) < err and SpawnRules.is_safe(Vector2(p.x, p.z), zones):
				err = absf(d - want)
				best = Vector2(p.x, p.z)
	return best


## Виды врагов верхнего мира: копии боевых данных (поведение — как у swordsman/brute) на своих телах (char:).
func _register_kinds() -> void:
	var defs: Dictionary = level.combat.get("enemies", {})
	var kinds: Dictionary = cfg.get("kinds", {})
	for k in kinds.values():
		var base := str(k.get("base", ""))
		if not defs.has(base) or defs.has(str(k["id"])):
			continue
		var d: Dictionary = (defs[base] as Dictionary).duplicate(true)
		var body := str(k.get("body", ""))
		d.erase("look")
		d.erase("items")
		if body != "":
			d["model"] = "char:" + body
			d["height"] = float(CharRig.profile(body).get("height", d.get("height", 1.75)))
		defs[str(k["id"])] = d


func _physics_process(dt: float) -> void:
	_clock += dt
	_t -= dt
	if _t > 0.0 or not enabled or level == null or level.player == null:
		return
	_t = float(cfg.get("tick", 0.2))
	var pp := level.player.global_position
	var p2 := Vector2(pp.x, pp.z)
	for c in camps:
		var cc: Vector2 = c["c"]
		var d := p2.distance_to(cc)
		match str(c["state"]):
			STATE_DORMANT:
				var tr: Vector2 = c["trigger"]
				if tr != Vector2.INF and p2.distance_to(tr) < float(cfg.get("trigger_r", 7.0)):
					c["triggered"] = true
				var sight := false
				if d <= float(cfg.get("activate_dist", 55.0)) and bool(cfg.get("need_sight", true)):
					sight = _sees(pp + Vector3.UP * 1.5, Vector3(cc.x, float(c["y"]) + 1.4, cc.y))
				if SpawnRules.should_wake(d, sight, bool(c["triggered"]), cfg):
					_wake(c, pp)
			STATE_AWAKE:
				if _all_dead(c):
					c["state"] = STATE_CLEARED
					c["cleared_at"] = _clock
				elif SpawnRules.should_sleep(d, _engaged(c, pp), cfg):
					_sleep(c)
			STATE_CLEARED:
				if SpawnRules.should_respawn(_clock - float(c["cleared_at"]), d, cfg):
					for i in (c["alive"] as Array).size():
						c["alive"][i] = true
					c["state"] = STATE_DORMANT
					c["triggered"] = false


func _sees(from: Vector3, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to, Player.LAYER_WORLD)
	return level.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _wake(c: Dictionary, pp: Vector3) -> void:
	var cc: Vector2 = c["c"]
	var kinds: Dictionary = cfg.get("kinds", {})
	var nodes: Array = []
	var members: Array = c["members"]
	var min_d := float(cfg.get("min_player_dist", 13.0))
	for i in members.size():
		nodes.append(null)
		if not c["alive"][i]:
			continue
		var m: Dictionary = members[i]
		var p := cc + (m["off"] as Vector2)
		if not SpawnRules.is_safe(p, zones):
			continue
		var y := terrain.height(p.x, p.y)
		var at := Vector3(p.x, y + 0.1, p.y)
		if at.distance_to(pp) < min_d:
			stats["skipped_close"] += 1
			continue
		var kd: Dictionary = kinds.get("brute" if bool(m["brute"]) else "light", {})
		var title := "%s %s-%d" % [str(kd.get("title", "Враг")), str(c["id"]), i + 1]
		var yaw := atan2(-(pp.x - at.x), -(pp.z - at.z)) + randf_range(-0.6, 0.6)   # смотрят примерно на подход
		var e := level.spawn_enemy(str(kd.get("id", "ow_grunt")), title, at, yaw)
		var push := FoliagePusher.new()                 # враги тоже приминают траву
		push.radius = float(cfg.get("trample_radius", 0.55))
		e.add_child(push)
		var idx := i
		e.died.connect(func(_x: Enemy) -> void: c["alive"][idx] = false)
		nodes[i] = e
		stats["spawned"] += 1
	c["nodes"] = nodes
	c["state"] = STATE_AWAKE
	stats["woken"] += 1
	Trace.line("spawn wake %s (%s) at %.0f,%.0f" % [str(c["id"]), str(c["site"]), cc.x, cc.y])


func _sleep(c: Dictionary) -> void:
	for e in c["nodes"]:
		if e != null and is_instance_valid(e) and not (e as Enemy).is_queued_for_deletion():
			level.enemies.erase(e)
			(e as Node).queue_free()
	c["nodes"] = []
	c["state"] = STATE_DORMANT
	c["triggered"] = false
	stats["slept"] += 1


func _all_dead(c: Dictionary) -> bool:
	for a in c["alive"]:
		if a:
			return false
	return true


func _engaged(c: Dictionary, pp: Vector3) -> bool:
	for e in c["nodes"]:
		if e != null and is_instance_valid(e) and (e as Node3D).global_position.distance_to(pp) < 40.0:
			return true
	return false


## Для панели и сценариев.
func debug_state() -> Dictionary:
	var st := {"camps": camps.size(), "awake": 0, "cleared": 0, "alive": 0, "spawned": stats["spawned"]}
	for c in camps:
		if str(c["state"]) == STATE_AWAKE:
			st["awake"] += 1
			for e in c["nodes"]:
				if e != null and is_instance_valid(e):
					st["alive"] += 1
		elif str(c["state"]) == STATE_CLEARED:
			st["cleared"] += 1
	return st


## Сколько живых врагов стоит в зоне безопасности (должно быть 0 — проверка сценария).
func enemies_in_zones() -> int:
	var k := 0
	for c in camps:
		for e in c["nodes"]:
			if e != null and is_instance_valid(e):
				var p := (e as Node3D).global_position
				if not SpawnRules.is_safe(Vector2(p.x, p.z), zones):
					k += 1
	return k


## Ближайший к точке лагерь (для команды сценария «к лагерю»).
func nearest_camp(p: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var bd := INF
	for c in camps:
		var d := p.distance_to(c["c"])
		if d < bd:
			bd = d
			best = c
	return best

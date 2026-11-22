class_name EffectsExt
extends RefCounted
## Призыв помощников, стены, предметы из воздуха, телекинез. Как и весь слой правил —
## только меняет состояние и возвращает события; рисует их сцена.

const SPIRIT_NAMES := {
	"fire": "Огненный дух", "frost": "Ледяной дух", "water": "Водяной дух", "lightning": "Дух грозы",
	"earth": "Дух камня", "wind": "Дух ветра", "light": "Светлый дух", "shadow": "Тень-служитель",
	"nature": "Дух леса", "mind": "Видение", "force": "Дух силы",
}
const CLOUD_NAMES := {
	"fire": "Пепельная туча", "frost": "Снежная туча", "water": "Дождевая туча", "lightning": "Грозовая туча",
	"earth": "Пыльная туча", "wind": "Вихревая туча", "light": "Светлое облако", "shadow": "Чёрная туча",
	"nature": "Спорная туча", "mind": "Сонное облако", "force": "Грозовая туча",
}


static func _reaction(text: String, c: Vector2i) -> Dictionary:
	return {"type": "reaction", "text": text, "cell": c}


# ---------------------------------------------------------------- призыв

static func summon(board: BoardState, eff: Dictionary, ctx: Dictionary, ev: Array) -> void:
	var defs: Dictionary = board.defs.get("summons", {})
	var tid := str(eff.get("template", ""))
	if not defs.has(tid):
		return
	var base: Dictionary = defs[tid]
	var pl := board.player()
	var school := str(eff.get("school", ""))
	if not Balance.SCHOOLS.has(school):
		school = str(ctx.get("school", "force"))
	if RulesUtil.to_bool(base.get("transient", false), false):
		_storm(board, eff, ctx, school, ev)
		return
	var count := clampi(RulesUtil.to_int(eff.get("count", 1), 1), 1, RulesUtil.to_int(base.get("max_count", 1), 1))
	count = mini(count, Balance.MAX_ALLIES - board.active_allies().size())
	if count <= 0:
		ev.append(_reaction("Больше помощников не удержать", pl.cell))
		return
	for i in count:
		var d: Dictionary = base.duplicate(true)
		if str(base.get("special", "")) == "corpse":
			if board.corpses.is_empty():
				ev.append(_reaction("Некого поднимать — павших нет", pl.cell))
				return
			# кого поднять: названного (по имени, виду или клетке смерти), иначе последнего павшего
			var ci := corpse_index(board, str(eff.get("corpse", "")))
			var cp: Dictionary = board.corpses[ci]
			board.corpses.remove_at(ci)
			d["name"] = "Восставший " + str(cp.get("name", "")).to_lower()
			d["model"] = str(cp.get("model", d.get("model", "skeleton")))
			for k in ["mesh", "mesh_h", "mesh_yaw", "mesh_pose", "walk_amp", "weapon"]:
				if cp.has(k) and str(cp[k]) != "":
					d[k] = cp[k]
			d["hp"] = maxi(3, RulesUtil.to_int(cp.get("max_hp", 6), 6) / 2)
			d["damage"] = maxi(1, RulesUtil.to_int(cp.get("damage", 2), 2))
			d["behavior"] = str(cp.get("behavior", "melee"))
			d["range"] = RulesUtil.to_int(cp.get("range", 1), 1)
			d["speed"] = maxi(1, RulesUtil.to_int(cp.get("speed", 1), 1))
			d["color"] = "#" + Color(str(cp.get("color", "#888888"))).lerp(Color("#6f8f6a"), 0.55).to_html(false)
			d["art"] = str(cp.get("art", ""))
		if RulesUtil.to_bool(base.get("school_from_spell", false), false):
			d["school"] = school
			d["color"] = str(Balance.SCHOOL_COLORS.get(school, base.get("color", "#ffffff")))
			if tid == "spirit":
				d["name"] = SPIRIT_NAMES.get(school, "Дух")
			elif tid == "cloud":
				d["name"] = CLOUD_NAMES.get(school, "Туча")
		var zone: Dictionary = d.get("zone", {})
		if not zone.is_empty():
			var fx: Array = []
			for raw in zone.get("effects", []):
				var one: Dictionary = Dictionary(raw).duplicate()
				if str(one.get("school", "")) == "$school":
					one["school"] = school
				fx.append(one)
			zone["effects"] = fx
			d["zone"] = zone
		var custom := RulesUtil.clip(str(eff.get("name", "")), 24)
		if custom != "":
			d["name"] = custom
		var mult := float(ctx.get("mult", 1.0))
		if mult > 1.0:
			d["hp"] = ceili(float(d.get("hp", 1)) * mult)
		d["lifetime"] = RulesUtil.to_int(d.get("lifetime", 0), 0) + int(ctx.get("extra_turns", 0))
		var cell := _summon_cell(board, eff, d)
		if cell == RulesUtil.INVALID:
			ev.append(_reaction("Некуда поставить помощника", pl.cell))
			return
		var e := EntityState.from_def(board.new_id("ally"), tid, d, "ally", cell)
		board.add_entity(e)
		ev.append({"type": "spawn", "target": e.id, "cell": cell, "name": e.name, "kind": "ally", "from": pl.cell})
		Effects.say(e, "spawn", ev)
		Effects.enter_cell(board, e, ev)


## Номер павшего по ключу: id вида («goblin»), имя («Гоблин», «гоблина»), клетка смерти («F4»). Не нашли — последний павший.
static func corpse_index(board: BoardState, key: String) -> int:
	var k := key.strip_edges().to_lower()
	if k != "":
		var kc := RulesUtil.str_to_cell(k.to_upper())
		var ks := RulesUtil.stem(RulesUtil.norm_word(k))
		for i in range(board.corpses.size() - 1, -1, -1):
			var c: Dictionary = board.corpses[i]
			var nm := str(c.get("name", "")).to_lower()
			if str(c.get("def_id", "")) == k or nm == k or (kc != RulesUtil.INVALID and str(c.get("cell", "")) == RulesUtil.cell_to_str(kc)):
				return i
			if ks.length() >= 3 and RulesUtil.stem(RulesUtil.norm_word(nm.split(" ")[0])) == ks:
				return i
	return board.corpses.size() - 1


## Туча: прилетает над врагом, бьёт дважды (второй раз по площади) и рассеивается. Помощником не становится.
static func _storm(board: BoardState, eff: Dictionary, ctx: Dictionary, school: String, ev: Array) -> void:
	var cell := RulesUtil.str_to_cell(str(eff.get("cell", "")))
	if not board.inside(cell):
		var near := board.nearest_enemy_to(board.player().cell)
		cell = near.cell if near != null else board.player().cell
	ev.append({"type": "storm", "phase": "arrive", "cell": cell, "school": school})
	var strikes := 2 + (1 if int(ctx.get("extra_turns", 0)) > 0 else 0)
	for i in strikes:
		ev.append({"type": "zone_fx", "target": "", "at": cell, "school": school})
		Effects.apply_damage(board, {"type": "damage", "target": RulesUtil.cell_to_str(cell), "power": 2,
			"radius": 1 if i == strikes - 1 else 0, "school": school}, ctx, ev)
	ev.append({"type": "storm", "phase": "leave", "cell": cell, "school": school})


static func _summon_cell(board: BoardState, eff: Dictionary, d: Dictionary) -> Vector2i:
	var pl := board.player()
	var want := RulesUtil.str_to_cell(str(eff.get("cell", "")))
	if str(d.get("behavior", "")) == "zone" and not RulesUtil.to_bool(d.get("blocks", true), true):
		# туча прилетает к врагам и висит над клеткой
		if board.inside(want):
			return want
		var near := board.nearest_enemy_to(pl.cell)
		return near.cell if near != null else pl.cell
	if not board.inside(want):
		var near2 := board.nearest_enemy_to(pl.cell)
		want = pl.cell + (RulesUtil.sign_dir(pl.cell, near2.cell) if near2 != null else Vector2i(1, 0))
	return board.nearest_free(want)


# ---------------------------------------------------------------- стена

static func wall(board: BoardState, eff: Dictionary, ctx: Dictionary, ev: Array) -> void:
	var a := board.target_cell(str(eff.get("target", "")))
	if not board.inside(a):
		return
	var b := RulesUtil.str_to_cell(str(eff.get("cell", "")))
	if not board.inside(b):
		b = a
	var cells := RulesUtil.line_cells(a, b)
	if cells.size() > Balance.WALL_MAX_LEN:
		cells = cells.slice(0, Balance.WALL_MAX_LEN)
	var mat := str(eff.get("material", "stone"))
	var extra := int(ctx.get("extra_turns", 0))
	if mat == "fire":
		for c in cells:
			if not board.inside(c):
				continue
			if not Effects.school_hits_cell(board, c, "fire", ev):
				board.set_surface(c, "fire", 3 + extra)
				ev.append({"type": "surface_add", "cell": c, "surface": "fire", "turns": 3 + extra})
		for e in board.targets_in_cells(cells):
			Effects.enter_cell(board, e, ev)
		return
	var def_id := "wall_" + mat
	var pd: Dictionary = board.defs.get("props", {}).get(def_id, {})
	if pd.is_empty():
		return
	var placed := 0
	for c in cells:
		if not board.inside(c) or board.blocker_at(c) != null:
			continue
		var w := EntityState.from_def(board.new_id("wall"), def_id, pd, "prop", c)
		w.lifetime += extra
		board.add_entity(w)
		ev.append({"type": "spawn", "target": w.id, "cell": c, "name": w.name, "kind": "wall", "material": mat, "from": board.player().cell})
		placed += 1
	if placed == 0:
		ev.append(_reaction("Стене негде встать", a))


## Удар по стене: она трескается и рассыпается. Лёд и шипы боятся огня.
static func wall_hit(board: BoardState, w: EntityState, amount: int, school: String, ev: Array) -> void:
	if not w.is_active() or w.is_terrain():
		return
	var dmg := maxi(1, amount)
	if w.weak.has(school):
		dmg = ceili(dmg * Balance.WEAK_MULT)
	w.hp = maxi(0, w.hp - dmg)
	ev.append({"type": "damage", "target": w.id, "amount": dmg, "absorbed": 0, "school": school, "hp": w.hp, "notes": []})
	if w.hp <= 0:
		w.alive = false
		ev.append({"type": "death", "target": w.id, "material": w.material})
		if w.def_id == "wall_ice":
			board.set_surface(w.cell, "water", 2)
			ev.append({"type": "surface_add", "cell": w.cell, "surface": "water", "turns": 2})


# ---------------------------------------------------------------- предметы из воздуха

static func conjure(board: BoardState, eff: Dictionary, ctx: Dictionary, ev: Array) -> void:
	var obj_name := RulesUtil.clip(str(eff.get("name", "предмет")), 28)
	var shape := str(eff.get("shape", "box"))
	if not Balance.OBJECT_SHAPES.has(shape):
		shape = "box"
	var school := str(eff.get("school", ctx.get("school", "force")))
	if not Balance.SCHOOLS.has(school):
		school = "force"
	var center := board.target_cell(str(eff.get("target", "")))
	if not board.inside(center):
		return
	var pl := board.player()
	var icon := str(eff.get("icon", ""))
	if icon == "":
		icon = str(Balance.SHAPE_ICONS.get(shape, "📦"))
	var count := clampi(RulesUtil.to_int(eff.get("count", 1), 1), 1, Balance.CONJURE_MAX)
	if str(eff.get("mode", "throw")) == "place":
		var c := board.nearest_free(center)
		if c == RulesUtil.INVALID:
			return
		var pd: Dictionary = board.defs.get("props", {}).get("conjured", {})
		if pd.is_empty():
			return
		var o := EntityState.from_def(board.new_id("obj"), "conjured", pd, "prop", c)
		o.name = obj_name
		o.model = "icon:" + icon
		o.color = str(Balance.SCHOOL_COLORS.get(school, "#c9a64a"))
		o.lifetime += int(ctx.get("extra_turns", 0))
		board.add_entity(o)
		ev.append({"type": "spawn", "target": o.id, "cell": c, "name": o.name, "kind": "object", "shape": shape, "icon": icon, "school": school, "from": pl.cell})
		return
	ev.append({"type": "conjure", "name": obj_name, "shape": shape, "icon": icon, "school": school, "cell": center, "count": count, "from": pl.cell})
	var d := {"type": "damage", "target": str(eff.get("target", "")), "power": mini(int(eff.get("power", 2)) + count - 1, Balance.EPIC_POWER_MAX),
		"radius": int(eff.get("radius", 0)), "school": school}
	Effects.apply_damage(board, d, ctx, ev)


# ---------------------------------------------------------------- телекинез

## Швырнуть стоящий предмет в цель: удар по весу, толчок, раздавленные остаются кровавым пятном.
static func hurl(board: BoardState, eff: Dictionary, ctx: Dictionary, ev: Array) -> void:
	var prop: EntityState = board.get_entity(str(eff.get("target", "")))
	if prop == null or prop.kind != "prop" or not prop.is_active() or prop.hanging or prop.wall:
		return
	var dest := board.target_cell(str(eff.get("at", "")))
	if not board.inside(dest):
		return
	var from := prop.cell
	var mass := maxi(1, prop.mass)
	var power := mini(mass + 1, 7)
	power = ceili(float(power) * float(ctx.get("mult", 1.0)))
	var thrower := board.get_entity(str(ctx.get("caster", "")))
	if thrower != null and thrower.kind == "enemy":
		power = mini(power, Balance.ENEMY_HURL_MAX)
	ev.append({"type": "hurl", "target": prop.id, "from": from, "to": dest, "name": prop.name})
	prop.cell = dest
	var victims := board.targets_in_cells([dest])
	victims.erase(prop)
	# удар о цель или пол — предмет разлетается сразу (бочка масла и пороховая — срабатывают), потом урон
	if prop.actions.has("use") and (prop.on_hit.has("force") or prop.on_hit.has("any")):
		Effects.trigger_prop(board, prop, ev)
	if prop.is_active():
		prop.alive = false
		ev.append({"type": "remove", "target": prop.id, "material": prop.material, "break": true})
	var dir := RulesUtil.sign_dir(from, dest)
	for v in victims:
		if v.kind == "prop":
			continue
		Effects.deal_damage(board, v, power, "force", ev)
		# последнее событие урона помечаем: от тяжёлых вещей остаётся кровавое пятно
		for i in range(ev.size() - 1, -1, -1):
			if ev[i].get("type", "") == "damage" and ev[i].get("target", "") == v.id:
				ev[i]["gore"] = mass >= 3
				break
		# отбрасывает только бросок ученика; брошенное врагом бьёт, но не швыряет ученика о стену (двойной урон)
		if v.is_active() and dir != Vector2i.ZERO and not v.heavy and (thrower == null or thrower.kind != "enemy"):
			Effects.push(board, v, dir, 1 if mass < 4 else 2, ev)


# ---------------------------------------------------------------- зоны (тучи, тотемы)

## Ход зоны: туча летит к ближнему врагу и бьёт, тотем лечит своих.
static func zone_tick(board: BoardState, z: EntityState, ev: Array) -> void:
	var who := str(z.zone.get("who", "nearest_enemy"))
	var ctx := {"caster": z.id, "mult": 1.0, "extra_turns": 0, "school": z.school if z.school != "" else "force"}
	if who == "friends":
		var friends: Array = [board.player()]
		friends.append_array(board.active_allies())
		for f in friends:
			if f.is_active() and f.hp < f.max_hp and f != z:
				for raw in z.zone.get("effects", []):
					var pe: Dictionary = Dictionary(raw).duplicate()
					pe["target"] = f.id
					ev.append({"type": "zone_fx", "target": z.id, "at": f.cell, "school": ctx["school"]})
					ev.append_array(Effects.apply(board, pe, ctx))
		return
	var t := board.nearest_enemy_to(z.cell)
	if t == null:
		return
	if z.cell != t.cell:
		var from := z.cell
		z.cell = t.cell
		ev.append({"type": "move", "target": z.id, "path": [from, z.cell], "kind": "fly"})
	for raw in z.zone.get("effects", []):
		var pe2: Dictionary = Dictionary(raw).duplicate()
		pe2["target"] = t.id
		ev.append({"type": "zone_fx", "target": z.id, "at": t.cell, "school": ctx["school"]})
		ev.append_array(Effects.apply(board, pe2, ctx))


# ---------------------------------------------------------------- приказы помощникам

## Ученик отдаёт приказ помощнику: тот исполняет его в свой ход (ORDER_TURNS ходов или пока цель жива).
static func order(board: BoardState, eff: Dictionary, ev: Array) -> void:
	var a: EntityState = board.get_entity(str(eff.get("target", "")))
	if a == null or a.kind != "ally" or not a.is_active():
		return
	var mode := str(eff.get("mode", "attack"))
	if not Balance.ORDER_MODES.has(mode):
		mode = "attack"
	if a.def_id == "clone" and RulesUtil.dist(a.cell, board.player().cell) > Balance.CLONE_HEAR:
		ev.append({"type": "reaction", "text": "%s слишком далеко — не слышит" % a.name, "cell": a.cell})
		return
	var at := str(eff.get("at", ""))
	a.order = {"mode": mode, "at": at, "turns": Balance.ORDER_TURNS}
	ev.append({"type": "order", "target": a.id, "mode": mode, "at": at})


# ---------------------------------------------------------------- ближний бой ученика

## Пинок, кулак, посох или двоечка по врагу вплотную. Зачарованный (school): +1 к силе, урон стихией, после удара —
## статус стихии; пинок отбрасывает (волшебный — на 2, воздушный — на 3 и в прыжке с 2–3 клеток), тяжёлых не сдвинуть.
static func melee(board: BoardState, eff: Dictionary, ctx: Dictionary, ev: Array) -> void:
	var src: EntityState = board.get_entity(str(ctx.get("caster", board.player_id)))
	var t: EntityState = board.get_entity(str(eff.get("target", "")))
	if src == null or t == null or not t.is_active():
		return
	var mode := str(eff.get("mode", "punch"))
	if not Balance.MELEE_MODES.has(mode):
		mode = "punch"
	var sch := str(eff.get("school", ""))
	if not Balance.SCHOOLS.has(sch):
		sch = ""
	var d := RulesUtil.dist(src.cell, t.cell)
	if d > 1:
		# воздушный пинок: прыжок к врагу
		if not (mode == "kick" and sch == "wind" and d <= Balance.MELEE_LEAP):
			return
		var best := RulesUtil.INVALID
		for dd in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
			var c: Vector2i = t.cell + dd
			if board.is_free(c) and (best == RulesUtil.INVALID or RulesUtil.dist(src.cell, c) < RulesUtil.dist(src.cell, best)):
				best = c
		if best == RulesUtil.INVALID:
			return
		var from := src.cell
		src.cell = best
		ev.append({"type": "move", "target": src.id, "path": [from, best], "kind": "leap"})
	ev.append({"type": "melee", "source": src.id, "target": t.id, "mode": mode, "school": sch})
	var power := int(eff.get("power", Balance.MELEE_POWER.get(mode, 2))) + (1 if sch != "" else 0)
	power = maxi(1, ceili(float(power) * float(ctx.get("mult", 1.0))))
	var dmg_school := sch if sch != "" else "physical"
	if mode == "combo":
		# двоечка: лёгкий джеб и сильный кросс
		Effects.deal_damage(board, t, maxi(1, power - 1), dmg_school, ev)
		if t.is_active():
			Effects.deal_damage(board, t, power + 1, dmg_school, ev)
	else:
		Effects.deal_damage(board, t, power, dmg_school, ev)
	var push_n := 0
	if mode == "kick":
		push_n = 3 if sch == "wind" else (2 if sch != "" else 1)
	elif sch == "force" or sch == "wind":
		push_n = 1
	if push_n > 0 and t.is_active() and not t.heavy:
		var dir := RulesUtil.sign_dir(src.cell, t.cell)
		if dir != Vector2i.ZERO:
			Effects.push(board, t, dir, push_n, ev)
	if sch != "" and t.is_active() and Balance.MELEE_STATUS.has(sch):
		var st: Array = Balance.MELEE_STATUS[sch]
		Effects.add_status(board, t, str(st[0]), int(st[1]) + int(ctx.get("extra_turns", 0)), ev)

class_name Effects
extends RefCounted
## Исполнение эффектов и реакции мира. Возвращает только список событий;
## сцена потом проигрывает их, не меняя состояние.
##
## ctx: {"caster": id, "mult": float, "extra_turns": int, "school": String}


static func apply(board: BoardState, eff: Dictionary, ctx: Dictionary) -> Array:
	var ev: Array = []
	match str(eff.get("type", "")):
		"damage":
			_damage_effect(board, eff, ctx, ev)
		"status":
			_status_effect(board, eff, ctx, ev)
		"push":
			_push_effect(board, eff, ctx, ev)
		"surface":
			_surface_effect(board, eff, ctx, ev)
		"heal":
			_heal_effect(board, eff, ctx, ev)
		"ward":
			_ward_effect(board, eff, ctx, ev)
		"teleport":
			_teleport_effect(board, eff, ctx, ev)
		"use":
			_use_effect(board, eff, ctx, ev)
	return ev


static func _scaled(v: int, ctx: Dictionary) -> int:
	return ceili(float(v) * float(ctx.get("mult", 1.0)))


static func _area(board: BoardState, eff: Dictionary) -> Array:
	var center := board.target_cell(str(eff.get("target", "")))
	if not board.inside(center):
		return []
	return RulesUtil.cells_in_radius(center, int(eff.get("radius", 0)), board.width, board.height)


# ---------------------------------------------------------------- урон

static func _damage_effect(board: BoardState, eff: Dictionary, ctx: Dictionary, ev: Array) -> void:
	var school := str(eff.get("school", ctx.get("school", "force")))
	var power := _scaled(int(eff.get("power", 1)), ctx)
	var cells := _area(board, eff)
	if cells.is_empty():
		return
	var targets := board.targets_in_cells(cells)
	# Молния по луже бьёт всех, кто стоит в этой луже.
	if school == "lightning":
		var extra_cells: Array = []
		for c in cells:
			if board.surface_at(c) == "water":
				for wc in board.connected_surface(c, "water"):
					if not extra_cells.has(wc):
						extra_cells.append(wc)
		if not extra_cells.is_empty():
			ev.append({"type": "reaction", "text": "Разряд бежит по луже", "cell": extra_cells[0]})
			for e in board.targets_in_cells(extra_cells):
				if not targets.has(e):
					targets.append(e)
	for c in cells:
		school_hits_cell(board, c, school, ev)
	for e in targets:
		deal_damage(board, e, power, school, ev)


## Удар стихией по клетке: реакции с поверхностью на полу.
static func school_hits_cell(board: BoardState, c: Vector2i, school: String, ev: Array) -> bool:
	var s := board.surface_at(c)
	if s == "":
		return false
	match school:
		"fire":
			if s == "oil":
				var patch := board.connected_surface(c, "oil")
				for pc in patch:
					board.set_surface(pc, "fire", 2)
					ev.append({"type": "surface_add", "cell": pc, "surface": "fire", "turns": 2})
				ev.append({"type": "reaction", "text": "Масло вспыхивает — пожар расходится по пятну", "cell": c})
				for e in board.targets_in_cells(patch):
					if e.is_creature():
						add_status(board, e, "burning", 2, ev)
				return true
			if s == "water":
				board.set_surface(c, "fog", 2)
				ev.append({"type": "surface_add", "cell": c, "surface": "fog", "turns": 2})
				ev.append({"type": "reaction", "text": "Огонь шипит по воде — поднимается пар", "cell": c})
				return true
			if s == "ice":
				board.set_surface(c, "water", Balance.SURFACE_BASE_TURNS)
				ev.append({"type": "surface_add", "cell": c, "surface": "water", "turns": Balance.SURFACE_BASE_TURNS})
				ev.append({"type": "reaction", "text": "Лёд тает в лужу", "cell": c})
				return true
		"frost":
			if s == "water":
				board.set_surface(c, "ice", Balance.SURFACE_BASE_TURNS)
				ev.append({"type": "surface_add", "cell": c, "surface": "ice", "turns": Balance.SURFACE_BASE_TURNS})
				ev.append({"type": "reaction", "text": "Лужа схватывается льдом", "cell": c})
				return true
		"water":
			if s == "fire":
				board.clear_surface(c)
				ev.append({"type": "surface_remove", "cell": c, "surface": "fire"})
				ev.append({"type": "reaction", "text": "Вода гасит пламя", "cell": c})
				return false
		"wind":
			if s == "fog":
				board.clear_surface(c)
				ev.append({"type": "surface_remove", "cell": c, "surface": "fog"})
				ev.append({"type": "reaction", "text": "Ветер разгоняет туман", "cell": c})
				return false
	return false


## Урон по фишке с реакциями статусов, слабостями, меткой и щитом.
static func deal_damage(board: BoardState, e: EntityState, amount: int, school: String, ev: Array) -> void:
	if e == null or not e.is_active():
		return
	if e.kind == "prop":
		prop_hit(board, e, school, ev)
		return
	var dmg := amount
	var notes: Array = []
	if school == "lightning" and e.has_status("wet"):
		dmg += Balance.WET_LIGHTNING_BONUS
		notes.append("мокрый — разряд")
		add_status(board, e, "stunned", 1, ev)
	if school == "frost" and e.has_status("wet"):
		remove_status(e, "wet", "freeze", ev)
		add_status(board, e, "frozen", 1, ev)
		notes.append("вода замерзает")
	if (school == "force" or school == "earth") and e.has_status("frozen"):
		dmg += Balance.SHATTER_BONUS
		remove_status(e, "frozen", "shatter", ev)
		notes.append("лёд раскалывается")
	if school == "fire" and e.has_status("oiled"):
		dmg += Balance.OIL_FIRE_BONUS
		remove_status(e, "oiled", "ignite", ev)
		add_status(board, e, "burning", 2, ev)
		notes.append("масло вспыхивает")
	if school == "fire" and e.has_status("frozen"):
		remove_status(e, "frozen", "thaw", ev)
		notes.append("лёд тает")
	if school == "water":
		add_status(board, e, "wet", Balance.SURFACE_STATUS_TURNS, ev)
	if e.weak.has(school):
		dmg = ceili(dmg * Balance.WEAK_MULT)
		notes.append("слабость")
	elif e.resist.has(school):
		dmg = floori(dmg * Balance.RESIST_MULT)
		notes.append("устойчивость")
	if e.has_status("marked") and dmg > 0:
		dmg += Balance.MARKED_BONUS
		notes.append("метка")
	var absorbed := mini(e.ward, dmg)
	e.ward -= absorbed
	dmg -= absorbed
	e.hp -= dmg
	ev.append({"type": "damage", "target": e.id, "amount": dmg, "absorbed": absorbed, "school": school, "hp": e.hp, "notes": notes})
	if dmg > 0 and e.has_status("asleep"):
		remove_status(e, "asleep", "wake", ev)
	if e.hp <= 0:
		e.hp = 0
		e.alive = false
		ev.append({"type": "death", "target": e.id})
		_on_death(board, e, ev)


## Посмертный эффект существа на его клетке (например, клякса растекается маслом).
static func _on_death(board: BoardState, e: EntityState, ev: Array) -> void:
	if e.on_death.is_empty():
		return
	var eff: Dictionary = e.on_death.duplicate()
	eff["target"] = RulesUtil.cell_to_str(e.cell)
	ev.append({"type": "reaction", "text": str(eff.get("text", e.name + " оставляет след")), "cell": e.cell})
	ev.append_array(apply(board, eff, {"caster": e.id, "mult": 1.0, "extra_turns": 0, "school": str(eff.get("school", "force"))}))


## Удар по предмету: если стихия подходит — предмет срабатывает и ломается.
static func prop_hit(board: BoardState, prop: EntityState, school: String, ev: Array) -> void:
	if not prop.is_active() or prop.hanging:
		return
	if prop.on_hit.has(school) or prop.on_hit.has("any"):
		trigger_prop(board, prop, ev)
		if school == "fire":
			for c in RulesUtil.cells_in_radius(prop.cell, 1, board.width, board.height):
				school_hits_cell(board, c, "fire", ev)


## Действие предмета: его эффекты бьют по клетке, где он стоит или висит.
static func trigger_prop(board: BoardState, prop: EntityState, ev: Array) -> void:
	if not prop.is_active():
		return
	var action: Dictionary = prop.actions.get("use", {})
	var consume := RulesUtil.to_bool(action.get("consume", true), true)
	ev.append({"type": "prop_use", "target": prop.id, "text": str(action.get("text", prop.name + " срабатывает"))})
	if consume:
		prop.alive = false
		ev.append({"type": "remove", "target": prop.id})
	var here := RulesUtil.cell_to_str(prop.cell)
	for raw in action.get("effects", []):
		var pe: Dictionary = Dictionary(raw).duplicate()
		pe["target"] = here
		var sub := apply(board, pe, {"caster": prop.id, "mult": 1.0, "extra_turns": 0, "school": str(pe.get("school", "force"))})
		ev.append_array(sub)


# ---------------------------------------------------------------- статусы

static func add_status(board: BoardState, e: EntityState, status: String, turns: int, ev: Array) -> void:
	if not e.is_active() or not e.is_creature() or turns <= 0:
		return
	if e.immune.has(status):
		ev.append({"type": "immune", "target": e.id, "status": status})
		return
	if status == "burning" and e.has_status("wet"):
		remove_status(e, "wet", "steam", ev)
		ev.append({"type": "reaction", "text": "Мокрая цель шипит, но не горит", "cell": e.cell})
		return
	if status == "burning" and e.has_status("frozen"):
		remove_status(e, "frozen", "thaw", ev)
		return
	if status == "wet" or status == "frozen":
		if e.has_status("burning"):
			remove_status(e, "burning", "doused", ev)
	var cur := int(e.statuses.get(status, 0))
	e.statuses[status] = maxi(cur, turns)
	ev.append({"type": "status_add", "target": e.id, "status": status, "turns": e.statuses[status]})


static func remove_status(e: EntityState, status: String, reason: String, ev: Array) -> void:
	if e.statuses.has(status):
		e.statuses.erase(status)
		ev.append({"type": "status_remove", "target": e.id, "status": status, "reason": reason})


static func _status_effect(board: BoardState, eff: Dictionary, ctx: Dictionary, ev: Array) -> void:
	var status := str(eff.get("status", ""))
	var turns := int(eff.get("turns", 1)) + int(ctx.get("extra_turns", 0))
	for e in board.targets_in_cells(_area(board, eff)):
		if e.is_creature():
			add_status(board, e, status, turns, ev)


# ---------------------------------------------------------------- движение

static func _push_effect(board: BoardState, eff: Dictionary, ctx: Dictionary, ev: Array) -> void:
	var target: EntityState = board.get_entity(str(eff.get("target", "")))
	var caster: EntityState = board.get_entity(str(ctx.get("caster", board.player_id)))
	if target == null or caster == null or not target.is_active() or not target.is_creature():
		return
	var dir := RulesUtil.sign_dir(caster.cell, target.cell)
	if dir == Vector2i.ZERO:
		return
	var distance := _scaled(int(eff.get("distance", 1)), ctx)
	if target.heavy:
		distance = maxi(0, distance - 1)
		if distance == 0:
			ev.append({"type": "reaction", "text": target.name + " слишком тяжёл и не сдвинулся", "cell": target.cell})
			return
	push(board, target, dir, distance, ev)


## Толчок по направлению: удар о стену или предмет — урон за каждую непройденную клетку.
static func push(board: BoardState, target: EntityState, dir: Vector2i, distance: int, ev: Array) -> void:
	var path: Array = [target.cell]
	var moved := 0
	var obstacle: EntityState = null
	var hit_wall := false
	while moved < distance:
		var next: Vector2i = target.cell + dir
		if not board.inside(next):
			hit_wall = true
			break
		var b := board.blocker_at(next)
		if b != null:
			obstacle = b
			break
		target.cell = next
		path.append(next)
		moved += 1
	if path.size() > 1:
		ev.append({"type": "move", "target": target.id, "path": path, "kind": "push"})
		enter_cell(board, target, ev)
	var remaining := distance - moved
	if remaining > 0 and (hit_wall or obstacle != null):
		var what := "стену" if hit_wall else obstacle.name
		ev.append({"type": "reaction", "text": "%s врезается в %s" % [target.name, what.to_lower() if hit_wall else what], "cell": target.cell})
		deal_damage(board, target, remaining * Balance.PUSH_WALL_DAMAGE, "physical", ev)
		if obstacle != null and obstacle.kind == "prop":
			if obstacle.on_hit.has("force") or obstacle.on_hit.has("any"):
				trigger_prop(board, obstacle, ev)


static func _teleport_effect(board: BoardState, eff: Dictionary, _ctx: Dictionary, ev: Array) -> void:
	var target: EntityState = board.get_entity(str(eff.get("target", "")))
	if target == null or not target.is_active() or not target.is_creature():
		return
	var dest := RulesUtil.str_to_cell(str(eff.get("cell", "")))
	if not board.inside(dest):
		return
	dest = board.nearest_free(dest)
	if dest == RulesUtil.INVALID or dest == target.cell:
		return
	var from := target.cell
	target.cell = dest
	ev.append({"type": "move", "target": target.id, "path": [from, dest], "kind": "teleport"})
	enter_cell(board, target, ev)


## Существо встало на клетку: поверхность накладывает свой статус.
static func enter_cell(board: BoardState, e: EntityState, ev: Array) -> void:
	if not e.is_active() or not e.is_creature():
		return
	var s := board.surface_at(e.cell)
	# Туман прячет ученика, а не слепит его: стрелки по нему промахиваются (EnemyAI._shoot).
	if s == "fog" and e.kind == "player":
		return
	if s != "" and Balance.SURFACE_STATUS.has(s):
		var turns := 1 if s == "ice" or s == "fog" else Balance.SURFACE_STATUS_TURNS
		add_status(board, e, Balance.SURFACE_STATUS[s], turns, ev)


# ---------------------------------------------------------------- поверхности

static func _surface_effect(board: BoardState, eff: Dictionary, ctx: Dictionary, ev: Array) -> void:
	var surface := str(eff.get("surface", ""))
	if not Balance.SURFACES.has(surface):
		return
	var turns := int(eff.get("turns", Balance.SURFACE_BASE_TURNS)) + int(ctx.get("extra_turns", 0))
	var cells := _area(board, eff)
	for c in cells:
		var handled := false
		if Balance.SURFACE_SCHOOL.has(surface):
			handled = school_hits_cell(board, c, Balance.SURFACE_SCHOOL[surface], ev)
		if not handled:
			board.set_surface(c, surface, turns)
			ev.append({"type": "surface_add", "cell": c, "surface": surface, "turns": turns})
	for e in board.targets_in_cells(cells):
		enter_cell(board, e, ev)


# ---------------------------------------------------------------- лечение, щит, предметы

static func _heal_effect(board: BoardState, eff: Dictionary, ctx: Dictionary, ev: Array) -> void:
	var e: EntityState = board.get_entity(str(eff.get("target", board.player_id)))
	if e == null or not e.is_active() or not e.is_creature():
		return
	var amount := mini(_scaled(int(eff.get("power", 1)), ctx), e.max_hp - e.hp)
	e.hp += amount
	ev.append({"type": "heal", "target": e.id, "amount": amount, "hp": e.hp})


static func _ward_effect(board: BoardState, eff: Dictionary, ctx: Dictionary, ev: Array) -> void:
	var e: EntityState = board.get_entity(str(eff.get("target", board.player_id)))
	if e == null or not e.is_active() or not e.is_creature():
		return
	var amount := 2 * _scaled(int(eff.get("power", 1)), ctx)
	e.ward += amount
	ev.append({"type": "ward", "target": e.id, "amount": amount, "ward": e.ward})


static func _use_effect(board: BoardState, eff: Dictionary, _ctx: Dictionary, ev: Array) -> void:
	var prop: EntityState = board.get_entity(str(eff.get("target", "")))
	if prop == null or prop.kind != "prop" or not prop.is_active():
		return
	trigger_prop(board, prop, ev)


# ---------------------------------------------------------------- начало и конец хода

## Начало хода существа: горение жжёт, поверхность под ногами действует.
static func start_of_turn(board: BoardState, e: EntityState) -> Array:
	var ev: Array = []
	if not e.is_active():
		return ev
	enter_cell(board, e, ev)
	if e.has_status("burning") and e.is_active():
		ev.append({"type": "reaction", "text": e.name + " горит", "cell": e.cell})
		deal_damage(board, e, Balance.BURNING_TICK, "burn_tick", ev)
	return ev


## Конец хода существа: статусы тикают.
static func end_of_turn(_board: BoardState, e: EntityState) -> Array:
	var ev: Array = []
	for s in e.statuses.keys():
		e.statuses[s] = int(e.statuses[s]) - 1
		if int(e.statuses[s]) <= 0:
			e.statuses.erase(s)
			ev.append({"type": "status_remove", "target": e.id, "status": s, "reason": "expired"})
	return ev


## Конец раунда: поверхности высыхают и гаснут.
static func end_of_round(board: BoardState) -> Array:
	var ev: Array = []
	for c in board.surfaces.keys():
		board.surfaces[c]["turns"] = int(board.surfaces[c]["turns"]) - 1
		if int(board.surfaces[c]["turns"]) <= 0:
			var t := str(board.surfaces[c]["type"])
			board.surfaces.erase(c)
			ev.append({"type": "surface_remove", "cell": c, "surface": t})
	return ev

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
		"summon":
			EffectsExt.summon(board, eff, ctx, ev)
		"wall":
			EffectsExt.wall(board, eff, ctx, ev)
		"conjure":
			EffectsExt.conjure(board, eff, ctx, ev)
		"hurl":
			EffectsExt.hurl(board, eff, ctx, ev)
		"order":
			EffectsExt.order(board, eff, ev)
		"melee":
			EffectsExt.melee(board, eff, ctx, ev)
		"explode":
			var c := board.target_cell(str(eff.get("target", "")))
			if board.inside(c):
				explode(board, c, int(eff.get("radius", 1)), _scaled(int(eff.get("power", 3)), ctx), ev)
	return ev


## Урон по области — тот же, что у заклинания damage; нужен призванным предметам.
static func apply_damage(board: BoardState, eff: Dictionary, ctx: Dictionary, ev: Array) -> void:
	_damage_effect(board, eff, ctx, ev)


static func _scaled(v: int, ctx: Dictionary) -> int:
	return ceili(float(v) * float(ctx.get("mult", 1.0)))


static func _area(board: BoardState, eff: Dictionary) -> Array:
	var center := board.target_cell(str(eff.get("target", "")))
	if not board.inside(center):
		return []
	if int(eff.get("cross", 0)) > 0:
		return cross_cells(board, center, int(eff["cross"]))
	return RulesUtil.cells_in_radius(center, int(eff.get("radius", 0)), board.width, board.height)


## Крест: клетка цели и лучи в четыре стороны; луч обрывается о высокую стену.
static func cross_cells(board: BoardState, center: Vector2i, arm: int) -> Array:
	var out: Array = [center]
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		for k in range(1, arm + 1):
			var c: Vector2i = center + d * k
			if not board.inside(c) or not board.line_clear(center, c) or _high_wall(board, c):
				break
			out.append(c)
	return out


static func _high_wall(board: BoardState, c: Vector2i) -> bool:
	var t: EntityState = board.terrain.get(c)
	return t != null and t.def_id == "terrain_wall"


## Пробивание: клетки за целью по линии «колдун → цель», до len клеток или до высокой стены.
static func pierce_cells(board: BoardState, from: Vector2i, center: Vector2i, length: int) -> Array:
	var out: Array = []
	var dv := center - from
	if dv == Vector2i.ZERO:
		return out
	var far := center + dv * (length + 2)
	var line := RulesUtil.line_cells(from, far)
	var past := false
	for c in line:
		if c == center:
			past = true
			continue
		if not past:
			continue
		if not board.inside(c) or _high_wall(board, c) or not board.line_clear(center, c):
			break
		out.append(c)
		if out.size() >= length:
			break
	return out


# ---------------------------------------------------------------- урон

static func _damage_effect(board: BoardState, eff: Dictionary, ctx: Dictionary, ev: Array) -> void:
	var school := str(eff.get("school", ctx.get("school", "force")))
	var power := _scaled(int(eff.get("power", 1)), ctx)
	if school == "blast" and int(eff.get("cross", 0)) == 0:
		var bc := board.target_cell(str(eff.get("target", "")))
		if board.inside(bc):
			explode(board, bc, maxi(1, int(eff.get("radius", 1))), power, ev)
		return
	var cells := _area(board, eff)
	if cells.is_empty():
		return
	var targets := board.targets_in_cells(cells)
	# Молния по луже бьёт всех, кто стоит в этой луже.
	if school == "lightning":
		var extra_cells: Array = []
		for c in cells:
			var conductive := board.surface_at(c)
			if conductive in ["water", "mud", "bog"]:
				for wc in board.connected_surface(c, conductive):
					if not extra_cells.has(wc):
						extra_cells.append(wc)
		if not extra_cells.is_empty():
			ev.append({"type": "reaction", "text": "Разряд бежит по луже", "cell": extra_cells[0]})
			for e in board.targets_in_cells(extra_cells):
				if not targets.has(e):
					targets.append(e)
	for c in cells:
		school_hits_cell(board, c, school, ev)
	var caster: EntityState = board.get_entity(str(ctx.get("caster", board.player_id)))
	for e in targets:
		var was_wet: bool = e.has_status("wet")
		deal_damage(board, e, power, school, ev)
		if e.is_active() and e.is_creature():
			_school_aftermath(board, e, caster, power, school, was_wet, ev)
	# насквозь: снаряд летит дальше и ранит стоящих в линию за целью, каждого слабее на 1
	if int(eff.get("pierce", 0)) > 0 and caster != null:
		var p2 := power
		for c in pierce_cells(board, caster.cell, board.target_cell(str(eff.get("target", ""))), int(eff["pierce"])):
			for e in board.targets_in_cells([c]):
				if e.is_terrain() or e == caster or targets.has(e) or not e.is_creature():
					continue
				p2 = maxi(1, p2 - 1)
				ev.append({"type": "reaction", "text": "Насквозь — и дальше, в " + e.name, "cell": c})
				deal_damage(board, e, p2, school, ev)


## Что стихия делает с выжившей целью помимо урона: ветер сдувает, земля мешает идти, природа опутывает.
static func _school_aftermath(board: BoardState, e: EntityState, caster: EntityState, power: int, school: String, was_wet: bool, ev: Array) -> void:
	match school:
		"wind":
			if caster != null and caster.cell != e.cell and not e.heavy:
				var dir := RulesUtil.sign_dir(caster.cell, e.cell)
				if dir != Vector2i.ZERO:
					ev.append({"type": "reaction", "text": "Порыв сдувает " + e.name, "cell": e.cell})
					push(board, e, dir, 1, ev)
		"earth":
			if was_wet and board.surface_at(e.cell) == "":
				board.set_surface(e.cell, "mud", Balance.SURFACE_BASE_TURNS)
				ev.append({"type": "surface_add", "cell": e.cell, "surface": "mud", "turns": Balance.SURFACE_BASE_TURNS})
				ev.append({"type": "reaction", "text": "Мокрая земля — получилась грязь", "cell": e.cell})
			elif power >= 3 and not e.heavy:
				add_status(board, e, "slowed", 1, ev)
		"nature":
			var s := board.surface_at(e.cell)
			if s == "water" or s == "mud":
				board.set_surface(e.cell, "vines", Balance.SURFACE_BASE_TURNS)
				ev.append({"type": "surface_add", "cell": e.cell, "surface": "vines", "turns": Balance.SURFACE_BASE_TURNS})
				ev.append({"type": "reaction", "text": "Лианы пробиваются сквозь влажную землю", "cell": e.cell})
			if power >= 3:
				add_status(board, e, "rooted", 1, ev)
		"light":
			if e.tags.has("нежить") and power >= 2:
				add_status(board, e, "blinded", 1, ev)


## Удар стихией по клетке: реакции с поверхностью на полу.
static func school_hits_cell(board: BoardState, c: Vector2i, school: String, ev: Array) -> bool:
	var s := board.surface_at(c)
	if s == "":
		return false
	match school:
		"fire":
			if s == "oil" or s == "vines" or s == "slime":
				var patch := board.connected_surface(c, s)
				for pc in patch:
					board.set_surface(pc, "fire", 2)
					ev.append({"type": "surface_add", "cell": pc, "surface": "fire", "turns": 2})
				ev.append({"type": "reaction", "text": {"oil": "Масло вспыхивает — пожар расходится по пятну", "slime": "Чёрная слизь горит, как чернила"}.get(s, "Сухие лианы вспыхивают разом"), "cell": c})
				for e in board.targets_in_cells(patch):
					if e.is_creature():
						add_status(board, e, "burning", 2, ev)
				return true
			if s == "poison":
				var gas := board.connected_surface(c, "poison")
				for pc in gas:
					board.set_surface(pc, "fire", 2)
					ev.append({"type": "surface_add", "cell": pc, "surface": "fire", "turns": 2})
				ev.append({"type": "reaction", "text": "Ядовитый газ взрывается!", "cell": c})
				for e in board.targets_in_cells(gas):
					if e.is_creature():
						deal_damage(board, e, 2, "fire", ev)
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
			if s == "mud":
				board.clear_surface(c)
				ev.append({"type": "surface_remove", "cell": c, "surface": "mud"})
				ev.append({"type": "reaction", "text": "Грязь запекается в корку", "cell": c})
				return false
			if s == "bog":
				board.set_surface(c, "mud", Balance.SURFACE_BASE_TURNS)
				ev.append({"type": "surface_add", "cell": c, "surface": "mud", "turns": Balance.SURFACE_BASE_TURNS})
				ev.append({"type": "reaction", "text": "Трясина подсыхает в грязь", "cell": c})
				return true
		"frost":
			if s == "water" or s == "mud" or s == "bog":
				board.set_surface(c, "ice", Balance.SURFACE_BASE_TURNS)
				ev.append({"type": "surface_add", "cell": c, "surface": "ice", "turns": Balance.SURFACE_BASE_TURNS})
				ev.append({"type": "reaction", "text": "Лужа схватывается льдом" if s == "water" else "Грязь смерзается", "cell": c})
				return true
			if s == "lava":
				board.clear_surface(c)
				ev.append({"type": "surface_remove", "cell": c, "surface": "lava"})
				ev.append({"type": "reaction", "text": "Лава застывает чёрным камнем", "cell": c})
				return false
		"water":
			if s == "fire":
				board.clear_surface(c)
				ev.append({"type": "surface_remove", "cell": c, "surface": "fire"})
				ev.append({"type": "reaction", "text": "Вода гасит пламя", "cell": c})
				return false
			if s == "lava":
				board.set_surface(c, "fog", 2)
				ev.append({"type": "surface_add", "cell": c, "surface": "fog", "turns": 2})
				ev.append({"type": "reaction", "text": "Лава шипит и застывает, поднимается пар", "cell": c})
				return true
			if s == "poison":
				board.clear_surface(c)
				ev.append({"type": "surface_remove", "cell": c, "surface": "poison"})
				ev.append({"type": "reaction", "text": "Вода смывает ядовитый газ", "cell": c})
				return false
		"earth":
			if s == "fire":
				board.clear_surface(c)
				ev.append({"type": "surface_remove", "cell": c, "surface": "fire"})
				ev.append({"type": "reaction", "text": "Земля засыпает пламя", "cell": c})
				return false
			if s == "water":
				board.set_surface(c, "mud", Balance.SURFACE_BASE_TURNS)
				ev.append({"type": "surface_add", "cell": c, "surface": "mud", "turns": Balance.SURFACE_BASE_TURNS})
				ev.append({"type": "reaction", "text": "Земля и вода — липкая грязь", "cell": c})
				return true
		"nature":
			if s == "water" or s == "mud":
				board.set_surface(c, "vines", Balance.SURFACE_BASE_TURNS)
				ev.append({"type": "surface_add", "cell": c, "surface": "vines", "turns": Balance.SURFACE_BASE_TURNS})
				ev.append({"type": "reaction", "text": "Лианы прорастают из влаги", "cell": c})
				return true
		"wind":
			if s == "fog" or s == "poison":
				board.clear_surface(c)
				ev.append({"type": "surface_remove", "cell": c, "surface": s})
				ev.append({"type": "reaction", "text": "Ветер разгоняет " + ("туман" if s == "fog" else "ядовитый газ"), "cell": c})
				return false
			if s == "fire":
				# ветер раздувает пламя на соседние клетки
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var n: Vector2i = c + d
					if not board.inside(n) or board.surface_at(n) != "":
						continue
					var blocker := board.blocker_at(n)
					if blocker != null and not blocker.is_creature():
						continue
					board.set_surface(n, "fire", 2)
					ev.append({"type": "surface_add", "cell": n, "surface": "fire", "turns": 2})
					for e in board.entities_at(n):
						if e.is_creature():
							add_status(board, e, "burning", 2, ev)
				ev.append({"type": "reaction", "text": "Ветер раздувает пламя", "cell": c})
				return true
	return false


## Урон по фишке с реакциями статусов, слабостями, меткой и щитом.
static func deal_damage(board: BoardState, e: EntityState, amount: int, school: String, ev: Array) -> void:
	if e == null or not e.is_active():
		return
	if e.kind == "prop":
		if e.wall:
			EffectsExt.wall_hit(board, e, amount, school, ev)
		else:
			prop_hit(board, e, school, ev)
		return
	if not e.link_ids.is_empty():
		var living: Array = []
		for id in e.link_ids:
			var o: EntityState = board.get_entity(str(id))
			if o != null and o.is_active():
				living.append(o)
		if not living.is_empty():
			# связанный босс не получает урона: его поровну делят те, с кем он связан (округление вверх — остаток не теряется)
			var share := share_of(amount, living.size())
			var ids: Array = []
			for o in living:
				ids.append(o.id)
			ev.append({"type": "link_absorb", "target": e.id, "amount": amount, "share": share, "targets": ids})
			if e.kind == "enemy" and not e.alerted:
				alert(board, e, ev)
			if amount > 0 and int(e.cooldowns.get("absorb_line", 0)) <= 0 and e.lines.has("absorb"):
				# весь урон ушёл по связи: босс раскидывает руки и глумится (не чаще раза в несколько ходов)
				e.cooldowns["absorb_line"] = Balance.ABSORB_LINE_COOLDOWN
				ev.append({"type": "tpose", "target": e.id})
				say(e, "absorb", ev)
			for o2 in living:
				deal_damage(board, o2, share, school, ev)
			return
		e.link_ids = []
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
	if e.kind == "enemy" and not e.alerted and e.hp > 0:
		alert(board, e, ev)  # удар будит и разворачивает врага
	if dmg > 0 and e.has_status("asleep"):
		remove_status(e, "asleep", "wake", ev)
	if e.hp <= 0:
		e.hp = 0
		e.alive = false
		# последние слова — одна короткая реплика вида death (если есть), дальше мёртвые не говорят
		if e.kind == "enemy" and not Speech.is_mute(e) and not Array(e.lines.get("death", [])).is_empty():
			ev.append({"type": "say", "target": e.id, "kind": "death", "text": str(RulesUtil.pick(e.lines["death"], e.id))})
		ev.append({"type": "death", "target": e.id, "gore": dmg >= 4 or school in ["force", "physical", "earth"] and dmg >= 3, "cry": Speech.cry(e)})
		_unlink(board, e, ev)
		if e.kind == "enemy":
			var drop := Items.loot_for(board, e)
			if drop != "":
				board.loot.append(drop)
				ev.append({"type": "loot", "item": drop, "cell": e.cell})
			if e.traits.has("key") and not board.key_dropped:
				board.key_dropped = true   # ключ от двери — дверь откроется
				board.loot.append("key")
				ev.append({"type": "loot", "item": "key", "cell": e.cell})
			board.corpses.append({"def_id": e.def_id, "name": e.name, "model": e.model, "color": e.color, "max_hp": e.max_hp,
				"damage": e.damage, "behavior": e.behavior, "range": e.attack_range, "speed": e.speed, "art": e.art,
				"cell": RulesUtil.cell_to_str(e.cell), "mesh": e.mesh, "mesh_h": e.mesh_h, "mesh_yaw": e.mesh_yaw, "mesh_pose": e.mesh_pose, "walk_amp": e.walk_amp, "weapon": e.weapon})
		_on_death(board, e, ev)
	elif e.kind == "player":
		# Ученик: «мало здоровья» — один раз, когда здоровье падает до трети; иначе изредка «ранен»
		if e.hp <= e.max_hp / 3 and e.hp + dmg > e.max_hp / 3:
			say(e, "low", ev)
		elif dmg >= 3 and board.rng.randf() < Balance.STUDENT_HURT_LINE_CHANCE:
			say(e, "hurt", ev)
	elif dmg >= 3:
		say(e, "hurt", ev)


## След за существом с чертой «trail» (чёрная слизь): клетки, с которых оно ушло, покрываются слизью.
static func leave_trail(board: BoardState, e: EntityState, path: Array, ev: Array) -> void:
	if not e.traits.has("trail") or path.size() < 2:
		return
	var cells: Array = path.slice(0, path.size() - 1)
	cells = cells.slice(maxi(0, cells.size() - Balance.TRAIL_CELLS))
	for c in cells:
		var s := board.surface_at(c)
		if s in ["fire", "lava", "water", "ice"]:
			continue
		if s != "slime":
			board.set_surface(c, "slime", Balance.TRAIL_TURNS)
			ev.append({"type": "surface_add", "cell": c, "surface": "slime", "turns": Balance.TRAIL_TURNS})
		else:
			board.surfaces[c]["turns"] = Balance.TRAIL_TURNS


## Доля урона каждому связанному: поровну, с округлением вверх (сумма не меньше исходного урона).
static func share_of(amount: int, n: int) -> int:
	return ceili(float(amount) / float(maxi(1, n)))


## Враг заметил ученика: событие «!» и крик своим поблизости.
static func alert(board: BoardState, e: EntityState, ev: Array, shout: bool = true) -> void:
	if e == null or e.alerted or e.kind != "enemy" or not e.is_active():
		return
	e.alerted = true
	ev.append({"type": "alert", "target": e.id})
	if shout:
		say(e, "alert", ev)  # заметивший кричит коротко: «Вон он!»
		for o in board.active_enemies():
			if not o.alerted and RulesUtil.dist(o.cell, e.cell) <= Balance.ALERT_SHOUT:
				alert(board, o, ev, false)


## Погиб тот, к кому привязан босс: когда не остаётся никого, связь рвётся и босс уязвим.
static func _unlink(board: BoardState, dead: EntityState, ev: Array) -> void:
	for b in board.movers():
		if b.link_ids.has(dead.id):
			b.link_ids.erase(dead.id)
			var left := false
			for id in b.link_ids:
				var o: EntityState = board.get_entity(str(id))
				if o != null and o.is_active():
					left = true
			if not left:
				b.link_ids = []
				ev.append({"type": "link_break", "target": b.id})
				ev.append({"type": "reaction", "text": "Связь оборвана — %s уязвим!" % b.name, "cell": b.cell})
				# все, кем он прикрывался, пали: босс напуган, спесь слетает — больше не глумится
				say(b, "fear", ev)
				b.lines.erase("taunt")
				b.lines.erase("absorb")
				b.abilities.erase("link")


## Реплика существа (озвучка и пузырёк над фишкой): kind = hurt / spawn / taunt.
## Мёртвые и сбежавшие молчат; бессловесные (voice.mute) вместо слов издают звук (событие cry).
static func say(e: EntityState, kind: String, ev: Array) -> void:
	if e == null or not e.is_active() or kind == "death":
		return
	if Speech.is_mute(e):
		ev.append({"type": "cry", "target": e.id, "cry": Speech.cry(e), "kind": kind})
		return
	var list: Array = e.lines.get(kind, [])
	if list.is_empty():
		return
	ev.append({"type": "say", "target": e.id, "kind": kind, "text": str(RulesUtil.pick(list, e.id + str(e.hp) + kind))})


## Посмертный эффект существа на его клетке (например, клякса растекается маслом).
static func _on_death(board: BoardState, e: EntityState, ev: Array) -> void:
	if e.on_death.is_empty():
		return
	var eff: Dictionary = e.on_death.duplicate()
	eff["target"] = RulesUtil.cell_to_str(e.cell)
	ev.append({"type": "reaction", "text": str(eff.get("text", e.name + " оставляет след")), "cell": e.cell})
	ev.append_array(apply(board, eff, {"caster": e.id, "mult": 1.0, "extra_turns": 0, "school": str(eff.get("school", "force"))}))


## Глубина текущей цепочки взрывов (бочка подрывает бочку).
static var _chain := 0


## Взрыв в клетке: вспышка и звук, урон всем в радиусе (ученику тоже), отбрасывание, лёгкие предметы ломаются,
## пороховые бочки рядом взрываются цепочкой (не длиннее EXPLODE_CHAIN_MAX), масло и лианы вспыхивают.
static func explode(board: BoardState, center: Vector2i, radius: int, power: int, ev: Array) -> void:
	radius = clampi(radius, 1, Balance.EPIC_RADIUS_MAX)
	ev.append({"type": "explosion", "cell": center, "radius": radius, "power": power})
	_chain += 1
	var cells: Array = []
	for c in RulesUtil.cells_in_radius(center, radius, board.width, board.height):
		if c == center or board.line_clear(center, c) and not _high_wall(board, c):
			cells.append(c)
	var later: Array = []   # пороховые бочки рядом — после основного удара
	for c in cells:
		school_hits_cell(board, c, "fire", ev)
		var ring := maxi(absi(c.x - center.x), absi(c.y - center.y))
		var p := maxi(1, power - ring)
		for e in board.targets_in_cells([c]):
			if not e.is_active() or e.is_terrain():
				continue
			if e.kind == "prop":
				if e.hanging or e.wall:
					continue
				if e.on_hit.has("blast"):
					later.append(e)
				elif e.mass > 0 and e.mass <= Balance.EXPLODE_BREAK_MASS:
					if e.actions.has("use") and (e.on_hit.has("fire") or e.on_hit.has("force")):
						trigger_prop(board, e, ev)   # бочка масла лопается — масло, и оно тут же вспыхивает
						school_hits_cell(board, e.cell, "fire", ev)
					else:
						e.alive = false
						ev.append({"type": "remove", "target": e.id, "material": e.material, "break": true})
				continue
			var pe := p
			if e.kind == "player" and board.mod("blast_safe") > 0:
				pe = ceili(p / 2.0)   # «Закалка»
			deal_damage(board, e, pe, "blast", ev)
			if e.is_active() and e.is_creature() and not e.heavy and c != center:
				push(board, e, RulesUtil.sign_dir(center, c), Balance.EXPLODE_PUSH, ev)
	for b in later:
		if not b.is_active():
			continue
		if _chain >= Balance.EXPLODE_CHAIN_MAX:
			b.alive = false   # цепочка оборвалась: бочка просто разлетается
			ev.append({"type": "remove", "target": b.id, "material": b.material, "break": true})
			continue
		ev.append({"type": "reaction", "text": b.name + " детонирует", "cell": b.cell})
		trigger_prop(board, b, ev)
	_chain -= 1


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
	ev.append({"type": "prop_use", "target": prop.id, "text": str(action.get("text", prop.name + " срабатывает")), "material": prop.material})
	if consume:
		prop.alive = false
		ev.append({"type": "remove", "target": prop.id, "material": prop.material, "break": true})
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
		# имя препятствия стоит в именительном падеже («Каменная стена»), поэтому не склоняем его: «налетает на «…»»
		var txt := "%s врезается в стену" % target.name
		if obstacle != null and not obstacle.wall:
			txt = "%s налетает на «%s»" % [target.name, obstacle.name]
		ev.append({"type": "reaction", "text": txt, "cell": target.cell, "wall": true})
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
		var turns := 1 if s in ["ice", "fog", "mud", "vines"] else Balance.SURFACE_STATUS_TURNS
		if s == "bog":
			if e.heavy:
				turns = 1   # тяжёлые (голем, огр) вязнут ненадолго
			else:
				turns = Balance.BOG_ROOT_TURNS
			ev.append({"type": "reaction", "text": e.name + " увязает в трясине", "cell": e.cell})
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
	for bad in ["poisoned", "bleeding", "burning"]:
		remove_status(e, bad, "cleanse", ev)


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
	if e.has_status("poisoned") and e.is_active():
		ev.append({"type": "reaction", "text": e.name + " корчится от яда", "cell": e.cell})
		deal_damage(board, e, Balance.POISON_TICK, "poison_tick", ev)
	if e.has_status("bleeding") and e.is_active():
		ev.append({"type": "reaction", "text": e.name + " истекает кровью", "cell": e.cell})
		deal_damage(board, e, Balance.BLEED_TICK, "bleed_tick", ev)
		if ev.size() > 0 and ev[ev.size() - 1].get("type", "") == "damage":
			ev[ev.size() - 1]["gore"] = true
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
	# помощники и стены с ограниченным сроком
	for e in board.movers():
		if e.is_active() and e.lifetime > 0:
			e.lifetime -= 1
			if e.lifetime <= 0:
				e.alive = false
				var txt := "%s рассыпается" % e.name if e.kind == "prop" else "%s рассеивается" % e.name
				ev.append({"type": "reaction", "text": txt, "cell": e.cell})
				ev.append({"type": "remove", "target": e.id})
	for c in board.surfaces.keys():
		board.surfaces[c]["turns"] = int(board.surfaces[c]["turns"]) - 1
		if int(board.surfaces[c]["turns"]) <= 0:
			var t := str(board.surfaces[c]["type"])
			board.surfaces.erase(c)
			ev.append({"type": "surface_remove", "cell": c, "surface": t})
	return ev

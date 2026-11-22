extends Node
## Проверка баланса: бот проходит забег много раз и печатает долю побед по комнатам.
## Запуск: Godot..._console.exe --headless --path . res://tests/balance_sim.tscn -- [--games=300] [--skill=plain|smart]
## plain — новичок: бьёт ближайшего врага уроном 3, лечится при низком здоровье, слова не повторяет.
## smart — пользуется слабостями, предметами над врагами и иногда контролем.
## medium — средний игрок: как plain, но примерно в половине ходов вкладывает лишнюю ману в силу.

var games := 300
var skill := "plain"
## --isolated: каждая комната с полным здоровьем, поражение не обрывает забег (чтобы мерить трудность каждой комнаты отдельно).
var isolated := false
var only := ""     # --only=r_mines: только эта комната
var trace := false  # --trace: печатать каждый ход (клетки и здоровье)


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--games="):
			games = a.trim_prefix("--games=").to_int()
		elif a.begins_with("--only="):
			only = a.trim_prefix("--only=")
		elif a == "--trace":
			trace = true
		elif a == "--isolated":
			isolated = true
		elif a.begins_with("--skill="):
			skill = a.trim_prefix("--skill=")
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var order: Array = Content.room_order
	var reached := []
	var won := []
	var hp_left := []
	var turns := []
	for i in order.size():
		reached.append(0)
		won.append(0)
		hp_left.append(0)
		turns.append(0)
	var full_runs := 0
	for g in games:
		var hp := Balance.PLAYER_HP
		var burn := WordBurn.new()
		var bag: Dictionary = Balance.START_ITEMS.duplicate()   # сумка забега: стартовое зелье + добыча
		var word := 0
		var alive := true
		for i in order.size():
			if only != "" and str(order[i]) != only:
				continue
			reached[i] += 1
			if isolated:
				hp = Balance.PLAYER_HP
				bag = Balance.START_ITEMS.duplicate()
			var enc := Encounter.new()
			var rs := RunState.new()
			rs.rooms_done = i   # мана +5 за каждую пройденную комнату (улучшений из сундука бот не берёт)
			enc.setup(Content.room(str(order[i])), Content.enemies, Content.props, rng.randi(), {"hp": hp, "burn": burn, "mods": rs.mods()}, Content.summons)
			var t := 0
			while enc.result == "" and t < 60:
				t += 1
				word += 1
				_approach(enc)
				for it in enc.board.loot:
					bag[it] = int(bag.get(it, 0)) + 1
				enc.board.loot.clear()
				# средний и умный пьют зелье лечения, когда здоровья мало (простой о сумке не знает)
				if skill != "plain" and enc.board.player().hp <= 6 and int(bag.get("potion_heal", 0)) > 0:
					Items.use(enc.board, "potion_heal", bag, Content.items)
				var intent := _choose(enc, word, rng)
				intent["detail"] = 0 if skill == "plain" else 1   # новичок — голыми фразами, остальные описывают образ
				var card := enc.prepare(intent)
				var boosts := skill == "smart" or (skill == "medium" and rng.randf() < 0.5)
				if boosts and not card.get("effects", []).is_empty():
					# лишняя мана — в силу: оставляет запас на лечение, остальное вкладывает (как живой игрок кнопкой «+»)
					var spare := enc.board.mana - int(card["cost"]) - 4
					if spare > 0:
						card = enc.prepare(intent, mini(spare, enc.board.boost_cap()))
				if trace and str(card.get("refusal", "")) != "":
					print("  отказ: ", card["refusal"])
				enc.cast(intent, card)
				var eev := enc.enemy_phase()
				if trace:
					var last := ""
					for x in eev:
						if str(x.get("type", "")) in ["hand", "hurl", "attack", "shoot", "conjure", "reaction"]:
							last = "%s %s" % [x["type"], str(x.get("text", x.get("source", x.get("name", ""))))]
						if str(x.get("type", "")) == "damage" and str(x.get("target", "")) == enc.board.player_id:
							print("    урон ученику %d (%s) ← %s" % [int(x.get("amount", 0)), str(x.get("school", "")), last])
				enc.next_turn()
				if trace:
					var line := "ход %d: ученик %s ♥%d |" % [t, RulesUtil.cell_to_str(enc.board.player().cell), enc.board.player().hp]
					for e in enc.board.active_enemies():
						line += " %s %s ♥%d%s" % [e.def_id, RulesUtil.cell_to_str(e.cell), e.hp, "!" if e.alerted else ""]
					print(line)
			if enc.result != "win":
				alive = false
				if isolated:
					continue
				break
			won[i] += 1
			turns[i] += t
			hp_left[i] += enc.board.player().hp
			hp = mini(enc.board.player().max_hp, enc.board.player().hp + Balance.ROOM_HEAL)
		if alive:
			full_runs += 1
	print("Бот «%s», забегов: %d" % [skill, games])
	for i in order.size():
		var r: int = maxi(1, reached[i])
		var w: int = maxi(1, won[i])
		print("  %-14s дошёл %4d · прошёл %5.1f%% · ходов %4.1f · здоровья осталось %4.1f" % [
			str(order[i]), reached[i], 100.0 * won[i] / r, float(turns[i]) / w, float(hp_left[i]) / w])
	print("Весь забег без поражений: %.1f%%" % (100.0 * full_runs / games))
	get_tree().quit()


func _choose(enc: Encounter, word: int, rng: RandomNumberGenerator) -> Dictionary:
	var b := enc.board
	var pl := b.player()
	var kw := [_word(word)]
	if pl.hp <= 7 and b.mana >= 3:
		return {"keywords": kw, "creativity": 0, "school": "light", "effects": [{"type": "heal", "target": b.player_id, "power": 3}]}
	var target := b.nearest_enemy_to(pl.cell)
	if target == null or RulesUtil.dist(pl.cell, target.cell) > Balance.SPELL_RANGE:
		# враг дальше дальности заклинаний: бот уже подошёл, сколько мог, — ставит щит
		return {"keywords": kw, "creativity": 0, "school": "force", "effects": [{"type": "ward", "target": b.player_id, "power": 1}]}
	var school := "force"
	var creativity := 0
	if skill == "smart":
		# предмет над врагом или рядом с ним
		for p in b.active_props():
			if not p.actions.has("use"):
				continue
			for e in b.active_enemies():
				if RulesUtil.dist(p.cell, e.cell) <= (0 if p.hanging else 1) and RulesUtil.dist(p.cell, pl.cell) > 1 and RulesUtil.dist(p.cell, pl.cell) <= Balance.SPELL_RANGE:
					return {"keywords": kw, "creativity": 2, "school": "force", "effects": [{"type": "use", "target": p.id}]}
		if not target.weak.is_empty():
			school = str(target.weak[0])
		creativity = 1
		# иногда контроль по опасному врагу
		if target.damage >= 3 and not target.is_controlled() and not target.immune.has("stunned") and rng.randf() < 0.35:
			return {"keywords": kw, "creativity": 1, "school": "mind", "effects": [{"type": "status", "target": target.id, "status": "stunned", "turns": 1, "radius": 0}]}
	else:
		school = Balance.SCHOOLS[word % Balance.SCHOOLS.size()]
	var power := 3 if b.mana >= 3 else 2
	# цель за стеной: умный бот бросает навесом (+2 к сложности), простой — только прямо
	var path := "arc" if skill == "smart" and not b.line_clear(pl.cell, target.cell) else "direct"
	return {"keywords": kw, "creativity": creativity, "school": school, "path": path,
		"effects": [{"type": "damage", "target": target.id, "power": power, "radius": 0, "school": school}]}


## Бот подходит к ближайшему врагу, если тот дальше дальности заклинаний (шаги не тратят ход).
func _approach(enc: Encounter) -> void:
	var b := enc.board
	var pl := b.player()
	var target := b.nearest_enemy_to(pl.cell)
	var path: Array = []
	if target == null:
		# врагов нет — идём к открытому выходу (комната кончается проходом)
		if enc.exit_open and enc.exit_cell != RulesUtil.INVALID:
			path = EnemyAI.find_path(b, pl.cell, enc.exit_cell, 0, true)
	elif RulesUtil.dist(pl.cell, target.cell) <= b.spell_range() and (skill == "smart" or b.line_clear(pl.cell, target.cell)):
		return
	else:
		path = EnemyAI.find_path(b, pl.cell, target.cell, Balance.SPELL_RANGE, true, true)
	if path.is_empty():
		return
	var steps := mini(b.moves_left, path.size())
	if steps > 0:
		enc.move_player(path[steps - 1])


## Уникальное «слово» для каждого хода: три слога, чтобы основы не совпадали и слова не тлели.
static func _word(i: int) -> String:
	var c := "бвгджзклмнпрстфхцчшщ"
	var v := "аоуиэ"
	var out := ""
	for k in 3:
		out += c[i % c.length()] + v[(i / c.length()) % v.length()]
		i = i / 7 + 3 * k + 1
	return out + "кс"

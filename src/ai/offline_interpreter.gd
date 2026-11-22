class_name OfflineInterpreter
extends RefCounted
## Уровень C: разбор заклинания без сети. Словарь корней (стихии, действия, цели, помощники)
## и шаблоны рассказа. Отдаёт сырое намерение того же формата, что и облако.
##
## content: {"lexicon": {...}, "narration": {...}, "enemies": {...}, "props": {...}, "summons": {...}}

const ELEMENTAL_STATUSES := ["burning", "wet", "frozen", "oiled", "poisoned", "bleeding"]
const NUMERALS_2 := ["два", "две", "двое", "пару", "парочку", "дважды", "двух", "двойной"]
const NUMERALS_3 := ["три", "трое", "трёх", "трех", "несколько", "много", "кучу", "град", "рой", "стаю", "десяток", "толпу"]
## Пары стихий, которые вместе дают поверхность: лава, грязь, лианы.
const COMBO_SURFACES := {
	"earth+fire": "lava", "earth+water": "mud", "nature+water": "vines", "fire+wind": "fire",
	"fire+nature": "fire",
}
const STOP_WORDS := ["в", "во", "на", "по", "над", "к", "ко", "с", "со", "и", "а", "из", "для", "у", "от", "до", "за", "под", "перед", "прямо", "мне", "меня", "себе", "ему", "ей", "им", "всех", "врага", "врагов"]


## sel — выбор игрока кликом (Selection.context): подставляется, когда слова не называют цель или место.
static func interpret(text: String, board: BoardState, content: Dictionary, sel: Dictionary = {}) -> Dictionary:
	var ord := order_words(text, board, content, sel)
	if not ord.is_empty():
		return ord   # «Альтушка, бей гоблина» — приказ помощнику, а не своё заклинание
	var tw := RulesUtil.tokenize(text)
	if content.get("summons", {}).has("torch") and (_any(tw, ["факел", "фонар", "светоч", "светильник", "лампад", "лучин"]) or text.to_lower().contains("освети путь") or text.to_lower().contains("освети дорогу")) \
			and not _any(tw, ["брос", "кин", "метн", "швыр", "подожг", "поджечь", "сожг"]):
		return {"understood": true, "refusal": "", "title": "Блуждающий факел", "school": "fire", "keywords": ["факел"], "creativity": 1,
			"effects": [{"type": "summon", "template": "torch", "count": 1, "target": "self"}],
			"narration": {"success": "Над плечом вспыхивает факел и летит рядом с тобой.", "crit": "Факел горит ярко — темнота отступает далеко.",
				"fail": "Искра гаснет, не разгоревшись.", "fumble": "Факел вспыхнул прямо у лица."},
			"incantation": "Свет, иди со мной!"}
	var res := _interpret_one(text, board, content, sel)
	res = _volley(text, board, content, sel, res)
	if bool(res.get("understood", false)):
		var vis := visual_words(text)
		if not vis.is_empty():
			res["visual"] = vis
		res["path"] = path_words(text, content.get("lexicon", {}))
		res["detail"] = detail_words(text)
		var fh := form_words(text, content.get("lexicon", {}))
		res["form"] = fh[0]
		res["hits"] = fh[1]
	return res


## Форма удара без сети — по корням (lexicon.json → forms); в сети её определяет ИИ по смыслу. [форма, сколько ударов]
static func form_words(text: String, lex: Dictionary) -> Array:
	var t := " " + RulesUtil.norm_word(text) + " "
	var forms: Dictionary = lex.get("forms", {})
	var hits := 3
	for w in NUMERALS_2:
		if t.contains(" " + w + " "):
			hits = 2
	for w in ["четыре", "четырьмя", "четырех"]:
		if t.contains(" " + w):
			hits = 4
	for f in ["pierce", "cross", "series"]:
		for r in forms.get(f, []):
			if t.contains(str(r)):
				return [f, hits]
	return ["single", hits]


## Траектория без сети — грубо, по корням (lexicon.json → paths). В сети её определяет ИИ по смыслу.
static func path_words(text: String, lex: Dictionary) -> String:
	var t := " " + RulesUtil.norm_word(text) + " "
	var paths: Dictionary = lex.get("paths", {})
	for p in ["below", "above", "arc", "around"]:
		for r in paths.get(p, []):
			if t.contains(str(r)):
				return p
	return "direct"


## Эпитеты силы: сами по себе не стихия и не тлеют, но делают заклинание образнее.
const POWER_EPITHETS := ["божествен", "всеисцеля", "священ", "небесн", "древн", "великое", "великий", "великая", "первоздан",
	"всесокруша", "испепеляющ", "вечн", "абсолютн", "неукротим", "благословен", "проклят", "демоническ", "ангельск"]


## Образность без сети: сколько разных деталей образа (форма, цвет, след, попадание, размер, движение).
static func detail_words(text: String) -> int:
	var vis := visual_words(text)
	var kinds := 0
	for k in ["shape", "color", "trail", "impact", "size"]:
		if vis.has(k):
			kinds += 1
	if vis.has("spin") or vis.has("speed"):
		kinds += 1
	if vis.get("shape", "") == "orb" and not RulesUtil.norm_word(text).contains("шар") and not RulesUtil.norm_word(text).contains("сфер"):
		kinds -= 1   # шар по умолчанию (только цвет) — не деталь формы
	# эпитеты силы — «божественная защита», «всеисцеляющий свет», «древнее пламя»: +1 деталь (один раз)
	var t := RulesUtil.norm_word(text)
	var epithet := 0
	for r in POWER_EPITHETS:
		if t.contains(r):
			epithet = 1
			break
	return clampi(maxi(0, kinds - 1) + epithet, 0, 3)


## Приказ помощнику по словам: назван помощник (по виду или по имени) и есть глагол приказа.
const ORDER_ATTACK := ["атак", "бей", "бить", "удар", "напад", "убей", "порв", "разорв", "кусай", "кусн", "руби", "коли", "растопч", "раздав", "сраз", "взять", "фас", "огрей", "вмаж", "врежь", "дерись"]
const ORDER_GUARD := ["защищ", "защити", "охраня", "охрани", "прикро", "прикрой", "закрой", "стереги", "береги", "заслон", "ко мне", "держись"]
const ORDER_MOVE := ["иди", "встан", "встань", "беги", "двигай", "ступай", "перейди", "отойди", "подойди", "иди"]


static func order_words(text: String, board: BoardState, content: Dictionary, sel: Dictionary = {}) -> Dictionary:
	var tokens := RulesUtil.tokenize(text)
	var ally := _find_entity(board, tokens, content.get("summons", {}), "ally")
	if ally == "":
		# по имени помощника («Альтушка», «Дух Мабель»)
		for e in board.active_allies():
			for wn in RulesUtil.tokenize(str(e.name)):
				var st := RulesUtil.stem(wn)
				if st.length() >= 3:
					for t in tokens:
						if t.begins_with(st):
							ally = e.id
	if ally == "":
		return {}
	var who0 := board.get_entity(ally)
	# «двойник, телепортируйся ко мне» / «перенесись сюда» (выделенная клетка) — перенос помощника магией
	if _any(tokens, ["телепорт", "перенес", "переместись", "мигни", "прыгни", "явись", "переход"]):
		var dest := str(sel.get("target_cell", ""))
		if dest == "" or text.to_lower().contains("ко мне") or _any(tokens, ["рядом"]):
			var near := board.nearest_free(board.player().cell)
			dest = RulesUtil.cell_to_str(near) if near != RulesUtil.INVALID else ""
		if dest == "":
			return {}
		return {"understood": true, "refusal": "", "title": "Зов двойника", "school": "mind", "keywords": [], "creativity": 1,
			"effects": [{"type": "teleport", "target": ally, "cell": dest}],
			"narration": {"success": "%s тает и возникает там, где велено." % who0.name, "crit": "%s мгновенно оказывается рядом." % who0.name, "fail": "%s не расслышал зова." % who0.name, "fumble": "Зов отразился — двойник растерян."},
			"incantation": ""}
	var mode := ""
	if _any(tokens, ORDER_GUARD) or text.to_lower().contains("ко мне"):
		mode = "guard"
	elif _any(tokens, ORDER_ATTACK):
		mode = "attack"
	elif _any(tokens, ORDER_MOVE):
		mode = "move"
	if mode == "":
		return {}
	var at := ""
	if mode == "attack":
		at = _find_entity(board, tokens, content.get("enemies", {}), "enemy")
		if at == "" and str(sel.get("target", "")) != "":
			at = board.resolve_target(sel["target"])
	elif mode == "move":
		for t in tokens:
			var c := RulesUtil.str_to_cell(t)
			if c != RulesUtil.INVALID and board.inside(c):
				at = RulesUtil.cell_to_str(c)
		if at == "":
			at = str(sel.get("target_cell", ""))
		if at == "":
			return {}
	var who := board.get_entity(ally)
	var title := "Приказ: " + who.name
	var lines := {"attack": "%s кивает и бросается в бой." % who.name, "guard": "%s встаёт рядом с тобой." % who.name, "move": "%s идёт, куда велено." % who.name}
	return {"understood": true, "refusal": "", "title": title, "school": "force", "keywords": [], "creativity": 0,
		"effects": [{"type": "order", "target": ally, "mode": mode, "at": at}],
		"narration": {"success": lines[mode], "crit": lines[mode], "fail": "%s не расслышал приказа." % who.name, "fumble": "%s понял приказ наоборот и растерялся." % who.name},
		"incantation": ""}


## Вид заклинания по словам игрока (без ИИ): «рой фиолетовых игл», «огромное золотое копьё», «вращающийся стержень».
const VIS_SHAPE_WORDS := {"копь": "lance", "шар": "orb", "сфер": "orb", "игл": "spike", "игол": "spike", "шип": "spike",
	"стерж": "rod", "пушк": "rod", "пул": "rod", "снаряд": "rod", "кольц": "ring", "обруч": "ring", "луч": "beam",
	"клин": "blade", "лезв": "blade", "серп": "blade", "звезд": "star", "череп": "skull"}
const VIS_COLOR_WORDS := {"красн": "#ff3a30", "алый": "#ff2a40", "оранж": "#ff8a20", "жёлт": "#ffe040", "желт": "#ffe040",
	"зелён": "#40e070", "зелен": "#40e070", "изумруд": "#20d080", "голуб": "#70c8ff", "син": "#3a6bff", "фиолет": "#a050ff",
	"лилов": "#b070ff", "пурпур": "#c030c0", "розов": "#ff70c0", "золот": "#ffc840", "бел": "#f2f2ff", "чёрн": "#2a2030",
	"черн": "#2a2030", "серебр": "#d0d8e8", "кровав": "#c01020", "радуж": "#ff60ff"}
const VIS_TRAIL_WORDS := {"искр": "sparks", "дым": "smoke", "пламен": "flame", "огнен": "flame", "иней": "frost", "мороз": "frost",
	"лепест": "petals", "цвет": "petals", "волн": "rings"}
const VIS_IMPACT_WORDS := {"взрыв": "explosion", "взорв": "explosion", "осколк": "shatter", "вдребезг": "shatter", "брызг": "splash",
	"воронк": "vortex", "вихр": "vortex", "смерч": "vortex", "столб": "pillar", "колонн": "pillar"}
const VIS_COUNT_WORDS := {"два": 2, "две": 2, "двумя": 2, "три": 3, "тремя": 3, "четыре": 4, "пять": 5, "шесть": 6, "дюжин": 6, "град": 6}


static func visual_words(text: String) -> Dictionary:
	var out := {}
	var colors: Array = []
	var swarm := false
	for t in RulesUtil.tokenize(text):
		var w := str(t).to_lower()
		if w == "рой" or w == "роем" or w.begins_with("град"):
			swarm = true
		for k in VIS_SHAPE_WORDS.keys():
			if w.begins_with(k) and not out.has("shape"):
				out["shape"] = VIS_SHAPE_WORDS[k]
		for k in VIS_COLOR_WORDS.keys():
			if w.begins_with(k) and colors.size() < 2 and not colors.has(VIS_COLOR_WORDS[k]):
				colors.append(VIS_COLOR_WORDS[k])
		for k in VIS_TRAIL_WORDS.keys():
			if w.begins_with(k) and not out.has("trail"):
				out["trail"] = VIS_TRAIL_WORDS[k]
		for k in VIS_IMPACT_WORDS.keys():
			if w.begins_with(k) and not out.has("impact"):
				out["impact"] = VIS_IMPACT_WORDS[k]
		for k in VIS_COUNT_WORDS.keys():
			if w == k or (k.length() >= 4 and w.begins_with(k)):
				out["count"] = VIS_COUNT_WORDS[k]
		if w.begins_with("огромн") or w.begins_with("гигант") or w.begins_with("исполин"):
			out["size"] = 2.0
		elif w.begins_with("мелк") or w.begins_with("маленьк") or w.begins_with("крошеч"):
			out["size"] = 0.7
		if w.begins_with("враща") or w.begins_with("крутящ") or w.begins_with("вертящ"):
			out["spin"] = true
		if w.begins_with("быстр") or w.begins_with("стремит"):
			out["speed"] = "fast"
		elif w.begins_with("медлен"):
			out["speed"] = "slow"
	if swarm:
		if out.has("shape"):
			out["count"] = maxi(int(out.get("count", 1)), 5)   # рой игл — пять игл подряд
		else:
			out["shape"] = "swarm"
	if colors.is_empty() and out.is_empty():
		return {}
	if not colors.is_empty():
		out["color"] = colors[0]
		if colors.size() > 1:
			out["color2"] = colors[1]
	if not out.has("shape") and (out.has("color") or out.has("count")):
		out["shape"] = "orb"
	return out


## Залп по словам: «огнём в гоблина, молнией в огра» — каждая часть фразы со своим ударом в свою цель.
## Если частей с уроном хотя бы две и цели или стихии у них разные — заклинание становится залпом.
static func _volley(text: String, board: BoardState, content: Dictionary, sel: Dictionary, whole: Dictionary) -> Dictionary:
	if not bool(whole.get("understood", false)):
		return whole
	var t := " " + text.to_lower().replace(",", " , ").replace(";", " , ") + " "
	t = t.replace(" и ", " , ").replace(" а потом ", " , ").replace(" затем ", " , ").replace(" and ", " , ")
	var parts := t.split(",", false)
	if parts.size() < 2:
		return whole
	var shots: Array = []
	var seen := {}
	for p in parts:
		if str(p).strip_edges().length() < 3:
			continue
		var r := _interpret_one(str(p), board, content, sel)
		if not bool(r.get("understood", false)):
			continue
		for e in r.get("effects", []):
			if str(e.get("type", "")) == "damage":
				var key := "%s|%s" % [str(e.get("target", "")), str(e.get("school", ""))]
				if not seen.has(key):
					seen[key] = true
					shots.append(e)
				break
	if shots.size() < 2:
		return whole
	var out := whole.duplicate(true)
	var rest: Array = []
	for e in whole.get("effects", []):
		if str(e.get("type", "")) != "damage":
			rest.append(e)
	shots.append_array(rest)
	out["effects"] = shots.slice(0, Balance.MAX_EFFECTS)
	return out


static func _interpret_one(text: String, board: BoardState, content: Dictionary, sel: Dictionary = {}) -> Dictionary:
	var lex: Dictionary = content.get("lexicon", {})
	var summons: Dictionary = content.get("summons", {})
	var tokens := RulesUtil.tokenize(text)
	var matched_words: Array = []  # слова игрока, которые что-то значили

	# --- стихия: больше совпадений побеждает, при равенстве — что раньше в тексте
	var school := ""
	var best := 0
	var best_pos := 999
	var schools: Dictionary = lex.get("schools", {})
	var school_hits := {}
	for sk in schools.keys():
		var roots: Array = schools[sk].get("roots", [])
		var cnt := 0
		var pos := 999
		for i in tokens.size():
			if _match(tokens[i], roots):
				cnt += 1
				pos = mini(pos, i)
				_remember(matched_words, tokens[i])
		if cnt > 0:
			school_hits[sk] = pos
		if cnt > best or (cnt == best and cnt > 0 and pos < best_pos):
			best = cnt
			best_pos = pos
			school = sk

	var actions: Dictionary = lex.get("actions", {})
	var has := {}
	for ak in actions.keys():
		for t in tokens:
			if _match(t, actions[ak]):
				has[ak] = true
				_remember(matched_words, t)

	var statuses: Array = []
	var st_lex: Dictionary = lex.get("statuses", {})
	for sk in st_lex.keys():
		for t in tokens:
			if _match(t, st_lex[sk]) and not statuses.has(sk):
				statuses.append(sk)
				_remember(matched_words, t)

	var surface := ""
	var su_lex: Dictionary = lex.get("surfaces", {})
	for sk in su_lex.keys():
		for t in tokens:
			if surface == "" and _match(t, su_lex[sk]):
				surface = sk
				_remember(matched_words, t)

	var self_words: Array = lex.get("self", [])
	var area := _any(tokens, lex.get("area", []))
	var strong := _any(tokens, lex.get("power", []))
	var weak := _any(tokens, lex.get("weak_words", []))
	var floor_words := _any(tokens, lex.get("floor", []))
	var mentions_self := _any(tokens, self_words)
	var corpse_words := _any(tokens, lex.get("corpse", []))
	var split := _any(tokens, lex.get("split", []))
	var all_words := _any_exact(tokens, lex.get("all", []))

	# --- цели: клетки в тексте, враг по корням, предмет по корням, помощник по корням
	var cells: Array = []
	for t in tokens:
		var c := RulesUtil.str_to_cell(t)
		if c != RulesUtil.INVALID and board.inside(c):
			cells.append(RulesUtil.cell_to_str(c))
	var cell_target: String = cells[0] if not cells.is_empty() else ""
	var enemy_target := _find_entity(board, tokens, content.get("enemies", {}), "enemy")
	var prop_target := _find_entity(board, tokens, content.get("props", {}), "prop")
	var ally_target := _find_entity(board, tokens, summons, "ally")
	# выбор кликом: только там, где слова ничего не назвали (слова побеждают)
	var sel_dest := str(sel.get("dest", ""))
	if not sel.is_empty() and enemy_target == "" and prop_target == "" and ally_target == "" and cell_target == "":
		var se := board.get_entity(board.resolve_target(sel.get("target", "")))
		if se == null:
			cell_target = str(sel.get("target_cell", ""))
			cells = [cell_target]
		elif se.kind == "enemy":
			enemy_target = se.id
		elif se.kind == "ally":
			ally_target = se.id
		elif se.kind == "prop":
			prop_target = se.id
		if str(sel.get("source", "")) != "" and str(sel.get("source", "")) != str(sel.get("target", "")):
			prop_target = str(sel["source"])
		if sel_dest != "":
			cells.append(sel_dest)
			if cell_target == "":
				cell_target = sel_dest  # первым выбрано существо, вторым — место: «перенеси его туда»
	elif not sel.is_empty():
		# щелчок по шкафу + «брось в гоблина»: бросаемый предмет — выбранный
		if prop_target == "" and str(sel.get("source", "")) != "" and (has.has("throw") or has.has("levitate")):
			prop_target = str(sel["source"])
		# «брось шкаф» + щелчок по гоблину: цель броска — выбранная
		if prop_target != "" and enemy_target == "" and cell_target == "":
			var se2 := board.get_entity(board.resolve_target(sel.get("target", "")))
			if se2 != null and se2.kind == "enemy":
				enemy_target = se2.id
	var sel_cell := str(sel.get("target_cell", ""))

	var pl := board.player()
	var default_enemy := ""
	if enemy_target != "":
		default_enemy = enemy_target
	elif cell_target != "":
		default_enemy = cell_target
	else:
		var near := board.nearest_enemy_to(pl.cell)
		if near != null:
			default_enemy = near.id

	var power := 2
	if strong:
		power += 1
	if weak:
		power -= 1
	var radius := 1 if area else 0

	if frost_on_floor(school, floor_words, surface):
		surface = "ice"
	if (school == "lightning" and surface in ["water", "mud"]) or (school == "fire" and surface in ["oil", "vines", "poison"]):
		surface = ""  # это про то, что уже лежит на полу: стихия бьёт, а не создаёт поверхность

	var effects: Array = []
	var mode := ""  # главный замысел: wall / summon / conjure / hurl / kick / punch
	var title_name := ""
	var epic_kinds := {}

	# ---------- стена: «воздвигни стену от C3 до C6»
	if has.has("wall"):
		mode = "wall"
		var material := "stone"
		if school == "frost" or _any(tokens, ["ледян", "льда", "ледя"]):
			material = "ice"
		elif school == "fire" or _any(tokens, ["огненн", "пламенн", "горящ"]):
			material = "fire"
		elif school == "nature" or _any(tokens, ["шипов", "терн", "колюч", "лиан"]):
			material = "thorns"
		var a := ""
		var b := ""
		if cells.size() >= 2:
			a = str(cells[0])
			b = str(cells[cells.size() - 1])
		elif cells.size() == 1:
			var cc := RulesUtil.str_to_cell(str(cells[0]))
			a = RulesUtil.cell_to_str(Vector2i(cc.x, maxi(0, cc.y - 1)))
			b = RulesUtil.cell_to_str(Vector2i(cc.x, mini(board.height - 1, cc.y + 1)))
		else:
			var seg := SpellSchema.default_wall(board)
			a = seg[0]
			b = seg[1]
		if strong or area:
			var ca := RulesUtil.str_to_cell(a)
			var cb := RulesUtil.str_to_cell(b)
			var dir := RulesUtil.sign_dir(ca, cb)
			if dir != Vector2i.ZERO and board.inside(ca - dir):
				a = RulesUtil.cell_to_str(ca - dir)
			if dir != Vector2i.ZERO and board.inside(cb + dir):
				b = RulesUtil.cell_to_str(cb + dir)
		effects.append({"type": "wall", "target": a, "cell": b, "material": material})
		title_name = Balance.WALL_NAMES.get(material, "стена")
		epic_kinds["wall"] = true

	# ---------- телекинез: «подними шкаф и кинь в гоблина»
	var hurled := false
	if mode == "" and prop_target != "":
		var prop := board.get_entity(prop_target)
		if prop != null and prop.mass > 0 and not prop.hanging and (has.has("throw") or has.has("levitate") or has.has("push") or has.has("kick")):
			var at := enemy_target if enemy_target != "" else (cell_target if cell_target != "" else default_enemy)
			if at != "":
				effects.append({"type": "hurl", "target": prop_target, "at": at})
				mode = "hurl"
				hurled = true
				title_name = prop.name
				epic_kinds["hurl"] = true

	# ---------- помощники: клон, нежить из павших, голем, туча…
	if mode == "":
		var tid := _summon_template(tokens, has, corpse_words, board, summons)
		if tid != "" and (has.has("summon") or has.has("clone") or has.has("raise") or tid == "cloud" and has.has("summon")):
			var cnt := 1
			if _any_exact(tokens, NUMERALS_2):
				cnt = 2
			if _any_exact(tokens, NUMERALS_3):
				cnt = 3
			var eff := {"type": "summon", "template": tid, "target": "self", "count": cnt}
			if school != "" and tid in ["spirit", "cloud", "clone", "wyrm"]:
				eff["school"] = school
			elif tid == "cloud":
				eff["school"] = _cloud_school(tokens)
			if tid == "risen":
				eff["corpse"] = _corpse_named(board, tokens, content.get("enemies", {}))
			if tid == "cloud":
				eff["cell"] = default_enemy if default_enemy != "" else ""
				eff["target"] = default_enemy if default_enemy != "" else "self"
			elif cell_target != "":
				eff["cell"] = cell_target  # «призови голема на D4» или щелчок по клетке
			elif sel_cell != "" and board.player().cell != RulesUtil.str_to_cell(sel_cell):
				eff["cell"] = sel_cell  # щелчок по врагу: помощник встаёт рядом с ним
			effects.append(eff)
			mode = "summon"
			title_name = str(summons.get(tid, {}).get("name", "помощник"))
			epic_kinds["summon"] = true

	# ---------- предмет из воздуха: «брось в него взрывные кексы»
	if mode == "" and (has.has("throw") or has.has("summon")) and prop_target == "":
		var obj := _object_name(tokens, board, content, schools)
		if obj != "":
			var explosive := _any(tokens, ["взрывн", "взорв", "динамит", "бомб", "граната", "гранат"])
			var shape := _shape_of(tokens, lex)
			var csch := school if school != "" else ("fire" if explosive else "force")
			var ccount := 1
			if _any_exact(tokens, NUMERALS_2) or obj.ends_with("ы") or obj.ends_with("и"):
				ccount = 2
			if _any_exact(tokens, NUMERALS_3):
				ccount = 3
			var tgt := default_enemy if default_enemy != "" else "self"
			var place := _any(tokens, ["постав", "полож", "установ", "преград", "загородк"]) and not has.has("throw")
			effects.append({"type": "conjure", "name": obj, "icon": _icon_of(tokens, lex), "shape": shape, "mode": "place" if place else "throw", "target": tgt,
				"count": ccount, "power": power, "radius": 1 if explosive or area else 0, "school": csch})
			mode = "conjure"
			title_name = obj
			epic_kinds["conjure"] = true
			if school == "":
				school = csch

	# ---------- перенос, лечение, щит
	var ally_or_self := ally_target if ally_target != "" else "self"
	if has.has("teleport"):
		var who := "self"
		if enemy_target != "" and not mentions_self:
			who = enemy_target
		elif ally_target != "" and not mentions_self:
			who = ally_target
		var dest := ""
		if cells.size() >= 2 and who != "self":
			dest = str(cells[cells.size() - 1])
		elif cell_target != "":
			dest = cell_target
		else:
			dest = _safe_cell(board) if who == "self" else _far_cell(board)
		effects.append({"type": "teleport", "target": who, "cell": dest})
		epic_kinds["teleport"] = true
	if has.has("heal"):
		effects.append({"type": "heal", "target": ally_or_self if not mentions_self else "self", "power": power + 1})
		epic_kinds["heal"] = true
	if has.has("ward"):
		effects.append({"type": "ward", "target": ally_or_self if not mentions_self else "self", "power": power})
		epic_kinds["ward"] = true

	# ---------- предмет по месту
	var used_prop := hurled
	if prop_target != "" and not hurled:
		var prop2 := board.get_entity(prop_target)
		var fits := prop2 != null and prop2.on_hit.has(school)
		if fits and not has.has("use"):
			effects.append({"type": "damage", "target": prop_target, "power": power, "radius": 0, "school": school})
		else:
			effects.append({"type": "use", "target": prop_target})
		used_prop = true

	# ---------- пинок и затрещина
	var primary_hurt_mode := false
	var close_foe := default_enemy != "" and board.get_entity(default_enemy) != null and board.get_entity(default_enemy).kind == "enemy" \
		and RulesUtil.dist(board.player().cell, board.get_entity(default_enemy).cell) <= 1
	var staff_words := _any(tokens, ["посох", "палк", "дубин", "огрей", "огреть"])
	var hit_words := _any(tokens, ["ударь", "стукни", "тресни", "двинь", "огрей", "огреть", "бей", "врежь", "вмажь"])
	var combo_words := _any(tokens, ["двоечк", "двойк", "серией", "серию", "комбо", "джеб", "хук", "двумя"])
	var magic_words := _any(tokens, ["волшебн", "магическ", "заряжен", "усилен", "мощн", "колдовск", "чародейск"])
	var melee_school := ""
	if has.has("kick") or has.has("punch") or combo_words or staff_words:
		var first_pos := 999
		for sk in school_hits.keys():
			if int(school_hits[sk]) < first_pos and sk != "force":
				first_pos = int(school_hits[sk])
				melee_school = sk
		if melee_school == "" and magic_words:
			melee_school = "force"
	var foe_d := RulesUtil.dist(board.player().cell, board.get_entity(default_enemy).cell) if default_enemy != "" and board.get_entity(default_enemy) != null else 99
	var leap_kick := has.has("kick") and melee_school == "wind" and foe_d <= Balance.MELEE_LEAP
	if (close_foe or leap_kick) and (has.has("kick") or has.has("punch") or combo_words or staff_words or (hit_words and school_hits.is_empty())):
		# враг вплотную — бьём сами: пинок, кулак, двоечка или посох; со стихией — зачарованный удар
		var mm := "kick" if has.has("kick") else ("combo" if combo_words else ("staff" if staff_words else "punch"))
		effects.append({"type": "melee", "target": default_enemy, "mode": mm, "school": melee_school})
		mode = "melee_" + mm
		if melee_school != "":
			school = melee_school
		primary_hurt_mode = true
	elif has.has("kick") and default_enemy != "" and board.get_entity(default_enemy) != null:
		effects.append({"type": "push", "target": default_enemy, "distance": 2})
		effects.append({"type": "damage", "target": default_enemy, "power": 1, "radius": 0, "school": "force"})
		mode = "kick" if mode == "" else mode
		primary_hurt_mode = true
	elif has.has("punch") and default_enemy != "":
		effects.append({"type": "damage", "target": default_enemy, "power": power, "radius": 0, "school": "force"})
		if board.get_entity(default_enemy) != null:
			effects.append({"type": "push", "target": default_enemy, "distance": 1})
		mode = "punch" if mode == "" else mode
		primary_hurt_mode = true
	elif has.has("push") and default_enemy != "" and board.get_entity(default_enemy) != null:
		effects.append({"type": "push", "target": default_enemy, "distance": clampi(power - 1, 1, 3)})

	if surface != "" and mode != "wall":
		var st := default_enemy
		if cell_target != "":
			st = cell_target
		elif mentions_self:
			st = "self"
		if st != "":
			effects.append({"type": "surface", "target": st, "surface": surface, "radius": radius, "turns": 3})

	var harmful := default_enemy
	if mentions_self and not has.has("heal") and not has.has("ward") and not has.has("teleport") and enemy_target == "":
		harmful = "self"
	# Стихийные статусы (горит, мокрый, заморожен) идут вместе с уроном; контроль (страх, сон…) — без урона.
	var control_only := false
	for s in statuses:
		if not s in ELEMENTAL_STATUSES:
			control_only = true
	var other_primary := mode in ["wall", "summon", "conjure", "hurl"] or primary_hurt_mode
	var support_only := (has.has("heal") or has.has("ward") or has.has("teleport")) and enemy_target == "" and not split
	var explicit_attack := _any(tokens, ["ударь", "бей", "убей", "убить", "атак", "порази", "сожги", "испепел", "разруб", "уничтож", "взорви"])
	var wants_damage := has.has("damage") or (school != "" and not used_prop and surface == "" and not control_only and not other_primary \
		and not has.has("heal") and not has.has("ward") and not has.has("teleport") and not has.has("push"))
	if other_primary:
		wants_damage = explicit_attack and mode != "kick" and mode != "punch"
	if mode == "wall" and has.has("damage"):
		wants_damage = true
	if support_only:
		wants_damage = false
	# несколько стихий в одной фразе: вторая стихия идёт отдельным эффектом, а пары дают поверхности
	var second := ""
	if wants_damage and school_hits.size() >= 2 and not (split or all_words):
		var keys: Array = school_hits.keys()
		keys.sort_custom(func(x, y): return int(school_hits[x]) < int(school_hits[y]))
		for k in keys:
			if k != school:
				second = k
				break
	if wants_damage and harmful != "":
		if (split or all_words) and harmful != "self" and board.active_enemies().size() > 1:
			# «раздели атаку», «по всем врагам»: каждому ближнему врагу по удару, послабее
			for e in _nearest_enemies(board, 3):
				effects.insert(0, {"type": "damage", "target": e.id, "power": maxi(1, power - 1), "radius": 0, "school": school if school != "" else "force"})
		else:
			effects.insert(0, {"type": "damage", "target": harmful, "power": power, "radius": radius, "school": school if school != "" else "force"})
			if second != "":
				var pair := [school, second]
				pair.sort()
				var combo: String = COMBO_SURFACES.get("+".join(PackedStringArray(pair)), "")
				if combo != "":
					effects.append({"type": "surface", "target": harmful, "surface": combo, "radius": maxi(radius, 1), "turns": 3})
				else:
					effects.append({"type": "damage", "target": harmful, "power": maxi(1, power - 1), "radius": radius, "school": second})
	# «подожги бочку» — статус не перекидывается на случайного врага
	var status_target := harmful
	if used_prop and enemy_target == "" and cell_target == "":
		status_target = ""
	if other_primary and not has.has("damage"):
		status_target = ""
	for s in statuses:
		if status_target == "":
			break
		effects.append({"type": "status", "target": status_target, "status": s, "turns": 2, "radius": radius})
	if effects.size() > Balance.MAX_EFFECTS:
		effects = effects.slice(0, Balance.MAX_EFFECTS)

	var narr: Dictionary = content.get("narration", {})
	if effects.is_empty():
		return {"understood": false, "refusal": str(RulesUtil.pick(narr.get("not_understood", [SpellSchema.EMPTY_REFUSAL]), text))}

	if school == "":
		school = "earth" if surface == "bog" else "force"
	var kinds := {}
	for e in effects:
		kinds[e["type"]] = true
	var creativity := 0
	if kinds.size() >= 2:
		creativity += 1
	if used_prop or surface != "" or mode in ["summon", "conjure", "wall", "hurl"]:
		creativity += 1
	if school_hits.size() >= 2:
		creativity += 1
	creativity = mini(creativity, 3)

	# Много слов и много замыслов — легендарное заклинание: те же эффекты, но в полную силу (только на 20).
	var epic := tokens.size() >= Balance.EPIC_MIN_WORDS + 2 and (kinds.size() >= 3 or school_hits.size() >= 3)
	if epic:
		creativity = 3
		for e in effects:
			if e.has("power"):
				e["power"] = int(e["power"]) * 3
			if e.has("radius"):
				e["radius"] = int(e["radius"]) + 1

	var keywords: Array = matched_words.slice(0, 3)
	var titles: Dictionary = narr.get("titles", {})
	var title := str(RulesUtil.pick(titles.get(school, ["Плетение"]), text))
	title = _title_for(mode, title_name, has, title, text, school, effects)
	if mode.begins_with("melee_") and melee_school != "":
		var adj: Dictionary = {"fire": "Огненный", "frost": "Ледяной", "wind": "Воздушный", "force": "Волшебный", "lightning": "Грозовой",
			"earth": "Каменный", "water": "Водяной", "nature": "Колючий", "shadow": "Теневой", "light": "Светлый", "mind": "Ошеломляющий"}
		var what: String = {"melee_kick": "пинок", "melee_punch": "удар", "melee_staff": "удар посохом", "melee_combo": "двойной удар"}.get(mode, "удар")
		title = "%s %s" % [adj.get(melee_school, "Волшебный"), what]
	var first: Dictionary = effects[0]
	var target_name := _target_name(board, str(first.get("at", first.get("target", ""))) if first.get("type", "") == "hurl" else str(first.get("target", "")))
	var fill := func(list_key: String, salt: int) -> String:
		var line := Speech.pick_fresh(narr.get(list_key, ["{title}."]), "narr_" + list_key, text, salt)
		return line.replace("{title}", title).replace("{target}", target_name).replace("{school}", Balance.school_name(school))
	# реакция цели: только у говорящих (скелеты, слизь, звери молчат); прозвучит лишь если заклинание её реально задело
	var reaction := {"speaker": "", "line": ""}
	var tgt := board.get_entity(str(effects[0].get("at", "")) if first.get("type", "") == "hurl" else str(effects[0].get("target", "")))
	if tgt != null and tgt.kind == "enemy" and Speech.can_speak(tgt):
		var lines: Dictionary = narr.get("reactions", {})
		var l: Array = lines.get(tgt.def_id, [])
		if not l.is_empty():
			reaction = {"speaker": tgt.id, "line": Speech.pick_fresh(l, "react_" + tgt.def_id, text, 3)}
	var incantation := Speech.pick_fresh(narr.get("incantations", ["{title}!"]), "incantation", text).replace("{title}", title)
	return {
		"understood": true,
		"refusal": "",
		"title": title,
		"school": school,
		"keywords": keywords,
		"creativity": creativity,
		"epic": epic,
		"effects": effects,
		"fumble": [{"type": "damage", "target": "self", "power": mini(power, 3), "radius": 0, "school": school}],
		"narration": {"crit": fill.call("crit", 1), "success": fill.call("success", 2), "fail": fill.call("fail", 3), "fumble": fill.call("fumble", 4)},
		"reaction": reaction,
		"incantation": incantation,
	}


static func _title_for(mode: String, name_: String, has: Dictionary, base: String, text: String, school: String, effects: Array) -> String:
	match mode:
		"wall":
			return str(RulesUtil.pick(["Возведённый довод", "Стена из слов", "Глухая оговорка"], text)) if name_ == "" else name_.capitalize()
		"summon":
			return "Зов: " + name_
		"conjure":
			return "Явление: " + name_
		"hurl":
			return str(RulesUtil.pick(["Летучая мебель", "Телекинетический довод", "Тяжёлый аргумент"], text))
		"kick":
			return str(RulesUtil.pick(["Пинок Слушающего", "Невидимый башмак", "Вселенский пинок"], text))
		"melee_kick":
			return str(RulesUtil.pick(["Пинок", "Получай!", "Сапогом по делу"], text))
		"melee_punch":
			return str(RulesUtil.pick(["Кулаком!", "Затрещина", "Хук ученика"], text))
		"melee_staff":
			return str(RulesUtil.pick(["Посохом по лбу", "Удар посохом", "Тяжёлый посох"], text))
		"melee_combo":
			return str(RulesUtil.pick(["Двоечка", "Джеб и кросс", "Раз-два!"], text))
		"punch":
			return str(RulesUtil.pick(["Кулак из воздуха", "Затрещина слов", "Воздушный хук"], text))
	if has.has("heal") and not has.has("damage"):
		return str(RulesUtil.pick(["Исцеляющее слово", "Тёплое слово", "Слово-заплатка"], text))
	if has.has("ward") and not has.has("damage"):
		return str(RulesUtil.pick(["Щит из слов", "Слово-оберег", "Невидимая броня"], text))
	if has.has("teleport") and not has.has("damage"):
		return str(RulesUtil.pick(["Прыжок слова", "Шаг сквозь строчку", "Смена декораций"], text))
	return base


static func frost_on_floor(school: String, floor_words: bool, surface: String) -> bool:
	return school == "frost" and (floor_words or surface == "water")


## Короткие корни (до трёх букв) совпадают только со словом целиком или с его близкой формой:
## иначе «бес» нашёлся бы в «бесконечном», а «под» — в «подожги».
static func _match(token: String, roots) -> bool:
	if typeof(roots) != TYPE_ARRAY:
		return false
	for r in roots:
		var rs := RulesUtil.norm_word(str(r))
		if rs == "":
			continue
		if rs.length() < 4:
			if token == rs or (token.begins_with(rs) and token.length() <= rs.length() + 2):
				return true
		elif token.begins_with(rs):
			return true
	return false


static func _any(tokens: PackedStringArray, roots) -> bool:
	for t in tokens:
		if _match(t, roots):
			return true
	return false


static func _any_exact(tokens: PackedStringArray, words: Array) -> bool:
	for t in tokens:
		if words.has(t):
			return true
	return false


static func _remember(list: Array, word: String) -> void:
	if word != "" and not list.has(word):
		list.append(word)


## Какой помощник имеется в виду: клон, поднятый павший, туча или тот, чьё имя названо.
static func _summon_template(tokens: PackedStringArray, has: Dictionary, corpse_words: bool, board: BoardState, summons: Dictionary) -> String:
	if summons.is_empty():
		return ""
	if has.has("clone") and summons.has("clone"):
		return "clone"
	if has.has("raise") or corpse_words:
		# нежить поднимается только из павших: без трупов проверка откажет с подсказкой «некого поднимать»
		if summons.has("risen"):
			return "risen"
	# туча называется прямо: «грозовую тучу над скелетом» — это туча, а не скелет
	if summons.has("cloud") and _any(tokens, ["туч", "облак", "грозов", "ураган", "метел", "ливн"]):
		return "cloud"
	var best := ""
	var best_len := 0
	for id in summons.keys():
		var roots: Array = summons[id].get("roots", [])
		for r in roots:
			var rs := RulesUtil.norm_word(str(r))
			for t in tokens:
				if _match(t, [rs]) and rs.length() > best_len:
					best = id
					best_len = rs.length()
	return best


## «Подними гоблина»: вид павшего по корням его имени; "" — не назван (поднимется выбранный кликом или последний).
static func _corpse_named(board: BoardState, tokens: PackedStringArray, enemies: Dictionary) -> String:
	for i in range(board.corpses.size() - 1, -1, -1):
		var did := str(board.corpses[i].get("def_id", ""))
		var roots: Array = Dictionary(enemies.get(did, {})).get("roots", [])
		for t in tokens:
			if _match(t, roots):
				return did
	return ""


static func _cloud_school(tokens: PackedStringArray) -> String:
	if _any(tokens, ["дожд", "ливн", "ливен", "потоп", "water"]):
		return "water"
	if _any(tokens, ["град", "снег", "метел", "холод", "мороз", "лед", "льд"]):
		return "frost"
	if _any(tokens, ["пепел", "огнен", "огн", "жар", "пламе"]):
		return "fire"
	return "lightning"


## Слова между глаголом призыва/броска и предлогом/целью — название предмета («взрывные кексы»).
static func _object_name(tokens: PackedStringArray, board: BoardState, content: Dictionary, schools: Dictionary) -> String:
	var verbs := ["призов", "вызов", "вызыв", "созда", "сотвор", "брос", "кин", "метн", "запуст", "швыр", "зашвыр", "постав", "полож", "установ", "явь", "яви", "появ", "наколдуй", "наколдов"]
	var start := -1
	for i in tokens.size():
		if _match(tokens[i], verbs):
			start = i + 1
			break
	if start < 0 or start >= tokens.size():
		return ""
	var enemy_defs: Dictionary = content.get("enemies", {})
	var out := PackedStringArray()
	for i in range(start, tokens.size()):
		var t: String = tokens[i]
		if STOP_WORDS.has(t) or RulesUtil.str_to_cell(t) != RulesUtil.INVALID:
			if out.size() > 0:
				break
			continue
		var is_enemy := false
		for def_id in enemy_defs.keys():
			var roots: Array = Dictionary(enemy_defs[def_id]).get("roots", [])
			if _match(t, roots):
				is_enemy = true
		if is_enemy:
			if out.size() > 0:
				break
			continue
		if NUMERALS_2.has(t) or NUMERALS_3.has(t):
			continue
		out.append(t)
		if out.size() >= 3:
			break
	if out.is_empty():
		return ""
	# голая стихия («создай огонь») — не предмет
	var all_school := true
	for t2 in out:
		var found := false
		for sk in schools.keys():
			if _match(t2, schools[sk].get("roots", [])):
				found = true
		if not found:
			all_school = false
	if all_school:
		return ""
	var lex2: Dictionary = content.get("lexicon", {})
	for group in ["surfaces", "statuses"]:
		var g: Dictionary = lex2.get(group, {})
		for t3 in out:
			for gk in g.keys():
				if _match(t3, g[gk]):
					return ""
	return " ".join(out)


## Эмодзи-картинка по корню слова; пустая строка — возьмётся картинка по форме.
static func _icon_of(tokens: PackedStringArray, lex: Dictionary) -> String:
	var icons: Dictionary = lex.get("icons", {})
	for t in tokens:
		for ic in icons.keys():
			if _match(t, icons[ic]):
				return str(ic)
	return ""


static func _shape_of(tokens: PackedStringArray, lex: Dictionary) -> String:
	var shapes: Dictionary = lex.get("shapes", {})
	for sk in shapes.keys():
		if _any(tokens, shapes[sk]):
			return sk
	return "box"


static func _nearest_enemies(board: BoardState, n: int) -> Array:
	var list: Array = board.active_enemies()
	var pc := board.player().cell
	list.sort_custom(func(a, b): return RulesUtil.dist(pc, a.cell) < RulesUtil.dist(pc, b.cell))
	return list.slice(0, n)


## Находит фишку нужного вида по корням из data: при нескольких — ближайшую к ученику.
static func _find_entity(board: BoardState, tokens: PackedStringArray, defs: Dictionary, kind: String) -> String:
	var pl := board.player()
	var best := ""
	var best_d := 999
	for e in board.entities.values():
		if not e.is_active() or e.kind != kind:
			continue
		var def: Dictionary = defs.get(e.def_id, {})
		var roots: Array = def.get("roots", [])
		var hit := false
		for t in tokens:
			if _match(t, roots) or t == str(e.id).to_lower():
				hit = true
				break
		if hit:
			var d := RulesUtil.dist(pl.cell, e.cell)
			if d < best_d:
				best_d = d
				best = e.id
	return best


static func _name_token(board: BoardState, tokens: PackedStringArray, id: String, content: Dictionary) -> String:
	var e := board.get_entity(id)
	if e == null:
		return ""
	var defs: Dictionary = content.get("enemies" if e.kind == "enemy" else "props", {})
	var roots: Array = Dictionary(defs.get(e.def_id, {})).get("roots", [])
	for t in tokens:
		if _match(t, roots):
			return t
	return ""


static func _target_name(board: BoardState, target: String) -> String:
	var e := board.get_entity(target)
	if e != null:
		return "ученик" if e.kind == "player" else e.name
	if target == "self":
		return "ученик"
	return "клетка " + target


## Клетка подальше от врагов — для «перенеси меня» без указания клетки.
static func _safe_cell(board: BoardState) -> String:
	var best := board.player().cell
	var best_score := -1
	for y in board.height:
		for x in board.width:
			var c := Vector2i(x, y)
			if not board.is_free(c) or board.surface_at(c) == "fire":
				continue
			var score := 99
			for e in board.active_enemies():
				score = mini(score, RulesUtil.dist(c, e.cell))
			if score > best_score:
				best_score = score
				best = c
	return RulesUtil.cell_to_str(best)


## Клетка подальше от ученика — для «отправь врага подальше».
static func _far_cell(board: BoardState) -> String:
	var pc := board.player().cell
	var best := pc
	var best_d := -1
	for y in board.height:
		for x in board.width:
			var c := Vector2i(x, y)
			if not board.is_free(c) or board.surface_at(c) == "lava":
				continue
			var d := RulesUtil.dist(c, pc)
			if d > best_d:
				best_d = d
				best = c
	return RulesUtil.cell_to_str(best)

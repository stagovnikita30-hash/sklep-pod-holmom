class_name Speech
extends RefCounted
## Правила речи. Кто может говорить, что произносит колдун, когда допустима реакция.
## Чистая логика: без сцены, звука и сети (звук играет Voice, картинку — TableView).
##  - мёртвые и бессловесные (voice.mute) не говорят никогда — только невербальный звук (voice.cry);
##  - реакция на заклинание — только после успеха или крита и только от живой, говорящей и реально задетой цели;
##  - колдун произносит формулу заклинания, а не сырой текст игрока: коды клеток («H7», «Е5») вырезаются.

## Звуки по типу существа: audio/sfx/cry_<тип>.wav.
## Неречевые звуки голоса (смех, визг, рык, крик, вдох, предсмертный крик): audio/sfx/cry_<тип>.wav —
## их играет говорящий враг, если у реплики нет записи (вместе с текстом облачком).
const CRIES := ["groan", "groan_f", "bones", "slime", "stone", "beast", "poof",
	"laugh", "laugh_hi", "laugh_f", "squeal", "growl", "grunt", "scream", "scream_f", "gasp", "gasp_f", "death", "death_f",
	"scream_g", "hurt_g", "gasp_g", "death_g"]
const MAX_SPOKEN_WORDS := 10

## Последняя выбранная строка для каждого ключа — чтобы шаблоны не повторялись подряд.
static var _last := {}
static var _re_cells: RegEx
static var _re_master: RegEx


## Говорит ли существо словами (жив, на столе, не немой).
static func can_speak(e: EntityState) -> bool:
	return e != null and e.is_active() and e.is_creature() and not is_mute(e)


static func is_mute(e: EntityState) -> bool:
	return RulesUtil.to_bool(e.voice.get("mute", false), false)


## Невербальный звук существа (стон, хруст костей, бульк, грохот камня, рык, хлопок).
static func cry(e: EntityState) -> String:
	var c := str(e.voice.get("cry", ""))
	return c if CRIES.has(c) else "groan"


## Неречевой звук говорящего существа для вида реплики (voice.cries: {"alert": "laugh", "hurt": "squeal", ...}).
## Нет своего звука на этот вид — "" (молчит, остаётся только текст).
static func cry_for(e: EntityState, kind: String) -> String:
	var m: Dictionary = e.voice.get("cries", {})
	var k := "taunt" if kind in ["warn", "react", "reaction"] else kind
	var c := str(m.get(k, m.get("hurt", "") if k == "reaction" else ""))
	return c if CRIES.has(c) else ""


## Задето ли существо событиями заклинания на самом деле: урон, статус, перенос, щит, лечение.
static func touched(events: Array, id: String) -> bool:
	for raw in events:
		var ev: Dictionary = raw
		if str(ev.get("target", "")) != id:
			continue
		match str(ev.get("type", "")):
			"damage":
				if int(ev.get("amount", 0)) > 0 or int(ev.get("absorbed", 0)) > 0:
					return true
			"status_add", "move", "link_absorb", "immune", "heal", "ward", "hand":
				return true
	return false


## Реплика-реакция на заклинание или {} если её быть не должно.
## Провал и дикая магия — без реакций: эффекта не было, значит и реагировать не на что.
## pool — записанные реакции по видам существ (narration.reactions). Если он передан, текст реакции берётся из него:
## у каждой такой реплики есть файл с голосом, и ИИ не тратит на неё токены (он называет только, кто реагирует).
## Нет ИИ-говорящего — движок сам берёт первого задетого говорящего врага.
static func reaction(board: BoardState, intent: Dictionary, outcome: String, events: Array, pool: Dictionary = {}) -> Dictionary:
	if outcome != "success" and outcome != "crit":
		return {}
	var r: Dictionary = intent.get("reaction", {})
	var line := str(r.get("line", "")).strip_edges()
	var id := str(r.get("speaker", ""))
	if id == "" and not pool.is_empty():
		for raw in events:
			var t := board.get_entity(str(Dictionary(raw).get("target", "")))
			if t != null and t.kind == "enemy" and can_speak(t) and pool.has(t.def_id) and touched(events, t.id):
				id = t.id
				break
	var e := board.get_entity(id)
	if id == "" or not can_speak(e) or not touched(events, id):
		return {}
	var recorded: Array = pool.get(e.def_id, []) if e != null else []
	if not recorded.is_empty():
		line = pick_fresh(recorded, "react_" + e.def_id, line + str(board.turn), 3)
	if line == "":
		return {}
	if asks_who(line) and sees_caster(board, e):
		# враг стоит перед учеником и знает, кто колдует: «кто это сделал?» — глупо; берём его собственную реплику боли
		var own: Array = e.lines.get("hurt", [])
		if own.is_empty():
			return {}
		line = str(pick_fresh(own, "hurt_" + str(e.def_id), line))
	return {"speaker": id, "line": line}


## Реплика спрашивает, кто это сделал («Кто это кинул?», «Кто здесь?»).
static func asks_who(line: String) -> bool:
	var re := RegEx.new()
	re.compile("(?<!\\p{L})кто(?!\\p{L})")
	return re.search(line.to_lower()) != null


## Враг видит колдуна: уже заметил ученика или тот в прямой видимости.
static func sees_caster(board: BoardState, e: EntityState) -> bool:
	var pl := board.player()
	if pl == null or e == null:
		return false
	return e.alerted or board.line_clear(e.cell, pl.cell)


## Что ученик говорит вслух перед магией: только название заклинания с карточки.
static func spell_name(intent: Dictionary, templates: Array = []) -> String:
	var title := spoken(str(intent.get("title", "")).replace("«", "").replace("»", "").strip_edges())
	if title == "" or title == "Безымянное плетение":
		return incantation(intent, templates)
	if not (title.ends_with("!") or title.ends_with(".") or title.ends_with("?")):
		title += "!"
	return title


## Вырезает коды клеток («H7», «на клетку Е5») — их не произносят вслух.
static func strip_cells(text: String) -> String:
	if _re_cells == null:
		_re_cells = RegEx.new()
		# необязательный предлог и слово «клетка», затем буква (латиница или кириллица) и номер; буква не часть слова
		_re_cells.compile("(?i)(?:(?<!\\p{L})(?:на|в|во|к|ко|до|из|с|со|у|от|по)\\s+)?(?:(?<!\\p{L})(?:клетк\\p{L}*|пол[еюяи])\\s+)?(?<![\\p{L}\\d])[A-Xa-xА-ЯЁа-яё]-?\\d{1,2}(?![\\p{L}\\d])")
	var t := _re_cells.sub(text, "", true)
	return tidy(t)


## Сжимает пробелы и висящие знаки препинания после вырезания.
static func tidy(text: String) -> String:
	var t := text.replace("\n", " ").replace("\t", " ")
	while t.contains("  "):
		t = t.replace("  ", " ")
	for p in [",", ".", "!", "?", ";", ":"]:
		t = t.replace(" " + p, p)
	while t.contains(",,"):
		t = t.replace(",,", ",")
	t = t.strip_edges()
	while t.begins_with(",") or t.begins_with("—") or t.begins_with("-"):
		t = t.substr(1).strip_edges()
	while t.ends_with(",") or t.ends_with("—") or t.ends_with("-"):
		t = t.left(t.length() - 1).strip_edges()
	return t


## Текст, который произносит колдун: формула заклинания от ИИ, иначе — по шаблону из названия.
static func incantation(intent: Dictionary, templates: Array = []) -> String:
	var t := spoken(str(intent.get("incantation", "")))
	if t.split(" ", false).size() >= 2:
		return t
	var title := str(intent.get("title", "")).strip_edges()
	if title == "":
		return t
	var tpl := "{title}!"
	if not templates.is_empty():
		tpl = pick_fresh(templates, "incantation", title)
	return spoken(tpl.replace("{title}", title))


## Озвучиваемая строка: без кодов клеток, без «хозяина», не длиннее MAX_SPOKEN_WORDS слов.
static func spoken(text: String) -> String:
	var t := polite(strip_cells(text))
	var words := t.split(" ", false)
	if words.size() > MAX_SPOKEN_WORDS:
		t = " ".join(words.slice(0, MAX_SPOKEN_WORDS))
		t = tidy(t)
		if not (t.ends_with("!") or t.ends_with(".") or t.ends_with("?")):
			t += "!"
	return t


## Враги не называют ученика «хозяином»: слово заменяется на «ученик» в нужном падеже.
static func polite(text: String) -> String:
	if _re_master == null:
		_re_master = RegEx.new()
		_re_master.compile("([ХхXx])озя(ин|ина|ину|ином|ине|ева|ев|евам|евами|евах)(?!\\p{L})")
	var endings := {"ин": "", "ина": "а", "ину": "у", "ином": "ом", "ине": "е", "ева": "и", "ев": "ов", "евам": "ам", "евами": "ами", "евах": "ах"}
	var out := text
	for m in _re_master.search_all(text):
		var first := m.get_string(1)
		var word := ("У" if first == first.to_upper() else "у") + "ченик" + str(endings.get(m.get_string(2), ""))
		out = out.replace(m.get_string(0), word)
	return out


## Как RulesUtil.pick, но та же строка не выпадает два раза подряд для одного ключа.
static func pick_fresh(list: Array, key: String, seed_text: String, salt: int = 0) -> String:
	if list.is_empty():
		return ""
	var i := list.find(RulesUtil.pick(list, seed_text, salt))
	if list.size() > 1 and str(list[i]) == str(_last.get(key, "")):
		i = (i + 1) % list.size()
	_last[key] = str(list[i])
	return str(list[i])

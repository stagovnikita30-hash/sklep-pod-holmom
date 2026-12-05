# Этап 9: персонажи и враги — на тела капитана (char:c_*, tools/custom_models.json). Разовая правка данных,
# повторный запуск ничего не ломает (ищет прежние значения). python -I -X utf8 tools/swap_to_custom.py
#   combat.json   — враги на «model» KayKit-скелетов → char:c_*, их предметы в руках — из профиля тела (items убраны);
#                   враги с «look» остаются с ним (облик ниже).
#   looks.json    — облик врагов: base → char:c_*, без перекраски/пропорций/скрытия частей (у тел свои текстуры);
#                   у боссов остаётся кайма (rim), свечение, затемнение (val_mul), прозрачность призрака.
#                   Облики жителей убраны: жители берут тело прямо в world.json.
#   world.json    — жители: model → char:c_*, look/items/body убраны.
#   companions.json, player.json, living_world.json (тела врагов мира) — пути тел.
import io, json, os, re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def rd(p):
	return io.open(os.path.join(ROOT, p), encoding="utf8").read()


def wr(p, s):
	io.open(os.path.join(ROOT, p), "w", encoding="utf8", newline="\n").write(s)


# ---- враги на моделях KayKit-скелетов
ENEMY_BODY = {"swordsman": "c_skeleton", "minion": "c_skeleton", "brood": "c_skeleton", "archer": "c_skel_archer",
	"brute": "c_brute", "warlord": "c_skel_viking", "guard": "c_skel_viking", "crossbowman": "c_archer",
	"warlock": "c_dark_mage"}
LOOK_BODY = {"goblin": "c_goblin", "gnome": "c_gnome", "ogre": "c_ogre", "ogre_chief": "c_orc_king",
	"bull": "c_viking_dwarf", "golem": "c_golem", "dark_knight": "c_dark_knight", "headsman": "c_barbarian",
	"vampire_lord": "c_dark_knight", "victim": "c_old_man", "cultist": "c_assassin", "ice_mage": "c_ice_mage",
	"witch": "c_witch", "mushroom": "c_mushroom", "skeleton_mage": "c_dark_mage",
	"archbishop_mind": "c_white_mage", "archbishop_hand": "c_dark_mage", "echo": "c_dark_mage"}
NPC_BODY = {"Староста": "c_old_man", "Травница": "c_hood", "Стражник": "c_warrior", "Торговка": "c_anime",
	"Мастер Ирма": "c_ranger", "Гном-кузнец": "c_dwarf_helm", "Мельник": "c_cook", "Наёмник Ярослав": "c_barbarian",
	"Рыцарь Ратибор": "c_knight", "Барон Всеволод": "c_king", "Капитан стражи": "c_knight", "Горожанка": "c_witch2",
	"Торговец": "c_bear_hat", "Подмастерье": "c_dwarf", "Лесоруб": "c_warrior", "Привратник Фрол": "c_knight",
	"Привратник Савва": "c_dwarf", "Возчик Тимофей": "c_bear_hat", "Пекарь Степан": "c_cook", "Алёнка": "c_ranger",
	"Рыбак Ефим": "c_old_man", "Бабка Матрёна": "c_hood", "Менестрель Лука": "c_bard", "Мальчишка Петька": "c_bard",
	"Жрица Агафья": "c_white_mage", "Подручный Митяй": "c_dwarf_helm"}
KEEP_FX = ("rim", "rim_color", "emission", "emission_energy", "alpha")
DARKEN = {"headsman", "vampire_lord", "victim"}   # затемнение — часть облика босса

# combat.json: свой формат (отступ 2, массивы построчно) — правка текста внутри блока врага
s = rd("data/combat.json")
data = json.loads(s)
for eid, body in ENEMY_BODY.items():
	m = re.search(r'\n    "%s": \{\n' % re.escape(eid), s)
	assert m, eid
	start = m.end()
	end = s.index('\n    },', start) if '\n    },' in s[start:] else len(s)
	nxt = re.search(r'\n    "[a-z_]+": \{\n', s[start:])
	end = start + nxt.start() if nxt else len(s)
	block = s[start:end]
	block = re.sub(r'"model": "[^"]*"', '"model": "char:%s"' % body, block, count=1)
	block = re.sub(r'\n      "items": \[\n(?:        .*\n)*?      \],', "", block, count=1)
	s = s[:start] + block + s[end:]
new = json.loads(s)
for eid, body in ENEMY_BODY.items():
	assert new["enemies"][eid]["model"] == "char:" + body, eid
	assert "items" not in new["enemies"][eid], eid
wr("data/combat.json", s)

# looks.json: строка на облик
looks = json.loads(rd("data/looks.json"))
out = ['{', '  "_comment": ' + json.dumps("Облик врагов и союзников (этап 9 — тела капитана): base — тело char:<id> "
	"(data/characters/profiles.json), height — рост (м; герой 1,74). Тела не перекрашиваются — у них свои текстуры; "
	"recolor здесь — только кайма боссов (rim, rim_color), свечение (emission, emission_energy), затемнение (val_mul) "
	"и прозрачность призрака (alpha), см. ActorView._glow. float — парит над землёй (м). Жители — прямо в "
	"data/world.json → npcs → model.", ensure_ascii=False) + ","]
rows = []
for k, v in looks.items():
	if k.startswith("_") or k not in LOOK_BODY:
		continue
	d = {"name": v.get("name", k), "base": "char:" + LOOK_BODY[k], "height": v.get("height", 1.75)}
	rc = {x: v.get("recolor", {})[x] for x in KEEP_FX if x in v.get("recolor", {})}
	if k in DARKEN and "val_mul" in v.get("recolor", {}):
		rc["val_mul"] = v["recolor"]["val_mul"]
	if rc:
		d["recolor"] = rc
	if "float" in v:
		d["float"] = v["float"]
	rows.append('  %s: %s' % (json.dumps(k), json.dumps(d, ensure_ascii=False, separators=(", ", ": "))))
out.append(",\n".join(rows))
out.append("}")
txt = "\n".join(out) + "\n"
json.loads(txt)
wr("data/looks.json", txt)

# world.json: отступ 1
w = json.loads(rd("data/world.json"))
for n in w["npcs"]:
	b = NPC_BODY.get(n.get("name", ""))
	if b is None:
		print("нет тела для жителя", n.get("name"))
		continue
	n["model"] = "char:" + b
	for k in ("look", "items", "body"):
		n.pop(k, None)
wr("data/world.json", json.dumps(w, ensure_ascii=False, indent=1) + "\n")

# companions.json / player.json / living_world.json — текстом
c = rd("data/companions.json")
c = c.replace('"model": "res://assets/kaykit/adventurers/characters/Barbarian.glb", "look": "mercenary"', '"model": "char:c_barbarian", "look": ""')
c = c.replace('"model": "res://assets/kaykit/adventurers/characters/Knight.glb", "look": ""', '"model": "char:c_knight", "look": ""')
json.loads(c)
wr("data/companions.json", c)
p = rd("data/player.json")
p = p.replace('"model": "char:hero"', '"model": "char:c_hero"')
p = p.replace('— прежнее тело, вернуть заменой model', '— прежнее тело; до этапа 9 — char:hero (болванка своего конвейера)')
json.loads(p)
wr("data/player.json", p)
lw = rd("data/living_world.json")
lw = re.sub(r'("body": )"grunt"', r'\1"c_assassin"', lw)
lw = re.sub(r'("body": )"brute"', r'\1"c_brute"', lw)
json.loads(lw)
wr("data/living_world.json", lw)
print("ok")

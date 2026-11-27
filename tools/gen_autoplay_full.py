# Собирает tests/autoplay/full.json — бот проходит игру целиком нажатиями: деревня (задание, травы, лагерь), склеп
# (бои, факелы, ящики, ветер, ключи, громила, воевода), возвращение к старосте — колокол.
# Запуск: python -I tools/gen_autoplay_full.py
import io
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
T = []


def w(c, r):
    """Клетка склепа → x, z."""
    return [round((c - 10) * 4.0, 2), round((r - 10) * 4.0, 2)]


def go(*pts, **kw):
    T.append(dict({"do": "goto", "path": [list(p) for p in pts], "timeout": kw.pop("timeout", 40)}, **kw))


def use(name, *pts, **kw):
    T.append(dict({"do": "use", "name": name, "path": [list(p) for p in pts], "timeout": kw.pop("timeout", 25)}, **kw))


def fight(*names, timeout=90):
    T.append({"do": "fight", "names": list(names), "timeout": timeout})


def cast(spell, at, frm, timeout=20):
    T.append({"do": "cast", "spell": spell, "at": at, "from": list(frm), "timeout": timeout, "wait": 1.4})


def talk(name, choices, *pts):
    T.append({"do": "talk", "name": name, "choices": choices, "path": [list(p) for p in pts], "timeout": 60})


def expect(**kw):
    T.append(dict({"do": "expect"}, **kw))


def shot(name):
    T.append({"do": "shot", "name": name})


# ---------------------------------------------------------------- деревня
T.append({"do": "checkpoint"})
shot("01_старт")
talk("Староста", [1], (0.0, 6.0), (-6.9, -10.0))     # староста — у ратуши
expect(game={"quest_bell": 1})
talk("Травница", [1], (-4.0, 6.5), (-8.6, 4.4))
expect(game={"quest_herbs": 1})
# мир 27.11: город на возвышенности (спуск к реке — по дороге на север), лагерь — на востоке под обрывом,
# кладбище и склеп — далеко на северо-западе, через мост и лесом
DOWN = [(0.0, -10.0), (0.0, -20.0), (0.0, -32.0), (0.0, -44.0)]                     # с возвышенности к реке
EAST = [(0.0, -46.0), (25.0, -43.0), (50.0, -36.0), (66.0, -26.0), (74.0, -19.0)]   # низом к лагерю
NW = [(0.0, -50.0), (0.0, -58.0), (0.0, -66.0), (0.0, -72.0), (-30.0, -90.0), (-62.0, -104.0), (-88.0, -116.0), (-100.0, -127.0)]
go((-4.0, -2.0), *DOWN, (-10.0, -48.0), (-19.5, -50.2), timeout=60)
use("Трава-река", (-20.6, -50.1))
# лагерь гоблинов: настоящий бой
go((-10.0, -48.0), *EAST, timeout=90)
fight("Лесной-рубака-1", "Лесной-рубака-2", timeout=120)
use("Сундук-лагерь", (85.0, -25.4))
use("Трава-лагерь", (78.0, -26.6))
go((77.0, -18.0), (71.0, -17.0))
fight("Лесной-стрелок", timeout=60)
expect(flag={"camp_clear": True})
shot("02_лагерь")
# через мост и лесом на кладбище за травой
go(*reversed(EAST[1:-1]), *NW, (-95.0, -138.0), (-92.0, -141.0), timeout=150)
use("Трава-кладбище", (-91.8, -142.3))
expect(game={"item_moon_herb": 3})
go((-95.0, -138.0), *reversed(NW), *reversed(DOWN), (-4.0, -2.0), timeout=150)
talk("Травница", [], (-8.6, 4.4))
expect(game={"spell_ward": True, "quest_herbs": 2})
shot("03_оберег")
# к склепу
go((-4.0, -2.0), *DOWN, *NW, (-100.0, -140.0), (-100.0, -147.5), timeout=150)
use("Вход-склеп", (-100.0, -148.6))
T.append({"do": "wait_level", "id": "crypt", "timeout": 10})

# ---------------------------------------------------------------- склеп
T.append({"do": "checkpoint"})
go((0, 14.0), timeout=20)
fight("Костяшка-1")
go((0, 11.0), (0, 6.0), timeout=20)
fight("Рубака-1", "Рубака-2", timeout=120)
use("Жаровня-зал", (-5.6, 7.0))
T.append({"do": "checkpoint"})
# факелы → решётка → ключ №1
go((-6.0, 0.0), (-12.5, 0.0), timeout=20)
fight("Костяшка-2", "Костяшка-3", timeout=90)
cast(1, "Факел-1", (-19.2, -3.2))
cast(1, "Факел-2", (-19.2, 6.4))
cast(1, "Факел-3", (-13.6, 4.0))
T.append({"do": "wait", "sec": 1.2})
expect(flag={"open_Решётка-А": True})
go((-20.0, 7.0), (-20.0, 12.5), timeout=20)
use("Сундук-А", (-21.6, 13.8), wait=2.4)
expect(game={"item_key": 1})
# дверь №1, ящик на плиту
go((-20.0, 7.0), (-14.0, 1.0), (-6.0, 0.0), (6.0, 0.0), timeout=30)
use("Дверь-1", (8.0, 0.0))
go((12.5, 0.0), (12.5, 7.0), (16.0, 7.2), timeout=20)
T.append({"do": "push", "block": "Ящик-Б", "to": [16.0, -1.0], "axis": "z", "timeout": 30})
go((14.4, 0.4), (14.4, -1.0), timeout=15)
T.append({"do": "push", "block": "Ящик-Б", "to": [24.0, -1.0], "axis": "x", "timeout": 30})
T.append({"do": "wait", "sec": 1.2})
expect(flag={"open_Решётка-М": True})
shot("04_ящик")
# громила
go((20.0, -3.5), (20.0, -10.0), timeout=20, fight=False)
fight("Громила", timeout=180)
T.append({"do": "wait", "sec": 1.5})
use("Сундук-М", (24.4, -13.6), wait=2.4)
# дверь №2, свиток ветра, ветер через барьер
use("Дверь-2", (20.0, -17.0), (20.0, -19.8))
go((20.0, -21.4), (24.5, -23.6), (24.5, -30.2), timeout=25, spikes=["Шипы-4"])
use("Сундук-В", (21.9, -31.8), wait=2.4)
expect(game={"spell_wind": True})
go((22.2, -33.4), (18.3, -33.4), timeout=15)
cast(2, "Ящик-В", (18.3, -33.3))
T.append({"do": "wait", "sec": 1.0})
expect(flag={"open_Короткий-путь": True})
shot("05_ветер")
go((24.5, -30.2), (24.5, -23.6), timeout=20)
go((20.0, -21.4), (20.0, -17.0), (13.5, -8.0), (6.0, -8.0), timeout=30, spikes=["Шипы-4"])
# плита за барьером → багровый ключ
go((-6.0, -8.0), (-12.5, -8.0), timeout=20)
fight("Рубака-3", timeout=90)
# лучник в жёлобе: сбить огнём через барьер (иначе встаёт на пути ящика)
cast(1, "Стрелок-3", (-14.0, -16.9))
cast(1, "Стрелок-3", (-14.0, -16.9))
T.append({"do": "wait", "sec": 1.0})
cast(2, "Ящик-Л", (-14.0, -16.9))
T.append({"do": "wait", "sec": 0.6})
expect(node={"Ящик-Л": {"x": -14.0, "z": -22.0}})
cast(2, "Ящик-Л", (-14.0, -16.9))
T.append({"do": "wait", "sec": 1.2})
expect(flag={"open_Решётка-К": True})
go((-17.0, -14.5), (-24.0, -16.0), timeout=20)
use("Сундук-К", (-26.2, -18.0), wait=2.4)
expect(game={"item_boss_key": 1})
# воевода
go((-17.0, -14.5), (-12.0, -8.0), (-6.0, -8.0), timeout=30)
use("Дверь-босса", (0.0, -7.8))
go((0.0, -11.0), timeout=10)
use("Жаровня-сени", (0.0, -12.6))
T.append({"do": "checkpoint"})
go((0.0, -15.0), (0.0, -19.0), fight=False, timeout=15)
fight("Воевода", timeout=420)
T.append({"do": "wait", "sec": 2.5})
expect(flag={"clear_X": True})
shot("06_воевода")
go((0.0, -30.0), (0.0, -35.2), timeout=20)
use("Сундук-R", (0.0, -36.6), wait=2.4)
expect(flag={"shard": True})
# вниз, в пещеры: маршрут пещер из tests/autoplay/caves.json (собирает tools/gen_autoplay_caves.py), без «выдачи» ветра
go((-1.0, -38.0), (-4.0, -40.0), (-4.0, -43.0), timeout=20, fight=False)
T.append({"do": "wait_level", "id": "caves", "timeout": 10})
with io.open(os.path.join(ROOT, "tests", "autoplay", "caves.json"), encoding="utf-8") as cf:
    for ct in json.load(cf)["tasks"]:
        if ct["do"] not in ("grant", "end"):
            T.append(ct)
T.append({"do": "goto", "path": [[-8.0, -28.6], [-6.4, -30.4]], "timeout": 15, "fight": False})
T.append({"do": "use", "name": "Портал-пещеры", "path": [[-7.6, -30.4]], "timeout": 20})
T.append({"do": "wait_level", "id": "world", "timeout": 10})

# ---------------------------------------------------------------- домой: колокол
T.append({"do": "checkpoint"})
go((-100.0, -140.0), *reversed(NW), *reversed(DOWN), (0.0, -4.0), timeout=150)
talk("Староста", [], (-6.9, -10.0))
expect(game={"quest_bell": 2}, flag={"bell_rings": True})
shot("07_колокол")
T.append({"do": "end"})

doc = {"_comment": "Бот проходит игру целиком (собрано tools/gen_autoplay_full.py — правь генератор). Только нажатия: ходьба, бой, "
                   "головоломки, разговоры. Без окна: --headless --fixed-fps 60.", "level": "world", "tasks": T}
path = os.path.join(ROOT, "tests", "autoplay", "full.json")
with io.open(path, "w", encoding="utf-8", newline="\n") as f:
    f.write("{\n")
    f.write('  "_comment": %s,\n' % json.dumps(doc["_comment"], ensure_ascii=False))
    f.write('  "level": "world",\n  "tasks": [\n')
    f.write(",\n".join("    " + json.dumps(t, ensure_ascii=False) for t in T))
    f.write("\n  ]\n}\n")
print("задач", len(T))

# та же игра со спутниками с самого начала (Ярослав и Ратибор): плиты, ловушки, сценки боссов — спутники не мешают
TP = [T[0], {"do": "grant", "companions": ["yaroslav", "ratibor"]}] + T[1:]
path = os.path.join(ROOT, "tests", "autoplay", "full_party.json")
with io.open(path, "w", encoding="utf-8", newline="\n") as f:
    f.write("{\n")
    f.write('  "_comment": %s,\n' % json.dumps("Вся игра со спутниками (собрано tools/gen_autoplay_full.py — правь генератор).",
                                             ensure_ascii=False))
    f.write('  "level": "world",\n  "tasks": [\n')
    f.write(",\n".join("    " + json.dumps(t, ensure_ascii=False) for t in TP))
    f.write("\n  ]\n}\n")

# та же игра со всеми заказами гильдии с начала: именные монстры стоят в своих комнатах — головоломкам не мешают
TC = [T[0], {"do": "grant", "quests": {"c_goblin": 1, "c_witch": 1, "c_knight": 1, "c_bull": 1}}] + T[1:]
path = os.path.join(ROOT, "tests", "autoplay", "full_contracts.json")
with io.open(path, "w", encoding="utf-8", newline="\n") as f:
    f.write("{\n")
    f.write('  "_comment": %s,\n' % json.dumps("Вся игра со всеми заказами гильдии (собрано tools/gen_autoplay_full.py — правь генератор).",
                                             ensure_ascii=False))
    f.write('  "level": "world",\n  "tasks": [\n')
    f.write(",\n".join("    " + json.dumps(t, ensure_ascii=False) for t in TC))
    f.write("\n  ]\n}\n")

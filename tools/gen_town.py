# Город вокруг деревни (по просьбе капитана: «город больше, карта больше»): дописывает в data/world.json новые районы.
# Этап 9: после перезапуска — python -I -X utf8 tools/swap_to_custom.py (жители снова на телах капитана char:c_*; этот скрипт пишет KayKit).
# Старое (староста, мост, склеп, лагерь, площадь с колоколом) не двигаем — на нём сценарии и маршрут бота.
#   юг:      торговая площадь с рынками, таверной и кузницей, главная улица к церкви, поля и лесопилка на западе;
#   восток:  холм с замком, башнями, казармами и стрельбищем;
#   север:   сторожевая башня у моста, водяная мельница на реке.
# Повторный запуск заменяет всё, что добавил раньше (пометка "gen": "town"). Город стоит на возвышенности
# (terrain.plateaus в data/world.json, высота 8 м, обрывы); размер мира и горы — там же, не здесь.
# Запуск: python -I tools/gen_town.py
import io
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PATH = os.path.join(ROOT, "data", "world.json")
d = json.load(io.open(PATH, encoding="utf-8"))
G = "town"

t = d["terrain"]
t["pads"] = [p for p in t["pads"] if not (len(p) > 5 and p[5] == G)]
t["roads"] = [r for r in t["roads"] if not (len(r) > 4 and r[4] == G)]
d["props"] = [p for p in d["props"] if p.get("gen") != G]
d["npcs"] = [n for n in d["npcs"] if n.get("gen") != G]
d["signs"] = []
d["castle"] = {"c": [66, 40], "r": 22.5, "seg": 18, "gate_angle": 186}     # стена с воротами — World._build_castle

# ратуша вместо дома у площади (староста — в ратуше, не на площади); бочка с её места — к крыльцу
d["props"] = [p for p in d["props"] if not (p["model"] == "hex/building_home_B_red.gltf" and p["at"] == [-15.0, -10.0])]
for p in d["props"]:
    if p["model"] == "hex/barrel.gltf" and p["at"] == [-12.0, -6.0]:
        p["at"] = [-8.6, -5.2]
for n in d["npcs"]:
    if n["id"] == "Староста":
        n["model"] = "res://assets/kaykit/adventurers/characters/Barbarian.glb"
        n["look"] = "elder"
        n["at"] = [-9.2, -10.0]
        n["yaw"] = -90                    # лицом к площади (yaw −90 — смотрит на +x)

# ---------------------------------------------------------------- рельеф: ровные площадки и дороги
t["pads"] += [
    [66, 40, 24, 14.0, 3, G],      # холм с замком: выше города, кругом обрыв, въезд — пандус к воротам
    [-66, 30, 12, 0.0, 6, G],      # лесопилка (внизу, под обрывом)
    [-64, 62, 16, 0.0, 6, G],      # поля
    [-36, -48, 6, 0.2, 4, G],      # водяная мельница у реки
    [9, -49, 4, 0.0, 3, G],        # сторожевая башня у моста
]
t["roads"] += [
    [0, 20, 0, 62, G],             # главная улица на юг, к церкви
    [0, 34, 24, 35, G],            # к замку: по улице, дальше пандус к воротам
    [24, 35, 46, 38, G],
    [-10, 44, -30, 40, G],         # к лесопилке: по городу, дальше пандус вниз
    [-30, 40, -60, 34, G],
    [-60, 34, -62, 52, G],         # к полям
    [0, -46, -32, -48, G],         # вдоль реки к мельнице
]


def prop(model, x, z, yaw=0, scale=6.0, solid=True, dy=0.0):
    p = {"model": "hex/" + model + ".gltf", "at": [x, z], "yaw": yaw, "scale": scale, "solid": solid, "gen": G}
    if dy:
        p["dy"] = dy
    d["props"].append(p)


# ---------------------------------------------------------------- ратуша и гильдия у северного обрыва
prop("building_barracks_red", -15, -10, 90, 5.5)                 # ратуша: каменная, с башенками
prop("flag_blue", -10.5, -14.6, 0, 3.0, False)
prop("flag_blue", -10.5, -5.4, 0, 3.0, False)
d["signs"].append({"text": "Ратуша", "at": [-8.4, -14.2], "yaw": 90})
d["signs"].append({"text": "Гильдия авантюристов", "at": [-9.6, -25.0], "yaw": 90})   # гильдия — бывшая таверна у обрыва

# ---------------------------------------------------------------- торговая площадь и главная улица
prop("building_market_blue", -9.5, 39, 90, 4.5)
prop("building_market_red", 9.5, 39, -90, 4.5)
prop("building_market_green", -9.5, 52, 90, 4.5)
prop("building_well_green", 5.5, 47, 0, 3.6)
prop("building_tavern_yellow", 18, 46, -90, 6.0)
prop("building_blacksmith_blue", -18, 46, 90, 5.5)
prop("building_home_A_red", -16, 31, 90, 6.5)
prop("building_home_B_blue", 16, 30, -90, 6.5)
prop("building_home_A_green", -16, 60, 90, 6.5)
prop("building_home_B_yellow", 16, 60, -90, 6.5)
prop("building_church_blue", 0, 72, 180, 7.5)
prop("building_stage_A", 9.5, 53, -90, 5.0)
for x, z, y, m in [(-6, 44, 30, "wheelbarrow"), (6.5, 41, 0, "crate_B_big"), (7.5, 42.2, 20, "crate_open"),
                   (-6.5, 55, 0, "pallet"), (-5.8, 55.6, 0, "sack"), (-12.5, 44, 0, "barrel"), (-12.6, 45.1, 0, "barrel"),
                   (13, 49, 0, "barrel"), (12.6, 50.2, 0, "crate_A_big")]:
    prop(m, x, z, y, 2.6, False)
for x, z, m in [(-4, 36, "flag_blue"), (4, 36, "flag_yellow"), (-4, 64, "flag_red"), (4, 64, "flag_blue")]:
    prop(m, x, z, 0, 3.0, False)

# ---------------------------------------------------------------- замок на восточном холме
prop("building_castle_blue", 66, 44, -60, 8.0)
prop("building_tower_A_red", 52, 30, 0, 6.0)
prop("building_tower_B_yellow", 78, 54, 0, 6.0)
prop("building_barracks_red", 52, 52, 30, 6.0)
prop("building_archeryrange_red", 74, 28, -30, 6.0)
for x, z in [(70, 22), (73, 21), (76, 20)]:
    prop("target", x, z, 200, 2.8, False)
prop("weaponrack", 56, 46, 30, 2.8, False)
prop("bucket_arrows", 68, 25, 0, 2.6, False)
prop("flag_blue", 58, 38, 0, 3.2, False)

# ---------------------------------------------------------------- запад: лесопилка и поля
prop("building_lumbermill_green", -68, 30, 60, 6.0)
for x, z, y in [(-60, 26, 10), (-61, 36, -20), (-74, 22, 40)]:
    prop("resource_lumber", x, z, y, 3.0, False)
prop("tree_single_A_cut", -76, 38, 0, 4.0, False)
for x, z in [(-58, 56), (-70, 56), (-58, 68), (-70, 68)]:
    prop("building_grain", x, z, 0, 6.0, False, -0.85)       # плитка поля — вровень с землёй
prop("wheelbarrow", -64, 50, 60, 2.6, False)

# ---------------------------------------------------------------- север: башня у моста, мельница на реке
prop("building_tower_A_red", 9, -49, 0, 5.0)
prop("building_watermill_blue", -36, -49, 180, 6.0)

# ---------------------------------------------------------------- жители: ходят по улицам, у каждого пара реплик
R = "res://assets/kaykit/adventurers/characters/"


def npc(id_, name, dlg, model, at, yaw=0, path=None, items=None, look=None, height=1.95, **life):
    """life: anim — поза, когда стоит; work, work_every — работа на месте; cart — тележка (goods, logs)."""
    n = {"id": id_, "name": name, "dialogue": "res://dialogue/" + dlg + ".dtl", "model": R + model + ".glb",
         "items": items or [], "height": height, "at": at, "yaw": yaw, "gen": G}
    if path:
        n["path"] = path
    if look:
        n["look"] = look
    n.update(life)
    d["npcs"].append(n)


npc("Мастер Ирма", "Мастер Ирма", "guild", "Rogue", [-10.4, -21.5], -90, items=["2H_Crossbow"])      # гильдия авантюристов
npc("Гном-кузнец", "Гном-кузнец", "smith_gnome", "Barbarian", [-13.5, 47.5], -90, look="gnome", height=1.35,
    work="1H_Melee_Attack_Chop", work_every=1.7)
npc("Мельник", "Мельник", "miller", "Barbarian", [-33, -45], 160)
npc("Наёмник Ярослав", "Наёмник Ярослав", "mercenary", "Barbarian", [-8.8, -17.6], -90, look="mercenary", height=2.0,
    companion="yaroslav")                                                     # нанять в охрану (спутник)
npc("Рыцарь Ратибор", "Рыцарь Ратибор", "knight", "Knight", [56.5, 33.5], 90, items=["1H_Sword", "Round_Shield"], height=2.1,
    companion="ratibor")                                                      # в замке, у капитана
npc("Барон Всеволод", "Барон Всеволод", "baron", "Barbarian", [54.0, 40.5], 90, look="baron", height=2.05)   # в замке
npc("Капитан стражи", "Капитан стражи", "captain", "Knight", [58, 36], -120, items=["1H_Sword", "Round_Shield"])
npc("Горожанка", "Горожанка", "citizen", "Rogue", [-3, 30], 0, path=[[-3, 30], [-3, 44], [-7, 50], [-3, 60]])
npc("Торговец", "Торговец", "trader", "Barbarian", [3, 50], 180, path=[[3, 50], [3, 40], [7, 34]], look="trader")
npc("Подмастерье", "Подмастерье", "apprentice", "Barbarian", [12, 36], -90, path=[[12, 36], [24, 35], [34, 36]], look="apprentice", height=1.7)
npc("Лесоруб", "Лесоруб", "woodcutter", "Barbarian", [-58, 32], 60, path=[[-58, 32], [-44, 38], [-30, 40], [-14, 44]], items=["1H_Axe"])
npc("Привратник Фрол", "Привратник Фрол", "gate_frol", "Knight", [41.4, 34.9], 90, items=["1H_Sword", "Round_Shield"])
npc("Привратник Савва", "Привратник Савва", "gate_savva", "Knight", [41.6, 40.5], 90, items=["1H_Sword"])

# ---------------------------------------------------------------- 27.11: больше жителей, у каждого свои реплики и дела
npc("Возчик Тимофей", "Возчик Тимофей", "carter", "Barbarian", [2.0, 40.0], 0, path=[[2.0, 40.0], [2.0, 30.0], [2.0, 18.0], [4.0, 9.0]],
    cart="goods")
npc("Пекарь Степан", "Пекарь Степан", "baker", "Barbarian", [13.2, 36.0], -90, look="baker", height=1.95,
    work="Interact", work_every=3.2)
npc("Алёнка", "Алёнка", "girl", "Rogue", [-3.4, 8.8], 180, look="girl", height=1.25)
npc("Рыбак Ефим", "Рыбак Ефим", "fisher", "Barbarian", [-5.0, -51.8], 0, look="fisher", height=1.9, anim="Sit_Floor_Idle")
npc("Бабка Матрёна", "Бабка Матрёна", "granny", "Rogue_Hooded", [-6.2, -0.6], 180, look="granny", height=1.65, anim="Sit_Floor_Idle")
npc("Менестрель Лука", "Менестрель Лука", "minstrel", "Barbarian", [12.6, 50.2], -90, look="minstrel", height=1.9,
    work="Cheer", work_every=4.5)
npc("Мальчишка Петька", "Мальчишка Петька", "boy", "Barbarian", [-4.0, 38.5], 90, look="boy", height=1.2,
    path=[[-4.0, 38.5], [4.0, 38.5], [4.0, 52.0], [-4.0, 52.0], [-4.0, 40.0]])
npc("Жрица Агафья", "Жрица Агафья", "priestess", "Mage", [0.0, 64.5], 0, look="priestess", height=1.95)
npc("Подручный Митяй", "Подручный Митяй", "logger", "Barbarian", [-58.0, 36.0], 90, path=[[-58.0, 36.0], [-44.0, 38.0], [-30.0, 40.0],
    [-16.0, 44.0]], cart="logs")

# фонари на улицах: зажигаются в сумерках (SkyCycle)
d["lamps"] = [[-5.5, -4.5], [6.0, -6.5], [-7.0, 9.5], [7.0, 10.0], [3.5, -19.0], [-3.2, 22.0], [3.2, 30.0], [-3.2, 41.0],
              [3.2, 52.5], [-3.2, 61.0], [3.2, 66.0], [-11.0, -19.0], [20.0, 36.0], [40.0, 35.0]]

# дом героя: бывший жёлтый дом у площади (дверь на запад), вывеска; из дома герой выходит сюда (spawns.home)
d["hero_home"] = {"door": [11.3, 13.5]}
d["spawns"]["home"] = {"at": [9.6, 13.5], "yaw": 90}
d["signs"].append({"text": "Твой дом", "at": [10.6, 10.6], "yaw": -90})

# вещи для заданий жителей: лежат, пока задание взято (World._sync_quest_items)
d["quest_items"] = [
    {"item": "nails", "title": "Ящик гвоздей", "quest": "q_nails", "at": [86.5, -13.0], "model": "hex/crate_B_big.gltf", "scale": 2.0},
    {"item": "flour", "title": "Мешок муки", "quest": "q_flour", "at": [-30.0, -45.0], "model": "hex/sack.gltf", "scale": 2.6},
    {"item": "doll", "title": "Кукла Маруська", "quest": "q_doll", "at": [13.5, -50.5], "model": "hex/sack.gltf", "scale": 1.1},
]

# ---------------------------------------------------------------- распорядок дня и дома (отзыв 27.11 ночью)
# остановки: at — где, do — какое дело (клип KayKit), for — сколько секунд; первая остановка — там, где житель стоит
# (сценарии разговоров ждут его на месте). home — дверь дома: в 21:00 житель уходит туда и пропадает до 6:00.
def R(at, do="Idle", sec=6.0, face=None):
    st = {"at": at, "do": do, "for": sec}
    if face is not None:
        st["face"] = face
    return st


ROUTINES = {
    "Мельник": [R([-33, -45], "Interact", 12), R([-30, -43], "PickUp", 6), R([-36, -43], "Use_Item", 6)],
    "Горожанка": [R([-3, 30], "Idle", 20), R([4.5, 46.5], "Use_Item", 6), R([-6, 44], "Interact", 8), R([-2, 62], "Interact", 6),
                  R([-3, 38], "Idle", 4)],
    "Торговец": [R([3, 50], "Interact", 18), R([3, 40], "Cheer", 4), R([7, 34], "Interact", 8), R([-4, 42], "PickUp", 5)],
    "Подмастерье": [R([-11.5, 46], "1H_Melee_Attack_Chop", 12), R([38, 37], "PickUp", 4), R([17, 39], "Idle", 6)],
    "Лесоруб": [R([-58, 32], "1H_Melee_Attack_Chop", 12), R([-62, 26], "PickUp", 5), R([-30, 40], "Idle", 3),
                R([-14, 44], "Interact", 6)],
    "Возчик Тимофей": [R([2.0, 40.0], "PickUp", 18), R([2.0, 18.0], "Idle", 3), R([4.0, 9.0], "PickUp", 6), R([2.0, 30.0], "Idle", 2)],
    "Пекарь Степан": [R([13.2, 36.0], "Interact", 25), R([8.0, 41.5], "PickUp", 5), R([5.5, 45.5], "Use_Item", 5)],
    "Алёнка": [R([-3.4, 8.8], "Idle", 25), R([2.0, 12.0], "Cheer", 4), R([-6.0, 3.0], "PickUp", 5), R([-2.0, 5.0], "Sit_Floor_Idle", 8)],
    "Рыбак Ефим": [R([-5.0, -51.8], "Sit_Floor_Idle", 40, 0), R([-8.0, -49.0], "PickUp", 4)],
    "Бабка Матрёна": [R([-6.2, -0.6], "Sit_Floor_Idle", 40, 180), R([-3.5, 4.0], "Interact", 5)],
    "Менестрель Лука": [R([12.6, 50.2], "Cheer", 20), R([6.0, 46.0], "Cheer", 8), R([12.6, 50.2], "Sit_Floor_Idle", 10)],
    "Мальчишка Петька": [R([-4.0, 38.5], "Idle", 10), R([4.0, 52.0], "Cheer", 3), R([-8.0, 58.0], "Throw", 4), R([0.0, 46.0], "PickUp", 3),
                         R([6.0, 40.0], "Cheer", 3)],
    "Жрица Агафья": [R([0.0, 64.5], "Spellcasting", 20, 0), R([4.0, 68.0], "Interact", 6), R([-4.0, 68.0], "Interact", 6)],
    "Подручный Митяй": [R([-58.0, 36.0], "PickUp", 10), R([-44.0, 38.0], "Idle", 2), R([-30.0, 40.0], "Idle", 2), R([-16.0, 44.0], "PickUp", 8)],
}
HOMES = {
    "Староста": [-11.0, -10.0], "Травница": [-14.5, 4.0], "Торговка": [13.0, 60.0], "Мастер Ирма": [-12.5, -21.5],
    "Гном-кузнец": [-14.5, 46.0], "Мельник": [-33.5, -46.0], "Барон Всеволод": [60.0, 42.0], "Горожанка": [-13.0, 31.0],
    "Торговец": [13.0, 60.0], "Подмастерье": [13.0, 30.0], "Лесоруб": [-63.0, 30.0], "Возчик Тимофей": [13.0, 30.0],
    "Пекарь Степан": [13.0, 30.0], "Алёнка": [-11.5, 14.5], "Рыбак Ефим": [-33.5, -46.0], "Бабка Матрёна": [-14.5, 4.0],
    "Менестрель Лука": [14.0, 46.0], "Мальчишка Петька": [-13.0, 31.0], "Жрица Агафья": [0.0, 69.0], "Подручный Митяй": [-63.0, 30.0],
}
for n in d["npcs"]:
    if n["id"] in ROUTINES:
        n["routine"] = ROUTINES[n["id"]]
        n.pop("path", None)                     # распорядок вместо хождения туда-сюда
    if n["id"] in HOMES:
        n["home"] = HOMES[n["id"]]

io.open(PATH, "w", encoding="utf-8", newline="\n").write(json.dumps(d, ensure_ascii=False, indent=1) + "\n")
print("город: зданий и вещей %d, жителей %d, площадок %d, дорог %d" % (
    sum(1 for p in d["props"] if p.get("gen") == G), sum(1 for n in d["npcs"] if n.get("gen") == G),
    sum(1 for p in t["pads"] if len(p) > 5), sum(1 for r in t["roads"] if len(r) > 4)))

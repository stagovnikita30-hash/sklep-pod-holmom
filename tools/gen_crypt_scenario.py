# Собирает tests/scenarios/crypt.json — полное прохождение склепа от входа до портала.
# Враги убиваются скриптом (бой проверяет boss.json и combat.json), а головоломки — по-настоящему:
# огонь по факелам, герой толкает ящик, ветер через барьер, сундуки и двери на E, бои в запертых комнатах.
# Запуск: python -I tools/gen_crypt_scenario.py
import io
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CELL = 4.0
ORIGIN = (10, 10)
Y = 0.1

steps = []
t = 0.0


def w(c, r):
    """Клетка карты → x, z в мире."""
    return (c - ORIGIN[0]) * CELL, (r - ORIGIN[1]) * CELL


def step(dt, **kw):
    global t
    t = round(t + dt, 2)
    s = {"at": t}
    s.update(kw)
    steps.append(s)


def tp(x, z, yaw, dt=0.2):
    step(dt, teleport=[round(x, 2), Y, round(z, 2)], yaw=yaw)


def kill(*names):
    for n in names:
        step(0.02, enemy={"name": n, "kill": True})


def use(prompt, wait=1.3):
    """Подойти уже стоим: проверить подсказку и нажать E."""
    step(0.25, expect={"prompt": prompt})
    step(0.05, press="interact")
    step(wait)


def walk(sec, **expect):
    step(0.05, hold=["move_forward"])
    step(sec, release=["move_forward"])
    if expect:
        step(0.1, expect=expect)


def obj(name, **state):
    step(0.02, expect_enemy=dict({"name": name}, **state))


# ---------------------------------------------------------------- вход и зал
step(0.2, freeze_all=True)
kill("Костяшка-1")
step(0.3, expect={"state": "move", "keys": 0}, expect_game={"spell_fire": True, "spell_wind": False, "level": "crypt"})
walk(1.6, z_max=11.0)                         # своими ногами через арку в зал
kill("Рубака-1", "Рубака-2")
x, z = w(8.6, 12.2)
tp(x, z - 1.8, 180)
use("Отдохнуть", 0.8)                         # жаровня: сюда вернёт после гибели
step(0.1, shot="01_жаровня")

# ---------------------------------------------------------------- факелы → решётка → ключ №1
kill("Костяшка-2", "Костяшка-3")
tp(-6.0, 0.0, 90)
walk(1.3, x_max=-10.8)                        # через арку в комнату факелов
for name, (c, r), off, yaw in [("Факел-1", (4.2, 9.2), (4.0, 0.0), 90), ("Факел-2", (4.2, 11.6), (4.0, 0.0), 90),
                               ("Факел-3", (6.6, 12.0), (0.0, -4.0), 180)]:
    x, z = w(c, r)
    tp(x + off[0], z + off[1], yaw)
    step(0.3, press="spell_1")
    step(1.0)
    obj(name, lit=True)
step(0.9)
obj("Решётка-А", open=True)
step(0.02, expect_flag={"open_Решётка-А": True})
tp(-20.0, 7.0, 180)
walk(0.8, z_min=10.6)                         # через открытую решётку
x, z = w(4.5, 13.9)
tp(x, z - 1.8, 180)
use("Открыть", 1.3)
step(0.1, expect={"keys": 1}, shot="02_ключ1")

# ---------------------------------------------------------------- дверь №1, ящик на плиту
tp(8.0, 0.0, -90)
use("Открыть ключом", 1.3)
obj("Дверь-1", open=True)
step(0.02, expect={"keys": 0})
walk(0.8, x_min=11.0)
bx, bz = 16.0, 5.0                            # Ящик-Б
gap = 0.5 + 0.32 + 0.12
for dx, dz, n, yaw in [(0, -1, 6, 0), (1, 0, 8, -90)]:
    for _ in range(n):
        tp(bx - dx * gap, bz - dz * gap, yaw, 0.1)
        walk(0.45)
        step(0.35)
        bx += dx
        bz += dz
        obj("Ящик-Б", x=bx, z=bz)
step(0.2)
obj("Плита-Б", pressed=True)
step(1.0)
obj("Решётка-М", open=True)
step(0.1, shot="03_ящик_на_плите")

# ---------------------------------------------------------------- громила: гибель в запертой комнате, потом победа
tp(20.0, -3.5, 0)
walk(1.4, z_max=-8.4)
step(0.3)
obj("Решётка-М", open=False)
step(0.02, player={"hp": 1})
tp(20.0, -11.0, 0)
step(0.1, enemy={"name": "Громила", "teleport": [20.0, Y, -13.2], "face_player": True, "do": "attack"})
step(1.8, expect={"state": "dead"}, shot="04_гибель")
step(3.0)
x, z = w(8.6, 12.2)
step(0.02, expect={"state_not": "dead", "x_max": x + 1.0, "z_max": z - 0.8, "hp_min": 2})
obj("Решётка-М", open=True)
step(0.02, expect_flag={"clear_M": False})
step(0.6)
tp(20.0, -3.5, 0)
walk(1.4, z_max=-8.4)
step(0.3)
obj("Решётка-М", open=False)
kill("Громила")
step(1.6)
step(0.02, expect_flag={"clear_M": True, "dead_Громила": True})
obj("Решётка-М", open=True)
x, z = w(16.6, 6.6)
tp(x - 1.8, z, -90)
use("Открыть", 1.3)
step(0.1, expect={"keys": 1})

# ---------------------------------------------------------------- дверь №2, свиток ветра, ветер через барьер
tp(20.0, -19.8, 0)
use("Открыть ключом", 1.3)
obj("Дверь-2", open=True)
kill("Стрелок-1", "Стрелок-2")
tp(20.0, -30.6, 0)
use("Открыть", 1.5)
step(0.02, expect_game={"spell_wind": True})
tp(18.3, -33.0, 0)
step(0.02, player={"mana": 10})
step(0.3, press="spell_2")
step(0.5, shot="05_ветер")
step(1.2)
obj("Ящик-В", x=20.0, z=-39.0)
obj("Плита-В", pressed=True)
step(1.0)
obj("Короткий-путь", open=True)
tp(13.5, -8.0, 90)
walk(1.2, x_max=8.5)                          # коротким путём из громилы в зал

# ---------------------------------------------------------------- плита за барьером → багровый ключ
kill("Стрелок-3", "Рубака-3")
tp(-6.0, -8.0, 90)
walk(1.3, x_max=-11.0)
tp(-14.0, -16.9, 0)
step(0.02, player={"mana": 10})
step(0.3, press="spell_2")
step(1.4)
obj("Ящик-Л", x=-14.0, z=-22.0)
step(0.3, press="spell_2")
step(1.4)
obj("Ящик-Л", x=-14.0, z=-25.0)
obj("Плита-Л", pressed=True)
step(1.0)
obj("Решётка-К", open=True)
step(0.1, shot="06_плита_л")
tp(-19.0, -16.0, 90)
walk(1.0, x_max=-23.0)
x, z = w(3.0, 5.5)
tp(x + 1.8, z, 90)
use("Открыть", 1.5)
step(0.02, expect_game={"item_boss_key": 1})

# ---------------------------------------------------------------- дверь босса, бой заперт, победа, награда
tp(0.0, -7.8, 0)
use("Открыть багровым ключом", 1.4)
obj("Дверь-босса", open=True)
step(0.02, expect_game={"item_boss_key": 0})
walk(2.6, z_max=-16.5)
step(0.4)
obj("Ворота-X", open=False)
obj("Воевода", awake=True)
step(0.1, shot="07_воевода")
kill("Воевода")
step(2.2)
step(0.02, expect_flag={"clear_X": True})
obj("Ворота-R", open=True)
tp(0.0, -32.0, 0)
walk(0.7, z_max=-34.0)
x, z = w(10.0, 0.4)
tp(x, z + 1.8, 0)
use("Открыть", 1.5)
step(0.02, expect_game={"hp_bonus": 2}, expect_flag={"shard": True})
step(0.1, shot="08_награда")
x, z = w(11.0, 0.2)
tp(x - 1.8, z, -90)
use("Выйти наружу", 2.2)
step(0.02, expect_game={"level_not": "crypt"})
step(0.3, end=True)

doc = {
    "_comment": "Полное прохождение склепа (собрано tools/gen_crypt_scenario.py — правь генератор, не этот файл). "
                "Враги убиты скриптом, головоломки, двери, сундуки, гибель и бои в запертых комнатах — по-настоящему.",
    "level": "crypt",
    "steps": steps,
}
path = os.path.join(ROOT, "tests", "scenarios", "crypt.json")
with io.open(path, "w", encoding="utf-8", newline="\n") as f:
    f.write("{\n")
    f.write('  "_comment": %s,\n' % json.dumps(doc["_comment"], ensure_ascii=False))
    f.write('  "level": "crypt",\n  "steps": [\n')
    f.write(",\n".join("    " + json.dumps(s, ensure_ascii=False) for s in steps))
    f.write("\n  ]\n}\n")
print("шагов:", len(steps), "время:", t, "->", path)

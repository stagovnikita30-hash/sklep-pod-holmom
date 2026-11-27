# Собирает tests/scenarios/castle.json — замок: без грамоты ворота закрыты (не пройти), привратник Фрол по грамоте гильдии
# открывает, внутри барон награждает (50 монет, рыцарь в отряд). Запуск: python -I tools/gen_castle_scenario.py
import io
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
steps = []
t = 0.0


def step(dt, **kw):
    global t
    t = round(t + dt, 2)
    s = {"at": t}
    s.update(kw)
    steps.append(s)


def nxt(n=1):
    for _ in range(n):
        step(0.15, press="interact")


def pick(i):
    step(0.15, press="spell_%d" % i)


step(0.3, freeze_all=True)
step(0.1, player={"items": {"coin": 0}})
# без грамоты: в ворота не пройти
step(0.1, teleport=[39.0, 15.0, 37.7], yaw=-90)
step(0.2, hold=["move_forward"])
step(2.5, release=["move_forward"])
step(0.1, expect={"x_max": 43.4})
# Фрол без грамоты
step(0.1, teleport=[39.6, 15.0, 34.9], yaw=-90)
step(0.4, expect={"prompt": "Говорить: Привратник Фрол"})
step(0.05, press="interact")
step(0.15, expect_game={"talking": True, "line": "Куда? В замок — только по делу и с бумагой."})
nxt(1)
pick(1)
nxt(1)
step(0.4, expect_game={"talking": False, "quest_castle": 1})
# с грамотой — открывает
step(0.1, set_flag={"guild_letter": True})
step(0.1, teleport=[39.6, 15.0, 34.9], yaw=-90)
step(0.4, press="interact")
step(0.15, expect_game={"line": "Грамота гильдии? Печать настоящая... Ладно, открываю."})
nxt(1)
step(0.2, expect_game={"quest_castle": 3}, expect_flag={"castle_open": True})
nxt(1)
step(1.6, expect_game={"talking": False})
step(0.1, teleport=[39.0, 15.0, 37.7], yaw=-90)
step(0.2, hold=["move_forward"])
step(3.0, release=["move_forward"])
step(0.1, expect={"x_min": 47.0})
# барон
step(0.1, teleport=[52.2, 15.0, 40.5], yaw=-90)
step(0.4, expect={"prompt": "Говорить: Барон Всеволод"})
step(0.05, press="interact")
step(0.15, expect_game={"talking": True, "line": "Так вот кого хвалит гильдия. Входи, не робей."})
nxt(3)
step(0.2, expect_game={"item_coin": 50}, expect_flag={"knight_free": True})
nxt(1)
step(0.5, expect_game={"talking": False, "quest_castle": 4})
step(0.3, end=True)

path = os.path.join(ROOT, "tests", "scenarios", "castle.json")
with io.open(path, "w", encoding="utf-8", newline="\n") as f:
    f.write("{\n")
    f.write('  "_comment": %s,\n' % json.dumps("Замок (собрано tools/gen_castle_scenario.py — правь генератор): ворота закрыты без "
                                             "грамоты, Фрол открывает по грамоте гильдии, барон награждает.", ensure_ascii=False))
    f.write('  "level": "world",\n  "steps": [\n')
    f.write(",\n".join("    " + json.dumps(s, ensure_ascii=False) for s in steps))
    f.write("\n  ]\n}\n")
print("steps", len(steps), "time", t)

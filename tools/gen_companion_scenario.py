# Собирает tests/scenarios/companion.json — спутник: нанять Ярослава в гильдии (30 монет), он идёт за героем в склеп
# и бьёт врага, который напал на героя; отпустить — через мастера Ирму. Запуск: python -I tools/gen_companion_scenario.py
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
step(0.1, player={"items": {"coin": 40}})
step(0.15, teleport=[-6.8, 8.6, -17.6], yaw=90)
step(0.35, expect={"prompt": "Говорить: Наёмник Ярослав"})
step(0.05, press="interact")
step(0.15, expect_game={"talking": True, "line": "Ищешь охрану? Я Ярослав. Топор острый, рука твёрдая, язык за зубами."})
nxt(2)
step(0.1, expect_game={"options": 2})
pick(1)
step(0.6, expect_game={"talking": False, "item_coin": 10}, expect_flag={"with_yaroslav": True})
step(0.1, expect_enemy={"name": "Наёмник Ярослав", "attacking": False})
# в склеп — спутник идёт следом
step(0.1, teleport=[-100.0, 7.0, -148.4], yaw=0)
step(0.4, press="interact")
step(1.6, expect_game={"level": "crypt"})
step(0.1, freeze_all=True)
step(0.2, expect_enemy={"name": "Наёмник Ярослав", "attacking": False})
step(0.05, enemy={"name": "Костяшка-1", "kill": True})          # хозяин зала — не мешает пробе
step(0.1, spawn={"kind": "goblin", "name": "Гоблин-проба", "at": [0.0, 0.1, 13.6]})
step(0.05, enemy={"name": "Гоблин-проба", "hp": 1})
step(2.0, expect_enemy={"name": "Наёмник Ярослав", "target": "Гоблин-проба"})
step(4.0, expect_enemy={"name": "Гоблин-проба", "hp": 0})
# домой и отпустить
step(0.1, teleport=[0, 0.1, 17.2], yaw=180)
step(0.2, hold=["move_forward"])
step(1.5, release=["move_forward"])
step(1.2, expect_game={"level": "world"})
step(0.2, expect_enemy={"name": "Наёмник Ярослав", "attacking": False})
step(0.1, freeze_all=True)
step(0.15, teleport=[-8.1, 8.6, -21.5], yaw=90)
step(0.35, press="interact")
step(0.15, expect_game={"talking": True, "line": "Новенький? Это гильдия авантюристов. Берём заказы на тварей из подземелий и платим монетой."})
nxt(2)
step(0.1, expect_game={"options": 3})
pick(2)
nxt(1)
step(0.6, expect_game={"talking": False}, expect_flag={"with_yaroslav": False})
step(0.3, end=True)

path = os.path.join(ROOT, "tests", "scenarios", "companion.json")
with io.open(path, "w", encoding="utf-8", newline="\n") as f:
    f.write("{\n")
    f.write('  "_comment": %s,\n' % json.dumps("Спутник (собрано tools/gen_companion_scenario.py — правь генератор): нанять Ярослава, "
                                             "он идёт в склеп и бьёт врага, отпустить через Ирму.", ensure_ascii=False))
    f.write('  "level": "world",\n  "steps": [\n')
    f.write(",\n".join("    " + json.dumps(s, ensure_ascii=False) for s in steps))
    f.write("\n  ]\n}\n")
print("steps", len(steps), "time", t)

# Собирает tests/scenarios/folk.json — задания простых жителей: Алёнка (кукла у реки), пекарь (мука с мельницы),
# возчик (гвозди в лагере гоблинов). Вещь появляется, когда задание взято; принёс — награда.
# Запуск: python -I tools/gen_folk_scenario.py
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


def talk(who, x, z, yaw, first, npc_at=None):
    if npc_at:                                   # житель с маршрутом: поставить его на место, рядом с героем он стоит
        step(0.05, enemy={"name": who, "teleport": npc_at})
    step(0.15, teleport=[x, 8.6, z], yaw=yaw)
    step(0.35, expect={"prompt": "Говорить: " + who})
    step(0.05, press="interact")
    step(0.15, expect_game={"talking": True, "line": first})


def take(title, x, z):
    step(0.15, teleport=[x, 2.0, z], yaw=0)
    step(0.4, expect={"prompt": "Взять: " + title})
    step(0.05, press="interact")
    step(0.9, expect_gone="Вещь-" + title_item[title])


title_item = {"Кукла Маруська": "doll", "Мешок муки": "flour", "Ящик гвоздей": "nails"}
step(0.3, freeze_all=True)
step(0.1, player={"items": {"coin": 0, "potion": 0}})
# Алёнка у колодца
talk("Алёнка", -3.4, 10.8, 0, "Дяденька... Я куклу потеряла. Мы с мамой ходили к реке, и она уплыла.")
nxt(2)
pick(1)
nxt(1)
step(0.4, expect_game={"talking": False, "quest_q_doll": 1})
take("Кукла Маруська", 13.5, -48.8)
step(0.05, expect_game={"item_doll": 1})
talk("Алёнка", -3.4, 10.8, 0, "Маруська! Мокрая вся... Спасибо! Вот, возьми — это мои монетки, я копила.")
nxt(1)
step(0.5, expect_game={"talking": False, "item_coin": 10, "item_doll": 0, "quest_q_doll": 2})
# пекарь на рынке
talk("Пекарь Степан", 11.2, 36.0, -90, "Хлеба сегодня не будет. Мельник смолол муку, а мне за ней идти некогда — тесто стоит.")
nxt(2)
pick(1)
nxt(1)
step(0.4, expect_game={"talking": False, "quest_q_flour": 1})
take("Мешок муки", -30.0, -43.4)
talk("Пекарь Степан", 11.2, 36.0, -90, "Мука! Тяжёлый мешок, а? Держи зелье, как обещал. Завтра приходи за пирогом.")
nxt(1)
step(0.5, expect_game={"talking": False, "item_potion": 1, "quest_q_flour": 2})
# возчик: вещь лежит только пока задание взято
step(0.1, expect_gone="Вещь-nails")
talk("Возчик Тимофей", 0.0, 26.0, 0, "Эх, беда... Гоблины на дороге стащили у меня ящик гвоздей. Новенький, кованый!", [0.0, 8.0, 24.0])
nxt(2)
pick(1)
nxt(1)
step(0.4, expect_game={"talking": False, "quest_q_nails": 1})
take("Ящик гвоздей", 86.5, -11.4)
talk("Возчик Тимофей", 0.0, 26.0, 0, "Мой ящик! И гвозди все целы! Держи, как обещал.", [0.0, 8.0, 24.0])
nxt(1)
step(0.5, expect_game={"talking": False, "item_coin": 25, "quest_q_nails": 2})
step(0.3, end=True)

path = os.path.join(ROOT, "tests", "scenarios", "folk.json")
with io.open(path, "w", encoding="utf-8", newline="\n") as f:
    f.write("{\n")
    f.write('  "_comment": %s,\n' % json.dumps("Задания жителей (собрано tools/gen_folk_scenario.py — правь генератор): кукла, мука, гвозди.",
                                             ensure_ascii=False))
    f.write('  "level": "world",\n  "steps": [\n')
    f.write(",\n".join("    " + json.dumps(s, ensure_ascii=False) for s in steps))
    f.write("\n  ]\n}\n")
print("steps", len(steps), "time", t)

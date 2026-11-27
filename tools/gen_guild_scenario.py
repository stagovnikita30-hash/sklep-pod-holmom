# Собирает tests/scenarios/guild.json — гильдия авантюристов: мастер Ирма даёт заказ на атамана Шныря, в склепе он стоит
# в зале факелов (усиленный), убит — заказ выполнен; дома Ирма платит, меняет кристаллы на камень жизни (+1 сердце).
# Запуск: python -I tools/gen_guild_scenario.py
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


def talk_irma():
    step(0.15, teleport=[-8.1, 8.6, -21.5], yaw=90)
    step(0.35, expect={"prompt": "Говорить: Мастер Ирма"})
    step(0.05, press="interact")
    step(0.15, expect_game={"talking": True, "speaker": "Мастер Ирма"})


step(0.3, freeze_all=True)
step(0.1, player={"items": {"coin": 0, "crystal": 0}})
talk_irma()
step(0.02, expect_game={"line": "Новенький? Это гильдия авантюристов. Берём заказы на тварей из подземелий и платим монетой."})
nxt(2)
step(0.1, expect_game={"options": 2})
pick(1)
step(0.1, expect_game={"line": "Вот что висит на доске."})
nxt(1)
step(0.1, expect_game={"options": 5})
pick(1)
nxt(1)
step(0.4, expect_game={"talking": False, "quest_c_goblin": 1})
# склеп: атаман стоит в зале факелов
step(0.1, teleport=[-100.0, 7.0, -148.4], yaw=0)
step(0.4, press="interact")
step(1.6, expect_game={"level": "crypt"})
step(0.1, freeze_all=True)
step(0.2, expect_enemy={"name": "Атаман Шнырь", "hp_min": 12})
step(0.1, enemy={"name": "Атаман Шнырь", "kill": True})
step(0.4, expect_game={"quest_c_goblin": 2})
# домой аркой
step(0.1, teleport=[0, 0.1, 17.2], yaw=180)
step(0.2, hold=["move_forward"])
step(1.5, release=["move_forward"])
step(1.2, expect_game={"level": "world"})
step(0.1, freeze_all=True)
step(0.1, player={"items": {"crystal": 13, "coin": 0}})
talk_irma()
step(0.02, expect_game={"line": "А, это ты. С чем пришёл?"})
nxt(1)
step(0.1, expect_game={"options": 4})
pick(2)
step(0.2, expect_game={"line": "Шнырь больше не шныряет. Держи награду.", "quest_c_goblin": 3, "item_coin": 20,
                       "item_crystal": 16, "item_contracts_done": 1})
nxt(1)
step(0.5, expect_game={"talking": False})
talk_irma()
nxt(1)
step(0.1, expect_game={"options": 3})
pick(2)
step(0.1, expect_game={"line": "Кристаллов у тебя: 16. Что возьмёшь?"})
nxt(1)
step(0.1, expect_game={"options": 4})
pick(3)
step(0.2, expect_game={"line": "Камень жизни. Носи у сердца — станешь крепче.", "hp_bonus": 1, "item_crystal": 4},
     expect_flag={"guild_heart": True})
nxt(1)
step(0.5, expect_game={"talking": False})
step(0.3, end=True)

doc = {"_comment": "Гильдия авантюристов (собрано tools/gen_guild_scenario.py — правь генератор): заказ, именной монстр в склепе, "
                   "оплата, обмен кристаллов на камень жизни.", "level": "world"}
path = os.path.join(ROOT, "tests", "scenarios", "guild.json")
with io.open(path, "w", encoding="utf-8", newline="\n") as f:
    f.write("{\n")
    f.write('  "_comment": %s,\n' % json.dumps(doc["_comment"], ensure_ascii=False))
    f.write('  "level": "world",\n  "steps": [\n')
    f.write(",\n".join("    " + json.dumps(s, ensure_ascii=False) for s in steps))
    f.write("\n  ]\n}\n")
print("steps", len(steps), "time", t)

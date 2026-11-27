# Собирает tests/scenarios/talk.json — разговоры в деревне: староста даёт задание, стражник подсказывает, травница
# просит три лунные травы и учит оберегу, торговка лечит и продаёт зелья, стражник платит за огра, староста с осколком — колокол звонит. Запуск: python -I tools/gen_talk_scenario.py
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


def tp(x, y, z, yaw):
    step(0.15, teleport=[x, y, z], yaw=yaw)


def talk(prompt, first_line):
    step(0.35, expect={"prompt": prompt})
    step(0.05, press="interact")
    step(0.15, expect_game={"talking": True, "line": first_line})


def nxt(n=1):
    """Дальше (в сценарии текст появляется сразу, без печати по буквам)."""
    for _ in range(n):
        step(0.15, press="interact")


def pick(i):
    step(0.15, press="spell_%d" % i)


def closed():
    step(0.3, expect_game={"talking": False})
    step(0.5, expect_game={"talking": False})        # нажатие, закрывшее окно, не открыло его снова


step(0.3, freeze_all=True)
step(0.2, expect_game={"level": "world", "quest_bell": 0, "quest_herbs": 0, "talking": False})

# ---------------------------------------------------------------- староста: задание
tp(-6.9, 8.6, -10.0, 90)       # староста у дверей ратуши
talk("Говорить: Староста", "Здравствуй, путник. Беда у нас: колокол на площади замолчал.")
step(0.05, expect_game={"voice": True})          # реплика звучит голосом (audio/voice, tools/gen_voices_adv.py)
step(0.05, hold=["move_forward"])
step(0.5, release=["move_forward"])
step(0.05, expect={"x_min": -7.2, "state": "move"})    # в разговоре герой стоит (смотрит на запад, к старосте)
step(0.4, shot="01_староста")
nxt(3)
step(0.1, expect_game={"options": 3, "talking": True})
step(0.05, shot="02_выбор")
pick(1)
step(0.1, expect_game={"line": "Далеко на северо-западе, у гор. Спустись к реке, за мостом дорога уходит лесом. Вход — у подножия скалы, между двух огней."})
nxt(2)
closed()
step(0.02, expect_game={"quest_bell": 1})
step(0.3, shot="03_задание")

# ---------------------------------------------------------------- стражник: подсказка; меч его не трогает
tp(3.2, 0.6, -18.8, 0)
talk("Говорить: Стражник", "За мостом дорога уходит лесом на северо-запад, к горам. Там кладбище и вход в склеп. А под склепом, говорят, пещеры. Там огр-сторож: ходит дозором, жрёт что попало.")
nxt(1)
step(0.1, expect_game={"line": "Убьёшь огра — заплачу тридцать монет."})
nxt(1)
step(0.1, expect_game={"options": 2})
pick(1)
step(0.1, expect_game={"quest_bounty": 1, "line": "По рукам. Огра узнаешь сразу — большой, зелёный, с топором."})
nxt(1)
closed()
step(0.3, press="attack")
step(0.8, expect_enemy={"name": "Стражник"})

# ---------------------------------------------------------------- травница: три лунные травы → оберег
tp(-9.3, 0.6, 4.0, 90)
talk("Говорить: Травница", "Ох, гость! Не поможешь старухе? Мне нужны три лунные травы.")
nxt(2)
pick(1)
nxt(1)
closed()
step(0.02, expect_game={"quest_herbs": 1, "item_moon_herb": 0})
step(0.2, shot="04_травы_задание")
for name, x, z, y in [("Трава-река", -22.0, -50.5, 2.0), ("Трава-лагерь", 78.0, -29.0, 2.0), ("Трава-кладбище", -91.5, -144.0, 7.5)]:
    tp(x, y, z + 1.5, 0)
    step(0.6, expect={"prompt": "Сорвать лунную траву"})
    step(0.05, press="interact")
    step(0.9, expect_gone=name)
step(0.05, expect_game={"item_moon_herb": 3})
step(0.1, shot="05_три_травы")
tp(-9.3, 0.6, 4.0, 90)
talk("Говорить: Травница", "Все три! Чуешь, как пахнут?")
nxt(1)
step(0.1, expect_game={"spell_ward": True, "item_moon_herb": 0, "quest_herbs": 2})
nxt(1)
closed()

# ---------------------------------------------------------------- торговка лечит один раз; монет нет — подскажет, где взять
step(0.02, player={"hp": 3})
tp(8.9, 0.6, 3.5, -90)
talk("Говорить: Торговка", "Покупатель! Ты из склепа? Держи настой — за счёт лавки.")
nxt(1)
step(0.1, expect={"hp": 10}, expect_flag={"merchant_gift": True})
nxt(1)
step(0.1, expect_game={"options": 2})
pick(2)
step(0.1, expect_game={"line": "Заходи ещё."})
nxt(1)
closed()

# ---------------------------------------------------------------- огр в пещерах убит: стражник платит 30 монет
step(0.02, set_flag={"caves.clear_O": True})
tp(3.2, 0.6, -18.8, 0)
talk("Говорить: Стражник", "Так ты уже прибил огра-сторожа в пещерах? Слыхал я, как он ревел. Награда твоя — тридцать монет.")
nxt(1)
step(0.1, expect_game={"item_coin": 30, "quest_bounty": 3})
closed()

# ---------------------------------------------------------------- лавка: три зелья за 22 монеты, выпить одно (Q)
tp(8.9, 0.6, 3.5, -90)
talk("Говорить: Торговка", "Зелья, зелья! Восемь монет за склянку.")
nxt(1)
step(0.1, expect_game={"line": "У тебя монет: 30, склянок: 1."})
nxt(1)
step(0.1, expect_game={"options": 3})
pick(2)
step(0.1, expect_game={"item_potion": 4, "item_coin": 8, "line": "Три склянки — со скидкой. Береги себя."})
nxt(1)
closed()
step(0.02, player={"hp": 3})
step(0.1, press="potion")
step(1.2, expect={"hp": 9}, expect_game={"item_potion": 3})
step(0.2, shot="06_зелье")

# ---------------------------------------------------------------- староста и осколок: колокол звонит
step(0.02, set_flag={"shard": True})
tp(-6.9, 8.6, -10.0, 90)       # староста у дверей ратуши
talk("Говорить: Староста", "Ты вернулся! И осколок с тобой...")
nxt(2)
step(0.1, expect_game={"quest_bell": 2}, expect_flag={"bell_rings": True})
step(0.1, shot="06_колокол")
nxt(1)
closed()
step(0.3, end=True)

path = os.path.join(ROOT, "tests", "scenarios", "talk.json")
with io.open(path, "w", encoding="utf-8", newline="\n") as f:
    f.write("{\n")
    f.write('  "_comment": %s,\n' % json.dumps("Разговоры в деревне (собрано tools/gen_talk_scenario.py — правь генератор): задание старосты, подсказка стражника, "
                                             "три лунные травы → оберег, торговка лечит, осколок → колокол.", ensure_ascii=False))
    f.write('  "level": "world",\n  "steps": [\n')
    f.write(",\n".join("    " + json.dumps(s, ensure_ascii=False) for s in steps))
    f.write("\n  ]\n}\n")
print("steps", len(steps), "time", t)

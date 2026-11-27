# Собирает tests/autoplay/caves.json — бот проходит пещеры (второй этаж) от спуска до сокровищницы.
# Запуск: python -I tools/gen_autoplay_caves.py. Клетки — как в tools/gen_caves.py (origin 8, 8; клетка 4 м).
import io
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
T = []


def w(c, r):
    return [round((c - 8) * 4.0, 2), round((r - 8) * 4.0, 2)]


def go(*cells, **kw):
    T.append(dict({"do": "goto", "path": [w(*c) for c in cells], "timeout": kw.pop("timeout", 40)}, **kw))


def use(name, *cells, **kw):
    T.append(dict({"do": "use", "name": name, "path": [w(*c) for c in cells], "timeout": kw.pop("timeout", 25)}, **kw))


def fight(*names, timeout=120):
    T.append({"do": "fight", "names": list(names), "timeout": timeout})


def cast(spell, at, frm, timeout=20):
    T.append({"do": "cast", "spell": spell, "at": at, "from": w(*frm), "timeout": timeout, "wait": 1.4})


def expect(**kw):
    T.append(dict({"do": "expect"}, **kw))


T.append({"do": "checkpoint"})
T.append({"do": "grant", "spells": ["wind"]})
# S → G: гоблины и грибник; три зелёных огня
go((6.5, 12.6), (6.0, 11.2), timeout=60)          # у входа встречают гоблины и грибник — время на драку
fight("Гоблин-1", "Гоблин-2", "Грибник-1")
use("Привал-грот", (7.2, 11.4))
T.append({"do": "checkpoint"})
cast(1, "Огонь-П1", (5.2, 11.6))
cast(1, "Огонь-П2", (7.2, 11.6))
cast(1, "Огонь-П3", (7.2, 10.9))
T.append({"do": "wait", "sec": 1.2})
expect(flag={"caves.open_Решётка-кладовой": True})
go((4.6, 11.0), (3.2, 11.0), timeout=20)
use("Сундук-кладовой", (2.5, 10.65), wait=2.4)
expect(game={"item_key": 1})
# дверь в провал, ящик на плиту
go((4.6, 11.0), (5.0, 10.4), timeout=20)
use("Дверь-П", (5.0, 10.0))
go((5.0, 9.2), (5.5, 8.6), timeout=20)
fight("Гном-1")
T.append({"do": "push", "block": "Ящик-П", "to": w(6.0, 7.5), "axis": "z", "timeout": 40})
go((5.4, 7.6), (5.45, 7.5), timeout=15)
T.append({"do": "push", "block": "Ящик-П", "to": w(8.0, 7.5), "axis": "x", "timeout": 40})
T.append({"do": "wait", "sec": 1.2})
expect(flag={"caves.open_Решётка-О": True})
T.append({"do": "checkpoint"})
# логово огра: бой взаперти, багровый ключ
go((7.2, 8.5), (8.6, 8.4), (9.8, 8.4), (10.6, 8.6), timeout=25, fight=False)      # в обход ящика на плите
fight("Огр-сторож", "Гоблин-3", "Гоблин-4", timeout=240)
expect(flag={"caves.clear_O": True})
use("Сундук-О", (12.6, 7.85), wait=2.4)
expect(game={"item_boss_key": 1})
use("Привал-огр", (9.9, 7.6))
T.append({"do": "checkpoint"})
# зал гномов и быка; грибник за барьером — огнём; ящик — ветром → тайник
go((11.0, 7.4), (11.0, 6.2), timeout=60)          # по дороге налетят гномы и бык — время на драку
fight("Гном-2", "Гном-3", "Бык", timeout=240)
cast(1, "Грибник-2", (10.0, 5.6))
cast(1, "Грибник-2", (10.0, 5.6))
cast(2, "Ящик-W", (11.5, 5.1))
T.append({"do": "wait", "sec": 1.2})
expect(flag={"caves.open_Решётка-Q": True})
go((13.3, 5.3), (14.4, 5.0), timeout=20)
use("Сундук-тайник", (15.0, 4.75), wait=2.4)
# логово вожака
go((13.0, 5.3), (9.6, 5.2), timeout=25)
use("Дверь-логова", (9.2, 5.0))
use("Привал-логово", (8.0, 5.1))
T.append({"do": "checkpoint"})
go((7.2, 5.0), timeout=15, fight=False)
fight("Огр-вожак", timeout=480)
expect(flag={"caves.clear_B": True})
go((5.0, 2.4), (5.0, 1.2), timeout=20)
use("Сундук-T", (5.0, 0.8), wait=2.4)
expect(flag={"shard_caves": True})
T.append({"do": "end"})

doc = {"_comment": "Бот проходит пещеры (собрано tools/gen_autoplay_caves.py — правь генератор). Без окна: --headless --fixed-fps 60.",
       "level": "caves", "spawn": "top", "tasks": T}
path = os.path.join(ROOT, "tests", "autoplay", "caves.json")
with io.open(path, "w", encoding="utf-8", newline="\n") as f:
    f.write("{\n")
    f.write('  "_comment": %s,\n' % json.dumps(doc["_comment"], ensure_ascii=False))
    f.write('  "level": "caves",\n  "spawn": "top",\n  "tasks": [\n')
    f.write(",\n".join("    " + json.dumps(t, ensure_ascii=False) for t in T))
    f.write("\n  ]\n}\n")
print("задач", len(T))

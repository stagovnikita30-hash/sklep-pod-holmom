"""Планировки пещер для комнат забега: залы, коридоры, развилки, колонны — всё на сетке до 24×18.
Карта пишется в data/rooms/<id>.json полем "map" (строки: «#» — скала, «.» — пол), а враги, предметы,
поверхности, свита босса и помощники получают клетки в новых координатах. Числа (здоровье, урон) врагов
берутся из прежней записи комнаты. Проверка: каждая клетка с существом или предметом — пол, и до неё можно
дойти от ученика.
Запуск:  python tools/gen_maps.py          (печатает карты и пишет файлы)
         python tools/gen_maps.py --dry    (только печать и проверка)
"""
import io, json, os, sys
from collections import deque

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data", "rooms")
COLS = "ABCDEFGHIJKLMNOPQRSTUVWX"


def cell(x, y):
    return "%s%d" % (COLS[x], y + 1)


class Cave:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.g = [["#"] * w for _ in range(h)]

    def hall(self, x0, y0, x1, y1):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                if 0 < x < self.w - 1 and 0 < y < self.h - 1:
                    self.g[y][x] = "."
        return self

    def rock(self, *cells):
        for x, y in cells:
            self.g[y][x] = "#"
        return self

    def corners(self, x0, y0, x1, y1, k=2):
        """Скруглить зал: срезать углы ступенькой — круглый ритуальный зал, грот."""
        for i in range(k):
            for j in range(k - i):
                for x, y in [(x0 + i, y0 + j), (x1 - i, y0 + j), (x0 + i, y1 - j), (x1 - i, y1 - j)]:
                    self.g[y][x] = "#"
        return self

    def floor(self, x, y):
        return 0 <= x < self.w and 0 <= y < self.h and self.g[y][x] == "."

    def rows(self):
        return ["".join(r) for r in self.g]


ROOMS = {}

# ------------------------------------------------------------------ 1. Притвор: прихожая, коридор и зал с люстрой над лужей
c = Cave(16, 10).hall(1, 2, 4, 7).hall(5, 4, 7, 5).hall(8, 1, 14, 8).hall(2, 8, 8, 8).rock((10, 2), (10, 7), (14, 1), (14, 8))
# первый гоблин и люстра — в пределах дальности заклинаний (8 клеток) от старта, второй — дальше: учит подходить
ROOMS["r1_gate"] = dict(cave=c, biome="gate", player=(1, 4),
    enemies=[("goblin", 9, 6), ("goblin", 13, 2)], props=[("chandelier", 9, 4)],
    surfaces=[("water", 8, 4), ("water", 9, 4), ("water", 9, 5), ("water", 8, 5)],
    replace={"L5": "J5", "Наведи курсор на фишку — увидишь слабости. Щёлкни по клетке — её имя попадёт в заклинание.":
             "Слова слышны на 8 клеток: до дальнего гоблина не достать — подойди правой кнопкой мыши. Наведи курсор на фишку — увидишь слабости и расстояние."})

# ------------------------------------------------------------------ 2. Кладовая: зал с бочками, верхний обход
c = Cave(17, 11).hall(1, 3, 4, 7).hall(5, 5, 7, 5).hall(2, 1, 9, 1).hall(2, 1, 2, 3).hall(8, 1, 15, 9).rock((11, 3), (11, 7), (15, 1), (15, 9))
ROOMS["r2_pantry"] = dict(cave=c, biome="pantry", player=(1, 5),
    enemies=[("goblin", 12, 1), ("goblin", 13, 6), ("goblin", 14, 3), ("goblin", 9, 8)],
    props=[("oil_barrel", 10, 2), ("oil_barrel", 11, 6), ("brazier", 13, 2)],
    surfaces=[("oil", 11, 5), ("oil", 13, 5)])

# ------------------------------------------------------------------ 3. Затопленный архив: стеллажи-скалы, вода между ними
c = Cave(18, 12).hall(1, 4, 4, 7).hall(5, 5, 7, 6).hall(2, 8, 2, 10).hall(2, 10, 8, 10).hall(8, 1, 16, 10) \
    .rock((11, 3), (11, 4), (11, 7), (11, 8), (14, 5), (14, 6), (16, 1), (16, 10))
ROOMS["r3_archive"] = dict(cave=c, biome="archive", player=(1, 5),
    enemies=[("skeleton_archer", 15, 2), ("skeleton_archer", 15, 9), ("ink_blot", 10, 5), ("ink_blot", 12, 6), ("skeleton_archer", 12, 9)],
    props=[("bookshelf", 13, 2), ("font", 4, 7)],
    surfaces=[("water", 9, 5), ("water", 10, 5), ("water", 10, 6), ("water", 11, 5), ("water", 11, 6), ("water", 12, 6), ("water", 13, 7)])

# ------------------------------------------------------------------ 4. Гномья шахта: штольня с боковыми выработками
c = Cave(20, 13).hall(1, 4, 3, 8).hall(4, 5, 18, 7).hall(6, 1, 10, 4).hall(9, 8, 14, 11).hall(15, 2, 18, 10) \
    .rock((8, 1), (12, 11), (18, 2))
ROOMS["r_mines"] = dict(cave=c, biome="mine", player=(1, 6),
    enemies=[("gnome", 8, 2), ("gnome", 11, 10), ("gnome", 13, 6), ("bull", 17, 7), ("gnome", 16, 4)],
    props=[("crate", 7, 5), ("crate", 7, 7), ("crate", 12, 9), ("statue", 9, 4), ("oil_barrel", 16, 9)],
    surfaces=[("mud", 8, 5), ("mud", 9, 5), ("mud", 9, 6), ("lava", 18, 10)])

# ------------------------------------------------------------------ 5. Библиотека-лабиринт: ряды полок, обходы
c = Cave(20, 14).hall(1, 5, 4, 8).hall(5, 6, 6, 7).hall(7, 1, 18, 12) \
    .rock((9, 2), (9, 3), (9, 4), (10, 2), (9, 9), (9, 10), (9, 11), (10, 11), (13, 1), (13, 2), (13, 3), (13, 10), (13, 11), (13, 12), (16, 5), (16, 8))
ROOMS["r_library"] = dict(cave=c, biome="library", player=(1, 7),
    enemies=[("witch", 15, 3), ("skeleton_mage", 15, 10)], boss=("archbishop_hand", 17, 6),
    props=[("bookshelf", 8, 3), ("bookshelf", 8, 10), ("bookshelf", 11, 4), ("bookshelf", 11, 9), ("bookshelf", 14, 5), ("bookshelf", 14, 8),
           ("chandelier", 12, 6), ("wardrobe", 4, 5)],
    allies=[("gnome_pal", 2, 8)], surfaces=[("fog", 14, 11)])

# ------------------------------------------------------------------ 6. Ритуальный зал: круглый зал с колоннами
c = Cave(20, 14).hall(1, 5, 4, 8).hall(5, 6, 7, 7).hall(8, 1, 18, 12).corners(8, 1, 18, 12, 3) \
    .rock((10, 4), (16, 4), (10, 9), (16, 9))
ROOMS["r4_ritual"] = dict(cave=c, biome="ritual", player=(1, 6),
    enemies=[("ogre", 11, 6), ("cultist", 15, 2)], boss=("archbishop_mind", 16, 7), retinue=[("cultist", 15, 11)],
    props=[("chandelier", 11, 6), ("brazier", 9, 10), ("bookshelf", 18, 5)],
    surfaces=[("oil", 10, 5), ("oil", 10, 6), ("oil", 10, 7)])

# ------------------------------------------------------------------ 7. Грибной грот: два грота через узкий ход
c = Cave(21, 14).hall(1, 5, 4, 9).hall(5, 7, 7, 7).hall(8, 2, 13, 11).corners(8, 2, 13, 11, 2).hall(14, 6, 15, 7).hall(16, 1, 19, 12) \
    .rock((10, 4), (11, 9), (19, 1))
ROOMS["r_fungal"] = dict(cave=c, biome="fungal", player=(1, 7),
    enemies=[("gnome", 9, 5), ("gnome", 10, 10), ("mushroom", 12, 3), ("mushroom", 17, 9), ("ink_blot", 18, 4)],
    props=[("crate", 8, 8), ("statue", 12, 8)],
    surfaces=[("poison", 11, 6, 1, 6), ("vines", 9, 9, 1, 6), ("water", 16, 7), ("water", 17, 7)])

# ------------------------------------------------------------------ 8. Огненная кузня: река лавы с перешейком
c = Cave(22, 15).hall(1, 5, 4, 9).hall(5, 6, 6, 8).hall(7, 1, 20, 13).rock((14, 3), (14, 11), (7, 1), (20, 13), (20, 1))
lava = [("lava", x, y) for x in (11, 12) for y in range(3, 12) if y != 7]
ROOMS["r_forge"] = dict(cave=c, biome="forge", player=(1, 7),
    enemies=[("lava_slug", 10, 3), ("lava_slug", 10, 11), ("dark_knight", 18, 7), ("ice_mage", 17, 2), ("lava_slug", 16, 10)],
    props=[("brazier", 8, 2), ("brazier", 8, 12), ("oil_barrel", 15, 7), ("statue", 9, 7), ("wardrobe", 4, 5)],
    surfaces=lava + [("water", 19, 12), ("water", 18, 12)])

# ------------------------------------------------------------------ 9. Склеп: неф и четыре часовни
c = Cave(22, 16).hall(1, 6, 4, 9).hall(5, 7, 5, 8).hall(6, 6, 20, 9).hall(8, 1, 11, 5).hall(14, 1, 17, 5).hall(8, 10, 11, 14).hall(14, 10, 17, 14) \
    .rock((13, 6), (13, 9))
ROOMS["r_crypt"] = dict(cave=c, biome="crypt", player=(1, 8),
    enemies=[("skeleton_archer", 15, 3), ("skeleton_mage", 15, 12), ("dark_knight", 19, 8), ("witch", 10, 7), ("skeleton_archer", 9, 12)],
    props=[("statue", 9, 2), ("statue", 9, 13), ("crate", 12, 6), ("crate", 12, 9), ("wardrobe", 17, 7)],
    allies=[("altushka", 2, 9)], surfaces=[("fog", 7, 7, 0, 8), ("fog", 7, 8, 0, 8)])

# ------------------------------------------------------------------ 10. Чертог Пустоты: два зала и узкий мост
c = Cave(24, 18).hall(1, 2, 9, 15).hall(10, 8, 13, 9).hall(14, 1, 22, 16) \
    .rock((4, 5), (4, 12), (7, 4), (7, 13), (17, 4), (17, 13), (1, 2), (1, 15), (22, 1), (22, 16))
ROOMS["r_void"] = dict(cave=c, biome="void", player=(1, 8),
    enemies=[("ink_blot", 6, 4), ("ink_blot", 6, 13), ("witch", 19, 3), ("dark_knight", 16, 10)],
    boss=("archbishop_mind", 21, 8), retinue=[("ink_blot", 20, 6), ("ink_blot", 20, 11)],
    props=[("statue", 8, 8), ("crate", 2, 3), ("crate", 2, 14), ("wardrobe", 21, 14)],
    surfaces=[("poison", 19, 13, 1, 99)],
    hints={"прыгни через мост: телепортируй меня на P8": "прыгни к мосту: телепортируй меня на J10"})

# ------------------------------------------------------------------ 11. Слушающий: зал маски
c = Cave(20, 14).hall(1, 5, 4, 8).hall(5, 6, 7, 7).hall(8, 1, 18, 12).corners(8, 1, 18, 12, 2).rock((11, 3), (11, 10), (15, 3), (15, 10))
ROOMS["r5_listener"] = dict(cave=c, biome="listener", player=(1, 6),
    enemies=[("ink_blot", 11, 6), ("ink_blot", 12, 9)], boss=("echo", 17, 6),
    props=[("chandelier", 15, 6), ("font", 9, 2), ("brazier", 9, 11)],
    surfaces=[("fog", 8, 6, 0, 5)])

HANGING = {"chandelier"}


def check(rid, r):
    cv = r["cave"]
    errs = []
    px, py = r["player"]
    if not cv.floor(px, py):
        errs.append("ученик не на полу")
    seen = {(px, py)}
    q = deque([(px, py)])
    while q:
        x, y = q.popleft()
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                n = (x + dx, y + dy)
                if n not in seen and cv.floor(*n):
                    seen.add(n)
                    q.append(n)
    things = [(d, x, y) for d, x, y in r.get("enemies", [])] + [(d, x, y) for d, x, y in r.get("props", [])] + [(d, x, y) for d, x, y in r.get("allies", [])]
    if "boss" in r:
        things.append(r["boss"])
    things += r.get("retinue", [])
    occupied = {}
    for d, x, y in things:
        if not cv.floor(x, y):
            errs.append("%s на %s — скала" % (d, cell(x, y)))
        elif (x, y) not in seen:
            errs.append("%s на %s — не дойти" % (d, cell(x, y)))
        if d not in HANGING:
            if (x, y) in occupied and occupied[(x, y)] not in HANGING:
                errs.append("%s и %s на одной клетке %s" % (d, occupied[(x, y)], cell(x, y)))
            occupied[(x, y)] = d
    floor_cells = sum(row.count(".") for row in cv.rows())
    if len(seen) != floor_cells:
        errs.append("часть пола недостижима: %d из %d" % (len(seen), floor_cells))
    for s in r.get("surfaces", []):
        if not cv.floor(s[1], s[2]):
            errs.append("поверхность %s на скале %s" % (s[0], cell(s[1], s[2])))
    return errs


def tweak(old_list, def_id, used):
    """Числа врага из прежней записи комнаты (по порядку совпадающих видов)."""
    for i, e in enumerate(old_list):
        if e.get("def") == def_id and i not in used:
            used.add(i)
            return {k: v for k, v in e.items() if k not in ("def", "cell")}
    return {}


def write(rid, r):
    path = os.path.join(ROOT, rid + ".json")
    room = json.load(io.open(path, encoding="utf-8"))
    cv = r["cave"]
    for k in ("width", "height", "blocked"):
        room.pop(k, None)
    room["map"] = cv.rows()
    room["player"] = cell(*r["player"])
    used = set()
    old = room.get("enemies", [])
    room["enemies"] = [dict({"def": d, "cell": cell(x, y)}, **tweak(old, d, used)) for d, x, y in r["enemies"]]
    oldp = room.get("props", [])
    usedp = set()
    room["props"] = [dict({"def": d, "cell": cell(x, y)}, **tweak(oldp, d, usedp)) for d, x, y in r["props"]]
    if r.get("allies"):
        olda = room.get("allies", [])
        useda = set()
        room["allies"] = [dict({"def": d, "cell": cell(x, y)}, **tweak(olda, d, useda)) for d, x, y in r["allies"]]
    surf = []
    for s in r.get("surfaces", []):
        item = {"type": s[0], "cell": cell(s[1], s[2])}
        if len(s) > 3 and s[3]:
            item["radius"] = s[3]
        if len(s) > 4:
            item["turns"] = s[4]
        surf.append(item)
    room["surfaces"] = surf
    if "boss" in r:
        b = room.get("boss", {})
        d, x, y = r["boss"]
        b["def"] = d
        b["cell"] = cell(x, y)
        if r.get("retinue"):
            oldr = b.get("retinue", [])
            usedr = set()
            b["retinue"] = [dict({"def": rd, "cell": cell(rx, ry)}, **tweak(oldr, rd, usedr)) for rd, rx, ry in r["retinue"]]
        room["boss"] = b
    theme = room.get("theme", {})
    theme["biome"] = r["biome"]
    room["theme"] = theme
    room["music"] = r["biome"]
    for k, v in r.get("replace", {}).items():
        for key in ("intro", "outro"):
            if isinstance(room.get(key), str):
                room[key] = room[key].replace(k, v)
        room["guide"] = [g.replace(k, v) for g in room.get("guide", [])]
        room["hints"] = [g.replace(k, v) for g in room.get("hints", [])]
    for k, v in r.get("hints", {}).items():
        room["hints"] = [v if g == k else g for g in room.get("hints", [])]
    io.open(path, "w", encoding="utf-8", newline="\n").write(json.dumps(room, ensure_ascii=False, indent=2) + "\n")


def main():
    bad = 0
    for rid, r in ROOMS.items():
        errs = check(rid, r)
        cv = r["cave"]
        print("== %s %d×%d %s" % (rid, cv.w, cv.h, "OK" if not errs else "ОШИБКИ"))
        marks = {}
        for d, x, y in r.get("enemies", []) + r.get("retinue", []):
            marks[(x, y)] = "e"
        if "boss" in r:
            marks[(r["boss"][1], r["boss"][2])] = "B"
        for d, x, y in r.get("props", []):
            marks.setdefault((x, y), "p")
        marks[r["player"]] = "P"
        for y, row in enumerate(cv.rows()):
            print("   " + "".join(marks.get((x, y), ch) for x, ch in enumerate(row)))
        for e in errs:
            print("   !", e)
        bad += len(errs)
        if not errs and "--dry" not in sys.argv:
            write(rid, r)
    if bad:
        print("ошибок:", bad)
        sys.exit(1)


if __name__ == "__main__":
    main()

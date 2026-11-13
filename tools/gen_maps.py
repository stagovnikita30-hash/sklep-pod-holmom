"""Планировки пещер для комнат забега: залы, коридоры, развилки, колонны — всё на сетке до 24×24.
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

# Карты длиннее и с развилками: к цели всегда ведут минимум два пути (кольцо), сбоку — пещеры с бочками,
# ящиками и лишним врагом. Сетка до 24×24 (столбцы A–X, строки 1–24).

# ------------------------------------------------------------------ 1. Притвор: прихожая, зал с люстрой, дальний зал; верхний ход и нижняя пещера — обходы
c = Cave(20, 12).hall(1, 3, 4, 7).hall(5, 4, 6, 5).hall(7, 2, 12, 8).hall(2, 1, 13, 1).hall(2, 2, 2, 2) \
    .hall(13, 4, 13, 6).hall(14, 1, 18, 10).hall(2, 8, 2, 8).hall(1, 9, 6, 10).hall(7, 10, 16, 10).hall(14, 9, 14, 9) \
    .rock((10, 3), (10, 7), (16, 3), (16, 8), (18, 1))
# первый гоблин и люстра — в пределах дальности заклинаний (8 клеток) от старта, второй — дальше: учит подходить
ROOMS["r1_gate"] = dict(cave=c, biome="gate", player=(1, 5),
    enemies=[("goblin", 9, 2), ("goblin", 17, 5)], props=[("chandelier", 9, 5), ("crate", 4, 10)],
    surfaces=[("water", 8, 5), ("water", 9, 5), ("water", 8, 6), ("water", 9, 6)],
    replace={"Над J5 висит люстра": "Над J6 висит люстра"})

# ------------------------------------------------------------------ 2. Кладовая: склад с бочками, большой зал; северный коридор и южный погреб — обходы
c = Cave(22, 14).hall(1, 4, 4, 8).hall(5, 6, 7, 6).hall(8, 3, 13, 9).hall(2, 1, 16, 1).hall(2, 2, 2, 3).hall(16, 2, 16, 2) \
    .hall(14, 5, 14, 7).hall(15, 2, 20, 12).hall(3, 9, 3, 9).hall(3, 10, 9, 12).hall(10, 11, 14, 11) \
    .rock((10, 5), (10, 7), (18, 5), (18, 9), (20, 2), (20, 12))
ROOMS["r2_pantry"] = dict(cave=c, biome="pantry", player=(1, 6),
    enemies=[("goblin", 12, 1), ("goblin", 13, 6), ("goblin", 18, 3), ("goblin", 8, 11), ("goblin", 19, 10)],
    props=[("oil_barrel", 11, 4), ("oil_barrel", 11, 8), ("brazier", 17, 7), ("oil_barrel", 5, 11)],
    surfaces=[("oil", 12, 5), ("oil", 12, 7), ("oil", 6, 11)])

# ------------------------------------------------------------------ 3. Затопленный архив: ряды стеллажей, читальня; северная галерея и залитый южный ход
c = Cave(22, 16).hall(1, 5, 4, 9).hall(5, 7, 7, 8).hall(8, 2, 16, 13).hall(3, 1, 19, 1).hall(3, 2, 3, 4).hall(19, 2, 19, 2) \
    .hall(17, 3, 20, 14).hall(2, 10, 2, 14).hall(2, 14, 16, 14) \
    .rock((10, 3), (10, 4), (10, 5), (10, 9), (10, 10), (10, 11), (13, 3), (13, 4), (13, 5), (13, 9), (13, 10), (13, 11), (17, 8), (17, 9))
ROOMS["r3_archive"] = dict(cave=c, biome="archive", player=(1, 7),
    enemies=[("skeleton_archer", 19, 4), ("skeleton_archer", 19, 13), ("ink_blot", 11, 7), ("ink_blot", 14, 8), ("skeleton_archer", 15, 12)],
    props=[("bookshelf", 15, 2), ("font", 4, 9), ("bookshelf", 9, 12)],
    surfaces=[("water", 9, 7), ("water", 10, 7), ("water", 11, 8), ("water", 12, 7), ("water", 12, 8), ("water", 6, 14), ("water", 7, 14), ("water", 8, 14)])

# ------------------------------------------------------------------ 4. Гномья шахта: штольня, выработки сверху и снизу, связанные ходами, дальний забой
c = Cave(24, 16).hall(1, 6, 3, 10).hall(4, 7, 21, 8).hall(6, 2, 10, 6).hall(13, 1, 17, 6).hall(10, 2, 13, 2) \
    .hall(8, 9, 13, 13).hall(16, 9, 20, 14).hall(13, 12, 16, 12).hall(20, 3, 22, 13).hall(17, 3, 20, 3) \
    .rock((8, 2), (16, 1), (11, 13), (22, 3))
ROOMS["r_mines"] = dict(cave=c, biome="mine", player=(1, 8),
    enemies=[("gnome", 8, 3), ("gnome", 11, 11), ("gnome", 14, 8), ("bull", 21, 8), ("gnome", 16, 4), ("gnome", 19, 13)],
    props=[("crate", 6, 6), ("crate", 7, 8), ("crate", 12, 10), ("statue", 9, 4), ("oil_barrel", 17, 13)],
    surfaces=[("mud", 9, 7), ("mud", 10, 7), ("mud", 10, 8), ("lava", 22, 12), ("lava", 22, 13)])

# ------------------------------------------------------------------ 5. Библиотека-лабиринт: проходы между полками, читальный угол и нижний зал — обходы
c = Cave(24, 18).hall(1, 6, 4, 10).hall(5, 8, 6, 9).hall(7, 1, 21, 16).hall(2, 1, 5, 3).hall(3, 4, 3, 5).hall(6, 2, 6, 2) \
    .hall(2, 12, 6, 15).hall(2, 11, 2, 11) \
    .rock((9, 2), (9, 3), (9, 4), (9, 5), (9, 12), (9, 13), (9, 14), (9, 15), (13, 1), (13, 2), (13, 3), (13, 7), (13, 10),
          (13, 14), (13, 15), (13, 16), (17, 4), (17, 5), (17, 6), (17, 11), (17, 12), (17, 13), (21, 1), (21, 16))
ROOMS["r_library"] = dict(cave=c, biome="library", player=(1, 8),
    enemies=[("witch", 18, 3), ("skeleton_mage", 18, 14)], boss=("archbishop_hand", 20, 8),
    props=[("bookshelf", 8, 4), ("bookshelf", 8, 12), ("bookshelf", 12, 5), ("bookshelf", 12, 11), ("bookshelf", 15, 6), ("bookshelf", 15, 10),
           ("chandelier", 14, 8), ("wardrobe", 3, 2)],
    allies=[("gnome_pal", 2, 10)], surfaces=[("fog", 16, 15)])

# ------------------------------------------------------------------ 6. Ритуальный зал: круглый зал с колоннами, прихожая сверху и часовня снизу — два входа
c = Cave(24, 18).hall(1, 6, 4, 10).hall(5, 8, 7, 9).hall(3, 1, 9, 4).hall(3, 5, 3, 5).hall(3, 12, 9, 16).hall(3, 11, 3, 11) \
    .hall(8, 8, 10, 9).hall(11, 1, 22, 16).corners(11, 1, 22, 16, 3).hall(10, 3, 12, 3).hall(10, 14, 12, 14) \
    .rock((13, 5), (20, 5), (13, 12), (20, 12))
ROOMS["r4_ritual"] = dict(cave=c, biome="ritual", player=(1, 8),
    enemies=[("ogre", 14, 8), ("cultist", 17, 2), ("cultist", 6, 15)], boss=("archbishop_mind", 19, 8), retinue=[("cultist", 18, 14)],
    props=[("chandelier", 14, 8), ("brazier", 12, 13), ("bookshelf", 22, 6), ("crate", 5, 2)],
    surfaces=[("oil", 13, 7), ("oil", 13, 8), ("oil", 13, 9)])

# ------------------------------------------------------------------ 7. Грибной грот: два грота через узкий ход, северная галерея и южный тоннель — кругом
c = Cave(24, 19).hall(1, 7, 4, 11).hall(5, 9, 7, 9).hall(8, 3, 13, 14).corners(8, 3, 13, 14, 2).hall(16, 2, 22, 17).corners(16, 2, 22, 17, 2) \
    .hall(3, 1, 18, 1).hall(3, 2, 3, 6).hall(18, 2, 18, 2).hall(14, 8, 15, 9).hall(4, 12, 4, 17).hall(4, 17, 15, 17) \
    .hall(15, 15, 15, 16).rock((10, 5), (11, 11), (19, 6), (19, 13))
ROOMS["r_fungal"] = dict(cave=c, biome="fungal", player=(1, 9),
    enemies=[("gnome", 9, 5), ("gnome", 10, 12), ("mushroom", 12, 4), ("mushroom", 19, 15), ("ink_blot", 20, 5), ("mushroom", 9, 17)],
    props=[("crate", 8, 10), ("statue", 12, 10)],
    surfaces=[("poison", 11, 8, 1, 6), ("vines", 11, 13, 1, 6), ("water", 17, 9), ("water", 18, 9), ("water", 6, 17)])

# ------------------------------------------------------------------ 8. Огненная кузня: река лавы с двумя перешейками, северный обход и южная галерея
c = Cave(24, 20).hall(1, 7, 4, 11).hall(5, 9, 6, 10).hall(7, 2, 21, 17).hall(3, 1, 10, 1).hall(3, 2, 3, 6).hall(8, 18, 20, 18) \
    .rock((15, 4), (15, 14), (7, 2), (21, 17), (21, 2))
lava = [("lava", x, y) for x in (12, 13) for y in range(3, 17) if y not in (9, 15)]
ROOMS["r_forge"] = dict(cave=c, biome="forge", player=(1, 9),
    enemies=[("lava_slug", 10, 3), ("lava_slug", 10, 16), ("dark_knight", 19, 9), ("ice_mage", 18, 3), ("lava_slug", 16, 15)],
    props=[("brazier", 8, 3), ("brazier", 8, 16), ("oil_barrel", 16, 9), ("statue", 9, 9), ("wardrobe", 4, 7)],
    surfaces=lava + [("water", 20, 16), ("water", 19, 16)])

# ------------------------------------------------------------------ 9. Склеп: неф, четыре часовни с галереями между ними, южный обходной коридор к алтарю
c = Cave(24, 22).hall(1, 8, 4, 12).hall(5, 9, 5, 11).hall(6, 8, 21, 12).hall(8, 2, 11, 6).hall(9, 7, 10, 7).hall(15, 2, 18, 6).hall(16, 7, 17, 7) \
    .hall(11, 3, 15, 3).hall(8, 14, 11, 18).hall(9, 13, 10, 13).hall(15, 14, 18, 18).hall(16, 13, 17, 13).hall(11, 17, 15, 17) \
    .hall(20, 4, 22, 17).hall(2, 13, 2, 20).hall(2, 20, 20, 20).hall(20, 18, 20, 19) \
    .rock((13, 8), (13, 12))
ROOMS["r_crypt"] = dict(cave=c, biome="crypt", player=(1, 10),
    enemies=[("skeleton_archer", 16, 3), ("skeleton_mage", 16, 16), ("dark_knight", 21, 10), ("witch", 11, 10), ("skeleton_archer", 9, 16)],
    props=[("statue", 9, 3), ("statue", 9, 17), ("crate", 14, 8), ("crate", 14, 12), ("wardrobe", 21, 5)],
    allies=[("altushka", 2, 11)], surfaces=[("fog", 7, 9, 0, 8), ("fog", 7, 10, 0, 8)])

# ------------------------------------------------------------------ 10. Чертог Пустоты: два зала и три моста — северный, средний и южный
c = Cave(24, 24).hall(1, 2, 9, 21).hall(10, 11, 13, 12).hall(10, 3, 13, 3).hall(10, 20, 13, 20).hall(14, 1, 22, 22) \
    .rock((4, 6), (4, 17), (7, 5), (7, 18), (1, 2), (1, 21), (17, 5), (17, 18), (20, 9), (20, 14), (22, 1), (22, 22))
ROOMS["r_void"] = dict(cave=c, biome="void", player=(1, 11),
    enemies=[("ink_blot", 6, 4), ("ink_blot", 6, 19), ("witch", 19, 4), ("dark_knight", 16, 13)],
    boss=("archbishop_mind", 21, 11), retinue=[("ink_blot", 20, 7), ("ink_blot", 20, 16)],
    props=[("statue", 8, 11), ("crate", 2, 3), ("crate", 2, 20), ("wardrobe", 21, 20)],
    surfaces=[("poison", 19, 18, 1, 99)],
    hints={"прыгни к мосту: телепортируй меня на J10": "прыгни к мосту: телепортируй меня на J12"})

# ------------------------------------------------------------------ 11. Слушающий: зал маски, северная и южная галереи с купелью и жаровней
c = Cave(22, 18).hall(1, 6, 4, 10).hall(5, 8, 8, 9).hall(4, 1, 12, 3).hall(4, 4, 4, 5).hall(4, 13, 12, 15).hall(4, 11, 4, 12) \
    .hall(9, 1, 20, 16).corners(9, 1, 20, 16, 2).rock((12, 5), (12, 12), (17, 5), (17, 12))
ROOMS["r5_listener"] = dict(cave=c, biome="listener", player=(1, 8),
    enemies=[("ink_blot", 12, 8), ("ink_blot", 13, 11)], boss=("echo", 18, 8),
    props=[("chandelier", 16, 8), ("font", 6, 2), ("brazier", 6, 14)],
    surfaces=[("fog", 9, 8, 0, 5)])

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

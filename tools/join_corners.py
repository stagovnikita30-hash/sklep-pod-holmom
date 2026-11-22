"""Стены, которые касаются друг друга только углом (капитан 23.11): между ними с двух сторон пол, и выглядит это как
два блока, прорезанные насквозь. Закладываем одну из двух клеток пола у такого угла — стены соединяются.
Какую клетку: где никто не стоит (враги, предметы, поверхности, вход/выход, ниши — любые клетки из файла комнаты),
после закладки весь пол остаётся связным, и у неё меньше соседей-пола (меньше меняем проход).
Правим поле "map" (и "arena_map", если есть) на месте, остальное в файле не трогается.
Запуск:  python tools/join_corners.py          (правит data/rooms/*.json из index.json → order)
         python tools/join_corners.py --dry    (только печать)
"""
import json, os, re, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data", "rooms")
COLS = "ABCDEFGHIJKLMNOPQRSTUVWX"
CELL = re.compile(r"^([A-X])(\d{1,2})$")
RANGE = re.compile(r"^([A-X])(\d{1,2})-([A-X])(\d{1,2})$")
FLOOR = ".="


def name(x, y):
    return "%s%d" % (COLS[x], y + 1)


def busy_cells(d):
    """Все клетки, названные где-либо в файле комнаты (кроме самих карт)."""
    out = set()

    def walk(v):
        if isinstance(v, dict):
            for k, x in v.items():
                if k not in ("map", "arena_map"):
                    walk(x)
        elif isinstance(v, list):
            for x in v:
                walk(x)
        elif isinstance(v, str):
            m = CELL.match(v)
            if m:
                out.add((COLS.index(m.group(1)), int(m.group(2)) - 1))
            m = RANGE.match(v)
            if m:
                x0, y0 = COLS.index(m.group(1)), int(m.group(2)) - 1
                x1, y1 = COLS.index(m.group(3)), int(m.group(4)) - 1
                for y in range(min(y0, y1), max(y0, y1) + 1):
                    for x in range(min(x0, x1), max(x0, x1) + 1):
                        out.add((x, y))

    walk(d)
    return out


def connected(g):
    h, w = len(g), len(g[0])
    cells = [(x, y) for y in range(h) for x in range(w) if g[y][x] in FLOOR]
    if not cells:
        return True
    seen = {cells[0]}
    q = [cells[0]]
    while q:
        x, y = q.pop()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (x + dx, y + dy)
            if 0 <= n[0] < w and 0 <= n[1] < h and n not in seen and g[n[1]][n[0]] in FLOOR:
                seen.add(n)
                q.append(n)
    return len(seen) == len(cells)


def floor_nb(g, x, y):
    h, w = len(g), len(g[0])
    return sum(1 for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
               if 0 <= x + dx < w and 0 <= y + dy < h and g[y + dy][x + dx] in FLOOR)


def lonely(g, x, y):
    """Клетка стены без соседей-стен (край карты считается стеной) — в игре это колонна."""
    h, w = len(g), len(g[0])
    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        nx, ny = x + dx, y + dy
        if not (0 <= nx < w and 0 <= ny < h) or g[ny][nx] == "#":
            return False
    return True


def join(m, busy):
    g = [list(r) for r in m]
    h, w = len(g), len(g[0])
    filled, stuck = [], []
    changed = True
    while changed:
        changed = False
        for y in range(h - 1):
            for x in range(w - 1):
                a, b, c, d = g[y][x], g[y][x + 1], g[y + 1][x], g[y + 1][x + 1]
                # #.    .#
                # .#    #.
                if a == "#" and d == "#" and b == "." and c == ".":
                    cand = [(x + 1, y), (x, y + 1)]
                elif b == "#" and c == "#" and a == "." and d == ".":
                    cand = [(x, y), (x + 1, y + 1)]
                else:
                    continue
                walls = [(x, y), (x + 1, y + 1)] if a == "#" else [(x + 1, y), (x, y + 1)]
                if any(lonely(g, wx, wy) for wx, wy in walls):
                    continue   # одиночная клетка стены рисуется колонной, а не блоком — стыка нет
                cand = [p for p in cand if p not in busy]
                cand.sort(key=lambda p: floor_nb(g, p[0], p[1]))
                done = False
                for px, py in cand:
                    g[py][px] = "#"
                    if connected(g):
                        filled.append(name(px, py))
                        done = changed = True
                        break
                    g[py][px] = "."
                if not done:
                    stuck.append(name(x, y))
    return ["".join(r) for r in g], filled, sorted(set(stuck))


def main():
    dry = "--dry" in sys.argv
    order = json.load(open(os.path.join(ROOT, "index.json"), encoding="utf8"))["order"]
    for rid in order:
        p = os.path.join(ROOT, rid + ".json")
        raw = open(p, encoding="utf8", newline="").read()
        d = json.loads(raw)
        busy = busy_cells(d)
        for key in ("map", "arena_map"):
            if key not in d:
                continue
            new_map, filled, stuck = join(d[key], busy)
            print("%-12s %-9s заложено %2d %s%s" % (rid, key, len(filled), " ".join(filled),
                  ("  · не вышло у " + " ".join(stuck)) if stuck else ""))
            if dry:
                continue
            # по порядку строк, начиная с поля этой карты: одинаковые строки в других местах не задеваем
            at = raw.index('"%s"' % key)
            for old, new in zip(d[key], new_map):
                js_old = json.dumps(old, ensure_ascii=False)
                i = raw.index(js_old, at)
                if old != new:
                    raw = raw[:i] + json.dumps(new, ensure_ascii=False) + raw[i + len(js_old):]
                at = i + len(js_old)
        if not dry:
            open(p, "w", encoding="utf8", newline="").write(raw)


if __name__ == "__main__":
    main()

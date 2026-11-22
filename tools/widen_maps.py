"""Шире проходы (капитан 23.11): однoклеточный коридор получает вторую клетку прямо в готовой карте комнаты.
Правим поле "map" на месте — враги, предметы, низкая кладка «=», бочки, темы и прочие ручные правки не трогаются.
Правила: коридор вдоль y (стены слева и справа) расширяется вправо или влево, вдоль x — вниз или вверх;
расширяем, только если за новой клеткой стена ещё не кончается (между соседними проходами остаётся скала)
и новая клетка не соединит два разных прохода. Край карты и клетка выхода не трогаются.
Запуск:  python tools/widen_maps.py          (правит data/rooms/*.json из index.json → order)
         python tools/widen_maps.py --dry    (только печать: сколько расширено и где ещё узко)
"""
import json, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data", "rooms")
COLS = "ABCDEFGHIJKLMNOPQRSTUVWX"


def cell(x, y):
    return "%s%d" % (COLS[x], y + 1)


def parse(s):
    return COLS.index(s[0]), int(s[1:]) - 1


def shortcut(g, x, y, limit=6):
    """Новая клетка соединит места, которые сейчас далеко друг от друга по ходу (>limit шагов), — короткий путь."""
    h, w = len(g), len(g[0])
    nb = [(x + dx, y + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
          if 0 <= x + dx < w and 0 <= y + dy < h and g[y + dy][x + dx] in ".="]
    if len(nb) < 2:
        return False
    start = nb[0]
    dist = {start: 0}
    q = [start]
    i = 0
    while i < len(q):
        c = q[i]
        i += 1
        if dist[c] >= limit:
            continue
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (c[0] + dx, c[1] + dy)
            if n not in dist and 0 <= n[0] < w and 0 <= n[1] < h and g[n[1]][n[0]] in ".=":
                dist[n] = dist[c] + 1
                q.append(n)
    return any(o not in dist for o in nb[1:])


def widen(m, protect):
    g = [list(r) for r in m]
    h, w = len(g), len(g[0])
    wall = lambda x, y: not (0 <= x < w and 0 <= y < h) or g[y][x] == "#"
    floor = lambda x, y: 0 <= x < w and 0 <= y < h and g[y][x] in ".="
    carved = set()
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            if g[y][x] != ".":
                continue
            # коридор вдоль y: стены слева и справа; вдоль x: стены сверху и снизу
            for axis, sides in (("v", ((1, 0), (-1, 0))), ("h", ((0, 1), (0, -1)))):
                a, b = sides
                if not (wall(x + a[0], y + a[1]) and wall(x + b[0], y + b[1])):
                    continue
                along = ((0, 1), (0, -1)) if axis == "v" else ((1, 0), (-1, 0))
                for dx, dy in sides:
                    nx, ny = x + dx, y + dy
                    if not (1 <= nx < w - 1 and 1 <= ny < h - 1) or (nx, ny) in protect:
                        continue
                    if not wall(nx + dx, ny + dy):
                        continue   # за новой клеткой сразу другой проход — не сливаем
                    # соседи новой клетки вдоль коридора могут быть полом, только если рядом — тот же коридор
                    ok = True
                    for ax, ay in along:
                        px, py = nx + ax, ny + ay
                        if floor(px, py) and (px, py) not in carved and not floor(x + ax, y + ay):
                            ok = False
                    if ok and g[ny][nx] == "#" and not shortcut(g, nx, ny):
                        g[ny][nx] = "."
                        carved.add((nx, ny))
                        break
    return ["".join(r) for r in g], len(carved)


def narrow(m):
    """Клетки однoклеточных проходов, которые остались (для отчёта)."""
    g = m
    h, w = len(g), len(g[0])
    out = []
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            if g[y][x] != ".":
                continue
            v = g[y][x - 1] == "#" and g[y][x + 1] == "#"
            hz = g[y - 1][x] == "#" and g[y + 1][x] == "#"
            if v or hz:
                out.append(cell(x, y))
    return out


def main():
    dry = "--dry" in sys.argv
    order = json.load(open(os.path.join(ROOT, "index.json"), encoding="utf8"))["order"]
    for rid in order:
        p = os.path.join(ROOT, rid + ".json")
        raw = open(p, encoding="utf8", newline="").read()
        d = json.loads(raw)
        protect = set()
        if d.get("exit"):
            protect.add(parse(d["exit"]))
        before = len(narrow(d["map"]))
        new_map, n = widen(d["map"], protect)
        after = narrow(new_map)
        print("%-12s расширено клеток %3d · узких клеток было %3d, стало %3d" % (rid, n, before, len(after)))
        if dry:
            continue
        for old, new in zip(d["map"], new_map):
            if old != new:
                raw = raw.replace(json.dumps(old, ensure_ascii=False), json.dumps(new, ensure_ascii=False), 1)
        open(p, "w", encoding="utf8", newline="").write(raw)


if __name__ == "__main__":
    main()

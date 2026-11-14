"""Уровни длиннее: к каждому залу битвы (прежняя карта комнаты) снизу пристраивается подход — извилистый ход
с развилками, тупиками и боковыми пещерками, а в трёх комнатах — лабиринт. Ученик входит снизу, проход дальше
(клетка «exit») — у дальнего края зала. Числа и места врагов в зале не меняются.
Прежняя карта зала хранится в поле "arena_map", место ученика в ней — "arena_player": скрипт можно запускать
повторно, он строит подход заново от них.
Ещё пишет "nooks" — клетки тупиков и пещерок (там лежат останки прежних искателей), и "heights" — клетки уступов
(на ступень выше пола).
Запуск:  python tools/gen_levels.py          (печатает карты и пишет файлы)
         python tools/gen_levels.py --dry    (только печать и проверка)
"""
import io, json, os, random, sys
from collections import deque

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data", "rooms")
COLS = "ABCDEFGHIJKLMNOPQRSTUVWX"
MAZE = {"r_library", "r_crypt", "r_void"}


def cell(x, y):
    return "%s%d" % (COLS[x], y + 1)


def parse(s):
    return COLS.index(s[0]), int(s[1:]) - 1


def bfs(g, start):
    h, w = len(g), len(g[0])
    dist = {start: 0}
    q = deque([start])
    while q:
        x, y = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (x + dx, y + dy)
            if 0 <= n[0] < w and 0 <= n[1] < h and n not in dist and g[n[1]][n[0]] == ".":
                dist[n] = dist[(x, y)] + 1
                q.append(n)
    return dist


def carve(g, x, y, top):
    if 1 <= x < len(g[0]) - 1 and top <= y < len(g) - 1:
        g[y][x] = "."


def line(g, a, b, top):
    """Коридор из a в b: сначала по горизонтали, потом по вертикали."""
    (x0, y0), (x1, y1) = a, b
    sx = 1 if x1 >= x0 else -1
    for x in range(x0, x1 + sx, sx):
        carve(g, x, y0, top)
    sy = 1 if y1 >= y0 else -1
    for y in range(y0, y1 + sy, sy):
        carve(g, x1, y, top)


def winding(g, rng, top, bottom, w, cx):
    """Извилистый ход сверху (cx, top) вниз: повороты, залы, тупики с пещерками, обходная развилка."""
    path = []
    cur = (cx, top)
    pts = [cur]
    y = top
    while y < bottom - 1:
        y = min(bottom - 1, y + rng.randint(3, 4))
        x = rng.randint(2, w - 3)
        if abs(x - cur[0]) < 4:
            x = 2 + (cur[0] + w // 2) % (w - 4)
        pts.append((x, y))
        cur = (x, y)
    for a, b in zip(pts, pts[1:]):
        line(g, a, b, top)
    for p in pts:
        path.append(p)
    cells = [(x, yy) for yy in range(top, bottom + 1) for x in range(w) if g[yy][x] == "."]
    # пара небольших залов на поворотах
    for p in rng.sample(pts[1:], min(2, len(pts) - 1)):
        hw, hh = rng.randint(1, 2), 1
        for yy in range(p[1] - hh, p[1] + hh + 1):
            for xx in range(p[0] - hw, p[0] + hw + 1):
                carve(g, xx, yy, top)
    nooks = []
    # тупики: от случайной клетки хода в сторону, на конце — пещерка 2×2
    for _ in range(3):
        sx, sy = rng.choice(cells)
        dx, dy = rng.choice(((1, 0), (-1, 0), (0, 1)))
        x, yy = sx, sy
        n = rng.randint(3, 6)
        for _k in range(n):
            nx, ny = x + dx, yy + dy
            if not (2 <= nx < w - 2 and top + 1 <= ny < bottom):
                break
            x, yy = nx, ny
            carve(g, x, yy, top)
        if (x, yy) != (sx, sy):
            for ex in (0, dx if dx else 1):
                for ey in (0, dy if dy else 1):
                    carve(g, x + ex, yy + ey, top)
            nooks.append((x, yy))
    # развилка: второй путь между двумя далёкими точками хода
    if len(pts) >= 4:
        a, b = pts[1], pts[-2]
        mid = (rng.choice((2, w - 3)), (a[1] + b[1]) // 2)
        line(g, a, mid, top)
        line(g, mid, b, top)
    return pts[-1], nooks


def maze(g, rng, top, bottom, w, cx):
    """Лабиринт: клетки на нечётной сетке, проходы между ними (поиск в глубину), немного лишних проёмов — петли."""
    xs = list(range(1, w - 1, 2))
    ys = list(range(top + 1, bottom, 2))
    seen = set()
    start = (min(xs, key=lambda x: abs(x - cx)), ys[0])
    stack = [start]
    seen.add(start)
    carve(g, start[0], start[1], top)
    while stack:
        x, y = stack[-1]
        nb = [(x + dx, y + dy) for dx, dy in ((2, 0), (-2, 0), (0, 2), (0, -2)) if (x + dx) in xs and (y + dy) in ys and (x + dx, y + dy) not in seen]
        if not nb:
            stack.pop()
            continue
        n = rng.choice(nb)
        carve(g, (x + n[0]) // 2, (y + n[1]) // 2, top)
        carve(g, n[0], n[1], top)
        seen.add(n)
        stack.append(n)
    # вход из зала в лабиринт
    line(g, (cx, top), start, top)
    # петли
    for _ in range(len(xs) * len(ys) // 8):
        x, y = rng.choice(xs), rng.choice(ys)
        dx, dy = rng.choice(((1, 0), (0, 1)))
        if (x + 2 * dx) in xs and (y + 2 * dy) in ys:
            carve(g, x + dx, y + dy, top)
    dist = bfs(g, start)
    bottom_cells = [c for c in dist if c[1] == ys[-1]]
    entrance = max(bottom_cells, key=lambda c: dist[c])
    nooks = []
    for c in dist:
        if c[1] > top + 1 and c != entrance:
            k = sum(1 for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)) if g[c[1] + dy][c[0] + dx] == ".")
            if k == 1:
                nooks.append(c)
    rng.shuffle(nooks)
    return entrance, nooks[:5]


def build(rid, d):
    base = d.get("arena_map", d["map"])
    arena_player = d.get("arena_player", d["player"])
    g = [list(r) for r in base]
    h, w = len(g), len(g[0])
    rng = random.Random(sum(ord(c) * (i + 1) for i, c in enumerate(rid)))
    app = 15 if rid in MAZE else 14
    H = h + app
    g += [["#"] * w for _ in range(app)]
    px, py = parse(arena_player)
    # вход из подхода в зал: пол в нижнем ряду зала, ближе к прежнему месту ученика
    row = h - 2
    while row > 0 and not any(g[row][x] == "." for x in range(1, w - 1)):
        row -= 1
    cands = [x for x in range(1, w - 1) if g[row][x] == "."]
    cx = min(cands, key=lambda x: abs(x - px))
    for y in range(row + 1, h + 1):
        g[y][cx] = "."
    top, bottom = h, H - 2
    if rid in MAZE:
        entrance, nooks = maze(g, rng, top, bottom, w, cx)
    else:
        entrance, nooks = winding(g, rng, top, bottom, w, cx)
    g[entrance[1]][entrance[0]] = "."
    # второй вход в зал — развилка: у другого края нижнего ряда зала, ход вниз до ближайшего пола подхода
    far = [x for x in range(1, w - 1) if g[row][x] == "." and abs(x - cx) >= 6]
    if far:
        cx2 = max(far, key=lambda x: abs(x - cx))
        for y in range(row + 1, h + 1):
            g[y][cx2] = "."
        app_floor = [(x, y) for y in range(h + 1, bottom + 1) for x in range(1, w - 1) if g[y][x] == "."]
        if app_floor:
            tgt = min(app_floor, key=lambda c: abs(c[0] - cx2) + abs(c[1] - h))
            line(g, (cx2, h), tgt, top)
    # уступы: в подходе пятна на ступень выше (кроме входа и стыка с залом), в зале — у дальних стен
    heights = []
    for y in range(top + 2, bottom + 1):
        for x in range(1, w - 1):
            if g[y][x] == "." and (x, y) != entrance and ((x * 7 + y * 13 + len(rid)) % 11 == 0):
                for dx in (0, 1):
                    for dy in (0, 1):
                        c = (x + dx, y + dy)
                        if c[1] <= bottom and g[c[1]][c[0]] == "." and c != entrance:
                            heights.append(c)
    # проход дальше: в верхнем краю зала, как можно дальше от входа
    dist = bfs(g, entrance)
    tops = [x for x in range(1, w - 1) if g[1][x] == "." and (x, 1) in dist]
    if not tops:
        # у верхнего края скала: пробиваем короткий ход от самого верхнего пола зала
        r = min(c[1] for c in dist)
        x0 = max((c for c in dist if c[1] == r), key=lambda c: dist[c])[0]
        for y in range(1, r):
            g[y][x0] = "."
        tops = [x0]
        dist = bfs(g, entrance)
    ex = max(tops, key=lambda x: dist[(x, 1)])
    g[0][ex] = "."
    rows = ["".join(r) for r in g]
    # проверка: всё живое и предметы — на полу и достижимы
    dist = bfs(g, entrance)
    need = [e["cell"] for e in d.get("enemies", []) + d.get("props", []) + d.get("allies", [])]
    if d.get("boss"):
        need.append(d["boss"]["cell"])
    need.append(cell(ex, 0))
    for c in need:
        xy = parse(c)
        if g[xy[1]][xy[0]] != "." or xy not in dist:
            # предметы под потолком (люстры) могут висеть над скалой — проверяем только живых и проход
            if c == cell(ex, 0) or any(e["cell"] == c for e in d.get("enemies", [])):
                raise SystemExit("%s: %s недостижима" % (rid, c))
    # дозоры на подходе: того же вида, что враги зала, чуть слабее; в тупиках и на поворотах, не у входа,
    # не ближе 5 клеток друг к другу. Первые этажи — по три, дальше — по два. При перестройке старые убираются.
    d["enemies"] = [e for e in d.get("enemies", []) if not e.get("patrol")]
    kinds = [e for e in d["enemies"] if e.get("def") not in ("bull", "ogre", "dark_knight")] or d["enemies"]
    order = json.load(io.open(os.path.join(ROOT, "index.json"), encoding="utf-8"))["order"]
    want = 3 if order.index(rid) < 4 else 2
    dist0 = bfs(g, entrance)
    taken = {parse(e["cell"]) for e in d["enemies"] + d.get("props", []) + d.get("allies", [])}
    spots = [c for c in nooks] + sorted([c for c in dist0 if c[1] >= h and dist0[c] >= 8], key=lambda c: (c[0] * 31 + c[1] * 17) % 97)
    placed = []
    for c in spots:
        if len(placed) >= want:
            break
        if c in taken or c not in dist0 or dist0[c] < 8 or c[1] < h:
            continue
        if any(abs(c[0] - q[0]) + abs(c[1] - q[1]) < 5 for q in placed):
            continue
        # дозор не должен перегораживать единственный проход: без этой клетки всё нужное по-прежнему достижимо
        g2 = [row[:] for row in g]
        for q in placed + [c]:
            g2[q[1]][q[0]] = "#"
        reach = bfs(g2, entrance)
        must = [(ex, 0)] + [parse(e["cell"]) for e in d["enemies"] if not e.get("patrol")]
        if any(m not in reach for m in must if g[m[1]][m[0]] == "."):
            continue
        base_e = kinds[len(placed) % len(kinds)]
        e = {"def": base_e["def"], "cell": cell(*c), "patrol": True}
        if base_e.get("hp") is not None:
            e["hp"] = max(2, int(base_e["hp"] * 0.7))
        if base_e.get("damage") is not None:
            e["damage"] = base_e["damage"]
        d["enemies"].append(e)
        placed.append(c)
    d["arena_map"] = base
    d["arena_player"] = arena_player
    d["map"] = rows
    d["player"] = cell(*entrance)
    d["exit"] = cell(ex, 0)
    d["nooks"] = [cell(*c) for c in nooks]
    d["heights"] = sorted({cell(*c) for c in heights if c not in nooks})
    return rows, dist[(ex, 0)]


def main():
    dry = "--dry" in sys.argv
    order = json.load(io.open(os.path.join(ROOT, "index.json"), encoding="utf-8"))["order"]
    for rid in order:
        p = os.path.join(ROOT, rid + ".json")
        d = json.load(io.open(p, encoding="utf-8"))
        rows, steps = build(rid, d)
        print("== %s  %d×%d, до прохода %d шагов, тупиков %d%s" % (rid, len(rows[0]), len(rows), steps, len(d["nooks"]), " (лабиринт)" if rid in MAZE else ""))
        for r in rows:
            print(r)
        if not dry:
            io.open(p, "w", encoding="utf-8", newline="\n").write(json.dumps(d, ensure_ascii=False, indent=2) + "\n")


if __name__ == "__main__":
    main()

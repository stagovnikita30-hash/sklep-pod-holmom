# Собирает data/caves.json — уровень «Пещеры под склепом» (второй этаж подземелья).
# Формат — как у data/crypt.json (docs/DUNGEON.md): карта из букв, проходы, предметы, враги, связи, запираемые комнаты.
# Запуск: python -I tools/gen_caves.py
#
# Путь: S спуск → G грибной грот (три зелёных огня) → K кладовая: ключ → дверь в P провал (ящик на плиту между шипами)
#   → O логово огра (бой взаперти) → багровый ключ; W зал гномов (ветром ящик за барьером → Q тайник)
#   → A сени → B логово вожака (босс) → T сокровищница (осколок глубин, портал домой).
import io
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

ROOMS = {           # буква: (колонки от, до), (ряды от, до)
    "T": ((4, 6), (0, 1)),
    "B": ((3, 7), (2, 5)),
    "A": ((8, 8), (5, 5)),
    "W": ((9, 13), (4, 6)),
    "Q": ((14, 15), (4, 5)),
    "O": ((9, 13), (7, 10)),
    "P": ((4, 8), (7, 9)),
    "K": ((2, 3), (10, 11)),
    "G": ((4, 8), (10, 12)),
    "S": ((6, 7), (13, 14)),
}
W_, H_ = 16, 15
grid = [[" "] * W_ for _ in range(H_)]
for ch, ((c0, c1), (r0, r1)) in ROOMS.items():
    for r in range(r0, r1 + 1):
        for c in range(c0, c1 + 1):
            assert grid[r][c] == " ", (ch, c, r)
            grid[r][c] = ch
MAP = ["".join(row) for row in grid]

LINKS = [
    {"id": "Подъём", "a": [6, 14], "b": [6, 15], "kind": "exit", "to": "crypt", "spawn": "deep"},
    {"id": "Проход-С", "a": [6, 13], "b": [6, 12], "kind": "open"},
    {"id": "Решётка-кладовой", "a": [4, 11], "b": [3, 11], "kind": "gate"},
    {"id": "Дверь-П", "a": [5, 10], "b": [5, 9], "kind": "key", "item": "key"},
    {"id": "Решётка-О", "a": [8, 8], "b": [9, 8], "kind": "gate"},
    {"id": "Решётка-W", "a": [11, 7], "b": [11, 6], "kind": "gate"},
    {"id": "Решётка-Q", "a": [13, 5], "b": [14, 5], "kind": "gate"},
    {"id": "Дверь-логова", "a": [9, 5], "b": [8, 5], "kind": "key", "item": "boss_key"},
    {"id": "Решётка-логова", "a": [8, 5], "b": [7, 5], "kind": "gate", "open": True},
    {"id": "Решётка-Т", "a": [5, 2], "b": [5, 1], "kind": "gate"},
]

O = []


def obj(t, name, room, at, **kw):
    d = {"type": t, "name": name, "room": room, "at": list(at)}
    d.update(kw)
    O.append(d)


def enemy(kind, name, room, at, **kw):
    obj("enemy", name, room, at, kind=kind, **kw)


# S — спуск
obj("sign", "Табличка-спуск", "S", (7.3, 13.4), yaw=-30, text="Ниже склепа — пещеры. Здесь растут светящиеся грибы и живут те, кто их ест.")
obj("barrel", "Бочка-П1", "S", (7.4, 14.2), drop="heart")
# G — грибной грот: гоблины и грибной шаман; три зелёных огня открывают кладовую
enemy("goblin", "Гоблин-1", "G", (5.6, 11.4))
enemy("goblin", "Гоблин-2", "G", (7.4, 10.9))
enemy("mushroom", "Грибник-1", "G", (4.6, 10.2))
obj("torch", "Огонь-П1", "G", (4.2, 12.2))
obj("torch", "Огонь-П2", "G", (8.1, 12.2))
obj("torch", "Огонь-П3", "G", (8.1, 10.0))
obj("sign", "Табличка-грот", "G", (6.9, 12.35), yaw=0, text="Три зелёных огня у входа в кладовую. Зажги их огнём (1).")
obj("barrel", "Бочка-П2", "G", (4.4, 11.4), drop="mana")
obj("rest", "Привал-грот", "G", (7.7, 11.4))
obj("prop", "Грибы-1", "G", (5.0, 12.3), yaw=30, model="rubble_half")
# K — кладовая
obj("chest", "Сундук-кладовой", "K", (2.5, 10.2), yaw=0, item="key")
obj("barrel", "Бочка-П3", "K", (2.3, 11.3), drop="coin")
# P — провал: ящик на плиту между шипами; гном мешает
obj("sign", "Табличка-провал", "P", (4.4, 9.3), yaw=40, text="Плита откроет логово огра. Ящик — на плиту, шипы — обходить.")
obj("block", "Ящик-П", "P", (6.0, 8.75))
obj("plate", "Плита-П", "P", (8.0, 7.5))
obj("spikes", "Шипы-П1", "P", (4, 8), phase=0.0)
obj("spikes", "Шипы-П2", "P", (8, 9), phase=1.0)
enemy("gnome", "Гном-1", "P", (7.2, 8.6))
obj("barrel", "Бочка-П4", "P", (4.3, 7.3), drop="heart")
# O — логово огра (бой взаперти); после — багровый ключ
enemy("ogre", "Огр-сторож", "O", (11.5, 8.6))
enemy("goblin", "Гоблин-3", "O", (12.6, 9.9))
enemy("goblin", "Гоблин-4", "O", (10.2, 9.9))
obj("chest", "Сундук-О", "O", (12.6, 7.4), yaw=0, item="boss_key", after="O")
obj("barrel", "Бочка-П5", "O", (13.2, 10.2), drop="heart")
obj("barrel", "Бочка-П6", "O", (9.3, 10.3), drop="mana")
obj("rest", "Привал-огр", "O", (9.45, 7.35), after="O")
# W — зал гномов и быка; за барьером грибной шаман, ящик и плита (ветер) → тайник Q
enemy("gnome", "Гном-2", "W", (10.5, 5.6))
enemy("gnome", "Гном-3", "W", (12.2, 5.8))
enemy("bull", "Бык", "W", (11.6, 5.2))
enemy("mushroom", "Грибник-2", "W", (9.7, 3.9))
for i, x in enumerate([9, 10, 11, 12, 13]):
    obj("barrier", "Барьер-W%d" % (i + 1), "W", (x, 4.8), yaw=0)
obj("block", "Ящик-W", "W", (11.5, 4.45))
obj("plate", "Плита-W", "W", (11.5, 3.95))
obj("sign", "Табличка-гномы", "W", (13.2, 6.3), yaw=-20, text="Тайник гномов за барьером. Ветер (2) толкает ящики и сквозь барьер.")
# Q — тайник
obj("chest", "Сундук-тайник", "Q", (15.0, 4.3), yaw=0, item="spell:golem", gold=True)
obj("barrel", "Бочка-П7", "Q", (15.2, 5.2), drop="coin")
# A — сени перед логовом: отдых
obj("rest", "Привал-логово", "A", (8.3, 4.75))
# B — логово вожака
for i, (x, y) in enumerate([(3.6, 2.6), (6.4, 2.6), (3.6, 4.6), (6.4, 4.6)]):
    obj("pillar", "Сталагмит-%d" % (i + 1), "B", (x, y))
enemy("ogre_chief", "Огр-вожак", "B", (5.0, 3.0))
# T — сокровищница
obj("chest", "Сундук-T", "T", (5.0, 0.35), yaw=0, item="shard_caves", gold=True)
obj("portal", "Портал-пещеры", "T", (6.1, 0.2), to="world", spawn="crypt", text="Домой, в деревню")
obj("prop", "Монеты-П1", "T", (4.2, 0.2), yaw=20, model="coin_stack_large")

WIRES = [
    {"when": {"torches": ["Огонь-П1", "Огонь-П2", "Огонь-П3"]}, "open": ["Решётка-кладовой"]},
    {"when": {"plate": "Плита-П"}, "open": ["Решётка-О"]},
    {"when": {"clear": "O"}, "open": ["Решётка-W"]},
    {"when": {"plate": "Плита-W"}, "needs": "wind", "open": ["Решётка-Q"]},
    {"when": {"clear": "B"}, "open": ["Решётка-Т"]},
]
LOCKS = [
    {"room": "O", "gates": ["Решётка-О"], "enemies": ["Огр-сторож", "Гоблин-3", "Гоблин-4"], "quest": ["bounty", 1, 2]},
    {"room": "B", "gates": ["Решётка-логова"], "enemies": ["Огр-вожак"], "boss": "Огр-вожак"},
]


def torches():
    """Настенные факелы: на каждой второй клетке края комнаты, где за стеной камень, не на проходе."""
    link_edges = set()
    for l in LINKS:
        a, b = tuple(l["a"]), tuple(l["b"])
        link_edges.add((a, b))
        link_edges.add((b, a))
    out = []
    dirs = {"n": (0, -1), "s": (0, 1), "e": (1, 0), "w": (-1, 0)}
    for ch, ((c0, c1), (r0, r1)) in ROOMS.items():
        cand = []
        for r in range(r0, r1 + 1):
            for c in range(c0, c1 + 1):
                for dn, (dx, dy) in dirs.items():
                    nc, nr = c + dx, r + dy
                    other = MAP[nr][nc] if 0 <= nr < H_ and 0 <= nc < W_ else " "
                    if other == ch or ((c, r), (nc, nr)) in link_edges:
                        continue
                    cand.append([c, r, dn])
        step = 2 if len(cand) > 6 else 1
        out.extend(cand[::step][:8])
    return out


doc = {
    "_comment": "Пещеры под склепом (второй этаж). Собрано tools/gen_caves.py — правь генератор, не этот файл.",
    "title": "Пещеры под склепом",
    "music": "amb_cave_wind",
    "zone": "crypt",
    "cell": 4.0,
    "origin": [8, 8],
    "start": "S",
    "goal": "T",
    "start_spells": ["fire", "heal", "wind"],
    "look": {"wall": "dark_rock", "wall_size": 3.5, "wall_tint": "#c2b8aa", "floor": "forest_ground_04", "floor_size": 3.0,
             "floor_tint": "#b0a088", "ceiling": True, "ceiling_tex": "mossy_rock", "ceiling_size": 4.0, "ceiling_tint": "#3c423e",
             "ceiling_y": 4.0, "ambient": 0.34, "torch_energy": 3.0, "torch_shadows": True, "torch_color": "#7dffb4",
             "ambient_color": "#8c8676", "fog_color": "#0a0d0b", "haze_color": "#b8c4bc", "haze": 0.009,
             "motes": 220, "motes_color": "#9dffb0", "motes_glow": 2.6, "motes_rise": 0.03},
    "room_tips": {"W": ["archer", "wind"]},
    "map": MAP,
    "spawns": {"top": {"at": [6.5, 13.4], "yaw": 0}, "lair": {"at": [8.3, 5.3], "yaw": 90}, "ogre": {"at": [7.5, 8.0], "yaw": -90}, "hall": {"at": [11.0, 5.9], "yaw": 0}},
    "links": LINKS,
    "objects": O,
    "wires": WIRES,
    "locks": LOCKS,
    "torches": torches(),
}

path = os.path.join(ROOT, "data", "caves.json")
with io.open(path, "w", encoding="utf-8", newline="\n") as f:
    f.write(json.dumps(doc, ensure_ascii=False, indent=1) + "\n")
print("caves:", len(O), "предметов,", len(doc["torches"]), "факелов")
print("\n".join(MAP))

"""Звуки пещеры (редкие, тихие, случайно во время игры) — только низкие, без писка: далёкий гул, камень, упавший
где-то в темноте, глухая осыпь гравия, сквозняк. Пишет audio/sfx/amb_*.wav.
Запуск:  python tools/gen_dread.py
"""
import math, os, random, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_audio as g  # noqa: E402
import gen_cries as gc  # noqa: E402
from gen_music import echo, lowpass  # noqa: E402

random.seed(33)


def cave(track, wet=0.45):
    out = echo(track, 0.23, wet * 0.8)
    out = echo(out, 0.41, wet * 0.55)
    return lowpass(echo(out, 0.67, wet * 0.35), 0.35)


def rumble():
    r = lowpass(gc.rumble(3.5, 0.8, cutoff=0.006), 0.1)
    env = [math.sin(math.pi * i / len(r)) for i in range(len(r))]
    return [v * e for v, e in zip(r, env)]


def stone():
    thud = g.mix(g.tone(70, 0.35, 0.9, decay=0.2, slide=-20), lowpass(g.noise(0.12, 0.5, lp=0.08), 0.2))
    return cave(g.mix(thud, g.silence(2.5)), 0.55)


def gravel():
    out = g.silence(2.4)
    t = 0.0
    for k in range(12):
        t += random.uniform(0.03, 0.15)
        out = g.mix(out, g.at(lowpass(g.noise(0.06, 0.4 * (1 - k / 14), lp=0.12), 0.25), t))
    return cave(out, 0.4)


def draught():
    n = g.sweep_noise(3.4, 0.004, 0.009, 0.5)
    env = [math.sin(math.pi * i / len(n)) ** 2 for i in range(len(n))]
    return lowpass([v * e for v, e in zip(n, env)], 0.2)


for name, fn in [("amb_rumble", rumble), ("amb_stone", stone), ("amb_rocks", gravel), ("amb_draught", draught)]:
    g.save(name, fn(), "sfx", 0.6)
    print("ok", name)

"""Звуки пещеры (редкие, тихие, случайно во время игры): капля с эхом, струйка воды, далёкая осыпь камешков,
мягкий сквозняк. Без стонов, шёпота и рыка — только природа подземелья. Пишет audio/sfx/amb_*.wav.
Запуск:  python tools/gen_dread.py
"""
import math, os, random, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_audio as g  # noqa: E402
import gen_cries as gc  # noqa: E402
from gen_music import echo, lowpass  # noqa: E402

random.seed(21)


def cave(track, wet=0.45):
    """Пещерное эхо: несколько отражений с затуханием и смягчением."""
    out = echo(track, 0.19, wet * 0.8)
    out = echo(out, 0.37, wet * 0.6)
    return lowpass(echo(out, 0.61, wet * 0.4), 0.55)


def drip(f0=1300, f1=2300):
    return cave(g.mix(gc.bubble(0.07, f0, f1, 0.55), g.silence(2.2)), 0.5)


def trickle():
    out = g.silence(3.0)
    t = 0.2
    while t < 2.4:
        f = random.uniform(900, 1700)
        out = g.mix(out, g.at(gc.bubble(0.05, f, f * random.uniform(1.3, 1.8), random.uniform(0.12, 0.3)), t))
        t += random.uniform(0.04, 0.16)
    return cave(out, 0.35)


def rocks():
    out = g.silence(2.4)
    t = 0.0
    for k in range(9):
        t += random.uniform(0.04, 0.22)
        pebble = g.mix(g.tone(random.uniform(220, 520), 0.1, 0.35 * (1 - k / 12), decay=0.05, shape="bell"),
                       g.noise(0.05, 0.25 * (1 - k / 12), lp=0.25))
        out = g.mix(out, g.at(pebble, t))
    return cave(lowpass(out, 0.4), 0.5)


def draught():
    n = g.sweep_noise(3.2, 0.006, 0.014, 0.5)
    env = [math.sin(math.pi * i / len(n)) ** 2 for i in range(len(n))]
    return lowpass([v * e for v, e in zip(n, env)], 0.3)


for name, fn in [("amb_drip", drip), ("amb_drip2", lambda: drip(900, 1600)), ("amb_trickle", trickle),
                 ("amb_rocks", rocks), ("amb_draught", draught)]:
    g.save(name, fn(), "sfx", 0.6)
    print("ok", name)

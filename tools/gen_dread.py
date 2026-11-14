"""Страшные звуки пещеры (редкие, тихие, случайно во время игры): капля с эхом, скрежет камня, осыпь,
далёкий стон, шёпот, рык из темноты, вздох ветра. Пишет audio/sfx/amb_*.wav.
Запуск:  python tools/gen_dread.py
"""
import os, random, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_audio as g  # noqa: E402
import gen_cries as gc  # noqa: E402
from gen_music import echo, lowpass  # noqa: E402

random.seed(13)


def drip():
    return echo(g.mix(gc.bubble(0.08, 1100, 2100, 0.6), g.silence(1.4)), 0.31, 0.5)


def scrape():
    base = g.noise(1.6, 0.5, attack=0.3, decay=0.8, lp=0.08, hp=0.01)
    grind = g.tone(95, 1.6, 0.25, attack=0.3, decay=0.9, shape="saw", vib=8.0, vib_rate=11.0)
    return echo(g.mix(base, grind), 0.4, 0.4)


def rocks():
    out = g.silence(1.8)
    for k in range(7):
        t = random.uniform(0.0, 1.0)
        pebble = g.mix(g.tone(random.uniform(300, 700), 0.12, 0.4, decay=0.06, shape="bell"), g.noise(0.04, 0.3, lp=0.4))
        out = g.mix(out, g.at(pebble, t))
    return echo(out, 0.27, 0.45)


def moan():
    v = gc.voice(2.6, 110, 82, (520, 900, 2400), (420, 800, 2300), vol=0.5, breath=0.25, growl=0.05)
    return echo(lowpass(v, 0.35), 0.5, 0.45)


def whisper():
    parts = []
    t = 0.0
    for k in range(5):
        parts.append(g.at(g.noise(random.uniform(0.12, 0.3), 0.35, attack=0.03, decay=0.12, lp=0.6, hp=0.35), t))
        t += random.uniform(0.15, 0.35)
    return echo(g.mix(*parts, g.silence(2.0)), 0.23, 0.5)


def growl():
    v = gc.voice(1.8, 70, 55, (380, 700, 2200), (350, 650, 2100), vol=0.6, breath=0.15, growl=0.6, sub=0.4)
    return echo(lowpass(v, 0.25), 0.45, 0.35)


def sigh():
    return echo(g.sweep_noise(2.4, 0.01, 0.05, 0.5), 0.6, 0.3)


for name, fn in [("amb_drip", drip), ("amb_scrape", scrape), ("amb_rocks", rocks), ("amb_moan", moan),
                 ("amb_whisper", whisper), ("amb_growl", growl), ("amb_sigh", sigh)]:
    g.save(name, fn(), "sfx", 0.7)
    print("ok", name)

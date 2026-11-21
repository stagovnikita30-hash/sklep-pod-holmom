"""Синтез звуков попаданий: у каждого типа удара свой звук, по 3 варианта (<имя>.wav, <имя>_v2.wav, <имя>_v3.wav).
Запуск:  C:/UE/Tools/audiotools/venv/Scripts/python.exe tools/gen_hits.py   (пишет WAV в audio/sfx, нужен numpy)
Звуки свои, сгенерированы кодом — сторонних записей нет (как tools/gen_audio.py). Случайную высоту тона даёт игра
(data/audio.json → events). Заменить на записи: положить файлы с теми же именами — код менять не надо.
"""
import os, wave
import numpy as np

SR = 22050
## С 22.11 синтез только для молнии и воды: остальные звуки попаданий — записи Kenney (tools/import_kenney_hits.py).
SYNTH_ONLY = {"hit_lightning", "hit_water"}
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio", "sfx")


def save(name, x, gain=0.9):
    x = np.asarray(x, dtype=np.float64)
    fade = min(len(x), int(0.01 * SR))
    x[-fade:] *= np.linspace(1, 0, fade)
    x = x / max(1e-6, np.abs(x).max()) * gain
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32000).astype("<i2").tobytes())
    print("%-24s %.2f c" % (name, len(x) / SR))


def t(sec):
    return np.arange(int(sec * SR)) / SR


def env(sec, attack=0.003, decay=0.1):
    tt = t(sec)
    a = np.clip(tt / max(attack, 1e-4), 0, 1)
    return a * np.exp(-tt / decay)


def lowpass(x, k):
    """Однополюсный фильтр: k 0..1 (меньше — глуше)."""
    y = np.empty_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc += k * (v - acc)
        y[i] = acc
    return y


def highpass(x, k):
    return x - lowpass(x, k)


def tone(freq, sec, slide=0.0, shape="sin"):
    tt = t(sec)
    f = freq + slide * tt / sec
    ph = 2 * np.pi * np.cumsum(f) / SR
    if shape == "saw":
        return 2 * ((ph / (2 * np.pi)) % 1.0) - 1
    if shape == "sq":
        return np.sign(np.sin(ph))
    return np.sin(ph)


def pad(x, sec):
    out = np.zeros(int(sec * SR))
    out[:min(len(x), len(out))] += x[:len(out)]
    return out


def at(x, start, total):
    out = np.zeros(int(total * SR))
    s = int(start * SR)
    n = min(len(x), len(out) - s)
    out[s:s + n] += x[:n]
    return out


def crackle(sec, rate, rng):
    """Щелчки (огонь, искры, лёд): редкие короткие импульсы."""
    x = np.zeros(int(sec * SR))
    for _ in range(int(rate * sec)):
        p = rng.integers(0, len(x) - 60)
        x[p:p + 40] += rng.uniform(-1, 1) * np.exp(-np.arange(40) / 6.0)
    return x


def gen(rng, v):
    j = lambda a, b: rng.uniform(a, b)   # разброс между вариантами
    sounds = {}
    # огонь: глухой «пух» пламени + треск искр
    d = 0.45
    whump = lowpass(rng.normal(size=int(d * SR)), 0.08 * j(0.8, 1.2)) * env(d, 0.008, 0.12)
    sounds["hit_fire"] = whump * 3 + highpass(crackle(d, 60, rng), 0.5) * env(d, 0.001, 0.2) * 0.8
    # лёд: звон осколков (высокие затухающие ноты) + хруст
    d = 0.5
    ice = sum(tone(j(1800, 4200), d) * env(d, 0.001, j(0.04, 0.12)) for _ in range(5))
    sounds["hit_ice"] = ice * 0.5 + highpass(crackle(d, 140, rng), 0.6) * env(d, 0.001, 0.08)
    # камень: тяжёлый стук и осыпающийся гравий
    d = 0.5
    thud = tone(j(70, 95), d, slide=-30) * env(d, 0.002, 0.09)
    grit = lowpass(crackle(d, 220, rng), 0.35) * env(d, 0.01, 0.18)
    sounds["hit_stone"] = thud * 1.4 + grit * 0.9 + lowpass(rng.normal(size=int(d * SR)), 0.15) * env(d, 0.001, 0.05)
    # молния: резкий треск разряда (пила, сползающая вниз) + шипение
    d = 0.42
    zap = tone(j(900, 1400), d, slide=-700, shape="saw") * (rng.uniform(size=int(d * SR)) > 0.35)
    sounds["hit_lightning"] = highpass(zap, 0.3) * env(d, 0.001, 0.07) + highpass(rng.normal(size=int(d * SR)), 0.7) * env(d, 0.001, 0.15) * 0.6
    # вода: плеск — шум с «булькающими» падающими нотами
    d = 0.5
    splash = lowpass(rng.normal(size=int(d * SR)), 0.3) * env(d, 0.004, 0.12)
    bub = sum(at(tone(j(400, 900), 0.06, slide=j(300, 700)) * env(0.06, 0.002, 0.02), j(0.03, 0.3), d) for _ in range(4))
    sounds["hit_water"] = splash * 1.5 + bub * 0.6
    # физический удар: короткий глухой удар + щелчок
    d = 0.25
    sounds["hit_physical"] = tone(j(90, 130), d, slide=-50) * env(d, 0.001, 0.06) * 1.3 + \
        lowpass(rng.normal(size=int(d * SR)), 0.4) * env(d, 0.0005, 0.02)
    # взрыв: удар, низкий гул и рокот с хвостом
    d = 1.3
    boom = lowpass(rng.normal(size=int(d * SR)), 0.03 * j(0.8, 1.3)) * env(d, 0.002, 0.35) * 6
    crack = highpass(rng.normal(size=int(d * SR)), 0.5) * env(d, 0.0005, 0.03)
    sub = tone(j(45, 60), d, slide=-20) * env(d, 0.003, 0.25) * 1.2
    sounds["explosion"] = boom + crack + sub + lowpass(crackle(d, 50, rng), 0.3) * env(d, 0.05, 0.5) * 0.7
    # промах: свист мимо — шум с бегущим фильтром
    d = 0.35
    nz = rng.normal(size=int(d * SR))
    k = np.linspace(0.05, 0.4, len(nz)) if v % 2 == 0 else np.linspace(0.4, 0.05, len(nz))
    sw = np.empty_like(nz)
    acc = 0.0
    for i, val in enumerate(nz):
        acc += k[i] * (val - acc)
        sw[i] = acc
    sounds["miss"] = sw * np.sin(np.pi * t(d) / d) ** 2
    # удар о стену: каменный стук без «мяса» и сыплющаяся пыль
    d = 0.4
    sounds["hit_wall"] = tone(j(140, 190), d, slide=-60) * env(d, 0.001, 0.05) + \
        lowpass(rng.normal(size=int(d * SR)), 0.25) * env(d, 0.001, 0.04) * 1.2 + \
        lowpass(crackle(d, 120, rng), 0.3) * env(d, 0.03, 0.15) * 0.6
    return sounds


def main():
    for v in range(1, 4):
        rng = np.random.default_rng(100 + v)
        for name, x in gen(rng, v).items():
            if name not in SYNTH_ONLY:
                continue   # остальные — записи Kenney (CC0), tools/import_kenney_hits.py
            save(name if v == 1 else "%s_v%d" % (name, v), x)


if __name__ == "__main__":
    main()

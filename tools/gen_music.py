"""Музыка уровней и фон пещеры. Только стандартная библиотека Python (помощники из gen_audio.py).
Запуск:  python tools/gen_music.py            — все темы (пишет audio/music/<биом>.wav, boss.wav, ambient.wav)
         python tools/gen_music.py forge boss — только названные
Темы — петли по 32 с: у каждого биома свой лад, тембр и «шум места» (кирки в шахте, наковальня в кузне, капли в архиве,
хорал в ритуальном зале, пузыри в гроте). Тема босса быстрее, с барабаном. ambient — воздух пещеры и редкие капли
(вместо прежнего треска свечей).
"""
import math, os, random, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_audio as g  # noqa: E402
import gen_cries as gc  # noqa: E402

SR = g.SR


class _Notes:
    """Частота по имени ноты: «A4» = 440, «F#3», «Bb2», «Eb5»."""
    STEPS = {"C": -9, "D": -7, "E": -5, "F": -4, "G": -2, "A": 0, "B": 2}

    def __getitem__(self, name):
        k = self.STEPS[name[0]]
        rest = name[1:]
        if rest[0] in "#b":
            k += 1 if rest[0] == "#" else -1
            rest = rest[1:]
        return 440.0 * 2 ** ((k + (int(rest) - 4) * 12) / 12.0)

    def __contains__(self, name):
        return True


N = _Notes()
LOOP = 32.0


def blank(sec=LOOP):
    return [0.0] * g.n(sec)


def put(track, part, t, gain=1.0):
    s = g.n(t)
    for j, v in enumerate(part):
        k = s + j
        if k >= len(track):
            k -= len(track)  # петля: хвост ноты уходит в начало
        track[k] += v * gain


def echo(track, delay=0.38, fb=0.35, times=3):
    out = list(track)
    d = g.n(delay)
    for i in range(len(out)):
        if i >= d:
            out[i] += out[i - d] * fb
        else:
            out[i] += out[i - d + len(out)] * fb * 0.5
    return out


def lowpass(track, k=0.2):
    out = []
    lo = 0.0
    for v in track:
        lo += k * (v - lo)
        out.append(lo)
    return out


def chords(prog, vol=0.13):
    tr = []
    sec = LOOP / len(prog)
    for ch in prog:
        tr = g.seq(tr, g.pad([N[x] if isinstance(x, str) else x for x in ch], sec, vol))
    return tr[:g.n(LOOP)] + [0.0] * max(0, g.n(LOOP) - len(tr))


def melody(scale, rhythm, shape="bell", vol=0.2, octave=1.0, decay=1.4, start=1.0, step=3, seed=1):
    random.seed(seed)
    tr = blank()
    t = start
    i = 0
    while t < LOOP - 1.0:
        f = N[scale[(i * step + i // 4) % len(scale)]] * octave
        put(tr, g.tone(f, decay + 0.6, vol, shape=shape, decay=decay), t)
        t += rhythm[i % len(rhythm)]
        i += 1
    return tr


def hits(times, part, gain=1.0):
    tr = blank()
    for t in times:
        put(tr, part, t, gain)
    return tr


def drone(f, vol=0.2):
    return g.tone(f, LOOP, vol, attack=0.01, decay=500.0, vib=0.25, vib_rate=0.2)


# Глубина этажа (0 — притвор, 10 — самый низ): чем глубже, тем страшнее слой «жути» под темой.
DEPTH = {"gate": 0, "pantry": 1, "archive": 2, "mine": 3, "library": 4, "ritual": 5, "fungal": 6, "forge": 7,
         "crypt": 8, "void": 9, "listener": 10}


def dread(k):
    """Слой жути: низкий гул растёт с глубиной; глубже — диссонансные наплывы (малая секунда), далёкий стук сердца,
    шёпот-шум. k от 0 до 1."""
    random.seed(int(k * 100) + 7)
    parts = [lowpass(gc.rumble(LOOP, 0.25 + 0.6 * k, cutoff=0.008 + 0.01 * k), 0.15)]
    if k >= 0.25:
        sw = blank()
        for i in range(int(2 + 5 * k)):
            f = random.choice([55.0, 58.27, 65.4, 69.3, 82.4, 87.3]) * random.choice([1, 2])
            t0 = random.uniform(0.5, LOOP - 7.0)
            put(sw, g.tone(f, 6.0, 0.09 * k, attack=3.5, decay=40.0, vib=2.0, vib_rate=0.3), t0)
            put(sw, g.tone(f * 1.0595, 6.0, 0.07 * k, attack=3.5, decay=40.0, vib=2.0, vib_rate=0.27), t0 + 0.4)
        parts.append(echo(sw, 0.7, 0.35))
    if k >= 0.5:
        beat = g.mix(g.tone(48, 0.25, 0.9, decay=0.15, slide=-12), g.noise(0.04, 0.2, lp=0.05))
        times = []
        t = 0.8
        while t < LOOP - 1.0:
            times += [t, t + 0.32]
            t += random.uniform(1.35, 1.6) - 0.25 * (k - 0.5)
        parts.append(hits(times, beat, 0.35 * k))
    if k >= 0.6:
        wh = blank()
        for i in range(int(3 + 4 * k)):
            put(wh, g.noise(random.uniform(0.6, 1.4), 0.05 * k, attack=0.4, decay=0.6, lp=0.35, hp=0.25), random.uniform(1.0, LOOP - 2.0))
        parts.append(echo(wh, 0.45, 0.4))
    return parts


def theme(name):
    random.seed(hash(name) % 1000)
    if name == "gate":
        parts = [chords([["A2", "E3", "A3", "C4"], ["G2", "D3", "G3", "B4"], ["F2", "C3", "F3", "A3"], ["E2", "B3", "E3", "G3"]]),
                 melody(["A4", "C5", "D5", "E5", "G5", "E5", "D5", "C5"], [2.0, 1.0, 3.0, 2.0], seed=2), drone(55)]
    elif name == "pantry":
        knock = g.mix(g.tone(180, 0.12, 0.6, decay=0.08), g.noise(0.05, 0.3, lp=0.3))
        parts = [chords([["D3", "A3", "C4", "F4"], ["C3", "G3", "C4", "E4"], ["Bb2", "F3", "Bb3", "D4"], ["A2", "E3", "A3", "C4"]]),
                 melody(["D4", "E4", "F4", "A4", "C5", "A4", "F4", "E4"], [1.5, 1.5, 1.0, 2.0], shape="sin", vol=0.18, seed=3),
                 hits([1.0 + 2.0 * k + (0.5 if k % 3 == 0 else 0.0) for k in range(15)], knock, 0.5), drone(73.42, 0.15)]
    elif name == "archive":
        drip = gc.bubble(0.08, 900, 1600, 0.5)
        parts = [chords([["E2", "B3", "E3", "G3"], ["C3", "G3", "C4", "E4"], ["A2", "E3", "A3", "C4"], ["B2", "F3", "B3", "D4"]], 0.11),
                 echo(melody(["E5", "G5", "B4", "D5", "C5", "B4", "A4", "G4"], [3.0, 2.0, 4.0], vol=0.16, seed=4), 0.45, 0.4),
                 echo(hits([random.uniform(0.5, 31.0) for _ in range(14)], drip, 0.6), 0.3, 0.45), drone(41.2, 0.2)]
    elif name == "mine":
        pick = g.mix(g.tone(1400, 0.08, 0.5, decay=0.05, shape="bell"), g.noise(0.03, 0.4, hp=0.8))
        times = []
        t = 0.6
        while t < 31.5:
            times += [t, t + 0.35]
            t += random.choice([2.4, 3.0, 3.6])
        parts = [chords([["D2", "A2", "D3", "F3"], ["C3", "G3", "C4", "E4"], ["D2", "A2", "D3", "F3"], ["A2", "E3", "A3", "C4"]], 0.12),
                 echo(hits(times, pick, 0.6), 0.5, 0.3), melody(["D4", "F4", "G4", "A4", "C5", "A4"], [4.0, 2.0, 2.0], shape="saw", vol=0.06, decay=1.0, seed=5),
                 drone(36.7, 0.25)]
    elif name == "library":
        arps = blank()
        notes = ["B3", "D4", "F4", "B4", "D5", "F4", "B4", "D4"]
        t = 0.5
        i = 0
        while t < 31.0:
            for k in range(4):
                put(arps, g.tone(N[notes[(i + k) % len(notes)]] * 1.0, 1.2, 0.12, shape="bell", decay=0.8), t + k * 0.18)
            t += random.choice([3.0, 4.0, 2.5])
            i += 3
        parts = [chords([["B2", "F3", "B3", "D4"], ["G2", "D3", "G3", "B4"], ["E3", "B3", "E4", "G4"], ["F2", "C3", "F3", "A3"]], 0.11), echo(arps, 0.3, 0.3), drone(61.7, 0.15)]
    elif name == "ritual":
        chant = blank()
        seqn = [("D3", "A3"), ("C3", "G3"), ("D3", "A3"), ("Bb2", "F3")]
        for k, (a, b) in enumerate(seqn):
            v = gc.voice(7.6, N[a], N[a] * 0.99, (720, 1180, 2500), (480, 820, 2400), vol=0.25, breath=0.1)
            put(chant, v, k * 8.0 + 0.2)
            v2 = gc.voice(7.6, N[b], N[b] * 0.99, (480, 820, 2400), (720, 1180, 2500), vol=0.14, breath=0.08)
            put(chant, v2, k * 8.0 + 0.2)
        drum = g.mix(g.tone(60, 0.6, 1.0, decay=0.35, slide=-25), g.noise(0.1, 0.3, lp=0.1))
        parts = [chant, hits([k * 4.0 + 0.1 for k in range(8)] + [k * 4.0 + 2.6 for k in range(8)], drum, 0.55), drone(36.7, 0.18)]
    elif name == "fungal":
        bubbles = blank()
        for k in range(26):
            f = N[random.choice(["C4", "D4", "F4", "G4", "A4", "C5"])]
            put(bubbles, gc.bubble(0.12, f, f * 1.6, 0.35), random.uniform(0.3, 31.5))
        parts = [chords([["C3", "G3", "C4", "D4"], ["F2", "C3", "F3", "G3"], ["A2", "E3", "A3", "C4"], ["G2", "D3", "G3", "A3"]], 0.12),
                 echo(bubbles, 0.27, 0.35), melody(["G4", "A4", "C5", "D5", "F5", "D5"], [3.0, 2.5, 4.0], shape="sin", vol=0.14, seed=7), drone(65.4, 0.14)]
    elif name == "forge":
        anvil = g.mix(g.tone(880, 1.2, 0.5, decay=0.6, shape="bell"), g.tone(1320, 0.8, 0.3, decay=0.4, shape="bell"), g.noise(0.04, 0.6, hp=0.7))
        times = [k * 2.0 + 0.25 for k in range(16)]
        parts = [chords([["E2", "B2", "E3", "G3"], ["F2", "C3", "F3", "A3"], ["E2", "B2", "E3", "G3"], ["D2", "A2", "D3", "F3"]], 0.12),
                 hits(times, anvil, 0.45), lowpass(gc.rumble(LOOP, 0.6, cutoff=0.02), 0.3), drone(41.2, 0.25)]
    elif name == "crypt":
        bell = g.mix(g.tone(110, 4.0, 0.5, decay=2.5, shape="bell"), g.tone(116.5, 4.0, 0.3, decay=2.0, shape="bell"))
        parts = [chords([["A2", "C3", "E3"], ["Bb2", "D3", "F3"], ["A2", "C3", "E3"], ["G#2" if "G#2" in N else "A2", "B2", "E3"]], 0.1),
                 echo(hits([2.0, 10.0, 18.0, 26.0], bell, 0.7), 0.6, 0.35), melody(["A4", "Bb4", "E4", "A4", "F4", "E4"], [5.0, 3.0, 4.0], vol=0.1, decay=2.0, seed=9), drone(27.5, 0.28)]
    elif name == "void":
        swells = blank()
        for k in range(8):
            f = N[random.choice(["C4", "F4", "B4", "E5"])] * random.choice([1.0, 1.0145])
            sw = g.tone(f, 3.5, 0.18, attack=3.0, decay=50.0, vib=1.5, vib_rate=0.7)
            put(swells, sw, k * 4.0 + 0.3)
        parts = [chords([["C3", "F#3" if "F#3" in N else "E3", "C4"], ["B2", "F3", "B3"], ["C3", "E3", "B3"], ["Bb2", "E3", "A3"]], 0.12),
                 echo(swells, 0.5, 0.4), drone(32.7, 0.22)]
    elif name == "listener":
        parts = [chords([["C3", "E3", "G#3" if "G#3" in N else "A3"], ["D3", "F#3" if "F#3" in N else "F3", "A3"], ["E3", "G3", "C4"], ["D3", "F3", "Bb3"]], 0.1),
                 echo(melody(["C6", "D5", "E5", "G5", "A5", "C6", "E5"], [2.5, 1.5, 3.5, 2.0], vol=0.13, decay=1.8, seed=11), 0.42, 0.45), drone(32.7, 0.2)]
    elif name == "boss":
        beat = 0.5
        kick = g.mix(g.tone(70, 0.35, 1.0, decay=0.2, slide=-40), g.noise(0.03, 0.4, lp=0.2))
        bass = blank()
        arp = blank()
        notes = [["C3", "Eb3" if "Eb3" in N else "D3", "G3", "C4"], ["Ab2" if "Ab2" in N else "A2", "C3", "Eb3" if "Eb3" in N else "D3", "Ab3" if "Ab3" in N else "A3"], ["F2", "Ab2" if "Ab2" in N else "A2", "C3", "F3"], ["G2", "B2", "D3", "G3"]]
        t = 0.0
        bar = 0
        while t < LOOP - 0.01:
            ch = notes[(bar // 1) % 4]
            for k in range(16):
                f = N[ch[k % 4]] * 2
                put(arp, g.tone(f, beat / 2, 0.22, shape="saw", decay=0.18), t + k * beat / 2)
            for k in range(8):
                put(bass, g.tone(N[ch[0]] / 2, beat, 0.55, decay=0.3), t + k * beat)
            t += beat * 8
            bar += 1
        parts = [lowpass(arp, 0.3), bass, hits([k * beat for k in range(int(LOOP / beat)) if k % 2 == 0], kick, 0.8),
                 hits([k * beat + beat / 2 for k in range(int(LOOP / beat)) if k % 4 == 3], g.noise(0.05, 0.4, hp=0.8), 0.5)]
    elif name == "ambient":
        wind = g.sweep_noise(LOOP, 0.02, 0.02, 1.0)
        wind = [v * (0.6 + 0.4 * math.sin(2 * math.pi * i / len(wind) * 3)) for i, v in enumerate(lowpass(wind, 0.05))]
        drips = blank()
        for k in range(9):
            put(drips, gc.bubble(0.07, random.uniform(800, 1400), random.uniform(1600, 2400), 0.35), random.uniform(1.0, 30.0))
        parts = [wind, echo(drips, 0.33, 0.45), lowpass(gc.rumble(LOOP, 0.3, cutoff=0.01), 0.2)]
    else:
        raise SystemExit("нет такой темы: " + name)
    if name in DEPTH:
        parts += dread(DEPTH[name] / 10.0)
    track = g.mix(*[p[:g.n(LOOP)] for p in parts])
    if name in DEPTH and DEPTH[name] >= 6:
        track = lowpass(track, 0.55 - 0.03 * DEPTH[name])   # глубоко внизу звук глуше, темнее
    # мягкие края петли
    fade = g.n(0.05)
    for i in range(fade):
        k = i / fade
        track[i] *= k
        track[-1 - i] *= k
    g.save(name, track, "music", 0.5 if name == "ambient" else 0.72)


ALL = ["gate", "pantry", "archive", "mine", "library", "ritual", "fungal", "forge", "crypt", "void", "listener", "boss", "ambient"]

if __name__ == "__main__":
    for nm in (sys.argv[1:] or ALL):
        theme(nm)

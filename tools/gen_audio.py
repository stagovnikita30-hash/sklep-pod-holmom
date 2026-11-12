"""Синтез всех звуков и музыки игры. Только стандартная библиотека Python.
Запуск:  python tools/gen_audio.py      (пишет WAV в audio/sfx и audio/music)
Звуки свои, сгенерированы кодом — сторонних записей нет (см. docs/THIRD_PARTY.md).
Имя файла = имя события в игре: Audio.play("dice_roll") ищет audio/sfx/dice_roll.wav.
"""
import math, os, random, struct, wave

SR = 22050
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio")
random.seed(7)


def save(name, samples, folder="sfx", gain=0.9):
    peak = max(1e-6, max(abs(s) for s in samples))
    k = gain / peak
    path = os.path.join(ROOT, folder, name + ".wav")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1.0, min(1.0, s * k)) * 32000)) for s in samples))
    print("%-22s %.2f c" % (folder + "/" + name, len(samples) / SR))


def n(sec):
    return int(sec * SR)


def silence(sec):
    return [0.0] * n(sec)


def tone(freq, sec, vol=1.0, attack=0.005, decay=None, shape="sin", vib=0.0, vib_rate=6.0, slide=0.0):
    """Нота с огибающей. slide — на сколько герц уезжает частота к концу."""
    out = []
    total = n(sec)
    decay = decay if decay is not None else sec
    phase = 0.0
    for i in range(total):
        t = i / SR
        f = freq + slide * (i / total) + vib * math.sin(2 * math.pi * vib_rate * t)
        phase += 2 * math.pi * f / SR
        if shape == "sin":
            v = math.sin(phase)
        elif shape == "saw":
            v = ((phase / math.pi) % 2.0) - 1.0
        elif shape == "sqr":
            v = 1.0 if math.sin(phase) > 0 else -1.0
        else:  # мягкий колокол: основной тон и две гармоники
            v = math.sin(phase) + 0.4 * math.sin(2.01 * phase) + 0.2 * math.sin(3.02 * phase)
        env = min(1.0, t / attack) * math.exp(-3.0 * t / decay)
        out.append(v * env * vol)
    return out


def noise(sec, vol=1.0, attack=0.002, decay=None, lp=1.0, hp=0.0):
    """Шум с огибающей и простыми фильтрами: lp 0..1 (меньше — глуше), hp 0..1 (больше — тоньше)."""
    out = []
    total = n(sec)
    decay = decay if decay is not None else sec
    low = 0.0
    prev_in = 0.0
    high = 0.0
    for i in range(total):
        t = i / SR
        x = random.uniform(-1, 1)
        low += lp * (x - low)
        y = low
        if hp > 0.0:
            high = hp * (high + y - prev_in)
            prev_in = y
            y = high
        out.append(y * min(1.0, t / attack) * math.exp(-3.0 * t / decay) * vol)
    return out


def mix(*tracks):
    size = max(len(t) for t in tracks)
    out = [0.0] * size
    for t in tracks:
        for i, v in enumerate(t):
            out[i] += v
    return out


def seq(*parts):
    out = []
    for p in parts:
        out.extend(p)
    return out


def at(track, sec):
    return silence(sec) + track


def sweep_noise(sec, lp_from, lp_to, vol=1.0):
    out = []
    total = n(sec)
    low = 0.0
    for i in range(total):
        k = i / total
        lp = lp_from + (lp_to - lp_from) * k
        low += lp * (random.uniform(-1, 1) - low)
        out.append(low * math.sin(math.pi * k) * vol)
    return out


NOTE = {"A2": 110.0, "C3": 130.81, "D3": 146.83, "E3": 164.81, "F3": 174.61, "G3": 196.0, "A3": 220.0, "C4": 261.63,
        "D4": 293.66, "E4": 329.63, "F4": 349.23, "G4": 392.0, "A4": 440.0, "C5": 523.25, "D5": 587.33, "E5": 659.25,
        "G5": 783.99, "A5": 880.0, "C6": 1046.5, "D2": 73.42, "A1": 55.0, "F2": 87.31, "E2": 82.41, "G2": 98.0,
        "Bb2": 116.54, "Bb3": 233.08, "Eb5": 622.25, "B4": 493.88}


def sfx():
    knock = lambda f, v: mix(tone(f, 0.07, v, decay=0.05), noise(0.04, v * 0.6, decay=0.03, lp=0.5))
    save("step", mix(tone(95, 0.09, 0.9, decay=0.06), noise(0.05, 0.5, lp=0.25)), gain=0.5)
    roll = []
    for gap, f, v in [(0.0, 620, 1.0), (0.13, 540, 0.9), (0.11, 660, 0.8), (0.1, 500, 0.7), (0.09, 600, 0.6), (0.08, 520, 0.5), (0.1, 470, 0.45)]:
        roll = seq(roll, silence(gap), knock(f, v))
    save("dice_roll", roll, gain=0.8)
    save("dice_crit", mix(*[at(tone(NOTE[x], 0.7, 0.8, shape="bell", decay=0.5), i * 0.09) for i, x in enumerate(["C5", "E5", "G5", "C6"])]))
    save("dice_fumble", mix(*[at(tone(NOTE[x], 0.6, 0.8, shape="saw", decay=0.45, slide=-40), i * 0.13) for i, x in enumerate(["Eb5", "A4", "E4", "Bb3"])]), gain=0.6)
    save("hit", mix(tone(85, 0.18, 1.0, decay=0.12, slide=-30), noise(0.1, 0.8, decay=0.07, lp=0.5)))
    save("death", mix(tone(260, 0.5, 0.8, decay=0.4, slide=-200, shape="saw"), noise(0.35, 0.4, decay=0.3, lp=0.2)), gain=0.6)
    save("heal", mix(*[at(tone(NOTE[x], 0.6, 0.7, shape="bell", decay=0.5), i * 0.07) for i, x in enumerate(["E4", "A4", "C5", "E5"])]), gain=0.7)
    save("ward", mix(tone(392, 0.6, 0.6, attack=0.08, vib=6), tone(588, 0.6, 0.5, attack=0.1, vib=4), noise(0.5, 0.15, attack=0.1, lp=0.9, hp=0.9)), gain=0.6)
    save("push", sweep_noise(0.3, 0.05, 0.5, 1.0), gain=0.7)
    save("teleport", mix(tone(300, 0.35, 0.7, slide=900, decay=0.3), sweep_noise(0.35, 0.6, 0.1, 0.4)), gain=0.6)
    save("reaction", mix(tone(880, 0.5, 0.7, shape="bell", decay=0.35), tone(1320, 0.4, 0.3, decay=0.25)), gain=0.6)
    save("attack", sweep_noise(0.16, 0.2, 0.7, 1.0), gain=0.7)
    save("shoot", mix(tone(340, 0.3, 0.8, decay=0.2, vib=25, vib_rate=40), sweep_noise(0.12, 0.7, 0.3, 0.4)), gain=0.6)
    save("flee", seq(*[seq(knock(500 - i * 40, 0.8), silence(0.05)) for i in range(5)]), gain=0.5)
    save("card", noise(0.12, 1.0, decay=0.08, lp=0.9, hp=0.85), gain=0.5)
    save("ui_cast", mix(sweep_noise(0.3, 0.1, 0.6, 0.6), at(tone(660, 0.4, 0.5, shape="bell", decay=0.3), 0.1)), gain=0.6)
    save("ui_quill", noise(0.035, 1.0, decay=0.03, lp=0.9, hp=0.9), gain=0.25)
    save("ui_click", knock(700, 0.9), gain=0.5)
    save("refusal", seq(tone(196, 0.16, 0.8, decay=0.14, shape="saw"), silence(0.04), tone(165, 0.26, 0.8, decay=0.22, shape="saw")), gain=0.5)
    save("win", mix(*[at(mix(tone(NOTE[x], 0.9, 0.7, shape="bell", decay=0.8), tone(NOTE[x] / 2, 0.9, 0.3, decay=0.8)), t) for x, t in [("C4", 0.0), ("E4", 0.14), ("G4", 0.28), ("C5", 0.46), ("E5", 0.46)]]))
    save("lose", mix(*[at(tone(NOTE[x], 1.0, 0.7, shape="saw", decay=0.9, vib=3), t) for x, t in [("A3", 0.0), ("F3", 0.28), ("D3", 0.58), ("A2", 0.9)]]), gain=0.55)
    save("prop", mix(noise(0.3, 1.0, decay=0.2, lp=0.35), tone(120, 0.3, 0.8, decay=0.2, slide=-50)), gain=0.8)

    # магия: свой звук у каждой стихии
    crackle = [v * (1.0 if random.random() < 0.12 else 0.15) for v in noise(0.5, 1.0, decay=0.4, lp=0.6)]
    save("magic_fire", mix(crackle, sweep_noise(0.45, 0.05, 0.4, 0.8), tone(140, 0.4, 0.4, decay=0.3)), gain=0.75)
    save("magic_frost", mix(*[at(tone(f, 0.45, 0.5, decay=0.3), t) for f, t in [(1760, 0.0), (2093, 0.05), (2637, 0.1), (1568, 0.16)]], noise(0.3, 0.2, lp=1.0, hp=0.95)), gain=0.6)
    bubbles = []
    for i in range(9):
        bubbles = seq(bubbles, tone(random.uniform(300, 700), 0.05, 0.7, slide=200, decay=0.04))
    save("magic_water", mix(bubbles, sweep_noise(0.45, 0.3, 0.1, 0.5)), gain=0.65)
    save("magic_lightning", mix(noise(0.08, 1.0, decay=0.05, lp=1.0), at(tone(1200, 0.25, 0.6, slide=-1000, shape="sqr", decay=0.15), 0.02), at(noise(0.5, 0.5, decay=0.4, lp=0.12), 0.06)), gain=0.8)
    save("magic_earth", mix(noise(0.6, 1.0, decay=0.45, lp=0.08), tone(55, 0.6, 0.9, decay=0.45, vib=4)), gain=0.9)
    save("magic_wind", sweep_noise(0.7, 0.03, 0.35, 1.0), gain=0.7)
    save("magic_light", mix(*[tone(NOTE[x], 0.8, 0.5, shape="bell", attack=0.03, decay=0.6) for x in ["C5", "E5", "G5", "C6"]]), gain=0.65)
    save("magic_shadow", mix(tone(73, 0.8, 0.8, shape="saw", attack=0.1, decay=0.7), tone(77, 0.8, 0.8, shape="saw", attack=0.1, decay=0.7), noise(0.6, 0.3, attack=0.1, lp=0.08)), gain=0.6)
    save("magic_nature", mix(*[at(tone(NOTE[x], 0.35, 0.7, decay=0.2), i * 0.06) for i, x in enumerate(["D4", "F4", "A4", "D5", "A4"])]), gain=0.6)
    save("magic_mind", mix(tone(520, 0.8, 0.6, attack=0.1, vib=30, vib_rate=5, decay=0.7), tone(783, 0.8, 0.35, attack=0.15, vib=20, vib_rate=7, decay=0.7)), gain=0.55)
    save("magic_force", mix(tone(70, 0.3, 1.0, decay=0.2, slide=-20), sweep_noise(0.25, 0.5, 0.05, 0.7)), gain=0.85)


def pad(freqs, sec, vol=0.2):
    """Мягкий аккорд: слегка расстроенные синусы с медленным дыханием. Начало и конец сведены для петли."""
    total = n(sec)
    out = [0.0] * total
    for f in freqs:
        for det in (-0.6, 0.0, 0.7):
            ph = random.uniform(0, 6.28)
            step = 2 * math.pi * (f + det) / SR
            for i in range(total):
                k = i / total
                out[i] += math.sin(ph + step * i) * (0.5 - 0.5 * math.cos(2 * math.pi * k)) ** 0.5 * vol
    return out


def music_calm():
    """Спокойная тема подвала: аккорды ля минора и редкие ноты «капели». Петля 32 с."""
    bars = [(["A2", "E3", "A3", "C4"], 8), (["F2", "C3", "F3", "A3"], 8), (["D3", "A3", "D4", "F4"], 8), (["E2", "E3", "G3", "B4"], 8)]
    track = []
    for chord, sec in bars:
        track = seq(track, pad([NOTE[x] for x in chord], sec, 0.16))
    plucks = [0.0] * len(track)
    scale = ["A4", "C5", "D5", "E5", "G5", "A5", "E5", "C5"]
    t = 1.0
    i = 0
    while t < 29.5:
        note = tone(NOTE[scale[(i * 3 + i // 4) % len(scale)]], 2.2, 0.22, shape="bell", decay=1.6)
        start = n(t)
        for j, v in enumerate(note):
            if start + j < len(plucks):
                plucks[start + j] += v
        t += [2.0, 1.0, 3.0, 2.0, 1.5, 2.5][i % 6]
        i += 1
    drone = tone(55, 32.0, 0.25, attack=0.01, decay=400.0, vib=0.3, vib_rate=0.25)
    save("calm", mix(track, plucks, drone), "music", 0.75)


def music_battle():
    """Боевая тема: остинато в ре миноре, пульс баса и сухие «тики». Петля 19,2 с (100 ударов в минуту)."""
    beat = 0.6
    bars = [["D3", "F3", "A3", "F3"], ["D3", "F3", "A3", "C4"], ["Bb2", "D3", "F3", "D3"], ["A2", "C3", "E3", "A3"]] * 2
    arp = []
    bass = []
    for bar in bars:
        for x in bar:
            arp = seq(arp, mix(tone(NOTE[x] * 2, beat / 2, 0.35, shape="saw", decay=0.25), silence(beat / 2)), tone(NOTE[x] * 2, beat / 2, 0.22, shape="saw", decay=0.2))
        root = NOTE[bar[0]] / 2
        for k in range(4):
            bass = seq(bass, mix(tone(root, beat, 0.6, decay=0.35), tone(root * 2, beat, 0.15, shape="sqr", decay=0.2)))
    ticks = []
    for k in range(len(bars) * 8):
        ticks = seq(ticks, mix(noise(0.03, 0.25 if k % 2 else 0.12, decay=0.02, lp=1.0, hp=0.9), silence(beat / 2)))
    # сгладить саму пилу простым фильтром
    low = 0.0
    smooth = []
    for v in arp:
        low += 0.25 * (v - low)
        smooth.append(low)
    padding = pad([NOTE["D3"], NOTE["A3"], NOTE["F4"]], len(bass) / SR, 0.1)
    save("battle", mix(smooth, bass, ticks[:len(bass)], padding), "music", 0.7)


def extras():
    """Звуки поверхностей, статусов, «вау» от ИИ и фон подвала (добавлено 12.11)."""
    crackle = [v * (1.0 if random.random() < 0.15 else 0.1) for v in noise(0.7, 1.0, decay=0.6, lp=0.55)]
    save("surface_fire", mix(crackle, sweep_noise(0.6, 0.04, 0.3, 0.7)), gain=0.6)
    bub = []
    for i in range(6):
        bub = seq(bub, tone(random.uniform(250, 600), 0.06, 0.6, slide=180, decay=0.05), silence(0.03))
    save("surface_water", mix(bub, sweep_noise(0.5, 0.25, 0.08, 0.4)), gain=0.5)
    save("surface_ice", mix(*[at(tone(f, 0.35, 0.5, shape="bell", decay=0.2), t) for f, t in [(2093, 0.0), (2637, 0.04), (3136, 0.09)]], noise(0.2, 0.2, lp=1.0, hp=0.95)), gain=0.5)
    save("surface_oil", mix(noise(0.5, 0.8, attack=0.05, decay=0.4, lp=0.1), tone(90, 0.45, 0.5, slide=-25, decay=0.35)), gain=0.5)
    save("surface_fog", sweep_noise(0.9, 0.02, 0.15, 1.0), gain=0.4)
    save("status", mix(tone(330, 0.3, 0.6, slide=250, decay=0.22), at(tone(660, 0.3, 0.4, shape="bell", decay=0.2), 0.08)), gain=0.5)
    # «вау»: чем остроумнее заклинание, тем богаче перезвон
    save("splash_2", mix(*[at(tone(NOTE[x], 0.6, 0.6, shape="bell", decay=0.45), i * 0.1) for i, x in enumerate(["E5", "G5"])]), gain=0.55)
    save("splash_3", mix(*[at(tone(NOTE[x], 1.1, 0.7, shape="bell", decay=0.9), i * 0.09) for i, x in enumerate(["C5", "E5", "G5", "C6", "E5", "G5"])],
                          noise(0.9, 0.12, attack=0.2, lp=0.95, hp=0.9)), gain=0.7)
    # фон: тихий треск свечей и дыхание подвала, петля 8 с
    total = n(8.0)
    amb = [0.0] * total
    low = 0.0
    for i in range(total):
        low += 0.012 * (random.uniform(-1, 1) - low)
        amb[i] = low * (0.7 + 0.3 * math.sin(2 * math.pi * i / total))
    for _ in range(26):
        pos = random.randint(0, total - 2000)
        amp = random.uniform(0.15, 0.6)
        for j in range(random.randint(60, 400)):
            amb[pos + j] += random.uniform(-1, 1) * amp * math.exp(-j / 120.0)
    fade = n(0.06)
    for i in range(fade):
        amb[i] *= i / fade
        amb[total - 1 - i] *= i / fade
    save("ambient", amb, "music", 0.5)


def extras2():
    """Звуки призыва, стен, предметов из воздуха, телекинеза, крови и новых поверхностей (добавлено 13.11)."""
    # призыв помощника: восходящий перезвон и вздох
    save("summon", mix(*[at(tone(NOTE[x], 0.9, 0.6, shape="bell", decay=0.6), i * 0.08) for i, x in enumerate(["G3", "D4", "G4", "D5"])],
                       sweep_noise(0.7, 0.02, 0.25, 0.5), tone(110, 0.8, 0.5, slide=140, decay=0.6)), gain=0.65)
    save("summon_small", mix(tone(700, 0.25, 0.6, slide=500, decay=0.18), at(tone(1400, 0.2, 0.4, shape="bell", decay=0.12), 0.05)), gain=0.5)
    # стена вырастает: глухой грохот камня
    save("wall_rise", mix(noise(0.55, 0.9, attack=0.03, decay=0.45, lp=0.12), tone(60, 0.5, 0.9, slide=-20, decay=0.4), at(noise(0.2, 0.7, decay=0.12, lp=0.3), 0.25)), gain=0.8)
    # предмет возник из воздуха
    save("conjure", mix(sweep_noise(0.45, 0.4, 0.05, 0.6), tone(500, 0.4, 0.5, slide=900, decay=0.3), at(tone(1500, 0.3, 0.4, shape="bell", decay=0.2), 0.2)), gain=0.6)
    # бросок и свист
    save("whoosh", sweep_noise(0.35, 0.03, 0.5, 0.9), gain=0.55)
    # удар тяжёлого предмета
    save("crash", mix(tone(70, 0.4, 1.0, slide=-35, decay=0.3), noise(0.35, 1.0, decay=0.25, lp=0.35), at(noise(0.25, 0.6, decay=0.2, lp=0.8, hp=0.7), 0.04)), gain=0.9)
    # телекинез: низкий гул, нарастающий
    save("levitate", mix(tone(140, 0.55, 0.6, slide=260, vib=8, decay=0.5, shape="saw"), sweep_noise(0.55, 0.02, 0.1, 0.4)), gain=0.5)
    # кровь: мокрый шлепок
    save("splat", mix(noise(0.22, 0.9, decay=0.15, lp=0.18), tone(120, 0.2, 0.8, slide=-60, decay=0.12), at(noise(0.12, 0.5, decay=0.08, lp=0.4), 0.06)), gain=0.8)
    # легендарное заклинание: хор колоколов и раскат
    save("legend", mix(*[at(tone(NOTE[x], 1.6, 0.7, shape="bell", decay=1.3), i * 0.12) for i, x in enumerate(["C4", "G4", "C5", "E5", "G5", "C6"])],
                       noise(1.4, 0.35, attack=0.3, lp=0.9, hp=0.85), tone(55, 1.4, 0.8, decay=1.1)), gain=0.85)
    # новые поверхности
    save("surface_mud", mix(noise(0.45, 0.8, attack=0.05, decay=0.3, lp=0.08), tone(80, 0.4, 0.6, slide=-25, decay=0.3)), gain=0.5)
    save("surface_lava", mix(noise(0.7, 0.8, decay=0.6, lp=0.1), tone(70, 0.6, 0.6, vib=5, decay=0.5), sweep_noise(0.5, 0.03, 0.3, 0.5)), gain=0.55)
    save("surface_vines", mix(sweep_noise(0.5, 0.03, 0.4, 0.6), *[at(tone(f, 0.12, 0.4, slide=200, decay=0.08), t) for f, t in [(300, 0.0), (380, 0.12), (450, 0.25)]]), gain=0.5)
    save("surface_poison", mix(sweep_noise(0.8, 0.5, 0.05, 0.7), noise(0.6, 0.3, decay=0.5, lp=0.9, hp=0.6)), gain=0.4)


if __name__ == "__main__":
    import sys
    if "--extras2" in sys.argv:
        extras2()
    elif "--extras" in sys.argv:
        extras()
    else:
        sfx()
        extras()
        extras2()
        music_calm()
        music_battle()

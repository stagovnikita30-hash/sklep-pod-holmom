"""Свои звуки смерти, дверей и цепей (FOLIAGE_AND_AMBIENCE.md §10–13). Только стандартная библиотека Python.
!!! 05.12.2026 эти звуки (кроме death_poof) заменены готовыми CC0-записями по просьбе капитана (синтез резал слух),
!!! список — docs/THIRD_PARTY.md. Не запускать: скрипт перезапишет записи синтезом.
Запуск:  python tools/gen_death_sfx.py      (пишет WAV в audio/sfx; прежние звуки gen_audio.py не трогает)

Всё синтезировано кодом с нуля — ни одной чужой записи (docs/THIRD_PARTY.md, GAME_BIBLE §1). «Голос» — источник-импульсы
голосовых связок (с дрожанием высоты и громкости) через три полосовых фильтра-форманты, которые ползут от гласной
к гласной; падение тела — низкий затухающий тон с шумовым ударом. Дверь — скрип «прилипания-срыва» через резонансы
дерева; цепь — неровные (негармоничные) обертоны звеньев.

Звуки и варианты (Audio и SfxBank берут _v2, _v3 случайно):
  death_hero, death_light, death_brute — герой, лёгкий враг, громила (по 3 варианта)
  death_mage (3) — колдун: вскрик, уходящий вверх, и стеклянный «звон» распада
  death_boss (2) — босс: долгий рёв, нарастает 0,2–0,6 с (как длинная атака тяжёлых смертей у референса), гул и удар
  death_poof (3) — «пуф» распада: мгновенный шумовой хлопок с шипящим хвостом ~2 с (без голоса — его даёт death_*)
  Запуск только части: python tools/gen_death_sfx.py death_mage death_boss death_poof
  door_open, door_close (по 2), door_rattle
  chain_clink (3), chain_creak (2)
"""
import math, os, random, struct, wave

SR = 32000
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio", "sfx")


def save(name, x, gain=0.9):
    peak = max(1e-6, max(abs(s) for s in x))
    k = gain / peak
    fade = int(0.01 * SR)
    for i in range(min(fade, len(x))):            # без щелчка в конце
        x[-1 - i] *= i / fade
    path = os.path.join(ROOT, name + ".wav")
    os.makedirs(ROOT, exist_ok=True)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1.0, min(1.0, s * k)) * 32000)) for s in x))
    print("%-24s %.2f c" % (name, len(x) / SR))


def n(sec):
    return int(sec * SR)


def mix(dst, src, at=0.0, vol=1.0):
    o = n(at)
    if len(dst) < o + len(src):
        dst.extend([0.0] * (o + len(src) - len(dst)))
    for i, s in enumerate(src):
        dst[o + i] += s * vol
    return dst


class Biquad:
    """Полосовой резонатор (пик 0 дБ), частоту можно менять на ходу."""

    def __init__(self, f, q):
        self.q = q
        self.x1 = self.x2 = self.y1 = self.y2 = 0.0
        self.set(f)

    def set(self, f):
        f = max(30.0, min(f, SR * 0.45))
        w = 2 * math.pi * f / SR
        al = math.sin(w) / (2 * self.q)
        a0 = 1 + al
        self.b0, self.b2 = al / a0, -al / a0
        self.a1, self.a2 = -2 * math.cos(w) / a0, (1 - al) / a0

    def __call__(self, x):
        y = self.b0 * x + self.b2 * self.x2 - self.a1 * self.y1 - self.a2 * self.y2
        self.x2, self.x1 = self.x1, x
        self.y2, self.y1 = self.y1, y
        return y


def lowpass(x, f):
    a = math.exp(-2 * math.pi * f / SR)
    y, out = 0.0, []
    for s in x:
        y = (1 - a) * s + a * y
        out.append(y)
    return out


def lerp(a, b, t):
    return a + (b - a) * t


def path(points, t):
    """Кусочно-линейная кривая [(t0, v0), (t1, v1), ...] → значение в t."""
    if t <= points[0][0]:
        return points[0][1]
    for (t0, v0), (t1, v1) in zip(points, points[1:]):
        if t <= t1:
            return lerp(v0, v1, (t - t0) / max(1e-6, t1 - t0))
    return points[-1][1]


def voice(dur, pitch, formants, amp, rough=0.0, jitter=0.01, breath=0.15, sub=0.0, rnd=random):
    """Голос: импульсы связок (высота pitch(t)) → форманты formants(t) = [(F, Q, вес)...]; amp(t) — огибающая.
    rough — хрип (модуляция громкости ~30 Гц), sub — субгармоника (рык громилы), breath — шум дыхания."""
    out = []
    ph = 0.0
    ph2 = 0.0
    fs = [Biquad(f, q) for f, q, _ in formants(0.0)]
    nb = Biquad(1600, 0.8)
    jit = 0.0
    for i in range(n(dur)):
        t = i / SR
        if i % 64 == 0:
            for b, (f, q, _) in zip(fs, formants(t)):
                b.q = q
                b.set(f)
            jit = rnd.uniform(-jitter, jitter)
        f0 = pitch(t) * (1 + jit)
        ph += f0 / SR
        if ph >= 1.0:
            ph -= 1.0
        ph2 += f0 * 0.5 / SR
        if ph2 >= 1.0:
            ph2 -= 1.0
        src = (1.0 - 2.0 * ph) * (ph ** 0.3)                 # пила с мягким фронтом — «связки»
        if sub > 0:
            src += sub * (1.0 - 2.0 * ph2)                   # субгармоника: рык на октаву ниже
        src += breath * rnd.uniform(-1, 1)
        y = 0.0
        for b, (_, _, wgt) in zip(fs, formants(t)):
            y += b(src) * wgt
        y += nb(rnd.uniform(-1, 1)) * breath * 0.6
        a = amp(t)
        if rough > 0:
            a *= 1 - rough * (0.5 + 0.5 * math.sin(2 * math.pi * 31 * t + rnd.uniform(-0.3, 0.3)))
        out.append(math.tanh(y * 2.2) * a)
    return out


def thud(dur, f0, f1, vol=1.0, noise=0.6, rnd=random, lp=900):
    """Удар тела о землю: низкий тон с падением частоты + шумовой удар."""
    out = []
    ph = 0.0
    for i in range(n(dur)):
        t = i / SR
        f = f0 * (f1 / f0) ** (t / dur)
        ph += f / SR
        env = math.exp(-t * 9.0)
        out.append(math.sin(2 * math.pi * ph) * env * vol)
    nz = lowpass([rnd.uniform(-1, 1) * math.exp(-i / SR * 28.0) for i in range(n(dur))], lp)
    return [a + b * noise * vol * 2.0 for a, b in zip(out, nz)]


def metal(dur, f0, ratios, decays, vol=1.0, rnd=random):
    """Негармоничный металлический звон (звено, засов): обертоны f0×ratio, у каждого своё затухание."""
    out = [0.0] * n(dur)
    for r, dcy in zip(ratios, decays):
        f = f0 * r * rnd.uniform(0.985, 1.015)
        ph = rnd.uniform(0, 1)
        a = rnd.uniform(0.6, 1.0) / (1 + r * 0.35)
        for i in range(len(out)):
            t = i / SR
            out[i] += math.sin(2 * math.pi * (f * t + ph)) * a * math.exp(-t / dcy) * vol
    for i in range(min(n(0.004), len(out))):              # щелчок удара
        out[i] += rnd.uniform(-1, 1) * 0.5 * vol * (1 - i / n(0.004))
    return out


def stick_slip(dur, rate, res, amp, rnd=random, q_scale=1.0):
    """Скрип: срывы трения с частотой rate(t) возбуждают резонансы res = [(F, Q, вес)...]."""
    bs = [Biquad(f, q * q_scale) for f, q, _ in res]
    out = []
    ph = 0.0
    for i in range(n(dur)):
        t = i / SR
        ph += rate(t) * (1 + rnd.uniform(-0.08, 0.08)) / SR
        x = 0.0
        if ph >= 1.0:
            ph -= 1.0
            x = rnd.uniform(0.6, 1.0)
        x += rnd.uniform(-1, 1) * 0.03
        y = sum(b(x) * w for b, (_, _, w) in zip(bs, res))
        out.append(y * amp(t))
    return out


# ---------------------------------------------------------------- смерти

def vowel(a, b, t, q=(9, 11, 13)):
    """Плавный переход гласной a → b (каждая — [F1, F2, F3])."""
    return [(lerp(a[k], b[k], t), q[k], (1.0, 0.7, 0.35)[k]) for k in range(3)]


A = [760, 1250, 2600]
E = [520, 1850, 2550]
O = [480, 860, 2450]
U = [360, 720, 2350]


def death_hero(rnd):
    p = rnd.uniform(0.92, 1.08)
    d = rnd.uniform(1.0, 1.2)
    end = U if rnd.random() < 0.6 else O
    x = voice(d,
              lambda t: (255 * p) * (0.52 + 0.48 * math.exp(-t * 2.6)) * (1 + 0.03 * math.sin(t * 34)),
              lambda t: vowel(A, end, min(1.0, t / (d * 0.8))),
              lambda t: min(1.0, t / 0.04) * math.exp(-max(0.0, t - 0.18) * 3.2),
              rough=0.25, jitter=0.02, breath=0.12, rnd=rnd)
    mix(x, voice(0.35, lambda t: 170 * p - t * 90, lambda t: vowel(O, U, t / 0.35), lambda t: math.sin(math.pi * t / 0.35) * 0.35,
                 breath=0.4, jitter=0.03, rnd=rnd), d * 0.62)                       # последний выдох
    mix(x, thud(0.5, 72, 42, 0.9, rnd=rnd), d * 0.55)
    mix(x, metal(0.25, rnd.uniform(1900, 2400), [1, 1.48, 2.13, 2.87], [0.05, 0.04, 0.03, 0.02], 0.25, rnd), d * 0.56)   # снаряжение
    return x


def death_light(rnd):
    p = rnd.uniform(0.9, 1.12)
    d = rnd.uniform(0.62, 0.78)
    x = voice(d,
              lambda t: (400 * p) * (0.45 + 0.55 * math.exp(-t * 4.5)) * (1 + 0.06 * math.sin(t * 52)),
              lambda t: vowel(E, A, t / (d * 0.35)) if t < d * 0.35 else vowel(A, O, (t - d * 0.35) / (d * 0.65)),
              lambda t: min(1.0, t / 0.015) * math.exp(-max(0.0, t - 0.1) * 5.0),
              rough=0.4, jitter=0.035, breath=0.18, rnd=rnd)
    mix(x, thud(0.35, 95, 60, 0.6, rnd=rnd, lp=1300), d * 0.62)
    return x


def death_brute(rnd):
    p = rnd.uniform(0.9, 1.1)
    d = rnd.uniform(1.5, 1.8)
    x = voice(d,
              lambda t: (118 * p) * (0.5 + 0.5 * math.exp(-t * 1.6)),
              lambda t: vowel(O, U, min(1.0, t / d), q=(7, 9, 10)),
              lambda t: min(1.0, t / 0.08) * math.exp(-max(0.0, t - 0.35) * 2.2),
              rough=0.55, jitter=0.03, breath=0.1, sub=0.6, rnd=rnd)
    x = [math.tanh(s * 1.6) for s in x]
    mix(x, thud(0.9, 50, 28, 1.4, noise=0.9, rnd=rnd, lp=420), d * 0.6)              # тяжёлое падение
    debris = lowpass([rnd.uniform(-1, 1) * math.exp(-(i / SR) * 6) for i in range(n(0.6))], 2200)
    mix(x, debris, d * 0.62, 0.35)
    return x


def death_mage(rnd):
    p = rnd.uniform(0.92, 1.1)
    d = rnd.uniform(0.8, 0.95)
    x = voice(d,
              lambda t: (330 * p) * (1.0 + 0.9 * min(1.0, t / d) ** 1.5) * (1 + 0.05 * math.sin(t * 60)),   # уходит вверх
              lambda t: vowel(A, E, min(1.0, t / d)),
              lambda t: min(1.0, t / 0.02) * math.exp(-max(0.0, t - 0.25) * 3.5),
              rough=0.2, jitter=0.025, breath=0.25, rnd=rnd)
    shimmer = []
    for k in range(5):                                      # стеклянный звон: негармоничные тона с разным спадом
        f0 = rnd.uniform(1500, 2600)
        mix(shimmer, metal(1.2, f0, [1, 1.33, 1.92, 2.71], [0.5, 0.35, 0.25, 0.15], 0.3, rnd), k * rnd.uniform(0.04, 0.09))
    mix(x, shimmer, d * 0.55, 0.6)
    whoosh = lowpass([rnd.uniform(-1, 1) * math.sin(math.pi * min(1.0, i / n(0.5))) for i in range(n(0.5))], 2600)
    mix(x, whoosh, d * 0.5, 0.5)                            # схлопывание
    return x


def death_boss(rnd):
    p = rnd.uniform(0.94, 1.06)
    d = rnd.uniform(2.4, 2.7)
    swell = rnd.uniform(0.35, 0.55)                          # громкость растёт ~0,2–0,6 с, потом долгий спад
    x = voice(d,
              lambda t: (92 * p) * (1.15 - 0.45 * min(1.0, t / d)) * (1 + 0.04 * math.sin(t * 23)),
              lambda t: vowel(A, O, min(1.0, t / (d * 0.5))) if t < d * 0.5 else vowel(O, U, (t - d * 0.5) / (d * 0.5), q=(7, 9, 10)),
              lambda t: min(1.0, t / swell) ** 1.5 * math.exp(-max(0.0, t - swell - 0.3) * 1.3),
              rough=0.7, jitter=0.03, breath=0.08, sub=0.8, rnd=rnd)
    x = [math.tanh(s * 2.0) for s in x]
    rumble = lowpass([rnd.uniform(-1, 1) * min(1.0, i / n(0.4)) * math.exp(-(i / SR) * 0.9) for i in range(n(d))], 160)
    mix(x, rumble, 0.0, 1.8)
    mix(x, thud(1.3, 44, 24, 1.6, noise=1.0, rnd=rnd, lp=380), d * 0.7)                # рухнул
    mix(x, metal(0.6, rnd.uniform(700, 900), [1, 1.52, 2.33, 3.4], [0.2, 0.15, 0.1, 0.06], 0.35, rnd), d * 0.71)   # доспех
    return x


def death_poof(rnd):
    d = rnd.uniform(1.9, 2.3)
    k = rnd.uniform(0.8, 1.2)
    burst = [rnd.uniform(-1, 1) * math.exp(-(i / SR) * 18 * k) for i in range(n(0.25))]     # мгновенный хлопок
    x = lowpass(burst, 1800)
    hiss = [rnd.uniform(-1, 1) * min(1.0, (i / SR) / 0.03) * math.exp(-(i / SR) * 2.2) for i in range(n(d))]
    hiss = [a - b for a, b in zip(hiss, lowpass(hiss, 2500))]                               # высокое шипение
    mix(x, hiss, 0.01, 0.35)
    mix(x, thud(0.35, 140, 70, 0.6, noise=0.5, rnd=rnd, lp=900), 0.0, 0.8)
    return x


# ---------------------------------------------------------------- двери

WOOD = [(380, 9, 1.0), (920, 12, 0.7), (1750, 14, 0.45), (2900, 16, 0.25)]


def latch(rnd, vol=1.0):
    return metal(0.12, rnd.uniform(1300, 1700), [1, 1.71, 2.65], [0.025, 0.018, 0.012], vol, rnd)


def door_open(rnd):
    d = rnd.uniform(0.85, 1.05)
    x = latch(rnd, 0.18)                                  # щелчок засова тихий, главное — скрип петель
    c = stick_slip(d, lambda t: path([(0, 45), (d * 0.3, 160 * rnd.uniform(0.8, 1.2)), (d * 0.7, 90), (d, 55)], t), WOOD,
                   lambda t: min(1.0, t / 0.05) * (0.6 + 0.4 * math.sin(math.pi * t / d)) * math.exp(-max(0, t - d * 0.8) * 8), rnd)
    peak = max(1e-6, max(abs(v) for v in c))
    c = [math.tanh(v / peak * 4.0) * 0.8 for v in c]         # сжать срывы — скрип ровнее и слышнее
    mix(x, c, 0.05, 0.9)
    return x


def door_close(rnd):
    x = stick_slip(0.3, lambda t: 120 - t * 200, WOOD, lambda t: 0.5 * math.sin(math.pi * t / 0.3), rnd)
    mix(x, thud(0.45, 115, 80, 1.2, noise=0.8, rnd=rnd, lp=1500), 0.26)
    body = Biquad(220, 6)
    mix(x, [body(s) * 2.0 for s in thud(0.3, 230, 180, 0.6, rnd=rnd)], 0.26)
    mix(x, latch(rnd, 0.8), 0.3)
    return x


def door_rattle(rnd):
    x = []
    t = 0.0
    for k in range(4):
        mix(x, thud(0.12, 140, 110, 0.6, noise=1.0, rnd=rnd, lp=2000), t)
        mix(x, metal(0.18, rnd.uniform(900, 1200), [1, 1.53, 2.41, 3.1], [0.05, 0.04, 0.03, 0.02], 0.5, rnd), t + 0.005)
        t += rnd.uniform(0.07, 0.11)
    return x


# ---------------------------------------------------------------- цепи

LINK = [1.0, 2.32, 4.25, 6.63, 9.1]


def chain_clink(rnd):
    x = []
    hits = rnd.randint(3, 6)
    t = 0.0
    for k in range(hits):
        f0 = rnd.uniform(950, 1700)
        mix(x, metal(0.35, f0, LINK, [0.16, 0.1, 0.06, 0.04, 0.025], rnd.uniform(0.4, 1.0) * (0.85 ** k), rnd), t)
        t += rnd.uniform(0.02, 0.07)
    return x


def chain_creak(rnd):
    d = rnd.uniform(0.6, 0.8)
    res = [(rnd.uniform(600, 700), 25, 1.0), (rnd.uniform(1350, 1500), 28, 0.6), (rnd.uniform(2500, 2800), 30, 0.3)]
    return stick_slip(d, lambda t: path([(0, 22), (d * 0.5, 55), (d, 30)], t), res,
                      lambda t: math.sin(math.pi * t / d) ** 0.7 * 0.8, rnd)


SETS = [("death_hero", death_hero, 3), ("death_light", death_light, 3), ("death_brute", death_brute, 3),
        ("death_mage", death_mage, 3), ("death_boss", death_boss, 2), ("death_poof", death_poof, 3),
        ("door_open", door_open, 2), ("door_close", door_close, 2), ("door_rattle", door_rattle, 1),
        ("chain_clink", chain_clink, 3), ("chain_creak", chain_creak, 2)]

if __name__ == "__main__":
    import sys
    only = set(sys.argv[1:])
    for name, fn, count in SETS:
        if only and name not in only:
            continue
        for v in range(count):
            rnd = random.Random("%s:%d" % (name, v))      # своё зерно на вариант: повторный запуск даёт те же файлы
            save(name if v == 0 else "%s_v%d" % (name, v + 1), fn(rnd))

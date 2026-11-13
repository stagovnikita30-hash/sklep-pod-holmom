"""Невербальные звуки существ и осечка заклинания. Только стандартная библиотека Python.
Запуск:  python tools/gen_cries.py   (пишет audio/sfx/cry_*.wav и audio/sfx/fizzle.wav)
cry_<тип> — смерть и «голос» бессловесных: groan (мужской стон), groan_f (женский), bones (хруст костей),
slime (бульк), stone (грохот камня), beast (рык), poof (хлопок-развеивание). Тип задаёт поле voice.cry в данных.
"""
import math, os, random, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_audio as g  # noqa: E402  (save, n, noise, tone, mix, at, sweep_noise)

SR = g.SR
random.seed(13)


def env(i, N, attack, release):
    a = min(1.0, i / max(1, int(attack * SR)))
    r = min(1.0, (N - i) / max(1, int(release * SR)))
    return a * r


def voice(sec, f0a, f0b, fa, fb, vol=1.0, breath=0.12, growl=0.0, sub=0.0, harm=36):
    """Голосовой звук: гармоники f0 с формантами (fa → fb), дрожание, придыхание, рычание."""
    N = g.n(sec)
    out = []
    phase = 0.0
    lp = 0.0
    for i in range(N):
        u = i / N
        t = i / SR
        f0 = f0a + (f0b - f0a) * (u ** 0.8)
        f0 *= 1.0 + 0.012 * math.sin(2 * math.pi * 5.3 * t) + 0.01 * (random.random() - 0.5)
        phase += 2 * math.pi * f0 / SR
        forms = [(fa[j] + (fb[j] - fa[j]) * u, bw) for j, bw in enumerate((110.0, 140.0, 220.0))]
        s = 0.0
        for k in range(1, harm):
            fk = f0 * k
            if fk > 5000:
                break
            amp = 0.0
            for (F, bw), gain in zip(forms, (1.0, 0.7, 0.35)):
                d = (fk - F) / bw
                amp += gain * math.exp(-d * d)
            amp += 0.25 / k
            s += amp * math.sin(phase * k)
        if sub > 0:
            s += sub * math.sin(phase * 0.5)
        lp += 0.15 * ((random.random() * 2 - 1) - lp)
        s += breath * lp * 6.0
        if growl > 0:
            s *= 1.0 + growl * math.sin(2 * math.pi * (26 + 6 * u) * t)
        out.append(s * vol * env(i, N, 0.05, 0.25) * (1.0 - 0.35 * u))
    return out


def clicks(sec, count, f_lo, f_hi, decay=0.012, vol=1.0, slow=False):
    """Россыпь коротких щелчков — кости, камешки."""
    out = [0.0] * g.n(sec)
    for c in range(count):
        u = (c / count) ** (1.6 if slow else 1.0)
        start = int(u * (len(out) - g.n(0.05)) + random.randint(0, g.n(0.02)))
        f = random.uniform(f_lo, f_hi)
        L = g.n(decay * random.uniform(0.7, 1.5))
        a = vol * random.uniform(0.5, 1.0) * (1.0 - 0.5 * u)
        for i in range(L):
            if start + i >= len(out):
                break
            e = math.exp(-i / (L * 0.3))
            out[start + i] += a * e * (math.sin(2 * math.pi * f * i / SR) * 0.7 + (random.random() * 2 - 1) * 0.5)
    return out


def bubble(sec, f_from, f_to, vol=1.0):
    N = g.n(sec)
    out = []
    ph = 0.0
    for i in range(N):
        u = i / N
        f = f_from * ((f_to / f_from) ** u)
        ph += 2 * math.pi * f / SR
        out.append(vol * math.sin(ph) * math.sin(math.pi * u) ** 1.5)
    return out


def rumble(sec, vol=1.0, cutoff=0.04):
    N = g.n(sec)
    out = []
    lp1 = lp2 = 0.0
    for i in range(N):
        lp1 += cutoff * ((random.random() * 2 - 1) - lp1)
        lp2 += cutoff * (lp1 - lp2)
        out.append(vol * lp2 * 8.0 * env(i, N, 0.02, 0.4))
    return out


def main():
    A_MALE = (720, 1180, 2500)
    O_MALE = (480, 820, 2400)
    A_FEM = (900, 1450, 2900)
    O_FEM = (560, 980, 2800)
    # мужской стон: «а-аох», тон падает
    g.save("cry_groan", g.mix(voice(1.0, 128, 78, A_MALE, O_MALE, breath=0.18), g.at(g.noise(0.4, 0.05, lp=0.08), 0.6)))
    # женский стон: выше, короче, с придыханием
    g.save("cry_groan_f", voice(0.85, 250, 168, A_FEM, O_FEM, breath=0.22))
    # кости: глухой удар и россыпь щелчков
    g.save("cry_bones", g.mix(clicks(0.9, 26, 1400, 3600, slow=True), g.at(clicks(0.3, 6, 400, 900, decay=0.03, vol=0.8), 0.0)))
    # слизь: несколько бульков и мокрый шлепок
    sl = [0.0] * g.n(0.9)
    for k, (t0, fa, fb) in enumerate([(0.0, 140, 420), (0.18, 180, 520), (0.33, 120, 360), (0.52, 200, 640)]):
        b = bubble(0.16 + 0.03 * k, fa, fb, vol=0.9 - 0.12 * k)
        st = g.n(t0)
        for i, v in enumerate(b):
            if st + i < len(sl):
                sl[st + i] += v
    g.save("cry_slime", g.mix(sl, g.noise(0.25, 0.25, lp=0.12)))
    # камень: низкий гул и хруст
    g.save("cry_stone", g.mix(rumble(1.1, 1.0), clicks(1.0, 18, 300, 1200, decay=0.025, vol=0.7, slow=True)))
    # зверь: рык с рычанием и субгармоникой
    g.save("cry_beast", voice(1.0, 92, 70, A_MALE, (600, 950, 2300), breath=0.35, growl=0.55, sub=0.5, harm=48))
    # хлопок-развеивание: свист вниз и мягкий удар
    g.save("cry_poof", g.mix(g.sweep_noise(0.55, 0.5, 0.03, 0.9), g.tone(180, 0.35, 0.5, slide=-120)))
    # осечка заклинания: треск искр и угасающее шипение
    g.save("fizzle", g.mix(clicks(0.6, 14, 2000, 5000, decay=0.006, vol=0.7), g.sweep_noise(0.7, 0.35, 0.02, 0.5), g.tone(330, 0.45, 0.25, slide=-200)))
    breaks()


def breaks():
    """Разрушения по материалу и приземление после толчка (этап D)."""
    random.seed(29)
    # дерево: сухой треск досок — щелчки средней высоты и короткий глухой удар
    g.save("break_wood", g.mix(clicks(0.7, 22, 500, 1600, decay=0.02, vol=1.0, slow=True), g.tone(140, 0.25, 0.7, slide=-60), g.noise(0.3, 0.3, lp=0.25)))
    # камень: тяжёлый удар, гул и осыпающийся щебень
    g.save("break_stone", g.mix(rumble(1.1, 1.0, cutoff=0.06), g.tone(70, 0.4, 0.9, slide=-30), clicks(1.0, 26, 250, 1100, decay=0.03, vol=0.8, slow=True)))
    # металл: звон и дребезг
    ring = g.mix(g.tone(620, 0.9, 0.5, decay=0.5, shape="bell"), g.tone(915, 0.7, 0.35, decay=0.35, shape="bell"), g.tone(1430, 0.5, 0.2, decay=0.25))
    g.save("break_metal", g.mix(ring, clicks(0.5, 8, 1500, 3200, decay=0.015, vol=0.6)))
    # стекло и лёд: звонкие высокие осколки
    g.save("break_glass", g.mix(clicks(0.8, 34, 2600, 6500, decay=0.012, vol=0.9, slow=True), g.tone(2100, 0.4, 0.25, decay=0.2, shape="bell")))
    # приземление после полёта: глухой шлепок и пыль
    g.save("land", g.mix(g.tone(95, 0.22, 1.0, slide=-40), g.noise(0.25, 0.45, lp=0.1)))


if __name__ == "__main__":
    main()

"""Звуки подземелья «Инкубатор» (DUNGEONS_AND_PUZZLES.md §4, §5, §6). Только стандартная библиотека Python.
Запуск:  python tools/gen_dungeon_sfx.py            (пишет WAV в audio/sfx; чужие звуки не трогает)
         python tools/gen_dungeon_sfx.py fire_crackle death_victim   — только часть

Всё синтезировано кодом с нуля — ни одной чужой записи (docs/THIRD_PARTY.md, GAME_BIBLE §1); общие кирпичи
(голос с формантами, удар тела, металлический звон, скрип трения) — из tools/gen_death_sfx.py.

  fire_crackle (3)  — потрескивание огня по кругу ~2,5 с: шумовое «дыхание» пламени + редкие щелчки углей
  fire_ignite (2)   — чирк огнива и вспышка «вуф»;  fire_out (2) — шипение и короткий выдох
  water_drip (4)    — «кап»: короткий тон, падающий по высоте (пузырёк), с хвостом-эхом
  stone_grind (2)   — скрежет каменной плиты ~2,4 с (шум сквозь резонансы камня, неровный нажим)
  stone_thud (2)    — глухой удар плиты в паз
  mech_click (2), mech_wrong, mech_solved — механизм: щелчок шестерни; срыв с лязгом; гулкий спуск противовеса
  wall_hollow (3)   — гулкий низкий удар по пустой кладке (резонанс полости);  ring_click (3) — щелчок кольца двери
  glyph_hum (2)     — низкий гул «знаки молчат»;  glyph_read — светлый перезвон «знак прочитан»
  chain_break (2)   — цепь лопается: щелчок звена и звон падающих звеньев
  pod_burst (3)     — кокон лопается: влажный хлопок и всплеск
  death_victim (2)  — смерть «Жертвы»: долгий надломленный выдох-стон, звон цепей, тело оседает
  death_brood (3)   — смерть выводка: короткий визг-шипение и хруст
"""
import math, os, random, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_death_sfx import SR, save, n, mix, Biquad, lowpass, path, voice, thud, metal, stick_slip, vowel, A, E, O, U, LINK  # noqa: E402


def noise(dur, rnd, amp=1.0):
    return [rnd.uniform(-1, 1) * amp for _ in range(n(dur))]


def band(x, f, q):
    b = Biquad(f, q)
    return [b(s) for s in x]


def highpass(x, f):
    lp = lowpass(x, f)
    return [a - b for a, b in zip(x, lp)]


def env(x, fn):
    return [s * fn(i / SR) for i, s in enumerate(x)]


# ---------------------------------------------------------------- огонь

def fire_crackle(rnd):
    d = 2.5
    # «дыхание» пламени: низкий шум с медленно гуляющей громкостью
    base = lowpass(noise(d, rnd), 700)
    ph = rnd.uniform(0, 6.28)
    base = [s * (0.5 + 0.35 * math.sin(2 * math.pi * 0.7 * i / SR + ph) + 0.15 * math.sin(2 * math.pi * 1.9 * i / SR)) * 0.9 for i, s in enumerate(base)]
    x = list(base)
    # щелчки углей: короткие яркие импульсы разной высоты, иногда сериями
    t = rnd.uniform(0.02, 0.2)
    while t < d - 0.05:
        k = rnd.randint(1, 3)
        for j in range(k):
            f = rnd.uniform(1800, 5200)
            click = env(band(noise(0.03, rnd), f, 4.0), lambda tt: math.exp(-tt * 160))
            mix(x, click, t + j * rnd.uniform(0.008, 0.03), rnd.uniform(1.2, 3.0))
        t += rnd.uniform(0.08, 0.45)
    # шов цикла: начало и конец одинаково тихие — по кругу без щелчка
    fade = n(0.08)
    for i in range(fade):
        x[i] *= i / fade
    return x


def fire_ignite(rnd):
    x = []
    for k in range(2):     # чирк кремня
        mix(x, env(band(noise(0.06, rnd), rnd.uniform(3500, 4800), 3.0), lambda t: math.exp(-t * 70)), k * 0.07, 1.2)
    whoosh = lowpass(noise(0.7, rnd), 1100)
    whoosh = [s * math.sin(math.pi * min(1.0, i / SR / 0.7)) ** 0.6 * math.exp(-i / SR * 2.5) for i, s in enumerate(whoosh)]
    mix(x, whoosh, 0.12, 2.2)
    mix(x, thud(0.3, 90, 55, 0.5, noise=0.4, rnd=rnd, lp=600), 0.13, 0.7)
    return x


def fire_out(rnd):
    d = rnd.uniform(0.7, 0.9)
    hiss = highpass(noise(d, rnd), 2500)
    hiss = [s * math.exp(-i / SR * 4.0) for i, s in enumerate(hiss)]
    x = list(hiss)
    puff = lowpass(noise(0.25, rnd), 500)
    mix(x, [s * math.sin(math.pi * i / max(1, n(0.25))) for i, s in enumerate(puff)], 0.0, 1.8)
    return x


# ---------------------------------------------------------------- вода и камень

def water_drip(rnd):
    d = 0.9
    f0 = rnd.uniform(900, 1500)
    f1 = f0 * rnd.uniform(1.8, 2.4)          # пузырёк: тон уходит вверх
    out = []
    ph = 0.0
    for i in range(n(0.09)):
        t = i / SR
        ph += lerp_exp(f0, f1, t / 0.09) / SR
        out.append(math.sin(2 * math.pi * ph) * math.exp(-t * 38))
    x = [0.0] * n(d)
    mix(x, out, 0.0, 1.0)
    # хвост: два тихих отражения (пещерная акустика добавит своё)
    mix(x, [s * 0.35 for s in out], 0.11, 1.0)
    mix(x, [s * 0.15 for s in out], 0.23, 1.0)
    mix(x, env(lowpass(noise(0.02, rnd), 3000), lambda t: math.exp(-t * 200)), 0.0, 0.4)
    return x


def lerp_exp(a, b, t):
    return a * (b / a) ** max(0.0, min(1.0, t))


STONE_RES = [(140, 6, 1.0), (330, 8, 0.7), (720, 9, 0.45), (1500, 10, 0.25)]


def stone_grind(rnd):
    d = 2.4
    src = noise(d, rnd)
    # неровный нажим: срывы трения 12–30 в секунду поверх шума
    press = [0.6 + 0.4 * abs(math.sin(2 * math.pi * rnd.uniform(0.8, 1.3) * i / SR)) for i in range(len(src))]
    y = [0.0] * len(src)
    for f, q, w in STONE_RES:
        b = band(src, f * rnd.uniform(0.92, 1.08), q)
        for i in range(len(y)):
            y[i] += b[i] * w
    slip = stick_slip(d, lambda t: path([(0, 12), (d * 0.5, 26), (d, 14)], t), [(220, 6, 1.0), (520, 7, 0.6)],
                      lambda t: 0.5, rnd)
    a = lambda t: min(1.0, t / 0.25) * min(1.0, (d - t) / 0.35)
    return [(y[i] * press[i] + slip[i] * 0.6) * a(i / SR) for i in range(len(y))]


def stone_thud(rnd):
    x = thud(0.9, 70, 38, 1.5, noise=1.0, rnd=rnd, lp=450)
    mix(x, env(lowpass(noise(0.6, rnd), 1800), lambda t: math.exp(-t * 7)), 0.02, 0.6)     # пыль, осыпь
    return x


def wall_hollow(rnd):
    # удар по пустой кладке: короткий щелчок камня + низкая «бочка» полости (резонанс ~110–150 Гц, долго)
    x = env(band(noise(0.05, rnd), rnd.uniform(900, 1300), 2.5), lambda t: math.exp(-t * 90))
    x = [s * 1.6 for s in x]
    f = rnd.uniform(105, 150)
    body = [math.sin(2 * math.pi * f * i / SR) * math.exp(-i / SR * 5.0) + 0.5 * math.sin(2 * math.pi * f * 2.03 * i / SR) * math.exp(-i / SR * 8.0)
            for i in range(n(0.8))]
    mix(x, body, 0.004, 1.3)
    mix(x, env(lowpass(noise(0.5, rnd), 900), lambda t: math.exp(-t * 6)), 0.01, 0.5)
    return x


# ---------------------------------------------------------------- механизмы

def mech_click(rnd):
    x = metal(0.25, rnd.uniform(1400, 1800), [1, 1.71, 2.6, 3.9], [0.06, 0.04, 0.03, 0.02], 0.9, rnd)
    mix(x, thud(0.25, 160, 100, 0.6, noise=0.7, rnd=rnd, lp=1600), 0.0, 0.9)
    mix(x, metal(0.2, rnd.uniform(2200, 2600), [1, 1.5, 2.2], [0.04, 0.03, 0.02], 0.5, rnd), 0.06)
    return x


def mech_wrong(rnd):
    # шестерня срывается: быстрая серия щелчков вниз, лязг, глухой удар
    x = []
    t = 0.0
    for k in range(7):
        mix(x, metal(0.12, 1600 - k * 120, [1, 1.62, 2.5], [0.03, 0.02, 0.015], 0.6, rnd), t)
        t += 0.045
    mix(x, metal(0.6, rnd.uniform(500, 650), [1, 1.53, 2.41, 3.1], [0.2, 0.14, 0.1, 0.06], 1.0, rnd), t)
    mix(x, thud(0.6, 80, 45, 1.2, noise=0.8, rnd=rnd, lp=600), t + 0.02)
    return x


def mech_solved(rnd):
    # противовес уходит вниз: низкий гул с нарастанием, тяжёлый удар и звон цепи
    d = 1.6
    rum = lowpass(noise(d, rnd), 220)
    rum = [s * min(1.0, i / SR / 1.0) for i, s in enumerate(rum)]
    x = [s * 2.0 for s in rum]
    mix(x, thud(1.2, 60, 32, 1.8, noise=1.0, rnd=rnd, lp=380), 1.05)
    mix(x, metal(0.8, 700, LINK, [0.25, 0.16, 0.1, 0.07, 0.05], 0.5, rnd), 1.07)
    return x


def ring_click(rnd):
    x = mech_click(rnd)
    mix(x, env(band(noise(0.3, rnd), 420, 3.0), lambda t: math.exp(-t * 14)), 0.0, 0.8)    # каменное кольцо проворачивается
    return x


def glyph_hum(rnd):
    d = 1.6
    f = rnd.uniform(62, 72)
    x = []
    for i in range(n(d)):
        t = i / SR
        a = math.sin(math.pi * t / d) ** 0.8
        x.append((math.sin(2 * math.pi * f * t) + 0.4 * math.sin(2 * math.pi * f * 1.5 * t + 0.3) + 0.25 * math.sin(2 * math.pi * f * 3.01 * t))
                 * a * (0.8 + 0.2 * math.sin(2 * math.pi * 3.0 * t)))
    return x


def glyph_read(rnd):
    # светлый перезвон: три негармоничных колокольчика один за другим
    x = []
    for k, f in enumerate([880, 1175, 1568]):
        mix(x, metal(1.4, f * rnd.uniform(0.99, 1.01), [1, 2.76, 5.4], [0.6, 0.25, 0.12], 0.6, rnd), k * 0.12)
    return x


# ---------------------------------------------------------------- финал

def chain_break(rnd):
    x = thud(0.25, 300, 200, 0.6, noise=1.2, rnd=rnd, lp=3000)            # звено лопается
    mix(x, metal(0.5, rnd.uniform(800, 1000), LINK, [0.2, 0.12, 0.08, 0.05, 0.03], 1.2, rnd), 0.0)
    t = 0.25
    for k in range(rnd.randint(7, 11)):                                     # звенья падают на камень
        mix(x, metal(0.25, rnd.uniform(1100, 2000), LINK, [0.1, 0.07, 0.05, 0.03, 0.02], rnd.uniform(0.3, 0.8) * 0.9 ** k, rnd), t)
        t += rnd.uniform(0.04, 0.14)
    return x


def pod_burst(rnd):
    pop = lowpass(noise(0.12, rnd), 1500)
    x = [s * math.exp(-i / SR * 25) * 2.0 for i, s in enumerate(pop)]
    mix(x, thud(0.35, 120, 60, 0.8, noise=0.6, rnd=rnd, lp=700), 0.0)
    splash = band(noise(0.7, rnd), rnd.uniform(1800, 2600), 1.5)
    mix(x, [s * math.exp(-i / SR * 6) * (0.5 + 0.5 * abs(math.sin(i / SR * 70))) for i, s in enumerate(splash)], 0.03, 1.4)
    return x


def death_victim(rnd):
    # надломленный стон-выдох: голос с хрипом, тон падает, к концу — шёпот; звон цепей; тело оседает
    p = rnd.uniform(0.92, 1.05)
    d = rnd.uniform(1.6, 1.9)
    x = voice(d, lambda t: path([(0, 190 * p), (d * 0.3, 150 * p), (d, 85 * p)], t),
              lambda t: vowel(A, O if t < d * 0.6 else U, min(1.0, t / d), q=(8, 10, 12)),
              lambda t: math.sin(math.pi * min(1.0, t / d)) ** 0.6 * (1.0 - 0.6 * t / d) * 0.5,
              rough=0.35, jitter=0.03, breath=0.4, rnd=rnd)
    mix(x, metal(0.6, rnd.uniform(1000, 1300), LINK, [0.2, 0.12, 0.08, 0.05, 0.03], 0.35, rnd), d * 0.55)
    mix(x, thud(0.7, 62, 34, 1.0, noise=0.8, rnd=rnd, lp=500), d * 0.62)
    return x


def death_brood(rnd):
    p = rnd.uniform(0.9, 1.15)
    d = rnd.uniform(0.35, 0.45)
    x = voice(d, lambda t: path([(0, 520 * p), (d, 300 * p)], t), lambda t: vowel(E, A, t / d, q=(6, 8, 10)),
              lambda t: math.sin(math.pi * t / d) * 0.45, rough=0.6, jitter=0.05, breath=0.7, rnd=rnd)
    hiss = highpass(noise(0.5, rnd), 3000)
    mix(x, [s * math.exp(-i / SR * 8) * 0.5 for i, s in enumerate(hiss)], 0.05)
    for k in range(3):                                                      # хруст хитина
        mix(x, env(band(noise(0.03, rnd), rnd.uniform(2000, 3500), 3), lambda t: math.exp(-t * 120)), d * 0.6 + k * 0.035, 1.5)
    mix(x, thud(0.3, 110, 70, 0.5, noise=0.5, rnd=rnd, lp=900), d * 0.7)
    return x


SETS = [("fire_crackle", fire_crackle, 3), ("fire_ignite", fire_ignite, 2), ("fire_out", fire_out, 2),
        ("water_drip", water_drip, 4), ("stone_grind", stone_grind, 2), ("stone_thud", stone_thud, 2),
        ("wall_hollow", wall_hollow, 3), ("mech_click", mech_click, 2), ("mech_wrong", mech_wrong, 1),
        ("mech_solved", mech_solved, 1), ("ring_click", ring_click, 3), ("glyph_hum", glyph_hum, 2),
        ("glyph_read", glyph_read, 1), ("chain_break", chain_break, 2), ("pod_burst", pod_burst, 3),
        ("death_victim", death_victim, 2), ("death_brood", death_brood, 3)]

if __name__ == "__main__":
    only = set(sys.argv[1:])
    for name, fn, count in SETS:
        if only and name not in only:
            continue
        for v in range(count):
            rnd = random.Random("%s:%d" % (name, v))      # своё зерно на вариант: повторный запуск даёт те же файлы
            save(name if v == 0 else "%s_v%d" % (name, v + 1), fn(rnd), 0.85)

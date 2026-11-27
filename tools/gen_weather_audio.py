"""Звуки погоды (SkyCycle): шум дождя и ветра (петли), три раската грома. Синтез кодом — своё, без чужих записей.
Запуск: python -I tools/gen_weather_audio.py   → audio/sfx/amb_rain.wav, amb_wind.wav, thunder_1..3.wav
"""
import math
import os
import random
import struct
import wave

SR = 22050
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio", "sfx")
random.seed(27)


def save(name, s, gain=0.85):
    peak = max(1e-6, max(abs(v) for v in s))
    k = gain / peak
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1.0, min(1.0, v * k)) * 32000)) for v in s))
    print("%-16s %.1f c" % (name, len(s) / SR))


def lowpass(s, cut):
    a = math.exp(-2.0 * math.pi * cut / SR)
    y = 0.0
    out = []
    for v in s:
        y = (1.0 - a) * v + a * y
        out.append(y)
    return out


def highpass(s, cut):
    lp = lowpass(s, cut)
    return [v - l for v, l in zip(s, lp)]


def loop_fade(s, sec=0.6):
    """Петля без щелчка: конец плавно переходит в начало."""
    n = int(sec * SR)
    body = s[:-n]
    tail = s[-n:]
    for i in range(n):
        k = i / n
        body[i] = body[i] * k + tail[i] * (1.0 - k)
    return body


def rain(sec=9.0):
    n = int(sec * SR)
    white = [random.uniform(-1, 1) for _ in range(n)]
    hiss = highpass(lowpass(white, 5200), 600)            # ровный шелест
    body = lowpass(white, 900)                             # глухой гул ливня
    s = [h * 0.55 + b * 0.5 for h, b in zip(hiss, body)]
    # капли: короткие щелчки разной силы
    for _ in range(int(sec * 140)):
        at = random.randrange(0, n - 400)
        amp = random.uniform(0.15, 0.6)
        ln = random.randint(60, 300)
        for i in range(ln):
            s[at + i] += random.uniform(-1, 1) * amp * math.exp(-i / (ln * 0.25))
    return loop_fade(s)


def wind(sec=11.0):
    n = int(sec * SR)
    white = [random.uniform(-1, 1) for _ in range(n)]
    out = []
    y1 = y2 = 0.0
    for i, v in enumerate(white):
        t = i / SR
        gust = 0.55 + 0.45 * math.sin(t * 2 * math.pi / sec * 2.0) * math.sin(t * 2 * math.pi / sec * 3.0 + 1.3)
        cut = 250.0 + 650.0 * gust
        a = math.exp(-2.0 * math.pi * cut / SR)
        y1 = (1 - a) * v + a * y1
        y2 = (1 - a) * y1 + a * y2                          # два полюса — мягкий вой
        out.append(y2 * (0.35 + 0.65 * gust))
    return loop_fade(out, 1.0)


def thunder(seed, sec=5.5):
    rnd = random.Random(seed)
    n = int(sec * SR)
    white = [rnd.uniform(-1, 1) for _ in range(n)]
    crack = highpass(white[: int(0.35 * SR)], 900)
    rumble = lowpass(lowpass(white, 140), 220)
    out = []
    for i in range(n):
        t = i / SR
        env = (1.0 - math.exp(-t * 18.0)) * math.exp(-t * 0.75)
        wobble = 0.6 + 0.4 * math.sin(t * rnd.uniform(5, 9)) * math.sin(t * rnd.uniform(1.5, 3.0))
        v = rumble[i] * env * wobble * 3.0
        if i < len(crack):
            v += crack[i] * math.exp(-t * 14.0) * 0.6
        out.append(v)
    return out


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    save("amb_rain", rain(), 0.7)
    save("amb_wind", wind(), 0.7)
    for k in range(3):
        save("thunder_%d" % (k + 1), thunder(100 + k), 0.9)

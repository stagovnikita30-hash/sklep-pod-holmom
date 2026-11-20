"""Обработка живых записей голоса (капитан и друзья) для игры.

Как записывать: телефон или микрофон, тихая комната, 15–20 см от рта, формат WAV (в приложении-диктофоне
«WAV» или экспорт из Audacity). Один файл — один персонаж: реплики по порядку из docs/LIVE_VOICE_SCRIPT.md,
каждая 2–3 раза подряд, между дублями и репликами пауза 1,5 секунды (внутри реплики паузы короче). Первые 2 секунды файла — тишина (по ней
считается шум комнаты).

Что делает:
  1) моно, нормализация громкости;
  2) шумоподавление спектральным вычитанием (профиль шума — самые тихие кусочки записи);
  3) нарезка по паузам на дубли;
  4) из дублей каждой реплики берётся самый громкий и чистый (или все — ключ --all);
  5) характер: --pitch=-4 (полутоны: минус — ниже и медленнее, огр; плюс — выше и быстрее, гоблин),
     --echo=0.25 (подвал), --reverb=0.3 (зал);
  6) запись в audio/voice/<имя>.wav (24 кГц, 16 бит) и отметка «live» в audio/voice/manifest.json —
     tools/gen_voices.py такие файлы не перезаписывает.

Запуск (питон с numpy и scipy, например venv Hunyuan):
  C:\\UE\\Tools\\Hunyuan3D-2\\.venv\\Scripts\\python.exe tools/process_takes.py <файл.wav> --names=ogre_alert_0,ogre_hurt_0,ogre_death_0 --takes=3 --pitch=-4 --echo=0.2
  --gap=0.8 — какую паузу (с) считать границей дублей; --takes — сколько дублей у каждой реплики (по умолчанию 3); --dry — только показать найденные куски.
  --names — имена файлов в том порядке, как реплики шли в записи (для неречевых: cry_laugh, cry_growl …
  кладутся в audio/sfx/). Если кусков больше/меньше, чем names × takes, скрипт скажет и ничего не запишет.
"""
import json, os, sys, wave
import numpy as np
from scipy import signal

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT_RATE = 24000


def read(path):
    with wave.open(path, "rb") as w:
        ch, sw, rate, n = w.getnchannels(), w.getsampwidth(), w.getframerate(), w.getnframes()
        raw = w.readframes(n)
    dt = {1: np.uint8, 2: np.int16, 4: np.int32}[sw]
    x = np.frombuffer(raw, dtype=dt).astype(np.float32)
    if sw == 1:
        x = (x - 128.0) / 128.0
    else:
        x /= float(2 ** (8 * sw - 1))
    if ch > 1:
        x = x.reshape(-1, ch).mean(axis=1)
    return x, rate


def denoise(x, rate, strength=1.5):
    """Спектральное вычитание: профиль шума — 10% самых тихих окон."""
    f, t, z = signal.stft(x, fs=rate, nperseg=1024)
    mag = np.abs(z)
    energy = mag.mean(axis=0)
    quiet = energy <= np.percentile(energy, 10)
    noise = mag[:, quiet].mean(axis=1, keepdims=True)
    clean = np.maximum(mag - strength * noise, 0.08 * mag)
    _, y = signal.istft(clean * np.exp(1j * np.angle(z)), fs=rate, nperseg=1024)
    return y[: len(x)]


def split(x, rate, min_gap=0.8, min_len=0.25):
    """Куски речи между паузами длиннее min_gap секунд."""
    win = int(rate * 0.02)
    env = np.sqrt(np.convolve(x ** 2, np.ones(win) / win, mode="same"))
    thr = max(np.percentile(env, 20) * 3.0, env.max() * 0.04)
    loud = env > thr
    pieces, start, gap = [], None, 0
    for i in range(0, len(loud), win):
        if loud[i]:
            if start is None:
                start = i
            gap = 0
        elif start is not None:
            gap += win
            if gap >= min_gap * rate:
                end = i - gap + win
                if end - start >= min_len * rate:
                    pieces.append((max(0, start - win * 3), min(len(x), end + win * 5)))
                start, gap = None, 0
    if start is not None and len(x) - start >= min_len * rate:
        pieces.append((max(0, start - win * 3), len(x)))
    return pieces


def character(y, rate, pitch=0.0, echo=0.0, reverb=0.0):
    if pitch:
        k = 2 ** (pitch / 12.0)   # выше — короче, ниже — длиннее (как у живого «огра»)
        y = signal.resample(y, int(len(y) / k))
    if echo > 0:
        d = int(rate * 0.18)
        out = np.concatenate([y, np.zeros(d * 4)])
        for n in range(1, 4):
            out[d * n: d * n + len(y)] += y * (echo ** n)
        y = out
    if reverb > 0:
        ir_len = int(rate * 0.9)
        ir = np.random.default_rng(7).standard_normal(ir_len) * np.exp(-np.linspace(0, 6, ir_len))
        ir[0] = 1.0 / max(reverb, 1e-3)
        y = signal.fftconvolve(y, ir)[: len(y) + ir_len] * reverb
    return y


def save(y, rate, dst):
    y = signal.resample(y, int(len(y) * OUT_RATE / rate)) if rate != OUT_RATE else y
    peak = np.max(np.abs(y)) or 1.0
    pcm = (y / peak * 0.8 * 32767).astype(np.int16)
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    with wave.open(dst, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(OUT_RATE)
        w.writeframes(pcm.tobytes())
    return len(pcm) / OUT_RATE


def main():
    args = {a.split("=")[0]: (a.split("=", 1)[1] if "=" in a else True) for a in sys.argv[2:]}
    src = sys.argv[1]
    names = [n for n in str(args.get("--names", "")).split(",") if n]
    takes = int(args.get("--takes", 3))
    x, rate = read(src)
    x = x / (np.max(np.abs(x)) or 1.0)
    x = denoise(x, rate)
    pieces = split(x, rate, float(args.get("--gap", 0.8)))
    print("кусков речи: %d" % len(pieces))
    for i, (a, b) in enumerate(pieces):
        print("  %2d: %.2f–%.2f c" % (i + 1, a / rate, b / rate))
    if "--dry" in args:
        return
    if not names or len(pieces) != len(names) * takes:
        print("Ожидалось %d кусков (%d реплик x %d дублей). Поправь --takes/--names или паузы; ничего не записано."
              % (len(names) * takes, len(names), takes))
        return 1
    man_path = os.path.join(ROOT, "audio", "voice", "manifest.json")
    man = json.load(open(man_path, encoding="utf-8")) if os.path.exists(man_path) else {}
    for k, name in enumerate(names):
        group = pieces[k * takes:(k + 1) * takes]
        # лучший дубль — с самой высокой средней громкостью без перегруза
        best = max(group, key=lambda ab: float(np.sqrt(np.mean(x[ab[0]:ab[1]] ** 2))) * (0.5 if np.max(np.abs(x[ab[0]:ab[1]])) > 0.99 else 1.0))
        y = character(x[best[0]:best[1]], rate, float(args.get("--pitch", 0)), float(args.get("--echo", 0)), float(args.get("--reverb", 0)))
        sub = "sfx" if name.startswith("cry_") else "voice"
        dst = os.path.join(ROOT, "audio", sub, name + ".wav")
        print("%-28s %.2f c" % (name, save(y, rate, dst)))
        if sub == "voice":
            man[name + ".wav"] = "live:" + os.path.basename(src)
    json.dump(man, open(man_path, "w", encoding="utf-8"), ensure_ascii=False, indent=1, sort_keys=True)


if __name__ == "__main__":
    sys.exit(main())

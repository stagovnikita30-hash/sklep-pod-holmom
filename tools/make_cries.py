"""Неречевые звуки голоса врагов (audio/sfx/cry_*.wav) из CC0-исходников в audio_src/cc0/.
Нарезка по паузам, выбор кусков по карте MAP, высота (полутоны), выравнивание громкости, короткие затухания.
Варианты одного звука: cry_<тип>.wav, cry_<тип>_v2.wav … — игра берёт случайный.
Запуск (питон с numpy и miniaudio, например C:\\UE\\Tools\\audiotools\\venv):
  C:\\UE\\Tools\\audiotools\\venv\\Scripts\\python.exe tools/make_cries.py
Каждый исходник и его лицензия — в docs/THIRD_PARTY.md (раздел «Неречевые звуки»).
"""
import glob, os, wave
import numpy as np
import miniaudio
from scipy import signal

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SRC = os.path.join(ROOT, "audio_src", "cc0")
OUT = os.path.join(ROOT, "audio", "sfx")
RATE = 44100
MAX_LEN = 2.2       # секунд: длинный рык обрезается с затуханием
TARGET_RMS = 0.12   # около −18 дБ полной шкалы
PEAK = 0.89         # не выше −1 дБ

# тип звука: [(источник, номер куска по порядку или None — весь файл, полутоны), …]
# источник — id звука Freesound (число) или путь внутри audio_src/cc0 (строка)
DV = "female_20261121/dying_voices_female_rpg/DEATH -- "
MAP = {
    "laugh":    [(609782, 0, 0), (609782, 1, 0), (609780, 1, 0)],            # безумный смех — культист
    "laugh_hi": [(609790, 0, 4), (609781, 3, 4), (609787, 0, 4)],            # мерзкий смешок выше — гоблин
    "squeal":   [(609793, 0, 2), (609793, 2, 2), (609793, 3, 2)],            # визг — гоблин
    "growl":    [(609786, 0, 0), (609786, 1, 0), (609785, 5, -2), (482364, 0, -3)],  # рык — огр, бык
    "grunt":    [(609785, 0, -1), (609785, 3, -1), (609789, 3, 0), (609797, 1, 0), (609795, 3, -1)],  # кряхтение — гном, рыцарь
    "scream":   [(609784, 5, 0), (609797, 2, 0), (609788, 1, 0)],            # крик боли
    "gasp":     [(609794, 0, 0), (609794, 6, 0), (609788, 5, 0)],            # старческий вдох — грибной шаман
    "death":    [(609788, 2, -2), (609794, 7, -2), (609795, 5, -2)],         # предсмертный стон
    # женских голосов в скачанных наборах нет: пока — высокие звуки, поднятые по тону (заменить живой записью)
    "laugh_f":  [(609790, 1, 6), (609782, 1, 6)],
    "scream_f": [(609793, 3, 3), (609793, 6, 3)],
    "gasp_f":   [(609793, 4, 3), (609793, 1, 3)],
    "death_f":  [(609793, 3, 0)],
    # молодые девушки (ледяная чародейка, Альтушка): OpenGameArt, CC0 — см. docs/THIRD_PARTY.md
    "scream_g": [("female_20261121/female_scream_1.ogg", None, 0), ("female_20261121/wscream_2.wav", None, 0)],
    "hurt_g":   [(DV + "nerf this death noises.mp3", 0, 0), (DV + "nerf this death noises.mp3", 3, 0), (DV + "High ugh ouch!.mp3", 0, 0)],
    "gasp_g":   [(DV + "HIgh dying noise.mp3", 0, 0), (DV + "HIgh dying noise.mp3", 2, 0), (DV + "nerf this death noises.mp3", 1, 0)],
    "death_g":  [(DV + "HIgh dying noise.mp3", None, 0), (DV + "nerf this death noises.mp3", 2, 0)],
}


def decode(path):
    d = miniaudio.decode_file(path, output_format=miniaudio.SampleFormat.FLOAT32, nchannels=1, sample_rate=RATE)
    return np.frombuffer(d.samples, dtype=np.float32).copy()


def pieces(x):
    """Куски звука между паузами > 0,25 с (как при отборе)."""
    win = 882
    env = np.sqrt(np.convolve(x ** 2, np.ones(win) / win, mode="same"))
    thr = max(env.max() * 0.06, np.percentile(env, 30) * 2.5)
    loud = env > thr
    segs, start, gap = [], None, 0
    for i in range(0, len(x), win):
        if loud[i]:
            start = i if start is None else start
            gap = 0
        elif start is not None:
            gap += win
            if gap > 0.25 * RATE:
                segs.append((start, i - gap + win))
                start, gap = None, 0
    if start is not None:
        segs.append((start, len(x)))
    segs = [(a, b) for a, b in segs if b - a > 0.12 * RATE]
    return [x[max(0, a - 1323):min(len(x), b + 3528)] for a, b in segs]


def shape(y, semis):
    if semis:
        y = signal.resample(y, int(len(y) / (2 ** (semis / 12.0))))
    if len(y) > MAX_LEN * RATE:
        y = y[: int(MAX_LEN * RATE)]
    fade_in, fade_out = int(0.008 * RATE), int(min(0.25, len(y) / RATE * 0.3) * RATE)
    y = y.copy()
    y[:fade_in] *= np.linspace(0, 1, fade_in)
    y[-fade_out:] *= np.linspace(1, 0, fade_out)
    rms = float(np.sqrt(np.mean(y ** 2))) or 1.0
    y = y * (TARGET_RMS / rms)
    peak = float(np.max(np.abs(y))) or 1.0
    if peak > PEAK:
        y = y * (PEAK / peak)
    return y


def main():
    src = {}
    for f in glob.glob(os.path.join(SRC, "**", "*.*"), recursive=True):
        b = os.path.basename(f)
        if b[:6].isdigit() and b.lower().endswith((".mp3", ".wav")):
            src.setdefault(int(b.split("__")[0]), f)
    cache = {}
    for kind, items in MAP.items():
        for n, (sid, idx, semis) in enumerate(items):
            path = os.path.join(SRC, sid) if isinstance(sid, str) else src.get(sid, "")
            if not path or not os.path.exists(path):
                print("нет исходника %s — пропуск" % sid)
                continue
            if sid not in cache:
                whole = decode(path)
                cache[sid] = (whole, pieces(whole))
            whole, parts = cache[sid]
            y = shape(whole if idx is None else parts[idx], semis)
            name = "cry_%s%s.wav" % (kind, "" if n == 0 else "_v%d" % (n + 1))
            with wave.open(os.path.join(OUT, name), "wb") as w:
                w.setnchannels(1)
                w.setsampwidth(2)
                w.setframerate(RATE)
                w.writeframes((np.clip(y, -1, 1) * 32767).astype(np.int16).tobytes())
            print("%-20s %.2f c  <- %s кусок %s  %+d пт" % (name, len(y) / RATE, os.path.basename(str(sid)), "весь" if idx is None else idx, semis))


if __name__ == "__main__":
    main()

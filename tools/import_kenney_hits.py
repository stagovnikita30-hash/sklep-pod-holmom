"""Звуки попаданий из наборов Kenney (CC0) вместо синтеза tools/gen_hits.py.
Исходники: audio_src/cc0/kenney_dl_1122/<набор>/ (скачаны с kenney.nl 22.11.2026, лицензия CC0 — License.txt в наборе).
Запуск:  C:/UE/Tools/audiotools/venv/Scripts/python.exe tools/import_kenney_hits.py   (нужны miniaudio и numpy)
Пишет audio/sfx/<событие>.wav, _v2, _v3: моно 44,1 кГц, тишина по краям обрезана, пик −3 дБ.
Молнии и воды в наборах нет — hit_lightning и hit_water остаются из gen_hits.py.
"""
import glob, os, wave
import miniaudio
import numpy as np

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SRC = os.path.join(ROOT, "audio_src", "cc0", "kenney_dl_1122")
OUT = os.path.join(ROOT, "audio", "sfx")
SR = 44100

# событие → (шаблон файлов в наборах, сколько секунд максимум)
MAP = {
    "hit_physical": ("impact-sounds/**/impactPunch_medium_00[0-2].ogg", 0.6),
    "hit_stone": ("impact-sounds/**/impactMining_00[0-2].ogg", 0.8),
    "hit_wall": ("impact-sounds/**/impactSoft_heavy_00[0-2].ogg", 0.7),
    "hit_ice": ("impact-sounds/**/impactGlass_light_00[0-2].ogg", 0.8),
    "hit_fire": ("sci-fi-sounds/**/thrusterFire_00[0-2].ogg", 0.7),
    "explosion": ("sci-fi-sounds/**/explosionCrunch_00[0-2].ogg", 1.6),
    "miss": ("rpg-audio/**/knifeSlice*.ogg|rpg-audio/**/drawKnife3.ogg", 0.6),
}


def load(path):
    d = miniaudio.decode_file(path, output_format=miniaudio.SampleFormat.FLOAT32, nchannels=1, sample_rate=SR)
    return np.frombuffer(d.samples, dtype=np.float32).astype(np.float64)


def clean(x, max_sec):
    thr = np.abs(x).max() * 0.02
    idx = np.nonzero(np.abs(x) > thr)[0]
    if len(idx):
        x = x[max(0, idx[0] - int(0.005 * SR)): idx[-1] + int(0.03 * SR)]
    x = x[: int(max_sec * SR)]
    fade = min(len(x), int(0.02 * SR))
    x[-fade:] *= np.linspace(1, 0, fade)
    return x / max(1e-6, np.abs(x).max()) * 0.708   # −3 дБ


def save(name, x):
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())
    print("%-16s %.2f c" % (name, len(x) / SR))


def main():
    for ev, (pattern, max_sec) in MAP.items():
        files = []
        for pat in pattern.split("|"):
            files += sorted(glob.glob(os.path.join(SRC, pat), recursive=True))
        files = files[:3]
        assert len(files) == 3, (ev, files)
        for i, f in enumerate(files):
            save(ev if i == 0 else "%s_v%d" % (ev, i + 1), clean(load(f), max_sec))
            print("    ←", os.path.relpath(f, SRC))


if __name__ == "__main__":
    main()

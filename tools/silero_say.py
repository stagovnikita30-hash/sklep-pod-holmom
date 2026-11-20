"""Озвучка Silero TTS (локально, без сети). Вызывается из tools/gen_voices.py питоном с torch
(venv Hunyuan: C:\\UE\\Tools\\Hunyuan3D-2\\.venv\\Scripts\\python.exe).
Вход: путь к JSON со списком заданий [{"out": "...wav", "speaker": "eugene", "text": "...", "rate": 48000}].
Модель: C:\\UE\\Tools\\silero\\v5_6_ru.pt (или путь в переменной SILERO_MODEL).
Лицензия моделей Silero — CC BY-NC-SA 4.0 (см. docs/THIRD_PARTY.md).
"""
import json, os, sys, wave

MODEL = os.environ.get("SILERO_MODEL", r"C:\UE\Tools\silero\v5_6_ru.pt")


def main():
    import torch
    torch.set_num_threads(4)
    imp = torch.package.PackageImporter(MODEL)
    model = imp.load_pickle("tts_models", "model")
    model.to(torch.device("cpu"))
    jobs = json.load(open(sys.argv[1], encoding="utf-8"))
    for j in jobs:
        rate = int(j.get("rate", 48000))
        audio = model.apply_tts(text=j["text"], speaker=j["speaker"], sample_rate=rate)
        pcm = (audio.clamp(-1, 1) * 32767).short().numpy().tobytes()
        with wave.open(j["out"], "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(rate)
            w.writeframes(pcm)
        print("ok", os.path.basename(j["out"]))


if __name__ == "__main__":
    main()

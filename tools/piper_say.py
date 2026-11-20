"""Озвучка Piper (локально, без сети). Запускается питоном из C:\\UE\\Tools\\piper\\venv (pip install piper-tts).
Вход: JSON со списком заданий [{"out": "...wav", "voice": "denis"|"dmitri", "text": "...", "length": 1.0}].
Голоса: C:\\UE\\Tools\\piper\\voices\\ru_RU-<voice>-medium.onnx (или папка в переменной PIPER_VOICES).
Лицензии: denis — датасет CC0, база rdh CC0; dmitri — датасет CC0, база Hi-Fi TTS (CC BY 4.0, нужно указание
авторства). Движок piper-tts — GPL-3.0, в игру он не входит: в игре только записанные WAV (docs/THIRD_PARTY.md).
"""
import json, os, sys, wave

VOICES = os.environ.get("PIPER_VOICES", r"C:\UE\Tools\piper\voices")


def main():
    from piper import PiperVoice, SynthesisConfig
    jobs = json.load(open(sys.argv[1], encoding="utf-8"))
    cache = {}
    for j in jobs:
        v = j.get("voice", "denis")
        if v not in cache:
            cache[v] = PiperVoice.load(os.path.join(VOICES, "ru_RU-%s-medium.onnx" % v))
        cfg = SynthesisConfig(length_scale=float(j.get("length", 1.0)), noise_scale=0.5, noise_w_scale=0.333)
        with wave.open(j["out"], "wb") as w:
            cache[v].synthesize_wav(j["text"], w, syn_config=cfg)
        print("ok", os.path.basename(j["out"]))


if __name__ == "__main__":
    main()

"""Пробы голоса: одна фраза — несколько голосов Gemini TTS. Результат — build/voice_samples/<имя>.wav.
Запуск: python tools/voice_samples.py student
Профили проб — ниже, в SAMPLES. Ключ берётся из config/ai_secret.cfg и нигде не печатается.
"""
import os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_voices as gv

STUDENT_TAG = "young guy about 19, lively, a bit cocky, casual and natural, not theatrical"
STUDENT_TEXT = "Наставник? Вы тут? Так. Спокойно, справлюсь. Ай! Нормально, нормально. Получилось! В смысле — конечно, получилось."

SAMPLES = {
    "student": [
        ("student_1_Puck", STUDENT_TEXT, {"gemini": "Puck", "tag": STUDENT_TAG}),
        ("student_2_Fenrir", STUDENT_TEXT, {"gemini": "Fenrir", "tag": STUDENT_TAG}),
        ("student_3_Achird", STUDENT_TEXT, {"gemini": "Achird", "tag": STUDENT_TAG}),
        ("student_4_Umbriel", STUDENT_TEXT, {"gemini": "Umbriel", "tag": STUDENT_TAG}),
    ],
}


def main():
    group = sys.argv[1] if len(sys.argv) > 1 else "student"
    key = gv.gemini_key()
    if not key:
        print("Нет ключа Gemini в config/ai_secret.cfg")
        return 1
    out = os.path.join(gv.ROOT, "build", "voice_samples")
    os.makedirs(out, exist_ok=True)
    for name, text, prof in SAMPLES[group]:
        prof = dict(prof, gemini_model=gv.GEMINI_MODELS[0])
        got = gv.gemini_tts(text, prof, key)
        if got is None:
            print("%s: нет ответа (квота или сеть)" % name)
            continue
        print("%s: %.1f с" % (name, gv.finish(got[0], got[1], os.path.join(out, name + ".wav"))))
        time.sleep(21)  # у моделей 3.x около 3 запросов в минуту
    return 0


if __name__ == "__main__":
    sys.exit(main())

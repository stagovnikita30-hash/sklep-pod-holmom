"""Озвучка реплик героев: берёт data/enemies.json, data/summons.json и реакции из data/narration.json
и синтезирует каждую реплику голосом персонажа. Голос задаёт поле voice в данных:
  speaker  — pavel (мужской) или irina (женский): голоса Windows OneCore через WinRT (tools/winrt_say.ps1);
  pitch    — тон в процентах (SSML), только вниз или около нуля: писклявых голосов нет; длительность не меняется;
  rate     — темп в процентах (SSML);
  mad      — безумная манера: фразы чередуются шёпотом и криком;
  gemini, style — голос и «режиссура» для Gemini TTS (флаг --gemini, нужна квота);
  mute     — бессловесный: реплик и файлов нет (только звуки cry_*).
Мёртвые не говорят: реплик вида death нет и файлы для них не создаются.
Результат — audio/voice/<id>_<вид>_<номер>.wav (вид: hurt/taunt/spawn) и <id>_react_<номер>.wav (реакции).
Старые файлы, которых больше нет в данных, удаляются (вместе с .import).
Запуск:  python tools/gen_voices.py            (голоса Windows)
         python tools/gen_voices.py --gemini   (сначала Gemini TTS, при ошибке или 429 — голоса Windows)
Только стандартная библиотека Python и PowerShell.
"""
import array, base64, configparser, json, os, subprocess, sys, tempfile, urllib.request, wave

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "audio", "voice")
PS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "winrt_say.ps1")
GEMINI_MODEL = "gemini-2.5-flash-preview-tts"


def load(name):
    with open(os.path.join(ROOT, "data", name), encoding="utf-8") as f:
        return json.load(f)


def ssml(text, prof):
    """То же, что Voice.ssml в игре: тон и темп без ускорения; у безумных — шёпот и крик по фразам."""
    t = text.replace("&", " и ").replace("<", " ").replace(">", " ")
    pitch = int(prof.get("pitch", 0))
    rate = int(prof.get("rate", 0))
    if prof.get("mad"):
        parts, cur = [], ""
        for ch in t:
            cur += ch
            if ch in ",.!?…—":
                parts.append(cur)
                cur = ""
        if cur.strip():
            parts.append(cur)
        body = ""
        for i, p in enumerate(parts):
            if i % 2 == 0:
                body += '<prosody pitch="%d%%" rate="%d%%" volume="x-soft">%s</prosody><break time="120ms"/>' % (pitch - 6, rate + 22, p)
            else:
                body += '<prosody pitch="%d%%" rate="%d%%" volume="x-loud">%s</prosody><break time="80ms"/>' % (pitch + 10, rate - 8, p)
    else:
        body = '<prosody pitch="%d%%" rate="%d%%">%s</prosody>' % (pitch, rate, t)
    return '<speak version="1.0" xmlns="http://www.w3.org/2001/10/synthesis" xml:lang="ru-RU">%s</speak>' % body


def gemini_key():
    cfg = configparser.ConfigParser()
    try:
        cfg.read(os.path.join(ROOT, "config", "ai_secret.cfg"), encoding="utf-8")
        return cfg.get("gemini", "api_key").strip().strip('"')
    except Exception:
        return ""


def gemini_tts(text, prof, key):
    """PCM 24 кГц или None. Ключ не печатается никогда."""
    body = {
        "contents": [{"parts": [{"text": prof.get("style", "") + text}]}],
        "generationConfig": {"responseModalities": ["AUDIO"],
                             "speechConfig": {"voiceConfig": {"prebuiltVoiceConfig": {"voiceName": prof.get("gemini", "Charon")}}}},
    }
    req = urllib.request.Request(
        "https://generativelanguage.googleapis.com/v1beta/models/%s:generateContent" % GEMINI_MODEL,
        data=json.dumps(body).encode("utf-8"), headers={"Content-Type": "application/json", "x-goog-api-key": key})
    try:
        with urllib.request.urlopen(req, timeout=40) as r:
            data = json.loads(r.read().decode("utf-8"))
    except Exception as e:
        code = getattr(e, "code", "")
        print("  Gemini TTS: ошибка %s — дальше голоса Windows" % code)
        return None
    for p in data.get("candidates", [{}])[0].get("content", {}).get("parts", []):
        if "inlineData" in p:
            return array.array("h", base64.b64decode(p["inlineData"]["data"])), 24000
    return None


def finish(samples, rate, dst):
    """Обрезка тишины по краям и нормализация громкости; запись WAV 16 бит моно."""
    s = samples
    thr = max(1, int(max((abs(v) for v in s), default=1) * 0.03))
    first = next((i for i, v in enumerate(s) if abs(v) > thr), 0)
    last = len(s) - next((i for i, v in enumerate(reversed(s)) if abs(v) > thr), 0)
    pad = int(rate * 0.05)
    s = s[max(0, first - pad):min(len(s), last + pad)]
    peak = max(1, max(abs(v) for v in s)) if len(s) else 1
    k = 26000.0 / peak
    s = array.array("h", [int(v * k) for v in s])
    with wave.open(dst, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(s.tobytes())
    return len(s) / rate


def read_wav(path):
    with wave.open(path, "rb") as w:
        ch, rate, frames = w.getnchannels(), w.getframerate(), w.readframes(w.getnframes())
    s = array.array("h")
    s.frombytes(frames)
    if ch == 2:
        s = array.array("h", [(s[i] + s[i + 1]) // 2 for i in range(0, len(s) - 1, 2)])
    return s, rate


def collect():
    """Список (имя файла, текст, профиль голоса) по всем говорящим героям."""
    items = []
    reactions = load("narration.json").get("reactions", {})
    for src in ("enemies.json", "summons.json"):
        for key, d in load(src).items():
            if key.startswith("_") or not isinstance(d, dict):
                continue
            prof = d.get("voice", {})
            if prof.get("mute"):
                continue
            for kind, lines in d.get("lines", {}).items():
                if kind == "death":
                    continue
                for i, text in enumerate(lines):
                    items.append(("%s_%s_%d.wav" % (key, kind, i), text, prof))
            for i, text in enumerate(reactions.get(key, [])):
                items.append(("%s_react_%d.wav" % (key, i), text, prof))
    return items


def main():
    os.makedirs(OUT, exist_ok=True)
    items = collect()
    use_gemini = "--gemini" in sys.argv
    key = gemini_key() if use_gemini else ""
    tmp = tempfile.mkdtemp(prefix="voices_")
    jobs, rest = [], []
    for name, text, prof in items:
        dst = os.path.join(OUT, name)
        if key:
            got = gemini_tts(text, prof, key)
            if got is not None:
                print("%-34s %.2f c  (Gemini %s)" % (name, finish(got[0], got[1], dst), prof.get("gemini", "")))
                continue
            key = ""  # квота кончилась — остальное голосами Windows
        raw = os.path.join(tmp, name)
        who = "Irina" if prof.get("speaker") == "irina" else "Pavel"
        jobs.append({"out": raw, "voice": who, "ssml": ssml(text, prof)})
        rest.append((raw, dst, name, who))
    if jobs:
        jobs_path = os.path.join(tmp, "jobs.json")
        with open(jobs_path, "w", encoding="utf-8") as f:
            json.dump(jobs, f, ensure_ascii=False)
        r = subprocess.run(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", PS, jobs_path])
        if r.returncode == 3:
            print("Нет голоса Windows OneCore (Pavel/Irina, ru-RU). Установите русский речевой пакет.")
            sys.exit(3)
        for raw, dst, name, who in rest:
            s, rate = read_wav(raw)
            print("%-34s %.2f c  (%s)" % (name, finish(s, rate, dst), who))
    keep = {name for name, _, _ in items}
    for f in os.listdir(OUT):
        base = f[:-7] if f.endswith(".import") else f
        if base.endswith(".wav") and base not in keep:
            os.remove(os.path.join(OUT, f))
            print("удалён устаревший", f)


if __name__ == "__main__":
    main()

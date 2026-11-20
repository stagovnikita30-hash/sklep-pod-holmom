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
Старые файлы, которых больше нет в данных, только перечисляются — удаляет человек.
Запуск:  python tools/gen_voices.py            (голоса Windows)
         python tools/gen_voices.py --gemini   (сначала Gemini TTS, при ошибке или 429 — голоса Windows)
Только стандартная библиотека Python и PowerShell.
"""
import array, base64, configparser, json, os, subprocess, sys, tempfile, time, urllib.request, wave

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "audio", "voice")
PS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "winrt_say.ps1")
# По очереди: если у модели кончилась квота (429), пробуем следующую. Новые модели отдают WAV, старые — сырой PCM 24 кГц.
# Записи делаются ОДНОЙ моделью (первой), чтобы голос персонажа не менялся от реплики к реплике.
# Поле voice.gemini_model у персонажа может выбрать другую. Порядок тот же, что в src/autoload/voice.gd.
GEMINI_MODELS = ["gemini-3.1-flash-tts-preview", "gemini-3.8-flash-tts", "gemini-3.8-flash-lite-tts"]
_dead_models = set()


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


def _pcm_from_part(inline):
    """(samples, rate) из inlineData: WAV с заголовком или сырой l16."""
    raw = base64.b64decode(inline["data"])
    mime = inline.get("mimeType", "")
    if raw[:4] == b"RIFF":
        import io as _io
        with wave.open(_io.BytesIO(raw), "rb") as w:
            ch, rate, frames = w.getnchannels(), w.getframerate(), w.readframes(w.getnframes())
        s = array.array("h")
        s.frombytes(frames)
        if ch == 2:
            s = array.array("h", [(s[i] + s[i + 1]) // 2 for i in range(0, len(s) - 1, 2)])
        return s, rate
    rate = 24000
    if "rate=" in mime:
        try:
            rate = int(mime.split("rate=")[1].split(";")[0])
        except ValueError:
            pass
    s = array.array("h")
    s.frombytes(raw[: len(raw) // 2 * 2])
    return s, rate


def gemini_model(prof):
    return prof.get("gemini_model", GEMINI_MODELS[0])


def gemini_tts(text, prof, key, fallback=False):
    """(samples, rate) или None. Ключ не печатается никогда. Без fallback — только модель персонажа:
    кончилась квота — None (запишем завтра той же моделью). fallback=True — пробы голосов, любая модель."""
    models = GEMINI_MODELS if fallback else [gemini_model(prof)]
    for model in models:
        if model in _dead_models:
            continue
        got = _gemini_tts_model(model, text, prof, key)
        if got == "quota":
            _dead_models.add(model)
            continue
        return got
    return None


def _gemini_tts_model(model, text, prof, key):
    # Модели 3.x читают вслух длинную «режиссуру» перед текстом, но понимают короткую метку в квадратных скобках.
    if model.startswith("gemini-2.5"):
        spoken = prof.get("style", "") + text
    else:
        spoken = ("[%s] " % prof["tag"] if prof.get("tag") else "") + text
    body = {
        "contents": [{"parts": [{"text": spoken}]}],
        "generationConfig": {"responseModalities": ["AUDIO"],
                             "speechConfig": {"voiceConfig": {"prebuiltVoiceConfig": {"voiceName": prof.get("gemini", "Charon")}}}},
    }
    req = urllib.request.Request(
        "https://generativelanguage.googleapis.com/v1beta/models/%s:generateContent" % model,
        data=json.dumps(body).encode("utf-8"), headers={"Content-Type": "application/json", "x-goog-api-key": key})
    try:
        with urllib.request.urlopen(req, timeout=40) as r:
            data = json.loads(r.read().decode("utf-8"))
    except Exception as e:
        code = getattr(e, "code", "")
        print("  Gemini TTS %s: ошибка %s" % (model, code))
        return "quota" if code in (429, 404) else None
    for p in data.get("candidates", [{}])[0].get("content", {}).get("parts", []):
        if "inlineData" in p:
            return _pcm_from_part(p["inlineData"])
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


PIPER_PY = os.environ.get("PIPER_PY", r"C:\UE\Tools\piper\venv\Scripts\python.exe")
PIPER_SAY = os.path.join(os.path.dirname(os.path.abspath(__file__)), "piper_say.py")
SILERO_PY = os.environ.get("SILERO_PY", r"C:\UE\Tools\Hunyuan3D-2\.venv\Scripts\python.exe")
SILERO_SAY = os.path.join(os.path.dirname(os.path.abspath(__file__)), "silero_say.py")
MANIFEST = os.path.join(OUT, "manifest.json")


def collect():
    """Список (имя файла, текст, профиль голоса) по всем говорящим: враги, помощники, Ученик."""
    items = []
    narr = load("narration.json")
    reactions = narr.get("reactions", {})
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
    st = narr.get("student", {})
    sprof = dict(st.get("voice", {}))
    sprof.setdefault("engine", "gemini")
    for kind, lines in st.get("lines", {}).items():
        for i, text in enumerate(lines):
            items.append(("player_%s_%d.wav" % (kind, i), text, sprof))
    # катсцены: Мастер говорит голосом Эха (это Ольгерд), Ученик — своим, боссы — своими; записки не озвучиваются
    defs = dict(load("enemies.json"))
    defs.update(load("summons.json"))
    for scene, sd in load("cutscenes.json").items():
        if scene.startswith("_"):
            continue
        for i, f in enumerate(sd.get("frames", [])):
            if f.get("kind") == "note" or not f.get("text"):
                continue
            who = f.get("speaker", "master")
            prof = sprof if who == "player" else defs.get("echo" if who == "master" else who, {}).get("voice", {})
            if prof and not prof.get("mute"):
                items.append(("cs_%s_%d.wav" % (scene, i), f["text"], prof))
    return items


def signature(text, prof):
    """Что определяет запись: если поменялся текст или голос — файл пишется заново."""
    eng = prof.get("engine", "winrt")
    if eng == "gemini":
        return json.dumps([text, eng, prof.get("gemini"), prof.get("tag"), gemini_model(prof)], ensure_ascii=False)
    keys = {"silero": ["silero", "speed"], "piper": ["piper", "length", "speed"]}.get(eng, ["speaker", "pitch", "rate", "mad"])
    return json.dumps([text, eng] + [prof.get(k) for k in keys], ensure_ascii=False)


def main():
    """Ключи: --only=id1,id2 (только эти персонажи; player — Ученик), --engine=gemini|silero|winrt,
    --force (переписать даже готовые), --dry (только показать план). Готовые файлы с тем же текстом и голосом
    пропускаются — квоту Gemini можно тратить порциями по дням. Лишние файлы НЕ удаляются, только перечисляются."""
    os.makedirs(OUT, exist_ok=True)
    only = set()
    want_engine = ""
    for a in sys.argv[1:]:
        if a.startswith("--only="):
            only = set(a[7:].split(","))
        elif a.startswith("--engine="):
            want_engine = a[9:]
    force = "--force" in sys.argv
    dry = "--dry" in sys.argv
    manifest = {}
    if os.path.exists(MANIFEST):
        manifest = json.load(open(MANIFEST, encoding="utf-8"))
    items = collect()
    todo = []
    for name, text, prof in items:
        who = name.rsplit("_", 2)[0]
        eng = prof.get("engine", "winrt")
        if only and who not in only:
            continue
        if want_engine and eng != want_engine:
            continue
        sig = signature(text, prof)
        if not force and manifest.get(name) == sig and os.path.exists(os.path.join(OUT, name)):
            continue
        todo.append((name, text, prof, eng, sig))
    print("к записи: %d (gemini %d, piper %d, silero %d, windows %d)" % (len(todo), sum(t[3] == "gemini" for t in todo),
          sum(t[3] == "piper" for t in todo), sum(t[3] == "silero" for t in todo), sum(t[3] not in ("gemini", "piper", "silero") for t in todo)))
    if dry:
        for t in todo:
            print("  %-30s %-7s %s" % (t[0], t[3], t[1]))
        return
    tmp = tempfile.mkdtemp(prefix="voices_")

    def done(name, sig, secs, how):
        manifest[name] = sig
        with open(MANIFEST, "w", encoding="utf-8") as f:
            json.dump(manifest, f, ensure_ascii=False, indent=1, sort_keys=True)
        print("%-30s %.2f c  (%s)" % (name, secs, how))

    # 1) Silero — пачкой, локально
    sil = [t for t in todo if t[3] == "silero"]
    if sil:
        jobs = [{"out": os.path.join(tmp, t[0]), "speaker": t[2].get("silero", "aidar"), "text": t[1], "rate": 48000} for t in sil]
        jp = os.path.join(tmp, "silero.json")
        json.dump(jobs, open(jp, "w", encoding="utf-8"), ensure_ascii=False)
        r = subprocess.run([SILERO_PY, "-I", SILERO_SAY, jp])
        if r.returncode != 0:
            print("Silero не отработал (код %d) — эти реплики пропущены" % r.returncode)
        for name, text, prof, eng, sig in sil:
            raw = os.path.join(tmp, name)
            if os.path.exists(raw):
                smp, rate = read_wav(raw)
                # множитель speed: запись проигрывается быстрее/медленнее — голос выше/ниже (гоблин, огр)
                done(name, sig, finish(smp, int(rate * float(prof.get("speed", 1.0))), os.path.join(OUT, name)), "Silero %s" % prof.get("silero"))
    # 1б) Piper — пачкой, локально (голоса denis CC0 и dmitri CC0/CC BY — подходят для джема)
    pip = [t for t in todo if t[3] == "piper"]
    if pip:
        jobs = [{"out": os.path.join(tmp, t[0]), "voice": t[2].get("piper", "dmitri"), "text": t[1], "length": float(t[2].get("length", 1.0))} for t in pip]
        jp = os.path.join(tmp, "piper.json")
        json.dump(jobs, open(jp, "w", encoding="utf-8"), ensure_ascii=False)
        r = subprocess.run([PIPER_PY, "-I", PIPER_SAY, jp])
        if r.returncode != 0:
            print("Piper не отработал (код %d) — эти реплики пропущены" % r.returncode)
        for name, text, prof, eng, sig in pip:
            raw = os.path.join(tmp, name)
            if os.path.exists(raw):
                smp, rate = read_wav(raw)
                done(name, sig, finish(smp, int(rate * float(prof.get("speed", 1.0))), os.path.join(OUT, name)), "Piper %s" % prof.get("piper"))
    # 2) Gemini — по одной, с паузой (около 3 запросов в минуту); квота кончилась — остальное в следующий раз
    gem = [t for t in todo if t[3] == "gemini"]
    key = gemini_key() if gem else ""
    if gem and not key:
        print("Нет ключа Gemini — реплики Gemini пропущены")
    for n, (name, text, prof, eng, sig) in enumerate(gem if key else []):
        got = gemini_tts(text, prof, key)
        if got is None:
            print("Gemini не отвечает (квота?) — осталось %d реплик, запусти позже" % (len(gem) - n))
            break
        done(name, sig, finish(got[0], got[1], os.path.join(OUT, name)), "Gemini %s · %s" % (prof.get("gemini"), gemini_model(prof)))
        time.sleep(21)
    # 3) Голоса Windows — для профилей без движка
    win = [t for t in todo if t[3] not in ("gemini", "silero", "piper")]
    if win:
        jobs, rest = [], []
        for name, text, prof, eng, sig in win:
            raw = os.path.join(tmp, name)
            who = "Irina" if prof.get("speaker") == "irina" else "Pavel"
            jobs.append({"out": raw, "voice": who, "ssml": ssml(text, prof)})
            rest.append((raw, name, who, sig))
        jp = os.path.join(tmp, "jobs.json")
        json.dump(jobs, open(jp, "w", encoding="utf-8"), ensure_ascii=False)
        r = subprocess.run(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", PS, jp])
        if r.returncode == 3:
            print("Нет голоса Windows OneCore (Pavel/Irina, ru-RU).")
        for raw, name, who, sig in rest:
            if os.path.exists(raw):
                smp, rate = read_wav(raw)
                done(name, sig, finish(smp, rate, os.path.join(OUT, name)), who)
    keep = {name for name, _, _ in items}
    stale = [f for f in os.listdir(OUT) if f.endswith(".wav") and f not in keep]
    if stale:
        print("лишние файлы (не удалены, реши сам): " + ", ".join(sorted(stale)))


if __name__ == "__main__":
    main()

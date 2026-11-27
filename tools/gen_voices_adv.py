"""Озвучка «Склепа под холмом» голосами Gemini TTS (бесплатный уровень ключа команды).
Что пишется:
  - реплики разговоров из dialogue/*.dtl («Имя: текст», без {переменных}) → audio/voice/v_<md5(имя|текст)[:12]>.wav
    (игра находит файл по той же формуле: VoiceLines.line_path);
  - реплики боссов из data/combat.json (intro_line, rage_line, defeat_line; говорит name босса) — так же v_<…>.wav;
  - новые выкрики врагов (data/voices.json → barks) → audio/voice/<тип>_<вид>.wav;
  - готовые записи Словоплёта (data/voices.json → reuse) копируются как есть — только подходящие по сюжету.
Голос и манера персонажа — data/voices.json (speakers). Один персонаж — одна модель, чтобы голос не менялся.
Готовое с тем же текстом, голосом, манерой и моделью пропускается (audio/voice/manifest.json).
Кончилась суточная квота (ошибка 429) — остальное ждёт следующего запуска.
Запуск:  python -I tools/gen_voices_adv.py [--dry] [--limit N]
Ключи — config/ai_secret.cfg: [gemini] api_key, второй аккаунт — [gemini2] api_key и т. д. Не печатаются и не попадают в сборку.
"""
import array, base64, configparser, hashlib, io, json, os, re, shutil, sys, time, urllib.request, wave

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "audio", "voice")
SLOVO = os.path.normpath(os.path.join(ROOT, "..", "slovoplet", "audio", "voice"))
MANIFEST = os.path.join(OUT, "manifest.json")
TEXT_RE = re.compile(r'^(?:"(?P<qn>[^"]+)"|(?P<n>[^(:\s"]+))\s*(?:\((?P<p>[^)]*)\))?\s*:\s*(?P<text>.*)$')


def load(rel):
    with io.open(os.path.join(ROOT, rel), encoding="utf-8") as f:
        return json.load(f)


def line_file(speaker, text):
    """Та же формула, что VoiceLines.line_path в игре."""
    return "v_%s.wav" % hashlib.md5((speaker + "|" + text).encode("utf-8")).hexdigest()[:12]


def dtl_lines():
    """(говорящий, текст) из разговоров — как их разбирает Dtl в игре: строки «Имя: текст» вне команд."""
    out = []
    d = os.path.join(ROOT, "dialogue")
    for fn in sorted(os.listdir(d)):
        if not fn.endswith(".dtl"):
            continue
        for raw in io.open(os.path.join(d, fn), encoding="utf-8"):
            s = raw.strip()
            if not s or s.startswith(("#", "if ", "elif ", "else", "set ", "[", "- ")):
                continue
            m = TEXT_RE.match(s)
            if not m:
                continue
            who = m.group("qn") or m.group("n")
            text = m.group("text").strip().replace("\\:", ":")
            if "{" in text or not text:
                continue                                    # с переменными (монеты, травы) — только текстом
            out.append((who, text))
    return out


def collect():
    cfg = load("data/voices.json")
    model = cfg.get("model", "gemini-3.8-flash-tts")
    speakers = cfg["speakers"]
    items = []                                              # (файл, текст, профиль)
    for who, text in dtl_lines():
        if who in speakers:
            items.append((line_file(who, text), text, dict({"model": model}, **speakers[who], who=who)))
        else:
            print("  нет голоса для «%s» — пропуск" % who)
    for kind, d in load("data/combat.json")["enemies"].items():
        who = str(d.get("name", kind))
        for key in ("intro_line", "rage_line", "defeat_line"):
            if d.get(key) and who in speakers:
                items.insert(0, (line_file(who, d[key]), d[key], dict({"model": model}, **speakers[who], who=who)))
    for nm, b in cfg.get("barks", {}).items():
        items.append((nm + ".wav", b["text"], {"voice": b["voice"], "tag": b.get("tag", ""), "model": b.get("model", model), "who": nm}))
    # порядок по важности: боссы и жители раньше выкриков
    return items, cfg.get("reuse", {})


def gemini_keys():
    """Ключи всех аккаунтов: разделы [gemini], [gemini2], [gemini3]… в config/ai_secret.cfg (у каждого аккаунта свой лимит)."""
    c = configparser.ConfigParser()
    keys = []
    try:
        c.read(os.path.join(ROOT, "config", "ai_secret.cfg"), encoding="utf-8")
    except Exception:
        return keys
    for sec in sorted(c.sections(), key=lambda s: (len(s), s)):
        if sec.startswith("gemini") and c.has_option(sec, "api_key"):
            k = c.get(sec, "api_key").strip().strip('"')
            if k and k not in keys:
                keys.append(k)
    return keys


def _pcm(inline):
    raw = base64.b64decode(inline["data"])
    if raw[:4] == b"RIFF":
        with wave.open(io.BytesIO(raw), "rb") as w:
            ch, rate, frames = w.getnchannels(), w.getframerate(), w.readframes(w.getnframes())
        s = array.array("h")
        s.frombytes(frames)
        if ch == 2:
            s = array.array("h", [(s[i] + s[i + 1]) // 2 for i in range(0, len(s) - 1, 2)])
        return s, rate
    rate = 24000
    mime = inline.get("mimeType", "")
    if "rate=" in mime:
        try:
            rate = int(mime.split("rate=")[1].split(";")[0])
        except ValueError:
            pass
    s = array.array("h")
    s.frombytes(raw[: len(raw) // 2 * 2])
    return s, rate


def tts(text, prof, key, with_tag=True):
    """(samples, rate), "quota" или None. Модели 3.x понимают короткую метку манеры в квадратных скобках."""
    if prof["model"].startswith("gemini-2.5"):
        spoken = (prof.get("style", "") if with_tag else "") + text      # модели 2.5 понимают «Say …: текст»
    else:
        spoken = ("[%s] " % prof["tag"] if with_tag and prof.get("tag") else "") + text
    body = {"contents": [{"parts": [{"text": spoken}]}],
            "generationConfig": {"responseModalities": ["AUDIO"],
                                 "speechConfig": {"voiceConfig": {"prebuiltVoiceConfig": {"voiceName": prof["voice"]}}}}}
    req = urllib.request.Request(
        "https://generativelanguage.googleapis.com/v1beta/models/%s:generateContent" % prof["model"],
        data=json.dumps(body).encode("utf-8"), headers={"Content-Type": "application/json", "x-goog-api-key": key})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            data = json.loads(r.read().decode("utf-8"))
    except Exception as e:
        code = getattr(e, "code", "")
        print("  Gemini %s: ошибка %s" % (prof["model"], code))
        if code in (400, 401, 403):
            return "bad"                                   # ключ не принят (отключён или чужой) — другой аккаунт
        return "quota" if code in (429, 404) else None
    for p in data.get("candidates", [{}])[0].get("content", {}).get("parts", []):
        if "inlineData" in p:
            return _pcm(p["inlineData"])
    return None


def finish(samples, rate, dst):
    """Обрезка тишины по краям, громкость к одному уровню, WAV 16 бит моно."""
    s = samples
    thr = max(1, int(max((abs(v) for v in s), default=1) * 0.03))
    first = next((i for i, v in enumerate(s) if abs(v) > thr), 0)
    last = len(s) - next((i for i, v in enumerate(reversed(s)) if abs(v) > thr), 0)
    pad = int(rate * 0.06)
    s = s[max(0, first - pad):min(len(s), last + pad)]
    peak = max(1, max(abs(v) for v in s)) if len(s) else 1
    k = 24000.0 / peak
    s = array.array("h", [int(v * k) for v in s])
    with wave.open(dst, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(s.tobytes())
    return len(s) / float(rate)


def main():
    dry = "--dry" in sys.argv
    limit = 999
    if "--limit" in sys.argv:
        limit = int(sys.argv[sys.argv.index("--limit") + 1])
    os.makedirs(OUT, exist_ok=True)
    man = {}
    if os.path.exists(MANIFEST):
        man = json.load(io.open(MANIFEST, encoding="utf-8"))
    items, reuse = collect()
    # 1) готовые записи Словоплёта
    copied = 0
    for nm, src in reuse.items():
        dst = os.path.join(OUT, nm + ".wav")
        sp = os.path.join(SLOVO, src)
        if os.path.exists(dst) or not os.path.exists(sp):
            continue
        if not dry:
            shutil.copyfile(sp, dst)
            man[nm + ".wav"] = ["slovoplet", src]
        copied += 1
    # 2) новые записи
    todo = []
    for fn, text, prof in items:
        sig = [text, prof["voice"], prof.get("style", prof.get("tag", "")), prof["model"]]
        if os.path.exists(os.path.join(OUT, fn)) and man.get(fn) == sig:
            continue
        todo.append((fn, text, prof, sig))
    print("готовых из Словоплёта скопировано: %d; новых к записи: %d (всего реплик %d)" % (copied, len(todo), len(items)))
    if dry:
        for fn, text, prof, _ in todo:
            print("  %-22s %-12s %s" % (fn, prof["who"][:12], text))
        return
    keys = gemini_keys()
    if not keys:
        print("нет ключа Gemini в config/ai_secret.cfg — записи нет")
        json.dump(man, io.open(MANIFEST, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
        return
    print("аккаунтов Gemini: %d" % len(keys))
    done = 0
    dead = set()               # (модель, номер аккаунта) — у этого аккаунта лимит модели на сегодня кончился
    bad_keys = set()           # номера аккаунтов, чей ключ не принят
    for fn, text, prof, sig in todo:
        if done >= limit:
            break
        got = "quota"
        key = ""
        for ki, k in enumerate(keys):
            if (prof["model"], ki) in dead or ki in bad_keys:
                continue
            key = k
            got = tts(text, prof, k)
            if got == "bad":
                print("  ключ аккаунта %d не принят — дальше без него" % (ki + 1))
                bad_keys.add(ki)
                got = "quota"
                continue
            if got == "quota":
                # 429 бывает и «слишком часто в минуту»: подождать и повторить; второй отказ подряд — суточный лимит
                print("  %s (аккаунт %d): подождать минуту…" % (prof["model"], ki + 1))
                time.sleep(65)
                got = tts(text, prof, k)
            if got == "quota":
                print("квота %s у аккаунта %d на сегодня кончилась" % (prof["model"], ki + 1))
                dead.add((prof["model"], ki))
                continue
            break
        if got == "quota" or got is None:
            continue
        dur = finish(got[0], got[1], os.path.join(OUT, fn))
        # модель иногда читает метку манеры вслух — запись выходит слишком длинной: повтор без метки
        # (у моделей 2.5 «режиссура» — указание, вслух не читается; медленные реплики с «…» длинные сами по себе)
        if not prof["model"].startswith("gemini-2.5") and dur > 3.5 + len(text) * 0.14:
            print("  %s: %.1f c — похоже, прочитана метка, повтор без неё" % (fn, dur))
            got = tts(text, prof, key, with_tag=False)
            if got in ("quota", None):
                os.remove(os.path.join(OUT, fn))
                continue
            dur = finish(got[0], got[1], os.path.join(OUT, fn))
        man[fn] = sig
        done += 1
        print("%-22s %5.2f c  %s: %s" % (fn, dur, prof["who"][:14], text[:60]))
        json.dump(man, io.open(MANIFEST, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    json.dump(man, io.open(MANIFEST, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    left = len(todo) - done
    print("записано: %d, осталось: %d" % (done, left))


if __name__ == "__main__":
    main()

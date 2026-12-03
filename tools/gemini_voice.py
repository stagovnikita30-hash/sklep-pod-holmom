"""Озвучка через Gemini TTS — пакетная запись реплик игры в audio/voice/*.wav.

Откуда берутся реплики (всё сразу, без ручного списка):
  dtl      — разговоры dialogue/*.dtl, строки «Имя: текст» (строки с {переменными} — только текстом, без голоса);
  boss     — data/combat.json: intro_line, rage_line, defeat_line боссов (говорит name босса);
  companion— data/companions.json: короткие реплики спутников (barks);
  bark     — data/voices.json → barks: выкрики врагов → audio/voice/<тип>_<вид>.wav;
  lines    — data/dialogue/lines.json: таблица сюжетных реплик (StoryDirector); approved: false пропускаются;
  file     — свой список: --from путь.csv | путь.json (колонки speaker,text[,emotion][,id][,file]).
Имя файла — та же формула, что в игре (VoiceLines.line_path): v_<md5("говорящий|текст")[:12]>.wav.
Голос, манера и модель — data/voices.json → speakers (один персонаж — одна модель, чтобы голос не менялся).

Бережность к готовой озвучке:
  - файл уже есть — НЕ перезаписывается никогда без --force;
  - --force перезаписывает только выбранное фильтрами (--only/--speaker/--source) и спрашивает подтверждение
    (без вопроса — --yes); старый файл сначала копируется в audio_src/voice_backup/<дата>/ (в сборку не попадает);
  - запись идёт во временный файл и только потом заменяет итоговый.
После записи обновляются audio/voice/manifest.json (тот же формат, что у tools/gen_voices_adv.py),
audio/voice/index.json (кто, что, откуда, модель, дата) и поле voice в data/dialogue/lines.json.

Ключ: только переменная окружения GEMINI_API_KEY (в коде и в файлах ключей нет). Несколько аккаунтов — ключи
через запятую: у каждого своя дневная квота, инструмент переходит к следующему, когда у текущего она кончилась.
  PowerShell на один сеанс:  $env:GEMINI_API_KEY = "ключ"
  навсегда для пользователя: setx GEMINI_API_KEY "ключ"   (потом открыть новое окно терминала)

Примеры:
  python -I tools/gemini_voice.py --report                 # что записано, что ждёт, что устарело (без ключа)
  python -I tools/gemini_voice.py --dry-run                # что будет записано (без ключа)
  python -I tools/gemini_voice.py --limit 10               # записать до 10 реплик
  python -I tools/gemini_voice.py --speaker "Староста"     # только один персонаж
  python -I tools/gemini_voice.py --source lines --include-unapproved
  python -I tools/gemini_voice.py --only v_71dace6c25ec.wav --force   # перезаписать одну (с резервной копией)
  python -I tools/gemini_voice.py --export-csv build/voice_script.csv # сценарий озвучки таблицей
  python -I tools/gemini_voice.py --godot-import           # после записи — импорт в Godot
Коды выхода: 0 — всё сделано; 1 — нет ключа или ключ не принят; 2 — часть осталась (квота, ошибки); 3 — неверные параметры.
"""
import argparse, array, base64, csv, datetime, hashlib, io, json, os, re, shutil, subprocess, sys, time, urllib.error, urllib.request, wave

try:
    sys.stdout.reconfigure(encoding="utf-8")
    sys.stderr.reconfigure(encoding="utf-8")
except Exception:
    pass

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
OUT = os.path.join(ROOT, "audio", "voice")
BACKUP = os.path.join(ROOT, "audio_src", "voice_backup")
LINES = os.path.join(ROOT, "data", "dialogue", "lines.json")
API = "https://generativelanguage.googleapis.com/v1beta/models/%s:generateContent"
DEFAULT_MODEL = "gemini-3.8-flash-tts"
TEXT_RE = re.compile(r'^(?:"(?P<qn>[^"]+)"|(?P<n>[^(:\s"]+))\s*(?:\((?P<p>[^)]*)\))?\s*:\s*(?P<text>.*)$')
EMOTION_EN = {"calm": "", "angry": "angry", "scared": "frightened", "sad": "sad", "surprised": "surprised",
              "happy": "glad", "hurt": "in pain", "whisper": "whispering"}
GODOT_DEFAULT = os.path.normpath(os.path.join(ROOT, "..", "_godot", "Godot_v4.7.2-stable_win64_console.exe"))


class KeyError_(Exception):
    """Ключ не принят — дальше писать бессмысленно."""


# ---------------------------------------------------------------- сбор реплик

def load(rel):
    with io.open(os.path.join(ROOT, rel), encoding="utf-8") as f:
        return json.load(f)


def line_file(speaker, text):
    """Та же формула, что VoiceLines.line_path в игре."""
    return "v_%s.wav" % hashlib.md5((speaker + "|" + text).encode("utf-8")).hexdigest()[:12]


def dtl_lines():
    """(файл, говорящий, текст, эмоция) из разговоров — как их разбирает Dtl в игре."""
    out = []
    d = os.path.join(ROOT, "dialogue")
    for fn in sorted(os.listdir(d)):
        if not fn.endswith(".dtl"):
            continue
        for raw in io.open(os.path.join(d, fn), encoding="utf-8"):
            s = raw.strip()
            if not s or s.startswith(("#", "if ", "elif ", "else", "set ", "[", "- ", "label ", "jump ", "join ", "leave ", "update ")):
                continue
            m = TEXT_RE.match(s)
            if not m:
                continue
            who = m.group("qn") or m.group("n")
            text = m.group("text").strip().replace("\\:", ":")
            if "{" in text or not text:
                continue
            out.append((fn, who, text, (m.group("p") or "").strip()))
    return out


def read_from(path):
    """Свой список реплик: CSV (заголовок speaker,text[,emotion][,id][,file]) или JSON (список словарей / {id: {...}})."""
    rows = []
    if path.lower().endswith(".csv"):
        with io.open(path, encoding="utf-8-sig", newline="") as f:
            for r in csv.DictReader(f):
                rows.append({k.strip(): (v or "").strip() for k, v in r.items() if k})
    else:
        data = json.load(io.open(path, encoding="utf-8"))
        if isinstance(data, dict):
            for k, v in data.items():
                if not k.startswith("_") and isinstance(v, dict):
                    rows.append(dict(v, id=v.get("id", k)))
        else:
            rows = [r for r in data if isinstance(r, dict)]
    return rows


def text_of(v):
    if isinstance(v, dict):
        return str(v.get("ru") or next((x for x in v.values() if x), ""))
    return str(v)


def collect(args, cfg):
    """Все реплики: [{file, speaker, text, emotion, source, id, approved, prof}] без повторов по файлу.
    Возвращает (items, без_голоса[(говорящий, источник)])."""
    model = cfg.get("model", DEFAULT_MODEL)
    speakers = cfg.get("speakers", {})
    items, seen, missing = [], {}, []

    def prof_for(who):
        sp = speakers.get(who)
        if sp is None:
            return None
        p = dict({"model": model}, **sp)
        p["who"] = who
        return p

    def add(file, who, text, emotion, source, lid="", approved=True, prof=None):
        prof = prof or prof_for(who)
        if prof is None:
            missing.append((who, source))
            return
        if file in seen:
            return
        it = {"file": file, "speaker": who, "text": text, "emotion": emotion or "", "source": source,
              "id": lid, "approved": approved, "prof": prof}
        seen[file] = it
        items.append(it)

    for kind, d in load("data/combat.json").get("enemies", {}).items():
        who = str(d.get("name", kind))
        for key in ("intro_line", "rage_line", "defeat_line"):
            if d.get(key):
                add(line_file(who, d[key]), who, d[key], "angry", "boss:%s.%s" % (kind, key))
    for fn, who, text, emo in dtl_lines():
        add(line_file(who, text), who, text, emo, "dtl:" + fn)
    for cid, c in load("data/companions.json").items():
        if cid.startswith("_"):
            continue
        who = str(c.get("name", cid))
        for why, lst in c.get("barks", {}).items():
            for text in lst:
                add(line_file(who, text), who, text, "", "companion:%s.%s" % (cid, why))
    for nm, b in cfg.get("barks", {}).items():
        add(nm + ".wav", nm, b["text"], "", "bark:" + nm, prof={"voice": b["voice"], "tag": b.get("tag", ""),
                                                               "model": b.get("model", model), "who": nm})
    if os.path.exists(LINES):
        for lid, l in load("data/dialogue/lines.json").items():
            if lid.startswith("_") or not isinstance(l, dict):
                continue
            who, text = str(l.get("speaker", "")), text_of(l.get("text", ""))
            if not text or "{" in text:
                continue
            fn = os.path.basename(str(l["voice"])) if l.get("voice") else line_file(who, text)
            add(fn, who, text, str(l.get("emotion", "")), "lines:" + lid, lid, bool(l.get("approved", True)))
    for path in args.from_files or []:
        for r in read_from(path):
            who, text = r.get("speaker", ""), r.get("text", "")
            if not who or not text:
                continue
            fn = r.get("file") or line_file(who, text)
            add(fn, who, text, r.get("emotion", ""), "file:" + os.path.basename(path), r.get("id", ""))
    return items, missing


def signature(prof, text):
    """Подпись записи — как у gen_voices_adv.py, чтобы оба инструмента одинаково понимали «готово»."""
    return [text, prof["voice"], prof.get("style", prof.get("tag", "")), prof["model"]]


def status(it, man):
    path = os.path.join(OUT, it["file"])
    if os.path.exists(path):
        sig = man.get(it["file"])
        if sig is None or not isinstance(sig, list) or sig[:1] == ["slovoplet"] or sig == signature(it["prof"], it["text"]):
            return "ready"
        return "stale"            # записано другим голосом/моделью — не трогаем без --force
    if not it["approved"]:
        return "unapproved"
    return "todo"


def select(items, args):
    out = []
    for it in items:
        if args.speaker and it["speaker"] not in args.speaker:
            continue
        if args.source and not any(it["source"].startswith(s) for s in args.source):
            continue
        if args.only and not (it["file"] in args.only or it["id"] in args.only or os.path.splitext(it["file"])[0] in args.only):
            continue
        out.append(it)
    return out


# ---------------------------------------------------------------- запрос к Gemini

def style_text(text, prof, emotion, with_tag=True):
    """Что отправить модели: модели 2.5 понимают «Say …: текст», модели 3.x — короткую метку манеры в [скобках]."""
    emo = EMOTION_EN.get((emotion or "").lower(), "")
    if prof["model"].startswith("gemini-2.5"):
        lead = prof.get("style", "") if with_tag else ""
        if with_tag and emo:
            lead = (lead.rstrip().rstrip(":") + ", sounding %s: " % emo) if lead else "Say it %s: " % emo
        return lead + text
    tag = prof.get("tag", "") if with_tag else ""
    if with_tag and emo:
        tag = (tag + ", " + emo) if tag else emo
    return ("[%s] " % tag if tag else "") + text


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


class Gemini:
    """Запросы с повторами: 429 — ждать и повторить, суточный лимит — модель выключается до завтра;
    5xx и обрыв сети — пауза и повтор; 401/403 — ключ не принят (стоп); 404 — модели нет."""

    def __init__(self, keys, args):
        self.keys = keys if isinstance(keys, list) else [keys]
        self.args = args
        self.dead = {}          # модель → причина (quota / missing): у всех ключей
        self.spent = set()      # (модель, № ключа) — у этого аккаунта дневная квота модели кончилась
        self.bad = set()        # № ключей, которые Gemini не принял
        self.key = self.keys[0]
        self.calls = 0
        self._last = 0.0

    def speak(self, spoken, prof):
        """(samples, rate) или None. Ключи по очереди: кончилась квота или ключ не принят — следующий аккаунт."""
        model = prof["model"]
        for ki in range(len(self.keys)):
            if model in self.dead:
                return None
            if ki in self.bad or (model, ki) in self.spent:
                continue
            self.key = self.keys[ki]
            got = self._speak_key(spoken, prof, ki)
            if got != "next":
                return got
        if model not in self.dead:
            if len(self.bad) == len(self.keys):
                raise KeyError_("Gemini не принял ни один ключ. Проверь GEMINI_API_KEY.")
            self.dead[model] = "quota"
            print("  у всех аккаунтов кончилась квота %s — остальное в следующий запуск" % model)
        return None

    def _post(self, model, body):
        wait = self.args.pause - (time.time() - self._last)
        if wait > 0:
            time.sleep(wait)
        self._last = time.time()
        self.calls += 1
        req = urllib.request.Request(API % model, data=json.dumps(body).encode("utf-8"),
                                     headers={"Content-Type": "application/json", "x-goog-api-key": self.key})
        with urllib.request.urlopen(req, timeout=self.args.timeout) as r:
            return json.loads(r.read().decode("utf-8"))

    def _speak_key(self, spoken, prof, ki):
        """Один аккаунт: (samples, rate), None (реплика не вышла) или "next" (перейти к следующему ключу)."""
        model = prof["model"]
        tag = "ключ %d" % (ki + 1) if len(self.keys) > 1 else "ключ"
        sc = {"voiceConfig": {"prebuiltVoiceConfig": {"voiceName": prof["voice"]}}}
        if self.args.lang:
            sc["languageCode"] = self.args.lang
        body = {"contents": [{"parts": [{"text": spoken}]}],
                "generationConfig": {"responseModalities": ["AUDIO"], "speechConfig": sc}}
        delay = 4.0
        for attempt in range(self.args.retries + 1):
            try:
                data = self._post(model, body)
            except urllib.error.HTTPError as e:
                msg = ""
                try:
                    msg = e.read().decode("utf-8", "replace")
                except Exception:
                    pass
                code = e.code
                if code in (401, 403) or (code == 400 and "API key" in msg):
                    print("  %s не принят (ошибка %d) — дальше без него" % (tag, code))
                    self.bad.add(ki)
                    return "next"
                if code == 400 and "languageCode" in json.dumps(sc) and "language" in msg.lower():
                    print("  модель %s не принимает languageCode — без него" % model)
                    sc.pop("languageCode", None)
                    continue
                if code == 404:
                    print("  модели %s нет (404) — её реплики пропущены. Другая модель: --model-map %s=<модель>" % (model, model))
                    self.dead[model] = "missing"
                    return None
                if code == 429:
                    if re.search(r"PerDay|per day|daily", msg, re.I):
                        print("  %s: суточная квота %s кончилась" % (tag, model))
                        self.spent.add((model, ki))
                        return "next"
                    m = re.search(r'"retryDelay":\s*"(\d+)', msg)
                    sec = float(m.group(1)) + 1 if m else 62.0
                    if attempt >= self.args.retries:
                        print("  %s: %s — 429 не проходит, следующий аккаунт" % (tag, model))
                        self.spent.add((model, ki))
                        return "next"
                    print("  %s: лимит в минуту, жду %.0f с…" % (model, sec))
                    time.sleep(sec)
                    continue
                if code >= 500 and attempt < self.args.retries:
                    print("  %s: ошибка сервера %d, повтор через %.0f с" % (model, code, delay))
                    time.sleep(delay)
                    delay *= 2
                    continue
                print("  %s: ошибка %d %s" % (model, code, msg[:160].replace("\n", " ")))
                return None
            except (urllib.error.URLError, TimeoutError, ConnectionError, OSError) as e:
                if attempt < self.args.retries:
                    print("  сеть: %s — повтор через %.0f с" % (type(e).__name__, delay))
                    time.sleep(delay)
                    delay *= 2
                    continue
                print("  сеть недоступна: %s" % e)
                return None
            cand = (data.get("candidates") or [{}])[0]
            for p in cand.get("content", {}).get("parts", []):
                if "inlineData" in p:
                    return _pcm(p["inlineData"])
            print("  ответ без звука (%s) — реплика пропущена" % cand.get("finishReason", data.get("promptFeedback", "?")))
            return None
        return None


# ---------------------------------------------------------------- звук

def split_n(samples, rate, n):
    """Разрезать запись пачки на n реплик по n−1 самым длинным паузам (как в gen_voices_adv.py). None — ненадёжно."""
    win = max(1, int(rate * 0.01))
    env = [max(abs(v) for v in samples[i:i + win]) for i in range(0, len(samples), win)]
    if not env:
        return None
    thr = max(env) * 0.05
    gaps, i = [], 0
    while i < len(env):
        if env[i] < thr:
            j = i
            while j < len(env) and env[j] < thr:
                j += 1
            if i > 0 and j < len(env):
                gaps.append((j - i, i, j))
            i = j
        else:
            i += 1
    if len(gaps) < n - 1:
        return None
    gaps.sort(reverse=True)
    chosen = gaps[:n - 1]
    if n > 1 and chosen[-1][0] < 35:
        return None
    if len(gaps) >= n and n > 1 and gaps[n - 1][0] * 1.25 > chosen[-1][0]:
        return None
    cuts = sorted(((st + en) // 2) * win for _, st, en in chosen)
    out, prev = [], 0
    for c in cuts:
        out.append(samples[prev:c])
        prev = c
    out.append(samples[prev:])
    return out


def plausible(dur, text):
    """Длина записи похожа на реплику (русская речь ~13–16 знаков в секунду)."""
    exp = len(text) * 0.066 + text.count("…") * 0.4 + text.count("...") * 0.4
    return exp * 0.4 <= dur <= exp * 2.4 + 1.2


def write_wav(samples, rate, dst):
    """Обрезка тишины по краям, громкость к одному уровню (как у готовых записей), WAV 16 бит моно."""
    s = samples
    thr = max(1, int(max((abs(v) for v in s), default=1) * 0.03))
    first = next((i for i, v in enumerate(s) if abs(v) > thr), 0)
    last = len(s) - next((i for i, v in enumerate(reversed(s)) if abs(v) > thr), 0)
    pad = int(rate * 0.06)
    s = s[max(0, first - pad):min(len(s), last + pad)]
    peak = max(1, max(abs(v) for v in s)) if len(s) else 1
    k = 24000.0 / peak
    s = array.array("h", [max(-32767, min(32767, int(v * k))) for v in s])
    with wave.open(dst, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(s.tobytes())
    return len(s) / float(rate)


def find_ffmpeg(mode):
    if mode == "off":
        return None
    exe = shutil.which("ffmpeg")
    if exe is None and mode == "on":
        print("ffmpeg не найден в PATH — подготовка звука без него (--ffmpeg off, чтобы не видеть это)")
    return exe


def ffmpeg_polish(exe, path, rate):
    """Подготовка под Godot: срез гула ниже 60 Гц и выравнивание громкости речи (EBU R128), тот же WAV 16 бит моно."""
    tmp = path + ".ff.wav"
    cmd = [exe, "-y", "-loglevel", "error", "-i", path, "-af", "highpass=f=60,loudnorm=I=-19:TP=-2:LRA=9",
           "-ar", str(rate), "-ac", "1", "-c:a", "pcm_s16le", tmp]
    try:
        subprocess.run(cmd, check=True, timeout=60)
        os.replace(tmp, path)
        return True
    except Exception as e:
        print("  ffmpeg не справился (%s) — оставлена запись без него" % type(e).__name__)
        if os.path.exists(tmp):
            os.remove(tmp)
        return False


# ---------------------------------------------------------------- манифест и связи

def read_json(path, default):
    if os.path.exists(path):
        try:
            return json.load(io.open(path, encoding="utf-8"))
        except ValueError:
            print("не читается %s — начат заново (старый сохранён рядом .bad)" % path)
            shutil.copyfile(path, path + ".bad")
    return default


def write_json_atomic(path, data, indent=1):
    tmp = path + ".tmp"
    with io.open(tmp, "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, ensure_ascii=False, indent=indent)
        f.write("\n")
    os.replace(tmp, path)


def link_lines(done_ids):
    """Проставить поле voice у записанных реплик data/dialogue/lines.json, сохранив вид файла (реплика — строка)."""
    if not done_ids or not os.path.exists(LINES):
        return 0
    data = json.load(io.open(LINES, encoding="utf-8"))
    n = 0
    for lid, fn in done_ids.items():
        l = data.get(lid)
        if isinstance(l, dict):
            want = "res://audio/voice/" + fn
            if l.get("voice") != want:
                l["voice"] = want
                n += 1
    if n == 0:
        return 0
    parts = []
    for k, v in data.items():
        parts.append("  %s: %s" % (json.dumps(k, ensure_ascii=False), json.dumps(v, ensure_ascii=False)))
    tmp = LINES + ".tmp"
    with io.open(tmp, "w", encoding="utf-8", newline="\n") as f:
        f.write("{\n" + ",\n".join(parts) + "\n}\n")
    os.replace(tmp, LINES)
    return n


def godot_import():
    exe = os.environ.get("GODOT_BIN") or GODOT_DEFAULT
    if not os.path.exists(exe):
        print("Godot не найден (%s) — импорт сделай сам: tools\\check.bat или открой проект в редакторе" % exe)
        return False
    print("Импорт в Godot…")
    try:
        r = subprocess.run([exe, "--headless", "--path", ROOT, "--import"], timeout=900,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        print("Импорт: %s" % ("готово" if r.returncode == 0 else "код %d" % r.returncode))
        return r.returncode == 0
    except subprocess.TimeoutExpired:
        print("Импорт не закончился за 15 минут")
        return False


# ---------------------------------------------------------------- отчёты

def report(items, man, missing):
    by = {}
    for it in items:
        st = status(it, man)
        row = by.setdefault(it["speaker"], {"ready": 0, "todo": 0, "stale": 0, "unapproved": 0, "model": it["prof"]["model"]})
        row[st] += 1
    total = {k: sum(r[k] for r in by.values()) for k in ("ready", "todo", "stale", "unapproved")}
    print("%-24s %6s %6s %8s %10s  %s" % ("говорящий", "готово", "ждёт", "устарел", "не утвержд", "модель"))
    for who in sorted(by, key=lambda w: (-by[w]["todo"], w)):
        r = by[who]
        print("%-24s %6d %6d %8d %10d  %s" % (who[:24], r["ready"], r["todo"], r["stale"], r["unapproved"], r["model"]))
    print("ВСЕГО: реплик %d — готово %d, ждёт записи %d, записано другим голосом/моделью %d, не утверждено %d"
          % (len(items), total["ready"], total["todo"], total["stale"], total["unapproved"]))
    if missing:
        names = sorted(set(w for w, _ in missing))
        print("Нет голоса в data/voices.json у %d говорящих (их реплики только текстом): %s" % (len(names), ", ".join(names)))
    known = set(it["file"] for it in items)
    orphans = sorted(f for f in os.listdir(OUT) if f.startswith("v_") and f.endswith(".wav") and f not in known)
    if orphans:
        print("Записи без реплики (текст поменяли или удалили) — %d: %s%s" % (len(orphans), ", ".join(orphans[:8]),
                                                                              " …" if len(orphans) > 8 else ""))
    return total


def export_csv(items, man, path):
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    with io.open(path, "w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f)
        w.writerow(["file", "status", "speaker", "text", "emotion", "voice", "model", "source", "id"])
        for it in items:
            w.writerow([it["file"], status(it, man), it["speaker"], it["text"], it["emotion"], it["prof"]["voice"],
                        it["prof"]["model"], it["source"], it["id"]])
    print("Сценарий озвучки: %s (%d строк)" % (path, len(items)))


def selftest():
    assert line_file("Староста", "Здравствуй, путник.").startswith("v_") and len(line_file("a", "b")) == 18
    assert hashlib.md5("a|b".encode()).hexdigest()[:12] in line_file("a", "b")
    p3 = {"model": "gemini-3.8-flash-tts", "tag": "old man", "voice": "Charon"}
    assert style_text("Привет", p3, "sad") == "[old man, sad] Привет"
    assert style_text("Привет", p3, "calm") == "[old man] Привет"
    p25 = {"model": "gemini-2.5-flash-preview-tts", "style": "Say gruffly: ", "voice": "Iapetus"}
    assert style_text("Стой", p25, "angry") == "Say gruffly, sounding angry: Стой"
    rate = 1000
    tone = array.array("h", [8000 if (i // 3) % 2 else -8000 for i in range(400)])
    gap = array.array("h", [0] * 600)
    parts = split_n(tone + gap + tone + gap[:100] + tone, rate, 2)
    assert parts is not None and len(parts) == 2
    sig = signature(p3, "x")
    assert sig == ["x", "Charon", "old man", "gemini-3.8-flash-tts"]
    m = TEXT_RE.match('"Бабка Матрёна" (sad): Сядь, послушай.')
    assert m.group("qn") == "Бабка Матрёна" and m.group("p") == "sad"
    print("самопроверка: всё верно")


# ---------------------------------------------------------------- главное

def main():
    ap = argparse.ArgumentParser(description="Озвучка реплик игры через Gemini TTS (ключ — GEMINI_API_KEY).",
                                 formatter_class=argparse.RawDescriptionHelpFormatter, epilog=__doc__.split("Примеры:")[1])
    ap.add_argument("--dry-run", "--dry", action="store_true", help="только показать, что будет записано")
    ap.add_argument("--report", action="store_true", help="сводка по персонажам: готово / ждёт / устарело")
    ap.add_argument("--export-csv", metavar="PATH", help="выгрузить сценарий озвучки в CSV")
    ap.add_argument("--selftest", action="store_true", help="проверить сам инструмент без сети")
    ap.add_argument("--limit", type=int, default=0, help="записать не больше N реплик")
    ap.add_argument("--speaker", action="append", help="только этот говорящий (можно несколько)")
    ap.add_argument("--source", action="append", help="только источник: dtl, boss, companion, bark, lines, file")
    ap.add_argument("--only", action="append", help="только эти файлы или id реплик")
    ap.add_argument("--from", dest="from_files", action="append", help="свой список реплик: .csv или .json")
    ap.add_argument("--include-unapproved", action="store_true", help="писать и реплики с approved: false")
    ap.add_argument("--force", action="store_true", help="перезаписать уже записанные (только выбранные фильтрами)")
    ap.add_argument("--yes", action="store_true", help="не спрашивать подтверждение для --force")
    ap.add_argument("--model-map", action="append", default=[], metavar="OLD=NEW",
                    help="временно писать модель OLD моделью NEW (голос может звучать иначе!)")
    ap.add_argument("--default-model", default="", help="модель для говорящих без своей (по умолчанию из voices.json)")
    ap.add_argument("--lang", default="", help="код языка для синтеза, например ru-RU (если модель понимает)")
    ap.add_argument("--batch", type=int, default=1, help="реплик одного персонажа в одном запросе (экономит квоту; 1 — по одной)")
    ap.add_argument("--retries", type=int, default=3)
    ap.add_argument("--timeout", type=float, default=90.0)
    ap.add_argument("--pause", type=float, default=2.0, help="секунд между запросами")
    ap.add_argument("--ffmpeg", choices=["auto", "on", "off"], default="off",
                    help="подготовка звука через ffmpeg (по умолчанию выключена: громкость как у готовых записей 27.11)")
    ap.add_argument("--godot-import", action="store_true", help="после записи запустить импорт Godot")
    ap.add_argument("--out", default="", help="папка записи (по умолчанию audio/voice; для проб — другая)")
    args = ap.parse_args()

    if args.selftest:
        selftest()
        return 0
    global OUT, BACKUP
    probe = False
    if args.out and os.path.abspath(args.out) != os.path.abspath(OUT):
        OUT = os.path.abspath(args.out)
        BACKUP = os.path.join(OUT, "_backup")     # проба в другой папке: проект не трогаем вовсе
        probe = True
    os.makedirs(OUT, exist_ok=True)
    if args.force and not (args.only or args.speaker or args.source):
        print("--force перезаписывает готовые записи: укажи, какие (--only, --speaker или --source).")
        return 3
    cfg = load("data/voices.json")
    if args.default_model:
        cfg["model"] = args.default_model
    remap = {}
    for m in args.model_map:
        if "=" not in m:
            print("--model-map пишется так: старая=новая")
            return 3
        a, b = m.split("=", 1)
        remap[a.strip()] = b.strip()
    man_path = os.path.join(OUT, "manifest.json")
    man = read_json(man_path, {})
    index_path = os.path.join(OUT, "index.json")
    index = read_json(index_path, {})
    items, missing = collect(args, cfg)
    for it in items:
        if it["prof"]["model"] in remap:
            it["prof"] = dict(it["prof"], model=remap[it["prof"]["model"]])

    if args.report:
        report(items, man, missing)
    if args.export_csv:
        export_csv(items, man, args.export_csv)
    if args.report or args.export_csv:
        return 0

    chosen = select(items, args)
    todo, overwrite, skipped = [], [], {"ready": 0, "stale": 0, "unapproved": 0}
    for it in chosen:
        st = status(it, man)
        if st == "todo" or (st == "unapproved" and args.include_unapproved):
            todo.append(it)
        elif args.force and st in ("ready", "stale"):
            overwrite.append(it)
        else:
            skipped[st] = skipped.get(st, 0) + 1
    print("Реплик всего %d, выбрано %d: к записи %d, к перезаписи %d; пропущено — готовые %d, другим голосом %d, не утверждены %d"
          % (len(items), len(chosen), len(todo), len(overwrite), skipped["ready"], skipped["stale"], skipped["unapproved"]))
    if skipped["stale"]:
        print("  «Другим голосом» — файл есть, но голос/модель/манера в voices.json уже другие. Не трогаю; перезапись — --force.")
    work = todo + overwrite
    if args.limit:
        work = work[:args.limit]
    if args.dry_run:
        for it in work:
            mark = "ПЕРЕЗАПИСЬ " if it in overwrite else ""
            print("  %s%-20s %-18s %-26s %s" % (mark, it["file"], it["speaker"][:18], it["prof"]["model"], it["text"][:70]))
        return 0
    if not work:
        print("Записывать нечего.")
        return 0

    keys = [k.strip().strip('"') for k in re.split(r"[,;\s]+", os.environ.get("GEMINI_API_KEY", "")) if k.strip()]
    if not keys:
        print("Нет ключа: переменная окружения GEMINI_API_KEY не задана.\n"
              "  PowerShell на этот сеанс:  $env:GEMINI_API_KEY = \"твой ключ\"\n"
              "  Навсегда:                  setx GEMINI_API_KEY \"твой ключ\"  (и открыть новое окно)\n"
              "Ключ — в Google AI Studio (aistudio.google.com → Get API key). В файлы проекта ключ не кладём.")
        return 1
    odd = [i + 1 for i, k in enumerate(keys) if not (k.isascii() and k.isprintable())]
    if odd:
        print("Ключ №%s в GEMINI_API_KEY — не ключ (русские буквы или лишние знаки; похоже, вставлен пример «ключ1»).\n"
              "  Подставь настоящие ключи из AI Studio через запятую." % ", ".join(map(str, odd)))
        return 1
    if overwrite and not args.yes:
        print("Будут ПЕРЕЗАПИСАНЫ %d готовых записей (старые уйдут в audio_src/voice_backup/):" % len(overwrite))
        for it in overwrite[:20]:
            print("   ", it["file"], it["speaker"], "—", it["text"][:60])
        try:
            ans = input("Перезаписать? [y/N] ").strip().lower()
        except EOFError:
            ans = ""
        if ans not in ("y", "yes", "д", "да"):
            print("Отменено — ничего не перезаписано.")
            work = [w for w in work if status(w, man) not in ("ready", "stale")]
            overwrite = []
            if not work:
                return 0

    ff = find_ffmpeg(args.ffmpeg)
    gem = Gemini(keys, args)
    if len(keys) > 1:
        print("Аккаунтов Gemini: %d (квота кончилась у одного — берётся следующий)" % len(keys))
    stamp = datetime.datetime.now().strftime("%Y%m%d_%H%M%S")
    linked = {}
    done = 0
    batch_log = os.path.join(ROOT, "build", "voices_batch_files.txt")

    def save(it, samples, rate, from_batch=False):
        dst = os.path.join(OUT, it["file"])
        tmp = dst + ".new.wav"
        dur = write_wav(samples, rate, tmp)
        if ff:
            ffmpeg_polish(ff, tmp, rate)
        if os.path.exists(dst):
            bdir = os.path.join(BACKUP, stamp)
            os.makedirs(bdir, exist_ok=True)
            shutil.copy2(dst, os.path.join(bdir, it["file"]))
        os.replace(tmp, dst)
        man[it["file"]] = signature(it["prof"], it["text"])
        index[it["file"]] = {"speaker": it["speaker"], "text": it["text"], "emotion": it["emotion"], "source": it["source"],
                             "id": it["id"], "voice": it["prof"]["voice"], "model": it["prof"]["model"],
                             "sec": round(dur, 2), "date": stamp, "batch": from_batch}
        if it["id"] and it["source"].startswith("lines:"):
            linked[it["id"]] = it["file"]
        write_json_atomic(man_path, man)
        write_json_atomic(index_path, index)
        if from_batch:
            os.makedirs(os.path.dirname(batch_log), exist_ok=True)
            io.open(batch_log, "a", encoding="utf-8").write("%s\t%s: %s\n" % (it["file"], it["speaker"], it["text"]))
        print("%-20s %5.2f c  %s: %s%s" % (it["file"], dur, it["speaker"][:16], it["text"][:60], "  [пачка]" if from_batch else ""))
        return dur

    def single(it):
        got = gem.speak(style_text(it["text"], it["prof"], it["emotion"]), it["prof"])
        if got is None:
            return False
        tmp_dur = len(got[0]) / float(got[1])
        # модель 3.x иногда читает метку манеры вслух — запись слишком длинная: повтор без метки
        if not it["prof"]["model"].startswith("gemini-2.5") and tmp_dur > 3.5 + len(it["text"]) * 0.14:
            print("  %s: %.1f c — похоже, прочитана метка, повтор без неё" % (it["file"], tmp_dur))
            got = gem.speak(style_text(it["text"], it["prof"], it["emotion"], with_tag=False), it["prof"])
            if got is None:
                return False
        save(it, got[0], got[1])
        return True

    groups = []
    for it in work:
        k = (it["speaker"], it["prof"]["model"], it["prof"]["voice"], it["emotion"])
        if groups and groups[-1][0] == k and len(groups[-1][1]) < max(1, args.batch):
            groups[-1][1].append(it)
        else:
            groups.append([k, [it]])
    try:
        for _, chunk in groups:
            if len(chunk) == 1 or chunk[0]["prof"]["model"] in gem.dead:
                for it in chunk:
                    done += 1 if single(it) else 0
                continue
            prof = chunk[0]["prof"]
            joined = "\n\n".join(c["text"] for c in chunk)
            if prof["model"].startswith("gemini-2.5"):
                lead = prof.get("style", "").strip().rstrip(":").strip()
                spoken = (lead + ". " if lead else "") + "Read each line separately, with a long pause between the lines:\n\n" + joined
            else:
                spoken = style_text(joined, prof, chunk[0]["emotion"])
            got = gem.speak(spoken, prof)
            pieces = split_n(got[0], got[1], len(chunk)) if got else None
            if pieces and all(plausible(len(pc) / float(got[1]), c["text"]) for c, pc in zip(chunk, pieces)):
                for c, pc in zip(chunk, pieces):
                    save(c, pc, got[1], True)
                    done += 1
            else:
                if got:
                    print("  пачка %s (%d) не разрезалась — по одной" % (prof["who"], len(chunk)))
                for it in chunk:
                    done += 1 if single(it) else 0
    except KeyError_ as e:
        print(str(e))
        if not probe:
            link_lines(linked)
        return 1
    except KeyboardInterrupt:
        print("\nОстановлено. Записанное сохранено.")
    n_link = 0 if probe else link_lines(linked)
    left = len(work) - done
    print("Записано: %d, осталось: %d, запросов к Gemini: %d%s" % (done, left, gem.calls,
          "; поле voice проставлено у %d реплик" % n_link if n_link else ""))
    if gem.dead:
        print("Отложены модели: " + ", ".join("%s (%s)" % kv for kv in gem.dead.items()))
    if done and args.godot_import and not probe:
        godot_import()
    elif done:
        print("Новые файлы увидит игра после импорта: tools\\check.bat (или --godot-import).")
    return 2 if left else 0


if __name__ == "__main__":
    sys.exit(main())

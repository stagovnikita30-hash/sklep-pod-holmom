"""Проверка сборки: в .exe/.pck и рядом с ним не должно быть ключей API.
Ищет образцы ключей (Gemini AIza…/AQ.…, Groq gsk_…, Cloudflare cfut_/cfat_…) и точные значения ключей
из config/ai_secret.cfg (если файл есть). Сами ключи не печатает — только где и что за вид.
Запуск: python tools/check_build_secrets.py build\\Slovoplet_Team.exe [ещё файлы или папки…]
Код выхода 1 — ключи найдены (сборку не отдавать), 0 — чисто. Вызывается из tools/build.bat.
"""
import configparser, os, re, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
PATTERNS = {
    "Gemini (AIza…)": re.compile(rb"AIza[0-9A-Za-z_\-]{30,}"),
    "Gemini (AQ.…)": re.compile(rb"AQ\.[0-9A-Za-z_\-]{40,}"),
    "Groq (gsk_…)": re.compile(rb"gsk_[0-9A-Za-z]{40,}"),
    "Cloudflare (cfut_/cfat_…)": re.compile(rb"cf[au]t_[0-9A-Za-z_\-]{30,}"),
}


def local_secrets():
    cfg = configparser.ConfigParser()
    out = []
    path = os.path.join(ROOT, "config", "ai_secret.cfg")
    if not os.path.exists(path):
        return out
    cfg.read(path, encoding="utf-8")
    for sec in cfg.sections():
        for k, v in cfg[sec].items():
            if "key" in k or "token" in k:
                for part in v.strip().strip('"').strip("[]").split(","):
                    part = part.strip().strip('"')
                    if len(part) >= 20:
                        out.append(("%s.%s" % (sec, k), part.encode()))
    return out


def scan(path, secrets):
    found = []
    with open(path, "rb") as f:
        data = f.read()
    for name, rx in PATTERNS.items():
        n = len(rx.findall(data))
        if n:
            found.append("%s ×%d" % (name, n))
    for name, val in secrets:
        if val in data:
            found.append("точный ключ из ai_secret.cfg [%s]" % name)
    return found


def main():
    targets = sys.argv[1:] or [os.path.join(ROOT, "build")]
    files = []
    for t in targets:
        if os.path.isdir(t):
            for root, _, names in os.walk(t):
                if os.sep + "ai" in root:   # свой ИИ (модель и llama) — большие файлы без ключей
                    continue
                files += [os.path.join(root, n) for n in names if n.lower().endswith((".exe", ".pck", ".cfg", ".json", ".txt"))]
        elif os.path.exists(t):
            files.append(t)
    secrets = local_secrets()
    bad = 0
    for f in files:
        found = scan(f, secrets)
        if found:
            bad += 1
            print("КЛЮЧИ НАЙДЕНЫ: %s — %s" % (f, ", ".join(found)))
    print("проверено файлов: %d, с ключами: %d" % (len(files), bad))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())

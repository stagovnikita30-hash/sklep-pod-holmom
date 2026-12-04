# Маршруты, где реквизиту склепа и пещер стоять нельзя (DUNGEONS_AND_PUZZLES.md §10.3): точки телепортов сценариев
# и пути бота (goto/use/cast) по уровням → data/<уровень>.json → dress.keep ([x, z] — точка, [x1, z1, x2, z2] — отрезок, м).
# Запуск: python -I -X utf8 tools/gen_dress_keep.py   (после новых сценариев и путей бота; тест test_dress_rules сверяет).
import glob
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LEVELS = ("crypt", "caves")


def r1(v):
    return round(float(v), 1)


def scenario_points():
    out = {k: [] for k in LEVELS}
    for f in sorted(glob.glob(os.path.join(ROOT, "tests", "scenarios", "*.json"))):
        d = json.load(open(f, encoding="utf-8"))
        lv = str(d.get("level", "arena"))
        for st in d.get("steps", []):
            if isinstance(st.get("level"), str):
                lv = st["level"]
            tp = st.get("teleport")
            if lv in out and isinstance(tp, list) and len(tp) >= 3:
                out[lv].append([r1(tp[0]), r1(tp[2])])
            en = st.get("enemy")
            if lv in out and isinstance(en, dict) and isinstance(en.get("teleport"), list):
                t = en["teleport"]
                out[lv].append([r1(t[0]), r1(t[2])])
    return out


def bot_paths():
    out = {k: [] for k in LEVELS}
    for f in sorted(glob.glob(os.path.join(ROOT, "tests", "autoplay", "*.json"))):
        d = json.load(open(f, encoding="utf-8"))
        lv = str(d.get("level", "world"))
        prev = None
        for t in d.get("tasks", []):
            if t.get("do") == "wait_level":
                lv = str(t.get("id", lv))
                prev = None
                continue
            if lv not in out:
                continue
            pts = []
            if isinstance(t.get("path"), list):
                pts += [p for p in t["path"] if isinstance(p, list) and len(p) >= 2]
            if isinstance(t.get("from"), list):
                pts.append(t["from"])
            for p in pts:
                cur = [r1(p[0]), r1(p[1])]
                if prev is not None and prev != cur:
                    out[lv].append(prev + cur)
                else:
                    out[lv].append(cur)
                prev = cur
    return out


def main():
    sp = scenario_points()
    bp = bot_paths()
    for lv in LEVELS:
        p = os.path.join(ROOT, "data", lv + ".json")
        txt = open(p, encoding="utf-8").read()
        d = json.loads(txt)
        if "dress" not in d:
            print(lv, ": нет dress — пропуск")
            continue
        keep = []
        for k in sp[lv] + bp[lv]:
            if k not in keep:
                keep.append(k)
        d["dress"]["keep"] = keep
        # пишем только ключ keep, остальной файл не трогаем: заменяем строку "keep": [...] в блоке dress
        new = json.dumps(keep, ensure_ascii=False)
        start = txt.find('"keep":', txt.find('"dress"'))
        if start < 0:
            print(lv, ": в dress нет строки keep — добавь \"keep\": [] вручную")
            sys.exit(1)
        depth = 0
        i = txt.find("[", start)
        j = i
        while True:
            if txt[j] == "[":
                depth += 1
            elif txt[j] == "]":
                depth -= 1
                if depth == 0:
                    break
            j += 1
        txt = txt[:i] + new + txt[j + 1:]
        open(p, "w", encoding="utf-8", newline="\n").write(txt)
        print(lv, ": точек и отрезков", len(keep))


if __name__ == "__main__":
    main()

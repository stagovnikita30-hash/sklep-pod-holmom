# Сводка прогонов бота: python -I tools/autoplay_summary.py <имя задачи> [<имя> …] [--seeds N]
# Читает build/autoplay/<имя>_<seed>/summary.json и печатает исход, время, урон, гибели, оценку, разнообразие ударов босса.
import collections
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
args = [a for a in sys.argv[1:] if not a.startswith("--")]
seeds = 6
for a in sys.argv[1:]:
    if a.startswith("--seeds="):
        seeds = int(a.split("=")[1])
for name in args:
    rows = []
    atk = collections.Counter()
    grams = collections.Counter()
    for s in range(1, seeds + 1):
        p = os.path.join(ROOT, "build", "autoplay", "%s_%d" % (name, s), "summary.json")
        if not os.path.exists(p):
            continue
        r = json.load(open(p, encoding="utf-8"))
        st = r["stats"]
        t = st.get("trial", {})
        a = st.get("boss_attacks", [])
        atk.update(a)
        for i in range(len(a) - 2):
            grams[tuple(a[i:i + 3])] += 1
        rows.append("%s %sс урон %s гибели %s %s" % ("ok" if r["passed"] else "FAIL", t.get("sec", st.get("boss_time")),
                    t.get("damage", st.get("damage_taken")), t.get("deaths", st.get("deaths")), t.get("grade", "")))
        for f in r.get("fails", []):
            rows.append("   ! " + f)
    print("== " + name)
    for x in rows:
        print("  " + x)
    if atk:
        print("  удары:", ", ".join("%s %d" % kv for kv in atk.most_common()))
        if grams:
            print("  троек %d, разных %d, частая %s" % (sum(grams.values()), len(grams), grams.most_common(1)))

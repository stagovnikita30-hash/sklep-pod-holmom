# Опись моделей капитана параллельно (этап 9): python -I -X utf8 tools/inventory_models.py <выход.jsonl> [--jobs=4]
# Пишет по строке JSON на модель (tools/blender/inventory_models.py), потом печатает короткую таблицу.
import json, os, subprocess, sys, concurrent.futures as cf

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BLENDER = r"C:\Program Files\Blender Foundation\Blender 5.3\blender.exe"
SRC = "C:/Users/LENOVO/Desktop/3 д модельки"
out = sys.argv[1]
jobs = 4
for a in sys.argv[2:]:
	if a.startswith("--jobs="):
		jobs = int(a.split("=")[1])
names = sorted(os.path.splitext(f)[0] for f in os.listdir(SRC) if f.lower().endswith(".glb"))
groups = [names[i::jobs] for i in range(jobs)]


def run(i):
	part = out + ".part%d" % i
	subprocess.run([BLENDER, "-b", "--factory-startup", "-P", os.path.join(ROOT, "tools", "blender", "inventory_models.py"),
		"--", SRC, part, "|".join(groups[i])], capture_output=True)
	return part


with cf.ThreadPoolExecutor(jobs) as ex:
	parts = list(ex.map(run, range(jobs)))
rows = []
for p in parts:
	if os.path.isfile(p):
		rows += [json.loads(l) for l in open(p, encoding="utf8") if l.strip()]
		os.remove(p)
rows.sort(key=lambda r: r["file"])
with open(out, "w", encoding="utf8", newline="\n") as f:
	for r in rows:
		f.write(json.dumps(r, ensure_ascii=False) + "\n")
for r in rows:
	if "error" in r:
		print(r["file"], "ERROR", r["error"])
		continue
	m = r["mats"][0] if r["mats"] else {}
	print("%-42s tris %6d  size %s  fwd %s %s  img %s  metal %s/%s rough %s" % (r["file"], r["tris"],
		"x".join("%.2f" % c for c in r["size"]), r["fwd"], r["fwd_d"], ",".join("%d" % i["w"] for i in r["images"]),
		m.get("metal"), m.get("mr_metal_mean"), m.get("mr_rough_mean")))

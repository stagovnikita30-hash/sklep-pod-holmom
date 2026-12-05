# Пакетная подготовка персонажей капитана (этап 9): tools/custom_models.json → Blender без окна
# (tools/blender/rig_custom_char.py) → art/characters/custom/<id>/<id>.glb; суставы, картинка проверки и журнал Blender —
# build/rig/<id>/ (не в папке игры: иначе попадут в сборку).
# python -I -X utf8 tools/rig_custom_chars.py [id ...] [--jobs=3]
# Без id — все. Существующие файлы перезаписываются (исходники капитана не трогаются).
import json, os, subprocess, sys, concurrent.futures as cf

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BLENDER = r"C:\Program Files\Blender Foundation\Blender 5.3\blender.exe"
SCRIPT = os.path.join(ROOT, "tools", "blender", "rig_custom_char.py")
cfg = json.load(open(os.path.join(ROOT, "tools", "custom_models.json"), encoding="utf8"))
args = [a for a in sys.argv[1:] if not a.startswith("--")]
jobs = 3
for a in sys.argv[1:]:
	if a.startswith("--jobs="):
		jobs = int(a.split("=", 1)[1])
ids = args or list(cfg["chars"].keys())


def run(cid):
	c = cfg["chars"][cid]
	src = os.path.join(cfg["src_dir"], c["src"] + ".glb")
	out_dir = os.path.join(ROOT, "art", "characters", "custom", cid)
	os.makedirs(out_dir, exist_ok=True)
	dst = os.path.join(out_dir, cid + ".glb")
	extra = ["tex=%d" % c.get("tex", 2048), "tris=%d" % c.get("tris", 16000), "metal=%s" % c.get("metal", "0.0")]
	for k, v in c.get("opt", {}).items():
		extra.append("%s=%s" % (k, v))
	cmd = [BLENDER, "-b", "--factory-startup", "-P", SCRIPT, "--", src, dst, str(c["h"])] + extra
	p = subprocess.run(cmd, capture_output=True, text=True, encoding="utf8", errors="replace")
	# служебное (суставы, картинка проверки, журнал Blender) — в build/rig/<id>/, не в папку игры (иначе попадёт в сборку)
	dbg = os.path.join(ROOT, "build", "rig", cid)
	os.makedirs(dbg, exist_ok=True)
	for ext in (".joints.json", ".joints.png"):
		src_f = os.path.join(out_dir, cid + ext)
		if os.path.isfile(src_f):
			os.replace(src_f, os.path.join(dbg, cid + ext))
	log = os.path.join(dbg, cid + ".rig.log")
	with open(log, "w", encoding="utf8", newline="\n") as f:
		f.write(p.stdout)
		f.write(p.stderr)
	lines = [ln for ln in p.stdout.splitlines() if ln.startswith("RIG")]
	ok = os.path.isfile(dst) and any("done" in ln for ln in lines)
	return cid, ok, [ln for ln in lines if any(w in ln for w in ("joints", "heat", "fallback", "decimate", "yaw"))]


with cf.ThreadPoolExecutor(max_workers=jobs) as ex:
	for cid, ok, info in ex.map(run, ids):
		print(("OK  " if ok else "FAIL") + " " + cid)
		for ln in info:
			print("     " + ln)

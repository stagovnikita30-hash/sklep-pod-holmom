# Подготовка моделей мира капитана (этап 9): tools/world_models.json → art/custom/<id>.glb через Blender без окна.
#   python -I -X utf8 tools/prep_world_models.py [id1,id2,…] [--out=папка] [--jobs=4]
# Без списка — все модели. Итог (размеры, треугольники, текстуры) — build/world_models_report.json.
# После первого импорта Godot (sh tools/godot_import_locked.sh): python -I -X utf8 tools/prep_world_models.py --vram
# — текстурам этих моделей сжатие VRAM с мипмапами, и ещё раз импорт под замком.
import json, os, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BLENDER = r"C:\Program Files\Blender Foundation\Blender 5.3\blender.exe"


def one(mid, m, src_dir, out_dir):
	src = os.path.join(src_dir, m["src"] + ".glb")
	out = os.path.join(out_dir, mid + ".glb").replace("\\", "/")
	cmd = [BLENDER, "-b", "--factory-startup", "-P", os.path.join(ROOT, "tools", "blender", "prep_custom_model.py"), "--",
		"prop", src, out] + m.get("args", "").split()
	r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
	res = {"id": mid, "src": m["src"], "where": m.get("where", "")}
	for line in r.stdout.splitlines():
		if line.startswith("PREPJSON "):
			res.update(json.loads(line[9:]))
	if "tris" not in res:
		res["error"] = (r.stdout[-1500:] + r.stderr[-1500:])
	print(mid, res.get("size_xyz"), res.get("tris_in"), "->", res.get("tris"), res.get("images"), res.get("error", "")[:300], flush=True)
	return res


def vram(cfg):
	"""Текстуры, извлечённые Godot из наших .glb, — сжатие VRAM и мипмапы (по умолчанию импорт ставит «без потерь»)."""
	ids = list(cfg["models"].keys())
	d = os.path.join(ROOT, cfg.get("out_dir", "art/custom"))
	n = 0
	for f in sorted(os.listdir(d)):
		if not f.endswith(".import") or f.endswith(".glb.import"):
			continue
		if not any(f.startswith(i + "_") for i in ids):
			continue
		p = os.path.join(d, f)
		s = open(p, encoding="utf-8").read()
		s2 = s.replace("compress/mode=0", "compress/mode=2").replace("mipmaps/generate=false", "mipmaps/generate=true")
		s2 = s2.replace("detect_3d/compress_to=1", "detect_3d/compress_to=0")
		if s2 != s:
			with open(p, "w", encoding="utf-8", newline="\n") as fo:
				fo.write(s2)
			n += 1
	print("vram: исправлено .import:", n, "(дальше — sh tools/godot_import_locked.sh)")


def main():
	args = [a for a in sys.argv[1:] if not a.startswith("--")]
	opts = dict(a[2:].split("=", 1) for a in sys.argv[1:] if a.startswith("--") and "=" in a)
	cfg = json.load(open(os.path.join(ROOT, "tools", "world_models.json"), encoding="utf-8"))
	if "--vram" in sys.argv:
		vram(cfg)
		return
	only = args[0].split(",") if args else None
	out_dir = opts.get("out", os.path.join(ROOT, cfg.get("out_dir", "art/custom")))
	os.makedirs(out_dir, exist_ok=True)
	items = [(k, v) for k, v in cfg["models"].items() if only is None or k in only]
	with ThreadPoolExecutor(max_workers=int(opts.get("jobs", "4"))) as ex:
		res = list(ex.map(lambda kv: one(kv[0], kv[1], cfg["src_dir"], out_dir), items))
	rp = os.path.join(ROOT, "build", "world_models_report.json")
	old = {}
	if os.path.exists(rp):
		old = {r["id"]: r for r in json.load(open(rp, encoding="utf-8"))}
	for r in res:
		old[r["id"]] = r
	with open(rp, "w", encoding="utf-8", newline="\n") as f:
		json.dump(list(old.values()), f, ensure_ascii=False, indent=1)
	bad = [r["id"] for r in res if "error" in r]
	print("errors:", bad)


main()
